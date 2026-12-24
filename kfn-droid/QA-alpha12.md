# KFN Droid Alpha12 — iPhone X boot profile recovery (experimental)

## Evidence from user-provided iPhone X / iOS 16.7.16 logs (2026-12-17)

The published Alpha11 build started QEMU and passed the native JIT plain-memory executable probe. QEMU guest RAM was 1280 MiB with 2 vCPUs. The logged panel was **360x800**, but a saved local machine identified as **sw+360x776** could not be restored due to its display signature mismatch. Android thus booted cold and only reached 72% / Loading system overlays after 6:21. The serial log showed Linux/Android init, Zygote starting, and system_server; this is not proof of successful Android boot or proof of a specific crash. The log reported available-before-jetsam headroom around 350 MiB by 7 minutes and ~226 MiB after extended failed startup. Do not diagnose MAP_JIT alone as failed: an alternate executable-memory allocation passed.

## Automatic recovery on first launch of Alpha12

On memory-constrained iPhones, before starting Android/QEMU, **once only**, store existing preferences under `kfn.alpha12.previous.*` and select:

- software-rendered guest display (existing low-memory behavior) and matching **360×776** resolution
- **160 DPI**, portrait
- sound disabled and virtio-sound device detached
- automatic QEMU save disabled (users can later re-enable a setting after checking compatibility)

The preexisting 2-vCPU and 1280 MiB QEMU low-memory profile remain unchanged. This avoids adjusting guest RAM and machine metadata in the same update, making the saved-machine display mismatch the sole intentional VM identity change.

**No filesystem wipes:** the patch does not delete/replace Documents, guest QCOW2 disks, snapshots, games, downloads or external data. Existing saved images remain intact. Previously selected custom-resolution values are not discarded; the custom-resolution toggle is off and original setting is backed up for recovery. Users may change preferences after the once-only migration.

## Limits and verification

The Alpha11 journal shows an obvious machine stamp mismatch, but **matching resolution does not guarantee that QEMU snapshots can be loaded**; compatibility also depends on hardware profile, QEMU state, snapshot presence and available memory. A cold boot may still be necessary. The Android framework could remain slow/unstable due to TCG software emulation on iPhone X. A separate iOS JetsamEvent would be needed to establish memory termination.

[ ] Python tests of one-time preference migration and no destructive file logic.
[ ] Apply all pinned Husk 3.4 patches and fix_alpha8..fix_alpha12 in the same order used for packaging.
[ ] Xcode iOS arm64 host compilation, signing and 5 rootless .deb packages.
[ ] Real iPhone X cold launch, Android boot-completed, Home activity, display and touch, no data loss.
[ ] Verify Android guest data intact and old settings available in UserDefaults.
[ ] Sileo publication **only after verified device acceptance**.

Alpha12 test packages are **not auto-published**. Alpha11 remains the installed public version until a separate release decision.
