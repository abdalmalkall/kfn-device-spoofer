# KFN Droid Alpha11 — engineering audit and release gates

Target: **iPhone X (iPhone10,6), iOS 16.7.16, rootless jailbreak**.
Build host: macOS 26 Intel + Xcode 26.3; the iOS app is compiled for **arm64/iPhoneOS**, not macOS.
Pinned upstream: Husk 3.4, commit `acfd7bcb6d1d2f6655a24e43d1d6f87cf142667a`.

## Evidence reviewed

- GitHub Actions run [49413141572](https://github.com/abdalmalkall/kfn-device-spoofer/actions/runs/49413141572) passed `tests` and `package`. It produced the five alpha11 .deb packages, packaging verification and GPL corresponding source archive (artifact `KFN-Droid-rootless-alpha11`). This is **build evidence**, not physical-device acceptance.
- Before the runner switch, GitHub-hosted `macos-26` runners were repeatedly queued then canceled without executing the build. The Intel runner started successfully.
- A later Intel run [49411169887](https://github.com/abdalmalkall/kfn-device-spoofer/actions/runs/49411169887) failed because Homebrew attempted Intel source builds and the installation step timed out at eight minutes; the CI now permits 35 minutes for tool installation and 90 minutes for packaging.
- The provided **Subway Surfers 3.72.20** Alpha10 crash report recorded an iPhone X with 2824 MiB physical RAM, 1280 MiB QEMU guest, Android snapshot restored, then Unity launched through the native translation layer. Headroom fell from ~357 MiB after QEMU startup to 25 then 16 MiB as Unity loaded. This establishes serious concurrent memory pressure; a separate iOS JetsamEvent would be needed to prove the system killed the process.
- MAP_JIT execution failed on this particular device, but **the alternate plain executable-memory route passed** in that log. Do not misdiagnose JIT as completely unavailable.

## Corrections in PR #26

1. Pin the CI builder to `macos-26-intel`, keep superseding work from silently canceling an active build, check the selected Xcode and iPhoneOS SDK, allow Intel Homebrew source-install time, and verify `dpkg-deb` / `xcodegen`.
2. Schedule destructive factory reset only after typing `RESET`; scope the wipe to the app sandbox's `Documents`, `Library`, and `tmp` data. Preflight the sandbox roots and reject root/marker symlinks before wiping. **Never** delete arbitrary iOS or other application data.
3. On an interrupted/incomplete factory reset, present a retry/recovery screen instead of initializing QEMU or downloaded games with partially erased local state; skip reconnecting background downloads until the reset completes. Retry still requires a cold relaunch.
4. On memory-constrained iPhones, prevent the full-screen translation-layer launcher **and floating game window** from starting a game while Android/QEMU is already running. Also block the reverse order: prevent QEMU starting after a native Android game has already loaded into the same process. Show a warning without deleting game data or Android snapshots. Running games alone may still be limited by physical RAM or game requirements.
5. Add Swift reset-boundary and symlink regression checks, Python integration checks for startup ordering / both game entry points, and Arabic localizations.

## Verification gates

- [x] Historic build: Alpha11 CI tests, iOS arm64 source build, Mach-O deployment target audit, signing verification, exactly five .deb files, matching payload hashes, and source artifact (**run 49413141572**; before subsequent safety improvements).
- [ ] New post-audit commit: all Ubuntu Python+Swift tests pass.
- [ ] New post-audit commit: `macos-26-intel` iOS compile and full packaging pass.
- [ ] Real iPhone X: upgrade from Alpha10 with **no accidental loss** of Android disks/snapshots, games, saves, or preferences.
- [ ] Real iPhone X: factory-reset confirmation and successful cold-launch wipe; separately simulate a failed wipe and confirm that QEMU/downloads never start before recovery.
- [ ] Real iPhone X: JIT route, app launch, guest boot and restore, APK imports, downloads/pause/resume, keyboard, rotation and Arabic RTL flow.
- [ ] Real iPhone X: test a native game **with Android not running**, then try both unsafe launch orders (Android → game and game → Android); verify no simultaneous high-RAM workload.
- [ ] Investigate Subway Surfers independent RAM usage and obtain an iOS JetsamEvent if termination repeats; **do not promise every Unity game will run on 3 GB RAM**.
- [ ] Verify Sileo `Packages` index and each dependency for the release; publish only with an explicit release request after passing device acceptance.

## Release policy

Alpha11 remains in [PR #26](https://github.com/abdalmalkall/kfn-device-spoofer/pull/26) until the safety changes are built and reviewed. Merging source is **not** the same as publishing to Sileo; the publishing workflow requires an explicit `publish-alpha11.request` marker. The previously installed Alpha10 app is not modified by these source changes.
