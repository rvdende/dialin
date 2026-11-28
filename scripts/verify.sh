#!/usr/bin/env bash
# Verify everything buildable WITHOUT full Xcode (Command Line Tools suffice):
#   1. Rust core unit tests
#   2. UniFFI Swift binding regeneration
#   3. FFI smoke test (Swift calling the real Rust dylib)
#   4. ShotStore persistence/override/grinder tests
#   5. Full-app type-check against the macOS SwiftUI SDK
# The iOS build itself still needs Xcode: ios/scripts/build-rust.sh + Dialin.xcodeproj.
set -euo pipefail

cd "$(dirname "$0")/.."
TARGET="$(uname -m)-apple-macosx14.0"
BUILD=.build/verify
rm -rf "$BUILD"
mkdir -p "$BUILD/include"

echo "== Rust core tests"
cargo test --manifest-path core/Cargo.toml --quiet

echo "== Rebuild dylib + regenerate Swift bindings"
cargo build --manifest-path core/Cargo.toml --quiet
# uniffi-bindgen resolves the crate via `cargo metadata` from the CWD.
(cd core && cargo run --quiet --features cli --bin uniffi-bindgen -- \
  generate --library target/debug/libdialin_core.dylib \
  --language swift --out-dir ../ios/Generated)
cp ios/Generated/dialin_coreFFI.h "$BUILD/include/"
cp ios/Generated/dialin_coreFFI.modulemap "$BUILD/include/module.modulemap"

COMMON=(ios/Generated/dialin_core.swift -I "$BUILD/include" -L core/target/debug -ldialin_core -target "$TARGET")

echo "== FFI smoke test"
swiftc "${COMMON[@]}" tests/macos/ffi-smoke/main.swift -o "$BUILD/ffi-smoke"
"$BUILD/ffi-smoke"

echo "== ShotStore tests"
swiftc "${COMMON[@]}" ios/Dialin/Models/ShotStore.swift tests/macos/store/main.swift -o "$BUILD/store-test"
"$BUILD/store-test"

echo "== Full-app macOS type-check"
swiftc -parse-as-library "${COMMON[@]}" \
  ios/Dialin/DialinApp.swift ios/Dialin/PlatformShims.swift \
  ios/Dialin/Models/ShotStore.swift ios/Dialin/Views/*.swift \
  -o "$BUILD/dialin-mac"

echo "All checks passed."
