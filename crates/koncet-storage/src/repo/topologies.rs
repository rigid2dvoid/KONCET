//! Strict topology persistence. The canonical document and semantic hash are
//! derived from the typed topology on every write and verified on load.

use koncet_domain::topology::{Topology, TopologyRecord};
use koncet_domain::{ProjectId, TimestampUtc};
use rusqlite::{params, OptionalExtension, Row};

use crate::codec;
use crate::db::Database;
use crate::error::{StorageError, StorageResult};
use crate::repo::project::clamp_limit;

/// List row for the topology picker.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TopologySummary {
    pub id: String,
    pub project_id: ProjectId,
    pub name: String,
    pub description: String,
    pub schema_version: u32,
    pub revision: u32,
    pub service_count: u32,
    pub created_at: TimestampUtc,
    pub updated_at: TimestampUtc,
}

impl Database {
    /// Inserts a new topology. Use [`Database::update_topology`] for edits.
    pub fn create_topology(&mut self, record: &TopologyRecord) -> StorageResult<()> {
        let tx = self.conn_mut().transaction()?;
        insert_topology_row(&tx, record)?;
        tx.commit()?;
        Ok(())
    }

    /// Updates a topology only if the caller edited the current revision.
    pub fn update_topology(
        &mut self,
        record: &TopologyRecord,
        expected_revision: u32,
    ) -> StorageResult<()> {
        validate_record(record)?;
        if record.revision != expected_revision.saturating_add(1) {
            return Err(StorageError::Conflict(
                "topology revision must increase by exactly one".into(),
            ));
        }
        let changed = self.conn().execute(
            "UPDATE topologies
             SET name = ?2, description = ?3, schema_version = ?4, revision = ?5,
                 document_json = ?6, document_hash = ?7, service_count = ?8, updated_at = ?9
             WHERE id = ?1 AND project_id = ?10 AND revision = ?11",
            params![
                record.id,
                record.topology.name.trim(),
                record.topology.description,
                record.schema_version as i64,
                record.revision as i64,
                record.canonical_json,
                record.document_hash,
                record.service_count() as i64,
                record.updated_at.as_millis(),
                record.project_id.to_string(),
                expected_revision as i64,
            ],
        )?;
        if changed == 0 {
            return Err(StorageError::Conflict(
                "topology changed since it was loaded".into(),
            ));
        }
        Ok(())
    }

    /// Inserts or bumps the revision in one call. Intended for authoring flows.
    pub fn save_topology(&mut self, record: &mut TopologyRecord) -> StorageResult<()> {
        let existing: Option<(u32, String)> = self
            .conn()
            .query_row(
                "SELECT revision, project_id FROM topologies WHERE id = ?1",
                [record.id.as_str()],
                |row| Ok((row.get(0)?, row.get(1)?)),
            )
            .optional()?;
        match existing {
            None => {
                self.create_topology(record)?;
                Ok(())
            }
            Some((revision, project_text)) => {
                let project_id: ProjectId = codec::parse_id(&project_text, "project id")?;
                if project_id != record.project_id {
                    return Err(StorageError::Conflict(
                        "topology belongs to a different project".into(),
                    ));
                }
                record.revision = revision.saturating_add(1);
                self.update_topology(record, revision)
            }
        }
    }

    pub fn load_topology(&self, topology_id: &str) -> StorageResult<Option<TopologyRecord>> {
        let record = self
            .conn()
            .query_row(
                "SELECT id, project_id, name, description, schema_version, revision,
                        document_json, document_hash, service_count, created_at, updated_at
                 FROM topologies WHERE id = ?1",
                [topology_id],
                map_topology,
            )
            .optional()?;
        record.transpose()
    }

    pub fn list_topologies(
        &self,
        project_id: ProjectId,
        limit: u32,
    ) -> StorageResult<Vec<TopologySummary>> {
        let mut statement = self.conn().prepare(
            "SELECT id, project_id, name, description, schema_version, revision,
                    service_count, created_at, updated_at
             FROM topologies WHERE project_id = ?1
             ORDER BY created_at ASC, id ASC LIMIT ?2",
        )?;
        let rows =
            statement.query_map(params![project_id.to_string(), clamp_limit(limit)], |row| {
                Ok(TopologySummary {
                    id: row.get(0)?,
                    project_id: codec::parse_id(&row.get::<_, String>(1)?, "project id")?,
                    name: row.get(2)?,
                    description: row.get(3)?,
                    schema_version: codec::positive(row.get(4)?, "schema version")?,
                    revision: codec::positive(row.get(5)?, "revision")?,
                    service_count: codec::positive_or_zero(row.get(6)?, "service count")?,
                    created_at: TimestampUtc::from_millis(row.get(7)?),
                    updated_at: TimestampUtc::from_millis(row.get(8)?),
                })
            })?;
        let mut topologies = Vec::new();
        for row in rows {
            topologies.push(row?);
        }
        Ok(topologies)
    }

    /// Deletes a topology. Referenced topologies will be protected when scenario
    /// v2 references are added; until then this is a direct delete.
    pub fn delete_topology(&mut self, topology_id: &str) -> StorageResult<()> {
        match self
            .conn()
            .execute("DELETE FROM topologies WHERE id = ?1", [topology_id])
        {
            Ok(0) => Err(StorageError::NotFound("topology")),
            Ok(_) => Ok(()),
            Err(rusqlite::Error::SqliteFailure(failure, _))
                if failure.code == rusqlite::ErrorCode::ConstraintViolation =>
            {
                Err(StorageError::Conflict(
                    "the topology is referenced by run history and cannot be deleted".into(),
                ))
            }
            Err(error) => Err(StorageError::Sqlite(error)),
        }
    }
}

pub(crate) fn insert_topology_row(
    conn: &rusqlite::Connection,
    record: &TopologyRecord,
) -> StorageResult<()> {
    validate_record(record)?;
    conn.execute(
        "INSERT INTO topologies(id, project_id, name, description, schema_version, revision,
                                document_json, document_hash, service_count, created_at, updated_at)
         VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11)",
        params![
            record.id,
            record.project_id.to_string(),
            record.topology.name.trim(),
            record.topology.description,
            record.schema_version as i64,
            record.revision as i64,
            record.canonical_json,
            record.document_hash,
            record.service_count() as i64,
            record.created_at.as_millis(),
            record.updated_at.as_millis(),
        ],
    )?;
    Ok(())
}

fn validate_record(record: &TopologyRecord) -> StorageResult<()> {
    let report = record.validate();
    if let Some(error) = report.to_error() {
        return Err(StorageError::Validation(error.to_string()));
    }
    Ok(())
}

fn map_topology(row: &Row<'_>) -> rusqlite::Result<StorageResult<TopologyRecord>> {
    let id: String = row.get(0)?;
    let project_text: String = row.get(1)?;
    let name: String = row.get(2)?;
    let description: String = row.get(3)?;
    let schema_version: i64 = row.get(4)?;
    let revision: i64 = row.get(5)?;
    let document_json: String = row.get(6)?;
    let document_hash: String = row.get(7)?;
    let service_count: i64 = row.get(8)?;
    let created_at: i64 = row.get(9)?;
    let updated_at: i64 = row.get(10)?;

    Ok((|| {
        let topology = Topology::from_json(&document_json)
            .map_err(|error| StorageError::Corrupt(format!("invalid topology JSON: {error}")))?;
        let schema_version = codec::positive(schema_version, "schema version")?;
        let revision = codec::positive(revision, "revision")?;
        let service_count = codec::positive_or_zero(service_count, "service count")?;
        if topology.schema_version != schema_version {
            return Err(StorageError::Corrupt(
                "topology schema version disagrees with its stored row".into(),
            ));
        }
        if topology.id != id {
            return Err(StorageError::Corrupt(
                "topology id disagrees with its stored row".into(),
            ));
        }
        if topology.name != name || topology.description != description {
            return Err(StorageError::Corrupt(
                "topology name or description disagrees with its stored row".into(),
            ));
        }
        if topology.services.len() as u32 != service_count {
            return Err(StorageError::Corrupt(
                "topology service count disagrees with its document".into(),
            ));
        }
        if topology.canonical_json() != document_json {
            return Err(StorageError::Corrupt(
                "stored topology JSON is not canonical".into(),
            ));
        }
        if topology.semantic_hash() != document_hash {
            return Err(StorageError::Corrupt(
                "stored topology hash does not match its document".into(),
            ));
        }
        Ok(TopologyRecord {
            id,
            project_id: codec::parse_id(&project_text, "project id")?,
            revision,
            schema_version,
            topology,
            canonical_json: document_json,
            document_hash,
            created_at: TimestampUtc::from_millis(created_at),
            updated_at: TimestampUtc::from_millis(updated_at),
        })
    })())
}
