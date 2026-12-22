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
  # The official 4.7.2 simulator archive contains Intel objects only.
  simulator) sdk=iphonesimulator; arch=x86_64; destination='generic/platform=iOS Simulator'; set -- --smoke ;;
  device) sdk=iphoneos; arch=arm64; destination='generic/platform=iOS'; set -- --store-distribution ;;
  *) exit 2 ;;
esac
python3 tools/configure_ios_export.py "$out/game" --build "$number" "$@"
printf '\ncustom_template/release="%s/ios.zip"\ncustom_template/debug="%s/ios.zip"\n' "$cache" "$cache" >> "$out/game/export_presets.cfg"
"$engine" --headless --path "$out/game" --editor --import --quit > "$evidence/import-$kind.log" 2>&1 || { tail -100 "$evidence/import-$kind.log"; exit 1; }
"$engine" --headless --path "$out/game" --export-release iOS "$out/xcode/PunchFactory.ipa" > "$evidence/export-$kind.log" 2>&1 || { tail -120 "$evidence/export-$kind.log"; exit 1; }
if grep -E 'SCRIPT ERROR|Parse Error|^ERROR:' "$evidence/"{import,export}"-$kind.log"; then exit 1; fi
ruby tools/ios/attach.rb "$out/xcode" "$cache/headers" "$@"
project="$out/xcode/PunchFactory.xcodeproj"
find "$out/xcode" -name libgodot.a -exec lipo -info {} \; | tee "$evidence/template-$kind.log"
# Never copy raw Xcode output into the evidence uploaded for this public repo.
private_log=$(mktemp "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/pf-xcode-$kind.XXXXXXXX")
trap 'rm -f "$private_log"' EXIT
xcodebuild -project "$project" -scheme PunchFactory -sdk "$sdk" \
  -destination "$destination" -configuration Release -derivedDataPath "$out/Derived" \
  -clonedSourcePackagesDirPath "$cache/packages" CODE_SIGNING_ALLOWED=NO ARCHS="$arch" \
  CURRENT_PROJECT_VERSION="$number" MARKETING_VERSION="$(python3 -c 'import json; print(json.load(open("native/ios/application.json"))["version"])')" ONLY_ACTIVE_ARCH=NO build > "$private_log" 2>&1 || {
  status=$?
  python3 tools/ios/xcode_diagnostics.py "$kind" "$status" < "$private_log" || echo "Xcode diagnostic summary unavailable."
  exit "$status"
}
rm -f "$private_log"
trap - EXIT
app="$out/Derived/Build/Products/Release-$sdk/PunchFactory.app"
cp "$project/project.xcworkspace/xcshareddata/swiftpm/Package.resolved" "$evidence/packages-$kind.json"
if [[ $kind == simulator ]]; then
  codesign --force --sign - --deep "$app"
  codesign --verify --deep --strict "$app"
fi
python3 tools/ios/verify.py "$app" "$kind" "$number"
python3 tools/ios/packed_age.py "$engine" "$app/PunchFactory.pck" "$evidence/$kind.json"
if [[ $kind == simulator ]]; then
  ditto -c -k --keepParent "$app" "$out/PunchFactory-simulator.zip"
else
  python3 tools/ios/archive_signing.py "$number"
  ditto -c -k --keepParent "$app" "$out/PunchFactory-unsigned-arm64.zip"
fi
