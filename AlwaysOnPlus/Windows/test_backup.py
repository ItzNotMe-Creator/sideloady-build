from pathlib import Path
import plistlib
import tempfile
import unittest

from backup import inspect_backup, read_plist


class BackupTests(unittest.TestCase):
    def test_target_backup_metadata_excludes_private_keys(self):
        with tempfile.TemporaryDirectory() as root:
            folder = Path(root)
            for name, data in {
                "Info": {"Product Type": "iPhone15,4", "Product Version": "27.2.1",
                         "Build Version": "fixture", "Serial Number": "Excluded"},
                "Manifest": {"IsEncrypted": True},
                "Status": {"SnapshotState": "finished"},
            }.items():
                (folder / f"{name}.plist").write_bytes(plistlib.dumps(data, fmt=plistlib.FMT_BINARY))
            metadata = inspect_backup(folder)
            self.assertEqual(metadata["Native AOD support"], "Unavailable")
            self.assertEqual(metadata["Configuration writes"], "Blocked")
            self.assertEqual(metadata["Backup encryption"], "Enabled")
            self.assertEqual(metadata["Manifest database present"], "No")
            self.assertNotIn("Excluded", metadata.values())

    def test_invalid_plists(self):
        with tempfile.TemporaryDirectory() as root:
            path = Path(root) / "Info.plist"
            for value in (b"bad plist", plistlib.dumps(["array"])):
                path.write_bytes(value)
                with self.assertRaises(ValueError):
                    read_plist(path)


if __name__ == "__main__":
    unittest.main()
