# KFN Device Spoofer source

This directory contains the Theos project. The package ID is `com.roboa.ios26spoofer`.

- `Tweak.x`: cosmetic model and iOS version labels in Settings.
- `KFNLockScreen.x`: Lock Screen appearance.
- `KFNStatusBatteryNative.x`: circular battery indicator in the status bar.
- `KFNStatusBattery.x`: older floating indicator; not listed in the current Makefile.
- `prefs/`: settings and labels.

Build with Theos from this directory:

```sh
make clean package FINALPACKAGE=1 DEBUG=0
```

The project workflow builds the rootless package and updates the package index after a successful build. See the [main README](../README.md) for installation, compatibility notes, and original project attribution.
