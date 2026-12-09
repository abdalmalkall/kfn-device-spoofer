# KFN Droid

KFN Droid is an experimental rootless repackaging of [Husk 3.4](https://github.com/Leviidev/Husk/releases/tag/3.4). Sileo installs the app package `com.kfn.droid` and its exact-version runtime dependencies into `/var/jb/Applications/KFNDroid.app`. The same APT source lists KFN Device Spoofer under `com.roboa.ios26spoofer`.

## Build and compatibility audit

| Check | Finding |
| --- | --- |
| Provenance | The downloaded IPA matches the release SHA-256 and reports Husk commit `acfd7bc`. CI reads the license and entitlements from that exact commit. |
| Packaging | CI stages fresh Debian packages outside the Sileo tree, extracts the complete set, verifies the ad hoc signature with macOS `codesign --deep --strict`, and compares the embedded main-app entitlements against the signing input. |
| iPhone X / iOS 16.7.16 | The IPA's main executable, QEMU and ANGLE are arm64 with a Mach-O minimum of iOS 15.5. The downloads widget requires iOS 16.1. The PS4 and StikJIT binaries declare iOS 17.4, and the built-in JIT helper declares iOS 26.0. These are static findings. App registration, dyld loading and entitlement handling require device testing. |
| Dopamine rootless | [Dopamine 2.5 beta 3](https://github.com/opa334/Dopamine/releases/tag/2.5b3) added arm64 support for iOS 16.7.16. An [iPhone X report](https://github.com/opa334/Dopamine/issues/1058) describes missing Sileo/Zebra icons on 3.0.12. Record the exact Dopamine version and confirm that its bootstrap and Sileo work before testing the package. |
| Signing on device | The app is ad hoc signed with Husk's upstream entitlements. macOS verification checks the bundle and signatures. Device acceptance, JIT, increased memory and extended virtual addressing need separate confirmation. AppSync is omitted from the package recommendations pending rootless compatibility evidence. |

The Droid workflow runs for relevant pull requests and manual dispatches. It uploads test artifacts and has read-only repository permissions. Files already indexed for Sileo are outside this workflow.

## APK import and JIT

- [HuskFilePicker and IncomingFiles](https://github.com/Leviidev/Husk/tree/3.4/src/app/Husk) handle file picker and incoming file URLs. The importer recognizes APK and split archives (XAPK, APKM and APKS), with separate OBB handling. The repackager preserves the upstream document types and `husk://` callbacks. An upstream Husk installation may also claim that scheme.
- Husk offers a native Android translation path and a QEMU/LineageOS guest. Husk 3.4's published compatibility percentages were measured on a Mac. APK import, guest boot, launch and rendering are separate checks on iPhone. See the [3.4 release notes](https://github.com/Leviidev/Husk/releases/tag/3.4).
- The [built-in JIT helper](https://github.com/Leviidev/Husk/blob/3.4/src/app/Husk/JITBuiltIn.swift) is gated to iOS 26 and later. Husk offers external StikDebug or another supported debugger path, subject to tool and OS compatibility. The signed app requesting `get-task-allow` and `dynamic-codesigning` does not establish that JIT becomes active. Upstream's certificate-based Play Without JIT path requires the signing certificate, which an ad hoc package does not supply.

### Physical-device checks before release

1. Install the complete alpha2 set from the CI artifact on iPhone X / iOS 16.7.16 with a working Dopamine rootless bootstrap. Record versions, verify the SpringBoard icon, cold launch, and capture any LaunchServices or dyld errors.
2. Import an APK with permission to redistribute it from the in-app picker and from Files. Repeat with a split archive and a malformed file. Verify library entries, errors, and persistence after restart.
3. For a small known APK, record the selected backend, JIT status, launch, graphics, input and relaunch. Test guest boot separately if testing QEMU. Record available storage and any memory termination. Leave APK execution marked unverified until these checks pass on hardware.
4. Check upgrade from alpha1 and removal of the app icon. Verify package IDs and exact-version runtime dependencies before reviewing Sileo indexes for release.

## Arabic localization and KFN identity plan

1. Create a source branch from Husk 3.4 commit `acfd7bcb6d1d2f6655a24e43d1d6f87cf142667a`. Track dependency revisions and document a reproducible Xcode build before replacing the release IPA input.
2. Add Arabic resources to the app and relevant extensions. Localize the library, import picker, install errors, JIT setup and settings using the upstream localization keys. Verify RTL navigation, truncation, VoiceOver, plurals and bidirectional APK filenames on the iPhone X display.
3. Apply KFN artwork and display names in source. Keep the Debian and host bundle IDs stable, audit extension IDs, background task IDs, callbacks and document types, and test existing data across an upgrade. The current package changes the display name, including the existing localized display-name resources.
4. Retain Husk attribution in About and ship upstream notices plus the applicable licenses for QEMU and every bundled component. For release, verify exact corresponding source, patches, pinned dependencies and build scripts for the binaries being distributed. See [COPYRIGHT.md](COPYRIGHT.md).
