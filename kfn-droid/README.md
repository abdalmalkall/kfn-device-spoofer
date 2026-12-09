# KFN Droid (experimental)

An independently installable rootless iOS application package based on **Husk 3.4**, with KFN branding. This is **not a tweak** and does not modify KFN Device Spoofer. Both are served through the **same existing Sileo source** under different Debian package identifiers.

**Source:** https://github.com/Leviidev/Husk/tree/3.4  
**Upstream release:** https://github.com/Leviidev/Husk/releases/tag/3.4  
**Upstream license:** GPL-2.0-or-later (LICENSE bundled in installed application documentation).  
**KFN packaging changes:** this directory and `.github/workflows/kfn-droid-build.yml`.

## What the alpha includes

- Standalone home-screen app called **KFN Droid** with package ID `com.kfn.droid` and bundle ID `com.kfn.droid`.
- Husk's actual Android APK import / translation / emulation engine, unmodified at binary logic level, preserving upstream compatibility.
- Separate background runtime dependencies, e.g. `com.kfn.droid.runtime1`, installed automatically alongside KFN Droid. Necessary to stay below GitHub's per-file size limit.
- Rootless app path: `/var/jb/Applications/KFNDroid.app`.
- `uicache` install/remove scripts to register the app with SpringBoard.
- SHA256 pinning of the original upstream IPA, ad hoc re-signing of the renamed bundle and embedded extensions, and per-package validation.
- **The user interface inside the app remains mostly upstream Husk in this first alpha.** Arabic UI and additional KFN-specific features will require rebuilding the upstream Swift sources, not just relabeling an existing IPA.

## Important testing requirements

This package uses ad hoc code signing. On Dopamine iOS 16 the device may need a compatible AppSync installation (from its own official repository) to launch ad hoc-signed apps. The build cannot verify that AppSync/JIT/Android graphics will work on a physical iPhone. A successful Debian build proves packaging only. Installing or opening Husk's Android guest may require JIT and significant free storage/RAM. A fresh backup and testing on a secondary device are recommended. This package may be uninstallable, crash at launch or run some APKs badly until tested.

**Do not claim this package works before physical-device validation.** The release workflow stages builds on `kfn-droid-package-v1`, but only publishes when merged into `main`.

## Compliance

KFN Droid is an unofficial modified redistribution, **not endorsed by Husk's maintainers**. The GPL license, full upstream source and all bundled attribution must remain available. The only software-level modifications in this initial build are the bundle display name / identifiers and platform integration; changes are fully expressed by `package_rootless.py`. Redistribution must carry corresponding source including any upstream dependencies required by GPL. Do not upload proprietary Android APKs in the repository.

## Rebuilding

The GitHub Actions workflow downloads the fixed Husk 3.4 IPA (verified against its published SHA256), reads the matching upstream entitlement and GPL documents, renames the app bundle, re-signs nested code and converts the app to rootless Debian packages. It then validates the files and regenerates both Sileo package entries. No changes to the existing Device Spoofer tweak binary are required.
