#!/usr/bin/env python3
"""Static, non-device checks for the KFN Gemini iOS 16 rootless Siri fork."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]


class KFNGeminiSourceTests(unittest.TestCase):
    def source(self, filename):
        return (ROOT / filename).read_text(encoding="utf-8")

    def test_package_metadata_and_theos_target(self):
        control = self.source("control")
        make = self.source("Makefile")
        self.assertIn("Package: com.kfn.gemini\n", control)
        self.assertIn("Architecture: iphoneos-arm64\n", control)
        self.assertIn("Depends: firmware (>= 16.0), ellekit", control)
        self.assertIn("TWEAK_NAME = KFNGemini", make)
        self.assertIn("TOOL_NAME = kfngemini", make)
        self.assertIn("ARCHS = arm64", make)
        self.assertIn("THEOS_PACKAGE_SCHEME = rootless", make)
        for name in ("KFNGemini.m", "KFNGemini.plist", "KFNConfigCLI.m",
                     "kfngemini.entitlements", "SAIClient.m", "SAIConfig.m",
                     "SAIConfig.h", "SAIClient.h", "LICENSE", "postinst"):
            self.assertTrue((ROOT / name).is_file(), name)

    def test_mac_case_insensitive_checkout_has_no_source_filename_collision(self):
        # APFS default is case-insensitive. A second *.m filename differing
        # only in case can overwrite the Siri hook during checkout.
        names = [p.name.casefold() for p in ROOT.iterdir() if p.is_file()]
        self.assertEqual(len(names), len(set(names)), "APFS case-fold collision")
        self.assertIn("KFNConfigCLI.m", self.source("Makefile"))
        self.assertNotIn("kfngemini.m", self.source("Makefile"))

    def test_google_endpoint_defaults_without_api_token(self):
        settings = self.source("SAIConfig.m")
        header = self.source("SAIConfig.h")
        self.assertIn("https://generativelanguage.googleapis.com/v1beta/openai", settings)
        self.assertIn('@"gemini-3.5-flash-lite"', settings)
        self.assertIn("com.kfn.gemini.plist", settings + header)
        self.assertNotIn("https://api.openai.com/v1", settings)
        # No credential is embedded as a source default.
        self.assertNotRegex(settings, r'AIza[0-9A-Za-z_-]{20,}')
        self.assertNotRegex(settings, r'AQ\\.[0-9A-Za-z_-]{20,}')

    def test_gemini_chat_compatibility(self):
        client = self.source("SAIClient.m")
        self.assertIn('stringByAppendingString:@"/chat/completions"', client)
        self.assertIn('headers[@"Authorization"]', client)
        self.assertIn('body[@"messages"]', client)
        self.assertIn('if (![cfg.baseURL containsString:@"generativelanguage.googleapis.com"]) {', client)
        self.assertIn('body[@"thinking"]', client)  # for non-Gemini compatibility only
        self.assertIn('body[@"model"]', client)

    def test_private_token_defaults(self):
        installer = self.source("postinst")
        cli = self.source("KFNConfigCLI.m")
        self.assertIn("chmod 0600", installer)
        self.assertNotIn("chmod 0644", installer)
        self.assertIn("<key>debug</key>\n    <false/>", installer)
        self.assertIn("NSFilePosixPermissions: @0600", cli)
        self.assertIn('puts("apiKey configured (value hidden)")', cli)
        self.assertIn("com.kfn.gemini.plist", cli)
        self.assertIn("SiriAI", self.source("README.md"))  # GPL source attribution

    def test_original_siri_fallback_and_no_new_wake_word(self):
        hook = self.source("KFNGemini.m")
        self.assertIn("AFConversation", hook)
        self.assertIn("KFNGemini", hook)
        self.assertNotIn("OK Google hotword activated", hook)
        self.assertIn("GPL-3.0", self.source("README.md"))
        self.assertIn("OK Google", self.source("README.md"))


if __name__ == "__main__":
    unittest.main()
