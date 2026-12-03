#!/usr/bin/python3
"""Supervise a root mount broker and an unprivileged API in one container."""
import json
import os
from pathlib import Path
import signal
import socket
import subprocess
import sys
import time


def require_limits(root=Path("/sys/fs/cgroup")):
    for name in ("memory.max", "pids.max"):
        if int((root / name).read_text().strip()) <= 0:
            raise ValueError("Missing container limit")
    if (root / "memory.swap.max").read_text().strip() != "0":
        raise ValueError("Container swap must be disabled")
    quota, period = (root / "cpu.max").read_text().split()
    if (quota != "max" and int(quota) <= 0) or int(period) <= 0:
        raise ValueError("Invalid container CPU scheduling configuration")
    if not 1 <= int((root / "cpu.weight").read_text().strip()) <= 10000:
        raise ValueError("Invalid container CPU weight")


def api_command(config, args):
    uid, gid = int(config["controlUID"]), int(config["gid"])
    if uid <= 0 or gid <= 0:
        raise ValueError("API requires non-root credentials")
    return ["/usr/bin/setpriv", f"--reuid={uid}", f"--regid={gid}",
            "--clear-groups", "--bounding-set=-all", "--inh-caps=-all",
            "--ambient-caps=-all", "--no-new-privs", "/filebeans", *args]


def stop_child(child, timeout):
    if child is None or child.poll() is not None:
        return
    child.terminate()
    try:
        child.wait(timeout=timeout)
    except subprocess.TimeoutExpired:
        child.kill()
        child.wait()


def supervise(config, args, stopping, startup_timeout=30):
    broker = api = None
    try:
        # Validate API identity before starting a broker or touching vaults.
        command = api_command(config, args)
        broker = subprocess.Popen(["/usr/bin/setpriv", "--bounding-set=-kill,-setpcap",
                                   "--inh-caps=-all", "--ambient-caps=-all", "--no-new-privs",
                                   "/usr/local/bin/filebeans-vault-broker", "-config",
                                   "/etc/filebeans/vault-broker.json"])
        deadline = time.monotonic() + startup_timeout
        while not stopping():
            if broker.poll() is not None:
                raise RuntimeError("Vault broker exited during startup")
            try:
                with socket.socket(socket.AF_UNIX) as probe:
                    probe.settimeout(0.2)
                    probe.connect(str(Path(config["runtime"]) / "broker.sock"))
                break
            except (OSError, TimeoutError):
                if time.monotonic() >= deadline:
                    raise RuntimeError("Vault broker readiness timed out")
                time.sleep(0.1)
        if stopping():
            return 0
        api = subprocess.Popen(command)
        while not stopping():
            if broker.poll() is not None or api.poll() is not None:
                raise RuntimeError("FileBeans API or vault broker exited")
            time.sleep(0.1)
        return 0
    finally:
        # Drain API requests before asking the broker to close protected mounts.
        stop_child(api, 35)
        stop_child(broker, 50)


def main():
    stopping = False

    def stop(_signum, _frame):
        nonlocal stopping
        stopping = True

    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)
    os.umask(0o077)
    if os.geteuid() != 0:
        raise ValueError("Container supervisor requires root")
    if Path("/proc/self/cgroup").read_text().strip() != "0::/":
        raise ValueError("Private cgroup namespace required")
    require_limits()
    config = json.loads(Path("/etc/filebeans/vault-broker.json").read_text())
    return supervise(config, sys.argv[1:] or ["-config", "/config/config.json"],
                     lambda: stopping)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception:
        # Configurations and exception messages can contain protected paths.
        print("FileBeans container stopped: supervision, configuration or limits failed", file=sys.stderr)
        sys.exit(1)
