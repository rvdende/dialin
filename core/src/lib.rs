//! dialin-core: domain logic for dialing in coffee.
//!
//! Everything platform-independent lives here — models, the dial-in engine,
//! units. UI layers (SwiftUI on iOS, later others) stay thin and call in
//! through UniFFI-generated bindings.

uniffi::setup_scaffolding!();

mod engine;
mod models;

pub use engine::*;
pub use models::*;
