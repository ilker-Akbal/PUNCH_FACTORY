#!/usr/bin/env bash
set -euo pipefail
[[ $(uname -s) == Darwin ]] || { echo 'macOS required'; exit 2; }
cd "$(dirname "$0")/.."
kind=${1:-simulator}
number=${2:-1}
cache="${RUNNER_TEMP:-$PWD/build/ios}/pf-godot"
engine="$cache/Godot.app/Contents/MacOS/Godot"
[[ $("$engine" --headless --version) == 4.7.2.stable.official.ed1daf0bf* ]]
out="$PWD/build/ios/$kind"
evidence="$PWD/build/ios/evidence"
mkdir -p "$out/xcode" "$evidence"
case "$kind" in
  simulator) sdk=iphonesimulator; destination='generic/platform=iOS Simulator'; args=(--smoke) ;;
  device) sdk=iphoneos; destination='generic/platform=iOS'; args=() ;;
  *) exit 2 ;;
esac
python3 tools/configure_ios_export.py "$out/game" --build "$number" "${args[@]}"
printf '\ncustom_template/release="%s/ios.zip"\ncustom_template/debug="%s/ios.zip"\n' "$cache" "$cache" >> "$out/game/export_presets.cfg"
"$engine" --headless --path "$out/game" --editor --import --quit > "$evidence/import-$kind.log" 2>&1 || { tail -100 "$evidence/import-$kind.log"; exit 1; }
"$engine" --headless --path "$out/game" --export-release iOS "$out/xcode/PunchFactory.ipa" > "$evidence/export-$kind.log" 2>&1 || { tail -120 "$evidence/export-$kind.log"; exit 1; }
if grep -E 'SCRIPT ERROR|Parse Error|^ERROR:' "$evidence/"{import,export}"-$kind.log"; then exit 1; fi
ruby tools/ios/attach.rb "$out/xcode" "$cache/headers"
project="$out/xcode/PunchFactory.xcodeproj"
xcodebuild -project "$project" -scheme PunchFactory -sdk "$sdk" \
  -destination "$destination" -configuration Release -derivedDataPath "$out/Derived" \
  -clonedSourcePackagesDirPath "$cache/packages" CODE_SIGNING_ALLOWED=NO ARCHS=arm64 \
  ONLY_ACTIVE_ARCH=NO build > "$evidence/build-$kind.log" 2>&1 || {
  grep -m 30 -E 'error:|could not|failed' "$evidence/build-$kind.log" || true
  tail -40 "$evidence/build-$kind.log"
  exit 1
}
app="$out/Derived/Build/Products/Release-$sdk/PunchFactory.app"
cp "$project/project.xcworkspace/xcshareddata/swiftpm/Package.resolved" "$evidence/packages-$kind.json"
python3 tools/ios/verify.py "$app" "$kind" "$number"
if [[ $kind == simulator ]]; then
  codesign --force --sign - --deep "$app"
  ditto -c -k --keepParent "$app" "$out/PunchFactory-simulator.zip"
fi
