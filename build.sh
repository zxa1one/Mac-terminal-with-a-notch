#!/bin/bash
set -euo pipefail

project_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
cd -- "$project_dir"

mkdir -p .build/module-cache dist
export CLANG_MODULE_CACHE_PATH="$project_dir/.build/module-cache"
export SWIFTPM_MODULECACHE_OVERRIDE="$project_dir/.build/module-cache"
swift_options=(
    --configuration release --arch arm64 --manifest-cache local
    --cache-path "$project_dir/.build/cache"
    --config-path "$project_dir/.build/configuration"
    --security-path "$project_dir/.build/security"
)
xcrun swift build "${swift_options[@]}"
bin_dir=$(xcrun swift build "${swift_options[@]}" --show-bin-path)

staging_dir=$(mktemp -d "$project_dir/dist/.app.XXXXXXXX")
trap 'rm -rf -- "$staging_dir"' EXIT
app_name='Notch Terminal.app'
candidate="$staging_dir/$app_name"
destination="$project_dir/dist/$app_name"
contents="$candidate/Contents"

mkdir -p "$contents/MacOS" "$contents/Resources"
install -m 755 "$bin_dir/NotchTerminal" "$contents/MacOS/NotchTerminal"
cp Info.plist "$contents/Info.plist"
cp -R "$bin_dir/NotchTerminal_SwiftTerm.bundle" "$contents/Resources/"
cp LICENSE NOTICE "$contents/Resources/"
cp Vendor/SwiftTerm/LICENSE "$contents/Resources/SwiftTerm-LICENSE.txt"

codesign --force --sign - "$candidate"
codesign --verify --strict "$candidate"
if [[ -e "$destination" || -L "$destination" ]]; then
    mv -- "$destination" "$staging_dir/Previous.app"
fi
if ! mv -- "$candidate" "$destination"; then
    if [[ -e "$staging_dir/Previous.app" || -L "$staging_dir/Previous.app" ]]; then
        mv -- "$staging_dir/Previous.app" "$destination"
    fi
    exit 1
fi

printf '%s\n' "$destination"
