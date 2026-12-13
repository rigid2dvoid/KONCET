//! Deterministic topology-engine random streams.

use rand::Rng;
use rand_chacha::ChaCha8Rng;

use crate::rng::stream;

pub(crate) struct TopologyRng {
    latency: ChaCha8Rng,
}

impl TopologyRng {
    pub(crate) fn from_seed(seed: u64) -> Self {
        Self {
            latency: stream(seed, "topology/latency"),
        }
    }

    /// Small deterministic jitter so latency samples are not flat.
    pub(crate) fn latency_jitter_ms(&mut self) -> u32 {
        self.latency.gen_range(0..=3)
    }
}
