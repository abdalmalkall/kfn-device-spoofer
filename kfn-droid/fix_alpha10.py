#!/usr/bin/env python3
"""Alpha10 low-memory preference migration: never overwrite explicit user choices."""
from pathlib import Path
import sys
from fix_alpha8 import change


def fix(root: Path) -> None:
    # Alpha9 wrote safe-profile defaults unconditionally on the first Android
    # launch. Preserve choices already made by the user before that launch.
    # Keep the alpha9 marker to avoid re-applying defaults during upgrades.
    old = '''                defaults.set(false, forKey: "husk.sound")
                defaults.set(false, forKey: "husk.customRes")
                defaults.set("360x776", forKey: KFNGuestDisplay.resolutionKey)
                defaults.set(160, forKey: KFNGuestDisplay.densityKey)
                defaults.set(true, forKey: "kfn.alpha9.safeProfileApplied")
                HuskLog.log("ui", "alpha9 low-memory profile: sound off, reduced display, two vCPUs")'''
    new = '''                if defaults.object(forKey: "husk.sound") == nil {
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
                HuskLog.log("ui", "alpha10 low-memory defaults applied without overwriting user settings")'''
    change(root, "src/app/Husk/ContentView.swift", [(old, new)])


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("Usage: fix_alpha10.py PATCHED_HUSK_SOURCE_DIR")
    fix(Path(sys.argv[1]))
