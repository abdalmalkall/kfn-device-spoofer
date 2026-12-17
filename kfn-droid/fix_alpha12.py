#!/usr/bin/env python3
"""Alpha12 iPhone X boot-profile recovery without destroying user data.

Inserted into ContentView's pre-QEMU startup path after the alpha9/10 migration.
All old preferences remain available under kfn.alpha12.previous.* and the
migration is applied once only. The QCOW2 disks and Android data are untouched.
"""
from pathlib import Path
import sys

from fix_alpha8 import change


def fix(root: Path) -> None:
    old = '''                HuskLog.log("ui", "alpha10 low-memory defaults applied without overwriting user settings")
            }
        }
        guard guest.state == .ready else {'''
    new = '''                HuskLog.log("ui", "alpha10 low-memory defaults applied without overwriting user settings")
            }
        }
        // One-time, recoverable iPhone X boot-profile repair. The previous
        // 360x800 custom panel could not restore the sw+360x776 saved machine.
        // Keep disk images, snapshots, game data and all previous preferences.
        if KFNGuestDisplay.constrainedMemory {
            let defaults = UserDefaults.standard
            if !defaults.bool(forKey: "kfn.alpha12.bootProfileApplied") {
                let safeProfile: [(String, Any)] = [
                    ("husk.sound", false),
                    ("husk.soundDevice", false),
                    ("husk.customRes", false),
                    ("husk.landscapeGuest", false),
                    ("husk.autoSave", false),
                    (KFNGuestDisplay.resolutionKey, "360x776"),
                    (KFNGuestDisplay.densityKey, 160)
                ]
                for (key, value) in safeProfile {
                    if let previous = defaults.object(forKey: key) {
                        defaults.set(previous, forKey: "kfn.alpha12.previous." + key)
                    }
                    defaults.set(value, forKey: key)
                }
                defaults.set(true, forKey: "kfn.alpha12.bootProfileApplied")
                HuskLog.log("ui", "alpha12 safe boot profile: 360x776, 160 DPI, software display, sound off; prior settings backed up, Android disks preserved")
            }
        }
        guard guest.state == .ready else {'''
    change(root, "src/app/Husk/ContentView.swift", [(old, new)])


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("Usage: fix_alpha12.py PATCHED_HUSK_SOURCE_DIR")
    fix(Path(sys.argv[1]))
