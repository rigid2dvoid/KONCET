//! Turn-based puzzle simulation: static allocation and dynamic resolution.

mod allocator;
mod resolve;

pub use allocator::allocate;
pub use resolve::resolve_turn;
