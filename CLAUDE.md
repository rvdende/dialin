# dialin

iPhone app for dialing in coffee. **Rust core + SwiftUI shell via UniFFI** —
the Rust core (`core/`, crate `dialin-core`) holds all domain logic so it can
later back Android (Kotlin bindings), web (wasm), and desktop; the UI layer is
per-platform.

## Commands

- `./scripts/verify.sh` — the full no-Xcode check: Rust tests, binding
  regeneration, FFI smoke test, ShotStore tests, full-app macOS type-check.
  Run it after any change to core or app code.
- `cd core && cargo test` — Rust core tests only.
- `./ios/scripts/build-rust.sh` then `open ios/Dialin.xcodeproj` — the real
  iOS build. **Requires full Xcode** (not Command Line Tools); as of 2026-11-28
  Xcode is not installed on this machine, so the app has never been compiled
  against the iOS SDK — expect possible minor fixes on first build.

## Rules

- `ios/Generated/` is UniFFI output — never hand-edit; regenerate via
  `scripts/verify.sh` or the uniffi-bindgen command inside it. New exported
  Rust API: use `#[uniffi::export]` / `uniffi::Record` / `uniffi::Enum`
  proc-macros (no UDL file).
- `ios/Dialin/Models/` must not import SwiftUI (portability; Combine +
  Foundation only). SwiftUI-only API differences between iOS and macOS go
  through `ios/Dialin/PlatformShims.swift`, never `#if` scattered in views.
- All advice/targets flow through `ShotStore.advice(for:)` and
  `ShotStore.targets(forBean:style:)` so per-bean overrides apply; don't call
  `advise()` with default targets from views.
- `ios/Dialin.xcodeproj` is hand-written (Xcode 16 synchronized-group format);
  sources are picked up from the `Dialin/` and `Generated/` folders
  automatically, so new Swift files need no project edits.
