"""Static tests for one-package Gemini integration."""
from pathlib import Path
import plistlib
import unittest

ROOT = Path(__file__).resolve().parents[1]


class GeminiIntegrationTests(unittest.TestCase):
    def test_single_package(self):
        make = (ROOT / "Makefile").read_text()
        ctrl = (ROOT / "control").read_text()
        self.assertIn("TWEAK_NAME = iOS26Spoofer KFNGemini", make)
        self.assertIn("TOOL_NAME = kfngemini", make)
        self.assertIn("gemini/KFNGemini.m", make)
        self.assertIn("Package: com.roboa.ios26spoofer", ctrl)
        self.assertIn("Conflicts: com.kfn.gemini", ctrl)

    def test_preferences(self):
        items = plistlib.loads((ROOT / "prefs/Resources/Root.plist").read_bytes())["items"]
        toggles = [x for x in items if x.get("key") == "enabled"
                   and x.get("defaults") == "com.kfn.gemini"]
        self.assertEqual(len(toggles), 1)
        self.assertFalse(toggles[0]["default"])
        actions = {x.get("action") for x in items}
        self.assertIn("editGeminiAPIKey", actions)
        self.assertIn("editGeminiModel", actions)
        self.assertIn("field.secureTextEntry = secret",
                      (ROOT / "prefs/I26RootListController.m").read_text())

    def test_siri_scope_and_safety(self):
        self.assertIn("com.apple.siri", (ROOT / "KFNGemini.plist").read_text())
        self.assertIn("assistantd", (ROOT / "KFNGemini.plist").read_text())
        self.assertIn('return [self boolFor:@"enabled" def:NO]',
                      (ROOT / "gemini/SAIConfig.m").read_text())
        self.assertIn("KFNGeminiPreferencesChanged",
                      (ROOT / "gemini/KFNGemini.m").read_text())
        self.assertTrue((ROOT / "gemini/LICENSE").exists())


if __name__ == "__main__":
    unittest.main()
