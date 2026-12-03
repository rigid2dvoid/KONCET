//! Turn-based puzzle simulation: static allocation and dynamic resolution.

mod allocator;
mod diagnose;
mod resolve;

pub use allocator::allocate;
pub use diagnose::{apply_repair, diagnose, submit_diagnosis};
pub use resolve::resolve_turn;
