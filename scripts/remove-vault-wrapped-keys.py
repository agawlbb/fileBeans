#!/usr/bin/env python3
"""Remove only EncryptedKey from explicit gocryptfs configs; never print keys.

Dry-run by default. No backup of the old key-bearing config is created.
Public format fields, ownership and permissions are preserved. The existing
device recovery code is required for future mounts, as with FileBeans already.
"""
import argparse
import json
import os
from pathlib import Path
import stat

LIMIT = 1024 * 1024


def unique_object(pairs):
    result = {}
    for name, value in pairs:
        if name in result:
            raise ValueError("Duplicate configuration field")
        result[name] = value
    return result


def remove_wrapped_key(path, apply=False):
    path = Path(path)
    if path.name != "gocryptfs.conf":
        raise ValueError("Expected an explicit gocryptfs.conf path")
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)
    with os.fdopen(fd, "rb") as source:
        info = os.fstat(source.fileno())
        if not stat.S_ISREG(info.st_mode) or info.st_size > LIMIT or info.st_nlink != 1:
            raise ValueError("Expected a bounded regular config without hard links")
        data = source.read(LIMIT + 1)
    if len(data) > LIMIT:
        raise ValueError("Configuration exceeds size limit")
    config = json.loads(data, object_pairs_hook=unique_object)
    if not isinstance(config, dict) or config.get("Version") != 2 or not isinstance(config.get("FeatureFlags"), list):
        raise ValueError("Expected gocryptfs version 2 public format settings")
    fields = [name for name in config if name.casefold() == "encryptedkey"]
    if not fields:
        return False
    for name in fields:
        del config[name]
    public = (json.dumps(config, indent=2) + "\n").encode()
    if len(public) > LIMIT:
        raise ValueError("Public configuration exceeds size limit")
    if not apply:
        return True
    # Only sanitized bytes enter the temporary file. Keep it on the same
    # filesystem so publishing the public config is atomic.
    temporary = path.with_name(".keyless-config-" + os.urandom(12).hex())
    fd = os.open(temporary, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
    try:
        with os.fdopen(fd, "wb") as target:
            os.fchown(target.fileno(), info.st_uid, info.st_gid)
            os.fchmod(target.fileno(), stat.S_IMODE(info.st_mode))
            target.write(public)
            target.flush()
            os.fsync(target.fileno())
        current = path.lstat()
        if not os.path.samestat(info, current) or current.st_mtime_ns != info.st_mtime_ns or current.st_size != info.st_size:
            raise ValueError("Configuration changed during migration")
        os.replace(temporary, path)
        directory = os.open(path.parent, os.O_RDONLY | os.O_DIRECTORY)
        try:
            os.fsync(directory)
        finally:
            os.close(directory)
    finally:
        if os.path.exists(temporary):
            os.unlink(temporary)
    return True


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("configs", type=Path, nargs="+")
    parser.add_argument("--apply", action="store_true")
    args = parser.parse_args()
    if len(args.configs) > 100:
        parser.error("Migrate at most 100 explicit configs per invocation")
    for path in args.configs:
        try:
            changed = remove_wrapped_key(path, args.apply)
        except (OSError, ValueError, TypeError):
            # Do not include parsing errors: they can quote key-bearing input.
            raise SystemExit(f"Migration failed for {path}; no key contents displayed") from None
        status = ("removed" if args.apply else "would remove") if changed else "already absent"
        print(f"{path}: wrapped key {status}")


if __name__ == "__main__":
    main()
