#!/usr/bin/env python3
"""Exercise container supervision with real synthetic Unix-socket children."""
import importlib.util
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import unittest
from unittest.mock import patch

SOURCE = Path(__file__).resolve().parents[1] / "companion/deploy/filebeans-container.py"
spec = importlib.util.spec_from_file_location("contained", SOURCE)
contained = importlib.util.module_from_spec(spec)
spec.loader.exec_module(contained)

CHILD = r'''
import pathlib, signal, socket, sys, time
role, mode, root = sys.argv[1:]
root = pathlib.Path(root)
def record(event):
    with (root / 'events').open('a') as f:
        f.write(role + ':' + event + '\n')
def stop(*_):
    record('stop')
    sys.exit(0)
signal.signal(signal.SIGTERM, stop)
if role == 'broker':
    if mode == 'startup-failure':
        sys.exit(1)
    if mode != 'timeout':
        server = socket.socket(socket.AF_UNIX)
        server.bind(str(root / 'broker.sock'))
        server.listen()
record('ready')
while True:
    events = (root / 'events').read_text()
    if mode == role + '-failure' and 'api:ready' in events:
        record('exit')
        sys.exit(1)
    time.sleep(0.01)
'''


class ContainerTests(unittest.TestCase):
    def test_limits_keep_memory_pids_swap_bounded_with_shares_only_cpu(self):
        valid = {"memory.max": "2147483648", "memory.swap.max": "0",
                 "pids.max": "128", "cpu.max": "max 100000", "cpu.weight": "100"}
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            for name, value in valid.items():
                (root / name).write_text(value)
            contained.require_limits(root)
            for name, value in {"memory.max": "max", "pids.max": "max",
                                "memory.swap.max": "1"}.items():
                with self.subTest(name=name):
                    (root / name).write_text(value)
                    with self.assertRaises(ValueError):
                        contained.require_limits(root)
                    (root / name).write_text(valid[name])

    def test_startup_does_not_require_cpu_controller_files(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            for name, value in {"memory.max": "2147483648", "memory.swap.max": "0",
                                "pids.max": "128"}.items():
                (root / name).write_text(value)
            contained.require_limits(root)

    def run_children(self, mode):
        children = []
        real_popen = subprocess.Popen
        with tempfile.TemporaryDirectory() as temp:
            config = {"controlUID": 1000, "gid": 1000, "runtime": temp}
            events = Path(temp) / "events"
            started = time.monotonic()

            def spawn(command):
                role = "broker" if "/usr/local/bin/filebeans-vault-broker" in command else "api"
                if role == "broker":
                    self.assertIn("--bounding-set=-kill,-setpcap", command)
                if role == "api":
                    self.assertIn("--reuid=1000", command)
                    self.assertIn("--regid=1000", command)
                    for arg in ("--clear-groups", "--bounding-set=-all", "--inh-caps=-all",
                                "--ambient-caps=-all", "--no-new-privs"):
                        self.assertIn(arg, command)
                child = real_popen([sys.executable, "-c", CHILD, role, mode, temp])
                children.append(child)
                return child

            def stopping():
                if time.monotonic() - started > 5:
                    raise AssertionError("Supervisor failed to finish")
                return (mode == "shutdown" and events.exists()
                        and "api:ready" in events.read_text())

            try:
                with patch.object(contained.subprocess, "Popen", side_effect=spawn):
                    if mode == "shutdown":
                        self.assertEqual(contained.supervise(config, [], stopping), 0)
                    else:
                        with self.assertRaises(RuntimeError):
                            contained.supervise(config, [], stopping, startup_timeout=0.2 if mode == "timeout" else 3)
                self.assertTrue(all(child.poll() is not None for child in children))
                return events.read_text().splitlines() if events.exists() else []
            finally:
                for child in children:
                    if child.poll() is None:
                        child.kill()
                    child.wait()

    def test_shutdown_drains_api_before_broker(self):
        events = self.run_children("shutdown")
        self.assertLess(events.index("broker:ready"), events.index("api:ready"))
        self.assertLess(events.index("api:stop"), events.index("broker:stop"))

    def test_broker_failure_stops_api(self):
        self.assertIn("api:stop", self.run_children("broker-failure"))

    def test_api_failure_stops_broker(self):
        self.assertIn("broker:stop", self.run_children("api-failure"))

    def test_startup_failure_never_starts_api(self):
        self.assertFalse(any(event.startswith("api:") for event in self.run_children("startup-failure")))

    def test_startup_timeout_stops_broker_without_starting_api(self):
        events = self.run_children("timeout")
        self.assertIn("broker:stop", events)
        self.assertFalse(any(event.startswith("api:") for event in events))

    def test_root_api_identity_is_rejected(self):
        with self.assertRaises(ValueError):
            contained.api_command({"controlUID": 0, "gid": 1000}, [])


if __name__ == "__main__":
    unittest.main()
