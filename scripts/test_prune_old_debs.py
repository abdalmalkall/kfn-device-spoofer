#!/usr/bin/env python3
"""Retention regression tests: never delete packages unless the APT index verifies."""
import hashlib
from pathlib import Path
import tempfile
import unittest

from prune_old_debs import prune_old_debs


IDS = ["com.roboa.ios26spoofer", "com.kfn.droid", "com.kfn.gemini"] + [
    f"com.kfn.droid.runtime{i}" for i in range(1, 5)
]


class PruneOldDebsTests(unittest.TestCase):
    def fixture(self, docs):
        debs = docs / "debs"
        debs.mkdir()
        blocks = []
        for i, identifier in enumerate(IDS):
            filename = f"{identifier}_1.0_iphoneos-arm64.deb"
            data = f"fixture-{i}".encode()
            (debs / filename).write_bytes(data)
            blocks.append(
                f"Package: {identifier}\nVersion: 1.0\n"
                f"Filename: debs/{filename}\nSize: {len(data)}\n"
                f"SHA256: {hashlib.sha256(data).hexdigest()}\n"
            )
        (docs / "Packages").write_text("\n".join(blocks), encoding="utf-8")
        old = debs / "com.kfn.droid_0.9_iphoneos-arm64.deb"
        old.write_bytes(b"obsolete")
        return old

    def test_dry_run_and_actual_removal(self):
        with tempfile.TemporaryDirectory() as tmp:
            docs = Path(tmp)
            old = self.fixture(docs)
            self.assertEqual(prune_old_debs(docs, dry_run=True), (1, 8))
            self.assertTrue(old.is_file())
            self.assertEqual(prune_old_debs(docs), (1, 8))
            self.assertFalse(old.exists())
            self.assertEqual(len(list((docs / "debs").glob("*.deb"))), 7)

    def test_corrupted_indexed_package_aborts_without_deletion(self):
        with tempfile.TemporaryDirectory() as tmp:
            docs = Path(tmp)
            old = self.fixture(docs)
            (docs / "debs" / f"{IDS[0]}_1.0_iphoneos-arm64.deb").write_bytes(b"tampered")
            with self.assertRaises(SystemExit):
                prune_old_debs(docs)
            self.assertTrue(old.is_file())

    def test_missing_package_aborts_without_deletion(self):
        with tempfile.TemporaryDirectory() as tmp:
            docs = Path(tmp)
            old = self.fixture(docs)
            index = docs / "Packages"
            index.write_text(
                "\n\n".join(block for block in index.read_text().split("\n\n")
                            if "Package: com.kfn.droid.runtime4\n" not in block)
            )
            with self.assertRaises(SystemExit):
                prune_old_debs(docs)
            self.assertTrue(old.is_file())


if __name__ == "__main__":
    unittest.main()
