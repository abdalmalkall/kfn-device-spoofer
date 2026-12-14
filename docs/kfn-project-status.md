# KFN Project Status and Engineering Baseline

> Documentation snapshot: 2026-12-14. This file describes the repository at the time of review, not a claim that every feature works on a physical device.

## Scope

KFN is a modular iOS system-customization project. This repository currently hosts the **KFN Device Spoofer** rootless tweak, an experimental **KFN Grid** feature, a separate experimental **KFN Droid** package, and a public Sileo/Zebra APT repository.

**Do not rename package identifiers or split this repository without a migration plan**: existing Sileo users depend on package names and indexes.

| Area | Current location | Current evidence / limitation |
| --- | --- | --- |
| Device information presentation | `source/Tweak.x` | Cosmetic labels only; no actual hardware or firmware identity change. |
| Lock Screen | `source/KFNLockScreen.x` | Clock and background customization; notification and layout behavior needs device testing. |
| Circular battery | `source/KFNStatusBatteryNative.x` | Native status-bar integration. Beta 13 native charging-indicator suppression remains unverified on device. |
| Grid | `source/KFNHomeGrid.x` | Experimental Grid 9 icon placement, undo and diagnostics. Requires physical iOS 16 checks; widgets and Dock are out of scope. |
| Settings | `source/prefs/` | PreferenceLoader interface, existing feature flags and actions. |
| Android host | `kfn-droid/` | Experimental Husk-based packages and reproducible packaging tests; Android guest usability is not certified. |
| Distribution | `docs/`, `scripts/update_apt.py` | Public APT indexes and published packages. Treat changes as release-sensitive. |

## Non-negotiable compatibility rules

1. Preserve the existing `com.roboa.ios26spoofer` and `com.kfn.droid` identifiers, settings domains, published package versions, and repository URL until a separately tested migration is approved.
2. Keep KFN Droid independent of the Spoofer tweak. Do not silently add Droid dependencies to the Spoofer package.
3. Feature changes must default to safe behavior and permit disabling or restoring the native UI where feasible. Avoid writing to system files or user icon layouts unless explicitly needed.
4. Log only bounded, privacy-conscious diagnostics; do not publish device identifiers, app inventories, personal logs or full crash reports.
5. Distinguish compilation/package checks from on-device correctness. A successful GitHub Actions build is **not** evidence of working SpringBoard hooks or Android boot.
6. A PR changing `source/` may trigger the Spoofer build workflow. Review any publishing implications before merging to `main`.
7. Preserve upstream attribution and license obligations, especially for the original Spoofer source and Husk-derived KFN Droid.

## Acceptance checklist for tweak changes

- [ ] Explain the tested iOS version, device and jailbreak/bootstrap combination.
- [ ] Verify the project compiles into a rootless `iphoneos-arm64` Debian package in CI.
- [ ] Confirm installation, enable/disable, Respring and removal behavior on a spare/test device.
- [ ] Confirm the original iOS interface returns when each applicable feature is disabled.
- [ ] Test SpringBoard cold launch, status bar in apps, Lock Screen notifications and normal Home Screen editing.
- [ ] Check that unrelated KFN modules retain their behavior.
- [ ] Document crash/Respring recovery and how to reproduce any regression.

## Android-specific release gates

- [ ] Confirm signed package integrity, correct runtime dependencies, file modes and launch registration.
- [ ] Confirm app data-container read/write and APK picker behavior on device.
- [ ] Confirm Android image download, hash validation, interrupted download resume and storage headroom.
- [ ] Test QEMU guest boot **all the way to an interactive Android launcher**, not just boot progress.
- [ ] Test keyboard, sound-device save restrictions, RTL host UI and app lifecycle.
- [ ] Measure idle/download/guest performance on the same physical device and conditions.
- [ ] Keep existing user image, userdata and UEFI files across upgrades.

## Suggested development order

1. **Foundation:** freeze existing behavior; establish this status baseline and a PR test checklist.
2. **Reliability:** reproduce and close outstanding battery/Grid device issues one at a time.
3. **Modularity:** introduce narrow interfaces for preferences and diagnostics only after compatibility tests exist.
4. **Release management:** separate build validation from intentional APT publication; record supported configurations.
5. **Experimental Android:** prioritize verified, recoverable physical-device acceptance over new features.

## Recovery principles

If a tweak causes repeated SpringBoard crashes, disable/remove its package through the jailbreak's recovery procedure and return to known-good settings. Back up preferences before risky changes. Never advertise an untested tweak as boot-safe.
