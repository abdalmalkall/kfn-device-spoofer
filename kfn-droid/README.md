# KFN Droid

KFN Droid is an experimental rootless repackaging of [Husk 3.4](https://github.com/Leviidev/Husk/releases/tag/3.4). Sileo installs the app package `com.kfn.droid` and its exact-version runtime dependencies into `/var/jb/Applications/KFNDroid.app`. The same APT source lists KFN Device Spoofer under `com.roboa.ios26spoofer`.

## Build and compatibility audit

| Check | Finding |
| --- | --- |
| Provenance | The downloaded IPA matches the release SHA-256 and reports Husk commit `acfd7bc`. CI reads the license and entitlements from that exact commit. |
| Alpha1 launch blocker | The published Debian archive stores `Frameworks/libFilePickerFix.dylib` as `root:root`, mode `0600`. The arm64 host has a required `LC_LOAD_DYLIB` for it via `@executable_path/Frameworks`. A mobile process cannot read the file, so dyld can fail before Husk starts. The guest's `initramfs-virt` has the same mode. Alpha3 normalizes the payload modes before signing and checks them after reassembly. |
| Packaging | CI runs a Debian ownership and permissions regression test on Ubuntu. macOS extracts the complete signed package set, audits the Mach-O load graph, verifies the bundle with `codesign --deep --strict`, and compares the embedded host entitlements with the signing input. |
| iPhone X / iOS 16.7.16 | The host hard-links QEMU (iOS 15.5) and the picker library (15.0). ANGLE (15.5) and MoltenVK (15.0) are bundled. The downloads widget is a separate process with a 16.1 minimum. The iOS 26 helper links StikJIT (17.4) and upstream gates the helper on iOS 26. The host's static load graph does not include that helper, StikJIT or the PS4 library (17.4). The audit covers embedded load commands. Device logs are still needed for shared-cache symbols, runtime loads, registration and signature acceptance. |
| Dopamine rootless | [Dopamine 2.5 beta 3](https://github.com/opa334/Dopamine/releases/tag/2.5b3) added arm64 support for iOS 16.7.16. An [iPhone X report](https://github.com/opa334/Dopamine/issues/1058) describes missing Sileo/Zebra icons on 3.0.12. Record the exact Dopamine version and confirm that its bootstrap and Sileo work before testing the package. |
| Signing on device | Alpha1 embeds `get-task-allow`, `dynamic-codesigning`, increased memory and extended virtual addressing. Alpha3 uses the upstream IPA signing profile and validates it on macOS. Upstream's TrollStore packaging variant strips certain entitlements because they can cause launch rejection on devices with PPL/TXM. Husk's earlier launch issue #67 used TrollStore and Husk 1.0.1. The current Dopamine install requires its own launch evidence. [Upstream signing source](https://github.com/Leviidev/Husk/blob/3.4/scripts/package_ipa.sh) · [Husk issue #67](https://github.com/Leviidev/Husk/issues/67) · [Husk PR #68](https://github.com/Leviidev/Husk/pull/68) |
| Registration | Alpha3 depends on `uikittools` and calls `/var/jb/usr/bin/uicache -p` after the runtime packages are configured. An error from that command fails configuration visibly. Check the actual LaunchServices record on the phone. |

The Droid workflow runs for relevant pull requests and manual dispatches. It uploads test artifacts and has read-only repository permissions. Files already indexed for Sileo are outside this workflow.

## Alpha4 device findings and alpha5 container test

USB logs from iPhone X (iOS 16.7.16, Dopamine rootless) show that LaunchServices registered `com.kfn.droid` as a System app with an app-specific data container and HOME/TMPDIR pointing into it. RunningBoard skipped the launch-time container path lookup. The installed host had the four upstream runtime entitlements and no explicit required container. The sandbox rejected file creation in that same container. Those denials identify a sandbox binding problem independently of UNIX ownership. The package installs only the root-owned app payload and does not write to mobile's data container. The USB House Arrest service returned `InstallationLookupFailed` despite the file sharing flag, so this check did not establish ownership of the on-device container.

- **Settings > Android.** A retry captured `deny(1) file-write-create` on `tmp/CFNetworkDownload_….tmp` as the default URLSession download started. GitHub redirected the request and the asset server returned HTTP 200. CFNetwork then logged `NSPOSIXErrorDomain Code=1` on the local write and Husk’s `didCompleteWithError` surfaced the Settings message. The download never reached `didFinishDownloadingTo`, which would move the download to stable temporary storage before digest/QCOW2 validation and the final move into Documents. A separate startup operation also receives `EPERM` on the destination open when `prepareFirmware` copies the bundled firmware into `Documents/edk2-aarch64-code.fd`. [GuestImage.swift](https://github.com/Leviidev/Husk/blob/3.4/src/app/Husk/GuestImage.swift)
- **APK import.** The picker presents, then the sandbox denies creation of `tmp/com.kfn.droid-Inbox`. The attempted open of the staged APK returns `ENOENT`, and the trace ends in picker cancellation. Upstream forwards successfully selected URLs after dismissing the picker. `IncomingFiles` holds a security scope around a plain copy into `Library/Caches/Incoming`, logs copy errors, and passes successful files to the guest queue or native Translation Layer. Translation Layer moves these owned copies into Documents and scans or unpacks them. Its direct plain-APK copy branch uses `NSFileCoordinator` while the security scope is active. The captured failure is upstream of these ingestion branches. [HuskFilePicker.swift](https://github.com/Leviidev/Husk/blob/3.4/src/app/Husk/HuskFilePicker.swift) · [IncomingFiles.swift](https://github.com/Leviidev/Husk/blob/3.4/src/app/Husk/IncomingFiles.swift) · [TranslationLayer.swift](https://github.com/Leviidev/Husk/blob/3.4/src/app/Husk/TranslationLayer.swift)

Alpha5 explicitly requests the sandbox container named `com.kfn.droid` in the signed host entitlement and binds each extension's main executable to its own rekeyed bundle ID, matching Procursus plugin container registration. It also sets the host CodeDirectory identifier to match. Procursus uses the string entitlement as the data container identifier. CI checks the host and extension signatures and entitlement contents after extracting the full package set, and the post-install script logs the LaunchServices record. Android guest and native APK code remain the pinned Husk 3.4 code. The device retest determines whether this signing change restores both access paths. [Procursus uicache source](https://github.com/ProcursusTeam/uikittools-ng/blob/main/uicache.m)

The alpha4 Keychain lookup returned `-34018` because the registered host had neither `application-identifier` nor `keychain-access-groups`. That is a separate signing issue. The alpha5 Debian signature claims no Apple team or Keychain identity. The `stikjit://` lookup returned `-10814` because LaunchServices found no handler. That affects the external JIT handoff and is separate from the temporary-file errors. [Apple entitlement troubleshooting](https://developer.apple.com/library/archive/technotes/tn2415/)

### Apple-provisioned development control

For a control with standard iOS installation, use a Mac with Xcode supporting the project’s iOS 26 SDK targets. Install the pinned Husk build’s prerequisites from its README, sign into Xcode, and enable Developer Mode on the test iPhone. Supply your own Apple team ID, a unique bundle identifier that your team can provision, and the iPhone UDID from Xcode. This produces a separate development app using automatic provisioning.

```sh
git clone https://github.com/Leviidev/Husk.git Husk-3.4
git -C Husk-3.4 checkout --detach acfd7bcb6d1d2f6655a24e43d1d6f87cf142667a
bash kfn-droid/build_development.sh Husk-3.4 TEAM_ID org.example.kfndroid.dev DEVICE_UDID ./husk-build
```

Install `husk-build/development/Build/Products/Release-iphoneos/Husk.app` using Xcode’s **Window > Devices and Simulators**. The script builds the pinned source, checks the signed team and application identifier against the embedded provisioning profile, and saves both for inspection. This control uses the profile that Xcode obtains for your account. Run the guest download and APK import checks before testing any JIT-dependent execution. [Apple device setup](https://developer.apple.com/documentation/Xcode/running-your-app-on-simulated-or-physical-devices)

### Alpha5 on-device acceptance procedure

1. Extract the Actions artifact. Copy the complete five-file Debian set into one directory on the phone. From an authenticated root shell, run `/var/jb/usr/bin/dpkg -i ./com.kfn.droid*alpha5_iphoneos-arm64.deb` from that directory and save the registration output.
2. From the phone shell run `/var/jb/usr/bin/uicache -i com.kfn.droid`. Set `container` to the data container shown by that command and run `ls -ldn "$container" "$container/Documents" "$container/Library/Caches" "$container/tmp"`. Record whether the owner UID is 501 and save the directory modes. Leave ownership and modes intact. Confirm the record lists plugin containers for `com.kfn.droid.Downloads` and, when present, `com.kfn.droid.JITHelper`. Where supported by the installed `ldid`, run `app=/var/jb/Applications/KFNDroid.app; /var/jb/usr/bin/ldid -e "$app/Husk"; /var/jb/usr/bin/ldid -e "$app/PlugIns/HuskDownloadsWidget.appex/HuskDownloadsWidget"` and check that each `com.apple.private.security.container-required` names its own bundle ID.
3. Start the USB log capture below, cold-launch KFN Droid, open **Settings > Android**, and tap **Download Android** or **Try Again** once. Verify progress and eventual installation. A passing trace reaches guest image validation and installation without a denial on the download temporary file. Test guest boot separately.
4. Open the in-app importer, choose one known-good APK stored locally, and confirm the destination chooser appears. Choose **Translation Layer** and confirm a library entry. Repeat with a provider-backed APK, then use the Files app share sheet as a separate entry point. Once the guest is running, repeat with **Android** and confirm delivery to the guest installer. A passing file-transfer trace produces the item in the target library and avoids inbox or cache write denials.
5. Record Keychain and external JIT results separately. Android boot and APK execution require their own hardware checks after import succeeds.

## APK import and JIT

- [HuskFilePicker and IncomingFiles](https://github.com/Leviidev/Husk/tree/3.4/src/app/Husk) handle file picker and incoming file URLs. The importer recognizes APK and split archives (XAPK, APKM and APKS), with separate OBB handling. The repackager preserves the upstream document types and `husk://` callbacks. An upstream Husk installation may also claim that scheme.
- Husk offers a native Android translation path and a QEMU/LineageOS guest. Husk 3.4's published compatibility percentages were measured on a Mac. APK import, guest boot, launch and rendering are separate checks on iPhone. See the [3.4 release notes](https://github.com/Leviidev/Husk/releases/tag/3.4).
- The [built-in JIT helper](https://github.com/Leviidev/Husk/blob/3.4/src/app/Husk/JITBuiltIn.swift) is gated to iOS 26 and later. Husk offers external StikDebug or another supported debugger path, subject to tool and OS compatibility. The signed app requesting `get-task-allow` and `dynamic-codesigning` does not establish that JIT becomes active. Upstream's certificate-based Play Without JIT path requires the signing certificate, which an ad hoc package does not supply.

### Physical-device checks before release

1. Install the complete alpha5 set from the CI artifact on iPhone X / iOS 16.7.16 with a working Dopamine rootless bootstrap. Record the versions and registration output. Cold launch, retry the Android download, and test the in-app picker separately from the Files share sheet. Capture both attempts and check for sandbox denials for the app's Documents, Caches and temporary inbox.
2. Import an APK with permission to redistribute it from the in-app picker and from Files. Repeat with a split archive and a malformed file. Verify library entries, errors, and persistence after restart.
3. For a small known APK, record the selected backend, JIT status, launch, graphics, input and relaunch. Test guest boot separately if testing QEMU. Record available storage and any memory termination. Leave APK execution marked unverified until these checks pass on hardware.
4. Check upgrade from alpha1 and removal of the app icon. Verify package IDs and exact-version runtime dependencies before reviewing Sileo indexes for release.

### Capture launch evidence on Ubuntu

Connect the unlocked iPhone over USB and tap **Trust** if prompted. Start the live capture, tap KFN Droid, wait a few seconds, then press Ctrl+C. Keep the full capture locally since process-spawn failures may be logged under SpringBoard or runningboardd.

```sh
sudo apt-get update
sudo apt-get install libimobiledevice-utils usbmuxd
mkdir -p kfn-droid-logs/crashes
idevicepair pair
ideviceinfo -k ProductVersion
idevicesyslog | tee kfn-droid-logs/launch.log
# Run after reproducing and stopping the live capture.
idevicecrashreport -k kfn-droid-logs/crashes
find kfn-droid-logs/crashes -type f \( -iname '*husk*' -o -iname '*kfn*' -o -iname '*jetsam*' \)
grep -Ei 'System Policy: Husk|Husk\(libcopyfile|Husk\(CFNetwork|\[guest\]|\[ui\]|\[tl\]|com\.kfn\.droid' kfn-droid-logs/launch.log
```

If OpenSSH is already enabled on the phone, substitute the address and account for your setup. Run this before refreshing the icon to capture the original registration state. A missing crash report makes the USB live log particularly important.

```sh
phone='mobile@192.168.1.42'
mkdir -p kfn-droid-logs
ssh "$phone" 'id; ls -ld /var/jb /var/jb/Applications/KFNDroid.app
  app=/var/jb/Applications/KFNDroid.app
  ls -l "$app/Husk" "$app/Frameworks/libFilePickerFix.dylib" "$app/initramfs-virt"
  test -r "$app/Frameworks/libFilePickerFix.dylib"; printf "picker readability exit: %s\n" "$?"
  /var/jb/usr/bin/dpkg-query -W "com.kfn.droid*" uikittools
  /var/jb/usr/bin/uicache -i com.kfn.droid' 2>&1 | tee kfn-droid-logs/registration.log
ssh "$phone" 'find /var/mobile/Library/Logs/CrashReporter -type f \( -iname "*husk*.ips" -o -iname "*kfn*.ips" -o -iname "*jetsam*.ips" \) -print'
# Copy one matching report using its exact path from the preceding output.
scp "$phone:/var/mobile/Library/Logs/CrashReporter/Husk-REPLACE.ips" kfn-droid-logs/
```

Share the matching report or launch-log excerpt with the package version, Dopamine version, launch time, exception type, termination reason and any missing-library or signature message. Review logs for private data before sharing. [Ubuntu crash-report command reference](https://manpages.ubuntu.com/manpages/noble/man1/idevicecrashreport.1.html)

## Arabic localization and KFN identity plan

1. Create a source branch from Husk 3.4 commit `acfd7bcb6d1d2f6655a24e43d1d6f87cf142667a`. Track dependency revisions and document a reproducible Xcode build before replacing the release IPA input.
2. Add Arabic resources to the app and relevant extensions. Localize the library, import picker, install errors, JIT setup and settings using the upstream localization keys. Verify RTL navigation, truncation, VoiceOver, plurals and bidirectional APK filenames on the iPhone X display.
3. Apply KFN artwork and display names in source. Keep the Debian and host bundle IDs stable, audit extension IDs, background task IDs, callbacks and document types, and test existing data across an upgrade. The current package changes the display name, including the existing localized display-name resources.
4. Retain Husk attribution in About and ship upstream notices plus the applicable licenses for QEMU and every bundled component. For release, verify exact corresponding source, patches, pinned dependencies and build scripts for the binaries being distributed. See [COPYRIGHT.md](COPYRIGHT.md).

## Experimental alpha6

Alpha6 compiles the Husk host and its translation-layer code from Husk 3.4 commit
`acfd7bcb6d1d2f6655a24e43d1d6f87cf142667a` with [the KFN patch](husk-3.4-alpha6.patch).
The build links it against the QEMU and file picker libraries from the SHA-256-verified 3.4 IPA.
That IPA also supplies the identical firmware, shaders, extension binaries, APK support
resources and remaining runtime libraries. These dependencies keep their upstream notices.
The workflow uses Xcode 26.3 and a pinned Rust toolchain with upstream's Cargo lockfile.
For a local macOS build, install XcodeGen, Rustup and dpkg, then use
`bash kfn-droid/build_alpha6.sh /path/to/Husk-3.4.ipa /path/to/new-build-directory`.
The Actions workflow includes the signing and packaging invocation and emits the app,
four exact-version runtime packages, a packaging audit and the patched source archive.
The workflow has read-only repository permissions and uploads artifacts to Actions.

### Android boot and display

- **Settings > Android > Android Diagnostics** shows the image and validation result,
  JIT probe state, QEMU stage and RAM, serial milestones, Android's boot-completed
  property, the Home activity result, and the host framebuffer result. It can
  share the app and serial logs. If iOS terminates the app, collect any relevant
  crash or JetsamEvent report alongside the last startup stage.
- Android startup checks the container, UEFI variables and userdata first. QEMU
  reads firmware directly from the signed app bundle. Downloads must match the
  [guest manifest](https://github.com/Leviidev/Husk/releases/download/lineage-v2/manifest.json)
  or the pinned v12 fallback, which is 2.06 GB. The system image, EFI variables and
  userdata must have a QCOW2 header before QEMU starts.
- On devices below 3328 MiB physical RAM, QEMU uses software scanout and the host
  displays its pixels through Core Animation without opening a Metal device for
  the guest. The VM uses 1024–1536 MiB anonymous guest RAM and a 64 MiB requested
  TCG cache with split W^X.
  It skips downloading or restoring the shipped snapshot and defaults autosave
  off unless the user has set a preference. The measured host headroom and
  selected guest RAM are recorded in the log. Existing userdata remains usable.
- In **Settings > Android > Input**, start with **480 × 1040 at 240 DPI**.
  Select **360 × 776** or **720 × 1560** and **160, 240, 320, or 400 DPI** as needed.
  The settings are persisted and take effect on the next guest start. Android's
  window manager applies and confirms the logical size and DPI over the guest bridge.
- On iPhone X with iOS 16.7.16 and Dopamine, verify that the five packages install,
  Android downloads, the JIT probe verifies executable memory, and the actual
  Android launcher appears and responds. Check portrait and rotated touch at all
  four corners, Home navigation, text input with the iOS keyboard open, and
  permission and import dialogs at the default density. Retest APK import and one
  native translation-layer app. A successful bridge probe or a completed Metal
  frame by itself cannot verify the visible launcher.

## Experimental alpha7

Alpha7 builds the same pinned Husk 3.4 host with the
[alpha6 patch](husk-3.4-alpha6.patch) followed by the
[alpha7 patch](husk-3.4-alpha7.patch). Use `build_alpha7.sh` with the verified
Husk 3.4 IPA on macOS. The read-only GitHub Actions workflow runs the packaging
tests and a real URLSession transfer against a local HTTP server. It uploads
five signed Debian packages, the corresponding source, the signing audit and
the download test report. Distribution is through Actions artifacts.

The Android transfer writes into `Documents/AndroidImageTransfer`. It sends
`Range` and `If-Range` for a saved partial with a matching image identity and
strong ETag or Last-Modified. It validates the returned range, size and
validator. A server that sends the full file restarts the partial from offset
zero. A mismatched or unsatisfiable range gets one clean restart. The app checks
disk headroom, full file length, SHA-256 and the QCOW2 header before moving the
verified file into place. Existing usable Android disks, userdata and UEFI
variables stay in place. A valid complete partial is available for another
install attempt after an installation error.

On iOS 16 the Android system image uses foreground disk streaming. Bringing the
app to the background requests a pause and retains resumable bytes. Resume from
Settings > Android when the app returns to the foreground. This leaves the
existing APK background URLSession available for regular downloads and avoids
staging another system-image-sized file for a background handoff. A server
without a usable validator may require restarting an interrupted transfer.

Holiday effects are removed, including saved alpha6 preferences that used to
enable them. The low-memory profile uses one concurrent foreground store
transfer and an 8 MiB decoded-icon cache cost limit. Software guest display
polling and frame copies end when its screen is hidden. Download progress is
limited to two periodic updates per second plus stage transitions. Boot uses
milestone updates and a slower timer. Normal guest logging keeps milestones,
terminal errors and low-frequency memory samples. The raw serial log is still
available in the log share sheet.

### Physical acceptance and termination evidence

The available iPhone X log predates the reported termination during an Android
download. It cannot establish Jetsam, a crash, disk exhaustion, a sandbox denial
or a network error for this incident. Compare the next device report and the
live log against the Android Diagnostics download checkpoint. A memory warning
or low headroom alone does not establish Jetsam.
[Apple Jetsam report guide](https://developer.apple.com/documentation/xcode/identifying-high-memory-use-with-jetsam-event-reports)

Install all five alpha7 packages on the iPhone X running iOS 16.7.16 and
Dopamine. Keep the existing container. Start the download, pause and resume,
interrupt connectivity, then relaunch and resume. Confirm the installed image
and start Android separately. Confirm the LineageOS launcher draws and responds
at 480 × 1040 and 240 DPI. Exercise APK import and an app in the translation
layer. Repeat idle, download and guest-screen measurements with the same image,
settings and thermal conditions on alpha6 and alpha7 before comparing CPU, RAM,
GPU or battery use.

On Ubuntu, attach an unlocked phone by USB and accept the trust prompt. Start
the live capture before reproducing the termination. Run the final two commands
in a second terminal from the same working directory after the incident.
[Ubuntu idevicecrashreport manual](https://manpages.ubuntu.com/manpages/noble/man1/idevicecrashreport.1.html)

```bash
sudo apt-get update
sudo apt-get install usbmuxd libimobiledevice-utils
idevice_id -l
idevicepair pair
idevicepair validate
mkdir -p kfn-alpha7-device/reports
idevicesyslog > kfn-alpha7-device/usb-syslog.txt
idevicecrashreport --keep kfn-alpha7-device/reports
find kfn-alpha7-device/reports -type f \( -iname '*JetsamEvent*' -o -iname '*Husk*' -o -iname '*KFNDroid*' \) -print
```


## Experimental alpha8: Android logs first, Arabic localization second

Alpha8 uses the exact pinned Husk 3.4 source and applies alpha6 and alpha7
patches before running the audited \`fix_alpha8.py\` source edits. If any source
anchor changes, the build fails rather than silently dropping a fix.

### Runtime findings from the iPhone X alpha7 log

The Android QCOW2 download completed and verified at 2,057,568,256 bytes.
JIT executable memory and QEMU initialization passed. The guest reached
72% / "Loading system overlays"; the log does not prove Android Home rendered.
Around 420-430 MiB remained before jetsam toward the end, but a memory
pressure sample is not a JetsamEvent or proof of termination.

Manual "Save Android" failed because QEMU explicitly rejected migration of
\`virtio-sound-device\`. Alpha8 tracks the sound device chosen at guest launch,
does not attempt a blocking save with that non-migratable device attached,
disables the Save buttons, and shows how to disable "Attach the sound device"
under Performance and cold-boot before saving. It also avoids autosave in that
configuration and stamps snapshots using the actual sound-device topology.
This is a safe guard, not implementation of sound-device migration.

Opening or dismissing the guest keyboard triggered repeated SwiftUI
\`AttributeGraph: cycle detected\` messages. Alpha8 schedules UIKit
first-responder changes after SwiftUI updates, and defers LogView scrolling
while reducing the live tail to 300 lines. These mitigations require testing
on the actual iPhone X; any remaining cycles should be captured in a full
syslog and a reproducible keyboard/rotation sequence.

### Arabic language support

Alpha8 adds \`ar.lproj/Localizable.strings\` with all 433 keys from upstream
Husk 3.4's existing localized-string reference, plus 57 KFN-specific strings,
and an Arabic InfoPlist localization. Appearance settings gain a Language
picker: Follow System, Arabic, or English. The root SwiftUI environment
selects the locale and RTL direction accordingly, and diagnostic labels are
localized through LocalizedStringKey.

Static tests validate Arabic entries and printf placeholders. Not all
hardcoded or dynamically assembled error messages are necessarily covered:
a claim of "100% Arabic" requires a complete in-app screen/flow audit on iOS
16.7.16, including sheets, notifications, accessibility text, and SDK-owned
dialogs. The LineageOS guest language is configured separately inside Android;
localizing the host does not translate third-party Android APKs.

Do not delete or re-download installed Android disks while upgrading. Alpha8
is an Actions-only test build until physical acceptance.


## Alpha10 — safe-profile preferences and verified package payload

Alpha10 is an experimental maintenance update, not proof that Android boots to an
interactive launcher on iPhone X. It carries the alpha9 image transfer, JIT,
keyboard and low-memory patches.

- **First-launch settings:** on memory-constrained devices, the safe profile
  now fills in *missing* sound, custom-resolution, resolution and density
  preferences only. Existing user preferences are preserved. The original
  alpha9 migration marker remains unchanged so upgrading does not reset
  previously configured settings.
- **Packaging integrity:** each reassembled Debian package payload is checked
  against the staged signed application for extra files, file modes, and SHA-256
  of every file before publication.
- **Distribution:** the build produces a new version of the app and four
  exact-version runtime packages; Sileo will not report an upgrade until all
  five packages and the refreshed APT index are explicitly published.
- **User data:** the update must not remove or recreate existing Android
  system images, userdata, UEFI variables, or app-specific containers.

Testing gates: unit tests, Swift image-transfer regression harness, macOS
source build, signed Debian package audit and archive verification in GitHub
Actions. Device-specific Android boot, app compatibility, battery usage and
stability remain unverified without physical iPhone acceptance.


## Alpha11 — factory reset of KFN Droid's local data

Settings > KFN Droid > Factory Reset contains a destructive **Erase All KFN Droid
Data** button. The user must explicitly type `RESET` and confirm. The action
*queues* a wipe; the user must fully close KFN Droid in the app switcher and
reopen it. The reset runs before Husk logs or the Android emulator start.

The reset deletes the contents of KFN Droid's own iOS sandbox Documents,
Library, and tmp directories, including downloaded Android images and
snapshots, installed APKs and translation-layer games, saves, local downloads,
logs, and preferences. It does **not** delete the app bundle, other iOS apps'
data, shared Keychain entries, or data held by remote account services.
Nothing is deleted merely by opening the Settings page. If a local deletion
fails, the reset request is retained for the next cold launch instead of
claiming a full reset.

This is a one-way operation. Make external backups before requesting it.
The reset helper is tested on temporary sandbox fixtures in Swift on CI, but
device acceptance is still required for real on-device resets and for
Subway Surfers memory-pressure behavior.
