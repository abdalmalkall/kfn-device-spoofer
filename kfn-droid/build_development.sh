#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
set -euo pipefail

if [ "$#" -ne 5 ]; then
    echo "Usage: $0 HUSK_CHECKOUT TEAM_ID BUNDLE_ID DEVICE_UDID BUILD_DIRECTORY" >&2
    exit 2
fi

checkout=$(cd "$1" && pwd)
team=$2
bundle=$3
device=$4
revision=acfd7bcb6d1d2f6655a24e43d1d6f87cf142667a

if [ "$(git -C "$checkout" rev-parse HEAD)" != "$revision" ] ||
   ! git -C "$checkout" diff --quiet HEAD; then
    echo "Use a clean Husk checkout at $revision." >&2
    exit 2
fi
if [ "$bundle" = com.kfn.droid ]; then
    echo "Use a development bundle ID registered to your team to keep the Debian app separate." >&2
    exit 2
fi
mkdir -p "$5"
output=$(cd "$5" && pwd)

cd "$checkout"
# Build the guest and translation dependencies with the pinned upstream recipes.
bash scripts/ci_build.sh "$output/Husk-upstream.ipa"

# Xcode generates the application identity from the user's Apple team/profile.
# An empty HUSK_ENTITLEMENTS setting omits the jailbreak runtime entitlement file.
xcodebuild -project src/app/Husk.xcodeproj -scheme Husk -configuration Release \
    -destination "id=$device" -derivedDataPath "$output/development" \
    -allowProvisioningUpdates -allowProvisioningDeviceRegistration \
    "DEVELOPMENT_TEAM=$team" "HUSK_BUNDLE_IDENTIFIER=$bundle" HUSK_ENTITLEMENTS= build

app="$output/development/Build/Products/Release-iphoneos/Husk.app"
test -s "$app/embedded.mobileprovision"
codesign --verify --deep --strict "$app"
codesign --display --entitlements - --xml "$app" > "$output/development-entitlements.plist"
security cms -D -i "$app/embedded.mobileprovision" > "$output/development-profile.plist"
python3 - "$output" "$team" "$bundle" <<'PY'
import plistlib
import sys
from pathlib import Path

output, team, bundle = sys.argv[1:]
root = Path(output)
signature = plistlib.loads((root / "development-entitlements.plist").read_bytes())
profile = plistlib.loads((root / "development-profile.plist").read_bytes())
identifier = signature.get("application-identifier", "")
allowed = profile["Entitlements"]["application-identifier"]
if (signature.get("com.apple.developer.team-identifier") != team
        or not identifier.endswith("." + bundle)
        or not (identifier == allowed
                or (allowed.endswith(".*") and identifier.startswith(allowed[:-1])))):
    raise SystemExit("Application identity does not match the selected team and profile")
print("Provisioned application identifier:", identifier)
PY
printf 'Install via Xcode Devices and Simulators: %s\n' "$app"
