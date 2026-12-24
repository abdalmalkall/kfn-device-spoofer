#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
set -euo pipefail

if [[ $# -ne 2 ]]; then
    echo "Usage: $0 PINNED_HUSK_IPA NEW_BUILD_DIRECTORY" >&2
    exit 2
fi

kfn_dir="$(cd "$(dirname "$0")" && pwd)"
input_dir="$(cd "$(dirname "$1")" && pwd)"
ipa="$input_dir/$(basename "$1")"
mkdir "$2"
output="$(cd "$2" && pwd)"
husk="$output/Husk"
revision=acfd7bcb6d1d2f6655a24e43d1d6f87cf142667a

git clone --branch 3.4 --depth 1 https://github.com/Leviidev/Husk.git "$husk"
test "$(git -C "$husk" rev-parse HEAD)" = "$revision"
for patch in husk-3.4-alpha6.patch husk-3.4-alpha7.patch; do
    git -C "$husk" apply --check "$kfn_dir/$patch"
    git -C "$husk" apply "$kfn_dir/$patch"
done
python3 "$kfn_dir/fix_alpha8.py" "$husk"
python3 "$kfn_dir/fix_alpha9.py" "$husk"
python3 "$kfn_dir/fix_alpha10.py" "$husk"
python3 "$kfn_dir/fix_alpha11.py" "$husk"
python3 "$kfn_dir/fix_alpha12.py" "$husk"
cp "$kfn_dir/KFNFactoryReset.swift" "$kfn_dir/KFNFactoryResetSettings.swift" "$husk/src/app/Husk/"
mkdir -p "$husk/src/app/Husk/ar.lproj"
cp "$kfn_dir/ar.lproj/"*.strings "$husk/src/app/Husk/ar.lproj/"

# Use the same signed release's libraries as the final packages. The host
# embeds the translation-layer C source, which Xcode compiles as part of Husk.
python3 -B - "$ipa" "$husk" "$kfn_dir" <<'PY'
import shutil
import sys
import zipfile
from pathlib import Path

sys.path.insert(0, sys.argv[3])
from package_rootless import check_ipa

ipa, husk = map(Path, sys.argv[1:3])
check_ipa(ipa, allow_unverified=False)
dependencies = {
    "libqemu-aarch64-softmmu.dylib": "build/ios-arm64/lib/libqemu-aarch64-softmmu.dylib",
    "libFilePickerFix.dylib": "src/app/Frameworks/libFilePickerFix.dylib",
}
with zipfile.ZipFile(ipa) as release:
    for name, path in dependencies.items():
        target = husk / path
        target.parent.mkdir(parents=True, exist_ok=True)
        with release.open("Payload/Husk.app/Frameworks/" + name) as source, target.open("wb") as dest:
            shutil.copyfileobj(source, dest)
PY

export RUSTUP_TOOLCHAIN=1.93.0
rustup toolchain install "$RUSTUP_TOOLCHAIN" --profile minimal --target aarch64-apple-ios
bash "$husk/scripts/build_rppairing_ios.sh"
(cd "$husk/src/app" && xcodegen generate --quiet)

xcodebuild -project "$husk/src/app/Husk.xcodeproj" -scheme Husk \
    -configuration Release -sdk iphoneos -derivedDataPath "$output/DerivedData" \
    CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build
app="$output/DerivedData/Build/Products/Release-iphoneos/Husk.app"
test -s "$app/Husk"
test "$(xcrun lipo -archs "$app/Husk")" = arm64
cp "$app/Husk" "$output/Husk-alpha12"
mkdir -p "$output/ar.lproj"
for strings in InfoPlist Localizable; do
    plutil -convert binary1 -o "$output/ar.lproj/$strings.strings" "$kfn_dir/ar.lproj/$strings.strings"
done

# Make the exact patched source and its build instructions available alongside
# the packages. Keep the original license and upstream build scripts in it.
source_dir="$output/corresponding-source"
mkdir -p "$source_dir/Husk" "$source_dir/kfn-droid"
git -C "$husk" archive HEAD | tar -x -C "$source_dir/Husk"
for patch in husk-3.4-alpha6.patch husk-3.4-alpha7.patch; do
    (cd "$source_dir/Husk" && GIT_CEILING_DIRECTORIES="$source_dir" git apply "$kfn_dir/$patch")
done
python3 "$kfn_dir/fix_alpha8.py" "$source_dir/Husk"
python3 "$kfn_dir/fix_alpha9.py" "$source_dir/Husk"
python3 "$kfn_dir/fix_alpha10.py" "$source_dir/Husk"
python3 "$kfn_dir/fix_alpha11.py" "$source_dir/Husk"
python3 "$kfn_dir/fix_alpha12.py" "$source_dir/Husk"
cp "$kfn_dir/KFNFactoryReset.swift" "$kfn_dir/KFNFactoryResetSettings.swift" "$source_dir/Husk/src/app/Husk/"
mkdir -p "$source_dir/Husk/src/app/Husk/ar.lproj" "$source_dir/kfn-droid/ar.lproj"
cp "$kfn_dir/ar.lproj/"*.strings "$source_dir/Husk/src/app/Husk/ar.lproj/"
cp "$kfn_dir/ar.lproj/"*.strings "$source_dir/kfn-droid/ar.lproj/"
test -f "$source_dir/Husk/src/app/Husk/KFNImageTransfer.swift"
test -f "$source_dir/Husk/src/app/Husk/HuskKeyboard.swift"
cp "$kfn_dir"/{build_alpha12.sh,fix_alpha8.py,fix_alpha9.py,fix_alpha10.py,fix_alpha11.py,fix_alpha12.py,KFNFactoryReset.swift,KFNFactoryResetSettings.swift,package_rootless.py,package_rootless_alpha12.py,husk-3.4-alpha6.patch,husk-3.4-alpha7.patch,COPYRIGHT.md,README.md} \
    "$source_dir/kfn-droid/"
cp -R "$kfn_dir/tests" "$source_dir/kfn-droid/"
printf '%s\n' "$revision" > "$source_dir/Husk/UPSTREAM_COMMIT"
tar -czf "$output/KFN-Droid-alpha12-source.tar.gz" -C "$source_dir" .
