//! Persisted topology record: the document plus storage metadata.

use super::model::Topology;
use crate::error::{DomainError, ValidationReport};
use crate::id::ProjectId;
use crate::time::TimestampUtc;

/// A topology document with revision and ownership metadata.
///
/// `canonical_json` and `document_hash` are always derived from `topology`;
/// callers must not treat them as independent inputs.
#[derive(Debug, Clone, PartialEq)]
pub struct TopologyRecord {
    pub id: String,
    pub project_id: ProjectId,
    pub revision: u32,
    pub schema_version: u32,
    pub topology: Topology,
    pub canonical_json: String,
    pub document_hash: String,
    pub created_at: TimestampUtc,
    pub updated_at: TimestampUtc,
}

impl TopologyRecord {
    /// Creates a validated first revision.
    pub fn new(
        project_id: ProjectId,
        topology: Topology,
        now: TimestampUtc,
    ) -> Result<Self, DomainError> {
        let report = topology.validate();
        if let Some(error) = report.to_error() {
            return Err(error);
        }
        Ok(Self {
            id: topology.id.clone(),
            project_id,
            revision: 1,
            schema_version: topology.schema_version,
            canonical_json: topology.canonical_json(),
            document_hash: topology.semantic_hash(),
            topology,
            created_at: now,
            updated_at: now,
        })
    }

    /// Replaces the document and recomputes derived storage fields.
    pub fn refresh(&mut self, topology: Topology, now: TimestampUtc) -> Result<(), DomainError> {
        let report = topology.validate();
        if let Some(error) = report.to_error() {
            return Err(error);
        }
        self.id = topology.id.clone();
        self.schema_version = topology.schema_version;
        self.canonical_json = topology.canonical_json();
        self.document_hash = topology.semantic_hash();
        self.topology = topology;
        self.updated_at = now;
        Ok(())
    }

    pub fn service_count(&self) -> u32 {
        self.topology.services.len() as u32
    }

    /// Checks record invariants and derived-field consistency.
    pub fn validate(&self) -> ValidationReport {
        let mut report = self.topology.validate();
        if self.revision == 0 {
            report.error(
                "out_of_range",
                "/revision",
                "revision must be greater than zero",
            );
        }
        if self.id != self.topology.id {
            report.error("inconsistent", "/id", "record id must match topology.id");
        }
        if self.schema_version != self.topology.schema_version {
            report.error(
                "inconsistent",
                "/schema_version",
                "record schema_version must match topology.schema_version",
            );
        }
        if self.canonical_json != self.topology.canonical_json() {
            report.error(
                "inconsistent",
                "/canonical_json",
                "canonical_json must be recomputed from the topology",
            );
        }
        if self.document_hash != self.topology.semantic_hash() {
            report.error(
                "inconsistent",
                "/document_hash",
                "document_hash must be recomputed from the topology",
            );
        }
        report
    }
}
