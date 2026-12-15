#!/usr/bin/env python3
"""KFN Droid alpha11: safe app-scoped reset and recovery before native startup."""
from pathlib import Path
import sys
from fix_alpha8 import change


def fix(root: Path) -> None:
    change(root, "src/app/Husk/HuskApp.swift", [
        (
            "    @UIApplicationDelegateAdaptor(HuskAppDelegate.self) private var appDelegate\n",
            "    @UIApplicationDelegateAdaptor(HuskAppDelegate.self) private var appDelegate\n"
            "    private let kfnResetBlocked: Bool\n",
        ),
        (
            "        HuskLog.start()\n",
            "        // Never start the runtime with a partially erased sandbox.\n"
            "        let resetRequested = KFNFactoryReset.isRequested()\n"
            "        let resetSucceeded = KFNFactoryReset.performIfRequested()\n"
            "        kfnResetBlocked = resetRequested && !resetSucceeded\n"
            "        if kfnResetBlocked { return }\n"
            "        HuskLog.start()\n",
        ),
        (
            "        WindowGroup {\n            ContentView()\n",
            "        WindowGroup {\n"
            "            if kfnResetBlocked {\n"
            "                KFNFactoryResetRecoveryView()\n"
            "            } else {\n"
            "                ContentView()\n",
        ),
        (
            "                    if !AppClip.handle(url) { IncomingFiles.shared.receive(url) }\n"
            "                }\n        }\n",
            "                    if !AppClip.handle(url) { IncomingFiles.shared.receive(url) }\n"
            "                }\n"
            "            }\n"
            "        }\n",
        ),
    ])
    change(root, "src/app/Husk/HuskApp.swift", [
        (
            "        _ = Downloads.shared\n        return true\n",
            "        if KFNFactoryReset.isRequested() {\n"
            "            // Prevent background session resume before a failed wipe is resolved.\n"
            "            guard KFNFactoryReset.performIfRequested() else { return true }\n"
            "        }\n"
            "        _ = Downloads.shared\n"
            "        return true\n",
        ),
        (
            "        HuskLog.log(\"downloads\", \"woken for background download events\")\n",
            "        if KFNFactoryReset.isRequested() {\n"
            "            completionHandler()\n"
            "            return\n"
            "        }\n"
            "        HuskLog.log(\"downloads\", \"woken for background download events\")\n",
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
