#!/usr/bin/env python3
"""KFN Droid alpha11: add an app-scoped factory reset before native startup."""
from pathlib import Path
import sys
from fix_alpha8 import change


def fix(root: Path) -> None:
    change(root, "src/app/Husk/HuskApp.swift", [
        (
            "        HuskLog.start()\n",
            "        // Consume a confirmed reset before native logs, Android or games open files.\n"
            "        _ = KFNFactoryReset.performIfRequested()\n"
            "        HuskLog.start()\n",
        ),
    ])
    // UIApplicationDelegate may reconnect background downloads before SwiftUI
    // presents its first view. The call is idempotent after HuskApp.init().
    change(root, "src/app/Husk/HuskApp.swift", [
        (
            "        _ = Downloads.shared\\n",
            "        _ = KFNFactoryReset.performIfRequested()\\n"
            "        _ = Downloads.shared\\n",
        ),
    ])
    change(root, "src/app/Husk/SettingsTab.swift", [
        (
            '                Section {\n'
            '                    row(AndroidSystemPage(), "apps.iphone", AndroidMark.green,',
            '                Section("KFN Droid") {\n'
            '                    row(KFNFactoryResetSettings(), "trash.slash.fill", .red,\n'
            '                        "Factory Reset", "Erase all local KFN Droid data")\n'
            '                }\n\n'
            '                Section {\n'
            '                    row(AndroidSystemPage(), "apps.iphone", AndroidMark.green,',
        ),
    ])


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("Usage: fix_alpha11.py PATCHED_HUSK_SOURCE_DIR")
    fix(Path(sys.argv[1]))
