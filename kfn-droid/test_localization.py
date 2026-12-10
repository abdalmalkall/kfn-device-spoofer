#!/usr/bin/env python3
"""Static audit of Arabic KFN Droid localization and format placeholders."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parent
ENTRY = re.compile(r'^"((?:\\.|[^"\\])*)"\s*=\s*"((?:\\.|[^"\\])*)";$')
PLACEHOLDER = re.compile(r'%(?:\d+\$)?(?:lld|@|d|f|s|%)')


def placeholders(value):
    return sorted(re.sub(r'^%\d+\$', '%', x) for x in PLACEHOLDER.findall(value))


def entries(path):
    values = {}
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        line = line.strip()
        if not line or line.startswith("/*") or line.startswith("*") or line.startswith("//"):
            continue
        match = ENTRY.match(line)
        if match is None:
            raise AssertionError(f"Bad localization syntax at {path}:{number}: {line!r}")
        key, value = match.groups()
        if key in values:
            raise AssertionError(f"Duplicate localization key: {key}")
        values[key] = value
    return values


class ArabicLocalizationTests(unittest.TestCase):
    def test_all_reference_keys_have_arabic_and_keep_placeholders(self):
        loc = entries(ROOT / "ar.lproj" / "Localizable.strings")
        self.assertGreaterEqual(len(loc), 490)
        for key, value in loc.items():
            self.assertTrue(value.strip(), f"No Arabic value: {key}")
            self.assertEqual(placeholders(key), placeholders(value), key)
        for key in ("Settings", "Android", "Language", "Follow System",
                    "Android Diagnostics", "Save Android", "Failure reason",
                    "Download stage", "Resume Download", "Guest density"):
            self.assertIn(key, loc)

    def test_localized_app_metadata(self):
        info = entries(ROOT / "ar.lproj" / "InfoPlist.strings")
        for key in ("CFBundleDisplayName", "NSLocalNetworkUsageDescription", "Android App"):
            self.assertIn(key, info)
        self.assertEqual(info["CFBundleDisplayName"], "KFN Droid")


if __name__ == "__main__":
    unittest.main()
