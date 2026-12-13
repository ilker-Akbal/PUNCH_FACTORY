#!/usr/bin/env bash
set -euo pipefail
[[ $(uname -s) == Darwin && $(uname -m) == arm64 ]]
cd "$(dirname "$0")/../.."
mkdir -p build/ios/evidence
exec > >(tee build/ios/evidence/toolchain.log) 2>&1
xcodebuild -version
for sdk in iphoneos iphonesimulator; do
    v=$(xcrun --sdk "$sdk" --show-sdk-version)
    echo "$sdk SDK $v"
    [[ ${v%%.*} -ge 26 ]]
done
[[ $(xcodebuild -version | awk '/^Xcode /{split($2,a,".");print a[1]}') -ge 26 ]]
xcrun simctl list runtimes available
CACHE="${RUNNER_TEMP:-$PWD/build/ios}/pf-godot"
mkdir -p "$CACHE"
cd "$CACHE"
fetch() {
    local file=$1 expected=$2
    if [[ ! -f "$file" ]]; then
        curl --retry 4 --fail -LsS -o "$file.part" "https://github.com/godotengine/godot/releases/download/4.7.2-stable/$file"
        mv "$file.part" "$file"
    fi
    echo "$expected  $file" | shasum -a 256 -c -
}
fetch Godot_v4.7.2-stable_macos.universal.zip c58a24e31d720be9d62f60cb5627c4e695fb72f21b0cfe1bc9ccaa9a3b3ba63e
fetch Godot_v4.7.2-stable_export_templates.tpz f298490b8d44d934be425a5a65a51bf15f422428b229a06a6e11d9ffea248011
fetch godot-4.7.2-stable.tar.xz a18ce0ccec3ecc40b0dd6c4f5132ca934e9fb7c2979717940ff32aee1eb35481
ditto -x -k Godot_v4.7.2-stable_macos.universal.zip .
touch Godot.app/Contents/MacOS/_sc_ _sc_
version=$(Godot.app/Contents/MacOS/Godot --headless --version)
echo "$version"
[[ "$version" == 4.7.2.stable.official.ed1daf0bf* ]]
tpz=Godot_v4.7.2-stable_export_templates.tpz
unzip -p "$tpz" templates/version.txt | grep -F '4.7.2.stable'
unzip -o -q -j "$tpz" templates/ios.zip
unzip -tq ios.zip
shasum -a 256 ios.zip
mkdir -p headers
tar -xJf godot-4.7.2-stable.tar.xz -C headers --strip-components=1
python3 -m venv venv
venv/bin/python -m pip install --quiet scons==4.9.1
(cd headers && ../venv/bin/scons -Q platform=ios target=template_release arch=arm64 core/disabled_classes.gen.h core/extension/gdextension_interface.gen.h)
ruby -rxcodeproj -e 'puts Xcodeproj::VERSION' || gem install xcodeproj --no-document --user-install
df -h .
