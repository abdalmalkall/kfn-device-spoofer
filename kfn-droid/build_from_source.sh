#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
set -euo pipefail

if [ "$#" -lt 2 ] || [ "$#" -gt 3 ]; then
    echo "Usage: $0 HUSK_CHECKOUT OUTPUT_IPA [PATCH_DIR]" >&2
    exit 2
fi

checkout=$(cd "$1" && pwd)
output_ipa=$2
patch_dir=${3:-$(cd "$(dirname "$0")/patches" && pwd)}
revision=acfd7bcb6d1d2f6655a24e43d1d6f87cf142667a

if [ "$(git -C "$checkout" rev-parse HEAD)" != "$revision" ]; then
    echo "Use a clean Husk checkout at $revision." >&2
    exit 2
fi
if ! git -C "$checkout" diff --quiet HEAD || ! git -C "$checkout" diff --cached --quiet; then
    echo "Husk checkout must be clean before applying KFN patches." >&2
    exit 2
fi

for patch in "$patch_dir"/*.patch; do
    [ -e "$patch" ] || break
    echo "==> applying $(basename "$patch")"
    git -C "$checkout" apply --whitespace=nowarn "$patch"
done

mkdir -p "$(dirname "$output_ipa")"
cd "$checkout"
bash scripts/ci_build.sh "$output_ipa"
echo "Built patched Husk IPA: $output_ipa"
