#!/usr/bin/env python3
"""Alpha12: user choices backed up; safe display chosen before QEMU starts."""
from pathlib import Path
import tempfile
import unittest
from fix_alpha12 import fix


class Alpha12BootRecoveryTests(unittest.TestCase):
    def fixture(self, root):
        swift = root / "src/app/Husk/ContentView.swift"
        swift.parent.mkdir(parents=True)
        swift.write_text('''        if KFNGuestDisplay.constrainedMemory {
            let defaults = UserDefaults.standard
            if !defaults.bool(forKey: "kfn.alpha9.safeProfileApplied") {
                if defaults.object(forKey: "husk.sound") == nil {
                    defaults.set(false, forKey: "husk.sound")
                }
                if defaults.object(forKey: "husk.customRes") == nil {
                    defaults.set(false, forKey: "husk.customRes")
                }
                if defaults.object(forKey: KFNGuestDisplay.resolutionKey) == nil {
                    defaults.set("360x776", forKey: KFNGuestDisplay.resolutionKey)
                }
                if defaults.object(forKey: KFNGuestDisplay.densityKey) == nil {
                    defaults.set(160, forKey: KFNGuestDisplay.densityKey)
                }
                defaults.set(true, forKey: "kfn.alpha9.safeProfileApplied")
                HuskLog.log("ui", "alpha10 low-memory defaults applied without overwriting user settings")
            }
        }
        guard guest.state == .ready else { return }
        QemuRunner.shared.start()
''')
        return swift

    def test_safe_profile_migrates_once_and_backups_original_settings(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            f = self.fixture(root)
            fix(root)
            s = f.read_text()
            self.assertIn('if !defaults.bool(forKey: "kfn.alpha12.bootProfileApplied")', s)
            self.assertIn('defaults.set(previous, forKey: "kfn.alpha12.previous." + key)', s)
            self.assertIn('(KFNGuestDisplay.resolutionKey, "360x776")', s)
            self.assertIn('(KFNGuestDisplay.densityKey, 160)', s)
            self.assertIn('("husk.customRes", false)', s)
            self.assertIn('("husk.soundDevice", false)', s)
            self.assertIn('("husk.autoSave", false)', s)
            self.assertIn('("husk.landscapeGuest", false)', s)
            self.assertLess(s.index('kfn.alpha12.bootProfileApplied'), s.index('QemuRunner.shared.start()'))
            for forbidden in ("removeItem", "KFNFactoryReset.performIfRequested", "deleteSnapshot", ".qcow2", ".remove("):
                self.assertNotIn(forbidden, s)
            with self.assertRaises(SystemExit):
                fix(root)

    def test_upstream_drift_causes_error(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            f = self.fixture(root)
            f.write_text(f.read_text().replace("alpha10 low-memory defaults", "old code removed"))
            with self.assertRaises(SystemExit):
                fix(root)


if __name__ == "__main__":
    unittest.main()
