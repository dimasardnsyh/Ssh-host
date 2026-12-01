#!/usr/bin/env bash
# Build djie-core untuk iOS (iPhone arm64 + Simulator arm64) → DjieCoreFFI.xcframework + binding Swift.
# Output: apps/ios/Frameworks/DjieCoreFFI.xcframework dan apps/ios/DjieShell/Core/Generated/djie_core.swift
set -euo pipefail
cd "$(dirname "$0")/.."
[ -f "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"

ROOT="$PWD"
CORE="$ROOT/core"
OUT="$ROOT/apps/ios/Frameworks"
GEN="$ROOT/apps/ios/DjieShell/Core/Generated"
TMP="$CORE/target/ios"
export IPHONEOS_DEPLOYMENT_TARGET=17.0

rustup target add aarch64-apple-ios aarch64-apple-ios-sim >/dev/null

cd "$CORE"
cargo build --release --lib --target aarch64-apple-ios
cargo build --release --lib --target aarch64-apple-ios-sim
# Binding Swift dibuat dari library host (API sama untuk semua target)
cargo build --release --lib

rm -rf "$TMP" && mkdir -p "$TMP/headers" "$GEN" "$OUT"

cargo run --quiet --release --features bindgen --bin uniffi-bindgen -- \
  generate --library "target/release/libdjie_core.dylib" \
  --language swift --out-dir "$TMP/bindings"

cp "$TMP/bindings/djie_core.swift" "$GEN/"
cp "$TMP/bindings/djie_coreFFI.h" "$TMP/headers/"
cp "$TMP/bindings/djie_coreFFI.modulemap" "$TMP/headers/module.modulemap"

rm -rf "$OUT/DjieCoreFFI.xcframework"
xcodebuild -create-xcframework \
  -library target/aarch64-apple-ios/release/libdjie_core.a -headers "$TMP/headers" \
  -library target/aarch64-apple-ios-sim/release/libdjie_core.a -headers "$TMP/headers" \
  -output "$OUT/DjieCoreFFI.xcframework" >/dev/null

echo "✓ DjieCoreFFI.xcframework (iOS) + djie_core.swift siap"
