#!/usr/bin/env bash
# Build dialin-core for iOS and package it as DialinCore.xcframework,
# regenerating the UniFFI Swift bindings along the way.
# Requires full Xcode (for xcodebuild and the iOS SDKs) and the Rust targets:
#   rustup target add aarch64-apple-ios aarch64-apple-ios-sim
set -euo pipefail

cd "$(dirname "$0")/../.."  # repo root
CORE=core
IOS=ios

for target in aarch64-apple-ios aarch64-apple-ios-sim; do
  cargo build --manifest-path "$CORE/Cargo.toml" --release --target "$target"
done

# Host build feeds the binding generator (it reads exported symbols from the dylib).
cargo build --manifest-path "$CORE/Cargo.toml"
cargo run --manifest-path "$CORE/Cargo.toml" --features cli --bin uniffi-bindgen -- \
  generate --library "$CORE/target/debug/libdialin_core.dylib" \
  --language swift --out-dir "$IOS/Generated"

# The xcframework carries the C header + modulemap so the generated Swift
# can `import dialin_coreFFI`.
HEADERS="$IOS/.build/headers"
rm -rf "$IOS/.build"
mkdir -p "$HEADERS"
cp "$IOS/Generated/dialin_coreFFI.h" "$HEADERS/"
cp "$IOS/Generated/dialin_coreFFI.modulemap" "$HEADERS/module.modulemap"

rm -rf "$IOS/Frameworks/DialinCore.xcframework"
mkdir -p "$IOS/Frameworks"
xcodebuild -create-xcframework \
  -library "$CORE/target/aarch64-apple-ios/release/libdialin_core.a" -headers "$HEADERS" \
  -library "$CORE/target/aarch64-apple-ios-sim/release/libdialin_core.a" -headers "$HEADERS" \
  -output "$IOS/Frameworks/DialinCore.xcframework"

echo "Built $IOS/Frameworks/DialinCore.xcframework"
