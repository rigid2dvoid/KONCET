//! Turn-based puzzle layer: authored turns, loadouts, and resolved read models.
//!
//! This module is pure data and validation. Simulation and allocation live in
//! `koncet-sim`; UI never owns puzzle rules.

mod diagnosis;
mod model;
mod result;

pub use diagnosis::*;
pub use model::*;
pub use result::*;
