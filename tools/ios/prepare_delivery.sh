#!/usr/bin/env bash
# Build the pinned cryptography release for the Intel runner before exporting the game.
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p build/ios/evidence
exec > >(tee build/ios/evidence/delivery-setup.log) 2>&1
stage=toolchain
trap 'echo "::error::iOS delivery prerequisite failed at $stage (line $LINENO)"' ERR
[[ $(uname -s) == Darwin && $(uname -m) == x86_64 ]]
: "${RUNNER_TEMP:?}" "${GITHUB_ENV:?}"
python3 -m venv "$RUNNER_TEMP/pf-delivery"
source "$RUNNER_TEMP/pf-delivery/bin/activate"
python3 -c 'import platform,sys; print(sys.executable, platform.python_version(), platform.machine()); assert platform.machine() == "x86_64"'

stage=Homebrew
if ! command -v brew >/dev/null; then
    curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh -o "$RUNNER_TEMP/pf-brew.sh"
    NONINTERACTIVE=1 /bin/bash "$RUNNER_TEMP/pf-brew.sh"
    export PATH="/usr/local/bin:$PATH"
fi
brew --version

stage=Clang
# Direct calls to Xcode's compiler (also made by Cargo) need the host SDK.
SDKROOT=$(xcrun --sdk macosx --show-sdk-path)
export SDKROOT
echo "macOS SDK: $SDKROOT"
[[ -d "$SDKROOT/usr/lib" ]]
if ! CC=$(xcrun --sdk macosx --find clang) || ! "$CC" --version; then
    brew install llvm
    CC="$(brew --prefix llvm)/bin/clang"
    "$CC" --version
fi
export CC
printf 'int main(void){return 0;}\n' | "$CC" -isysroot "$SDKROOT" -x c - -o "$RUNNER_TEMP/pf-cc"
"$RUNNER_TEMP/pf-cc"

stage=Rust
rust_ready() {
    cargo --version && rustc --version && python3 - <<'PY'
import re, subprocess, sys
version = subprocess.check_output(['rustc','--version'],text=True)
v = re.match(r'rustc (\d+)\.(\d+)\.(\d+)',version)
sys.exit(0 if v and tuple(map(int,v.groups())) >= (1,85,0) else 1)
PY
}
if ! rust_ready; then
    if ! command -v rustup >/dev/null; then
        curl --proto '=https' --tlsv1.2 -fsS https://sh.rustup.rs -o "$RUNNER_TEMP/pf-rustup.sh"
        sh "$RUNNER_TEMP/pf-rustup.sh" -y --profile minimal --no-modify-path --default-toolchain none
        export PATH="$HOME/.cargo/bin:$PATH"
    fi
    rustup toolchain install stable --profile minimal
    export RUSTUP_TOOLCHAIN=stable
    rust_ready
fi

stage=OpenSSL
openssl_ready() {
    local dir
    dir=$(brew --prefix openssl@3) &&
        [[ -s "$dir/include/openssl/ssl.h" && -s "$dir/lib/libcrypto.a" && -s "$dir/lib/libssl.a" ]] &&
        "$dir/bin/openssl" version | grep '^OpenSSL 3\.'
}
if ! openssl_ready; then
    brew install openssl@3
    openssl_ready
fi
OPENSSL_DIR="$(brew --prefix openssl@3)"
export OPENSSL_DIR OPENSSL_STATIC=1 OPENSSL_NO_VENDOR=1
echo "Homebrew OpenSSL: $OPENSSL_DIR"
stage=cryptography-source
python3 -m pip install --no-cache-dir --no-binary=cryptography cryptography==51.0.1 \
    --report "$RUNNER_TEMP/pf-crypto-install.json"

stage=cryptography-verification
python3 - <<'PY'
import json, os, platform, subprocess, sys
from pathlib import Path
from urllib.parse import urlparse
import cryptography
from cryptography.hazmat.backends.openssl.backend import backend
from cryptography.hazmat.bindings import _rust

report = json.loads((Path(os.environ["RUNNER_TEMP"])/"pf-crypto-install.json").read_text())
item, = [i for i in report["install"] if i["metadata"]["name"].lower()=="cryptography"]
source = item["download_info"]
filename = Path(urlparse(source["url"]).path).name
assert filename == "cryptography-51.0.1.tar.gz" and cryptography.__version__ == "51.0.1"
sha = source["archive_info"]["hashes"]["sha256"]
assert sha == "1f763c5bcb70bd3edcf94ba085ea576de3e1f8ca77703b7c06838a67762d7483"
version = backend.openssl_version_text()
assert version.startswith("OpenSSL 3.") and version.split()[1] == subprocess.check_output(
    [os.environ["OPENSSL_DIR"]+"/bin/openssl","version"],text=True).split()[1]
deps = subprocess.check_output(["otool","-L",_rust.__file__],text=True)
assert "libcrypto." not in deps and "libssl." not in deps
proof = dict(python=sys.executable, version=platform.python_version(), arch=platform.machine(),
             source=filename, sha256=sha, cryptography=cryptography.__version__,
             openssl=version, static_openssl=True)
Path("build/ios/evidence/delivery-runtime.json").write_text(json.dumps(proof,indent=2))
print(proof)
PY
python3 -m pip check
stage=synthetic-delivery
python3 tools/ios/test_delivery.py 2>&1 | tee build/ios/evidence/delivery-offline.log
stage=synthetic-keychain
python3 tools/ios/test_keychain_macos.py 2>&1 | tee build/ios/evidence/keychain-synthetic.log
printf 'PF_DELIVERY_PYTHON=%s\n' "$VIRTUAL_ENV/bin/python3" >> "$GITHUB_ENV"
