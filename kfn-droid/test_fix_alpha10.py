#!/usr/bin/env python3
"""Regression tests for alpha10's additive, user-preserving preference fix."""
from pathlib import Path
import tempfile
import unittest

from fix_alpha10 import fix


class Alpha10PreferenceTests(unittest.TestCase):
    def fixture(self, directory: Path) -> Path:
        swift = directory / "src/app/Husk/ContentView.swift"
        swift.parent.mkdir(parents=True)
        swift.write_text(
            'let defaults = UserDefaults.standard\n'
            '                defaults.set(false, forKey: "husk.sound")\n'
            '                defaults.set(false, forKey: "husk.customRes")\n'
            '                defaults.set("360x776", forKey: KFNGuestDisplay.resolutionKey)\n'
            '                defaults.set(160, forKey: KFNGuestDisplay.densityKey)\n'
            '                defaults.set(true, forKey: "kfn.alpha9.safeProfileApplied")\n'
            '                HuskLog.log("ui", "alpha9 low-memory profile: sound off, reduced display, two vCPUs")\n'
        )
        return swift

    def test_defaults_are_only_applied_for_missing_preferences(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            swift = self.fixture(root)
            fix(root)
            content = swift.read_text()
            for key in ('"husk.sound"', '"husk.customRes"',
                        'KFNGuestDisplay.resolutionKey', 'KFNGuestDisplay.densityKey'):
                self.assertIn('if defaults.object(forKey: ' + key + ') == nil {', content)
            self.assertIn('"kfn.alpha9.safeProfileApplied"', content)
            self.assertIn("alpha10 low-memory defaults applied", content)

    def test_source_drift_fails_closed(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            swift = self.fixture(root)
            swift.write_text(swift.read_text().replace('"husk.sound"', '"renamed.sound"'))
            with self.assertRaises(SystemExit):
                fix(root)


if __name__ == "__main__":
    unittest.main()
