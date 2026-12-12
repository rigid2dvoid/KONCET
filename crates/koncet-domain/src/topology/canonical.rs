//! Canonical JSON and semantic hashing for topology documents.
//!
//! Canonical form sorts entity collections by id, sorts tag and SAN lists, and
//! preserves the order of listeners, routes, records, rules, and alerts. Layout
//! is included in the stored JSON but excluded from the semantic hash.

use sha2::{Digest, Sha256};

use super::model::{Layout, Topology};

impl Topology {
    /// Canonical storage/export form: sorted entities, pretty JSON, trailing newline.
    pub fn canonical_json(&self) -> String {
        let mut clone = self.clone();
        clone.normalise_for_canonical();
        let value = serde_json::to_value(&clone).expect("topology is always serialisable");
        let mut text = serde_json::to_string_pretty(&value).expect("topology JSON is valid");
        text.push('\n');
        text
    }

    /// SHA-256 of the canonical document with layout removed.
    ///
    /// Two documents with the same semantics and different layout produce the
    /// same hash. Rule, route, listener, record, and alert order still matter.
    pub fn semantic_hash(&self) -> String {
        let mut clone = self.clone();
        clone.layout = Layout::default();
        let canonical = clone.canonical_json();
        let digest = Sha256::digest(canonical.as_bytes());
        format!("{digest:x}")
    }

    fn normalise_for_canonical(&mut self) {
        self.metadata.tags.sort();
        self.zones.sort_by(|a, b| a.id.cmp(&b.id));
        self.nodes.sort_by(|a, b| a.id.cmp(&b.id));
        self.services.sort_by(|a, b| a.id.cmp(&b.id));
        self.components.sort_by(|a, b| a.id().cmp(b.id()));
        self.certificates.sort_by(|a, b| a.id.cmp(&b.id));
        self.edges.sort_by(|a, b| a.id.cmp(&b.id));
        for certificate in &mut self.certificates {
            certificate.sans.sort();
        }
    }
}
