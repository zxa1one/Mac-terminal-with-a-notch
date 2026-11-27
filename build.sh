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
adapter="$project_dir/Vendor/MediaRemoteAdapter"
framework="$contents/Frameworks/MediaRemoteAdapter.framework"
framework_version="$framework/Versions/A"

mkdir -p "$contents/MacOS" "$contents/Resources" "$framework_version/Resources"
install -m 755 "$bin_dir/NotchTerminal" "$contents/MacOS/NotchTerminal"
cp Info.plist "$contents/Info.plist"
cp -R "$bin_dir/NotchTerminal_SwiftTerm.bundle" "$contents/Resources/"
cp LICENSE NOTICE "$contents/Resources/"
cp Vendor/SwiftTerm/LICENSE "$contents/Resources/SwiftTerm-LICENSE.txt"
cp "$adapter/LICENSE" "$contents/Resources/MediaRemoteAdapter-LICENSE.txt"
install -m 644 "$adapter/bin/mediaremote-adapter.pl" "$contents/Resources/mediaremote-adapter.pl"

xcrun clang -dynamiclib -O2 -arch arm64 -arch arm64e -mmacosx-version-min=14.0 \
    -fobjc-arc -I"$adapter/include" -I"$adapter/src" \
    "$adapter"/src/{adapter,private,utility}/*.m \
    -framework Foundation -framework AppKit -framework UniformTypeIdentifiers \
    -install_name @rpath/MediaRemoteAdapter.framework/Versions/A/MediaRemoteAdapter \
    -o "$framework_version/MediaRemoteAdapter"
cat > "$framework_version/Resources/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key>
    <string>com.vandenbe.MediaRemoteAdapter</string>
    <key>CFBundleExecutable</key>
    <string>MediaRemoteAdapter</string>
    <key>CFBundlePackageType</key>
    <string>FMWK</string>
    <key>CFBundleVersion</key>
    <string>0.9.0</string>
</dict>
</plist>
EOF
ln -s A "$framework/Versions/Current"
ln -s Versions/Current/MediaRemoteAdapter "$framework/MediaRemoteAdapter"
ln -s Versions/Current/Resources "$framework/Resources"

codesign --force --sign - "$framework"
codesign --force --sign - "$candidate"
codesign --verify --deep --strict "$candidate"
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
