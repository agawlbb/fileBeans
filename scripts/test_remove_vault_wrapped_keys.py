import importlib.util
import json
import os
from pathlib import Path
import tempfile
import unittest

spec = importlib.util.spec_from_file_location("remove_wrapped_keys", Path(__file__).with_name("remove-vault-wrapped-keys.py"))
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


class WrappedKeyMigrationTests(unittest.TestCase):
    def test_dry_run_and_migration_preserve_all_public_fields(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "gocryptfs.conf"
            public = {"Version": 2, "FeatureFlags": ["HKDF", "DirIV"], "ScryptObject": {"N": 65536}, "Extra": [1, 2]}
            path.write_text(json.dumps(dict(public, EncryptedKey="synthetic-only")))
            path.chmod(0o400)
            before = path.stat()
            original = path.read_bytes()
            self.assertTrue(module.remove_wrapped_key(path))
            self.assertEqual(path.read_bytes(), original)
            self.assertTrue(module.remove_wrapped_key(path, apply=True))
            self.assertEqual(json.loads(path.read_bytes()), public)
            after = path.stat()
            self.assertEqual((after.st_uid, after.st_gid, after.st_mode), (before.st_uid, before.st_gid, before.st_mode))
            self.assertFalse(module.remove_wrapped_key(path, apply=True))
            self.assertEqual(after.st_ino, path.stat().st_ino)
            self.assertEqual([item.name for item in Path(directory).iterdir()], ["gocryptfs.conf"])

    def test_invalid_or_linked_inputs_remain_unchanged(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "gocryptfs.conf"
            for data in (b"invalid", b"null", b'{"Version":2,"Version":3,"EncryptedKey":"synthetic"}'):
                path.write_bytes(data)
                with self.assertRaises(ValueError):
                    module.remove_wrapped_key(path, apply=True)
                self.assertEqual(path.read_bytes(), data)
            alias = Path(directory) / "alias"
            os.link(path, alias)
            with self.assertRaises(ValueError):
                module.remove_wrapped_key(path, apply=True)
            path.unlink()
            path.symlink_to(alias)
            with self.assertRaises(OSError):
                module.remove_wrapped_key(path, apply=True)


if __name__ == "__main__":
    unittest.main()
