#!/usr/bin/env bash
# Builds the iPhone game's SimCore as WebAssembly for the Windows version (desktop/src/sim/simcore.wasm).
# Needs Swift 6.0.3 and its WebAssembly SDK:
#   swift sdk install https://github.com/swiftwasm/swift/releases/download/swift-wasm-6.0.3-RELEASE/swift-wasm-6.0.3-RELEASE-wasm32-unknown-wasi.artifactbundle.zip
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
python3 "$here/scripts/sync-from-app.py"
cd "$here/swift"
swift build --swift-sdk 6.0.3-RELEASE-wasm32-unknown-wasi -c release
mkdir -p "$here/src/sim"
node "$here/scripts/strip-wasm.js" .build/release/SimBridge.wasm "$here/src/sim/simcore.wasm"
