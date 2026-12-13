//! Finalised topology runs and their append-only evidence.

use koncet_domain::{ProjectId, RunId, TimestampUtc};
use rusqlite::{params, OptionalExtension, Row};
use serde_json::Value;

use crate::codec;
use crate::db::Database;
use crate::error::{StorageError, StorageResult};
use crate::repo::project::clamp_limit;

/// List row for topology history.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TopologyRunSummary {
    pub id: RunId,
    pub project_id: ProjectId,
    pub topology_id: String,
    pub topology_name: String,
    pub status: String,
    pub result: String,
    pub started_at: TimestampUtc,
    pub ended_at: TimestampUtc,
    pub clock_ms: i64,
    pub counters_json: String,
    pub scenario_name: Option<String>,
    pub verdict: Option<String>,
}

/// One finalised topology run.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TopologyRunRecord {
    pub id: RunId,
    pub project_id: ProjectId,
    pub topology_id: String,
    pub topology_name: String,
    pub topology_hash: String,
    pub seed: String,
    pub config_json: String,
    pub status: String,
    pub result: String,
    pub started_at: TimestampUtc,
    pub ended_at: TimestampUtc,
    pub clock_ms: i64,
    pub counters_json: String,
    pub snapshot_json: String,
    pub scenario_key: Option<String>,
    pub scenario_name: Option<String>,
    pub scenario_hash: Option<String>,
    pub objectives_json: Option<String>,
    pub verdict: Option<String>,
}

/// One append-only evidence item.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TopologyEvidenceRecord {
    pub kind: String,
    pub seq: u64,
    pub at_ms: i64,
    pub payload_json: String,
}

impl Database {
    pub fn save_topology_run(
        &mut self,
        record: &TopologyRunRecord,
        evidence: &[TopologyEvidenceRecord],
    ) -> StorageResult<()> {
        validate_record(record)?;
        for item in evidence {
            validate_evidence(item)?;
        }

        let tx = self.conn_mut().transaction()?;
        tx.execute(
            "INSERT INTO topology_runs(
                id, project_id, topology_id, topology_name, topology_hash, seed,
                config_json, status, result, started_at, ended_at, clock_ms,
                counters_json, snapshot_json, scenario_key, scenario_name,
                scenario_hash, objectives_json, verdict)
             VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12, ?13, ?14,
                     ?15, ?16, ?17, ?18, ?19)",
            params![
                record.id.to_string(),
                record.project_id.to_string(),
                record.topology_id,
                record.topology_name,
                record.topology_hash,
                record.seed,
                record.config_json,
                record.status,
                record.result,
                record.started_at.as_millis(),
                record.ended_at.as_millis(),
                record.clock_ms,
                record.counters_json,
                record.snapshot_json,
                record.scenario_key,
                record.scenario_name,
                record.scenario_hash,
                record.objectives_json,
                record.verdict,
            ],
        )?;

        for item in evidence {
            tx.execute(
                "INSERT INTO topology_evidence(run_id, kind, seq, at_ms, payload_json)
                 VALUES (?1, ?2, ?3, ?4, ?5)",
                params![
                    record.id.to_string(),
                    item.kind,
                    item.seq as i64,
                    item.at_ms,
                    item.payload_json,
                ],
            )?;
        }
        tx.commit()?;
        Ok(())
    }

    pub fn load_topology_run(&self, run_id: RunId) -> StorageResult<Option<TopologyRunRecord>> {
        self.conn()
            .query_row(
                "SELECT id, project_id, topology_id, topology_name, topology_hash, seed,
                        config_json, status, result, started_at, ended_at, clock_ms,
                        counters_json, snapshot_json, scenario_key, scenario_name,
                        scenario_hash, objectives_json, verdict
                 FROM topology_runs WHERE id = ?1",
                [run_id.to_string()],
                map_record,
            )
            .optional()?
            .transpose()
    }

    pub fn list_topology_runs(
        &self,
        project_id: Option<ProjectId>,
        limit: u32,
    ) -> StorageResult<Vec<TopologyRunSummary>> {
        let project = project_id.map(|id| id.to_string());
        let mut statement = self.conn().prepare(
            "SELECT id, project_id, topology_id, topology_name, status, result,
                    started_at, ended_at, clock_ms, counters_json,
                    scenario_name, verdict
             FROM topology_runs
             WHERE (?1 IS NULL OR project_id = ?1)
             ORDER BY started_at DESC, id DESC
             LIMIT ?2",
        )?;
        let rows = statement.query_map(params![project, clamp_limit(limit)], map_summary)?;
        let mut runs = Vec::new();
        for row in rows {
            runs.push(row?);
        }
        Ok(runs)
    }

    pub fn load_topology_evidence(
        &self,
        run_id: RunId,
        kind: Option<&str>,
        after_seq: u64,
        limit: u32,
    ) -> StorageResult<Vec<TopologyEvidenceRecord>> {
        let mut statement = self.conn().prepare(
            "SELECT kind, seq, at_ms, payload_json
             FROM topology_evidence
             WHERE run_id = ?1 AND (?2 IS NULL OR kind = ?2) AND seq > ?3
             ORDER BY kind ASC, seq ASC
             LIMIT ?4",
        )?;
        let rows = statement.query_map(
            params![
                run_id.to_string(),
                kind,
                after_seq as i64,
                clamp_limit(limit)
            ],
            |row| {
                Ok(TopologyEvidenceRecord {
                    kind: row.get(0)?,
                    seq: codec::positive(row.get(1)?, "evidence seq")? as u64,
                    at_ms: row.get(2)?,
                    payload_json: row.get(3)?,
                })
            },
        )?;
        let mut evidence = Vec::new();
        for row in rows {
            evidence.push(row?);
        }
        Ok(evidence)
    }

    pub fn delete_topology_run(&mut self, run_id: RunId) -> StorageResult<()> {
        match self.conn().execute(
            "DELETE FROM topology_runs WHERE id = ?1",
            [run_id.to_string()],
        ) {
            Ok(0) => Err(StorageError::NotFound("topology run")),
            Ok(_) => Ok(()),
            Err(error) => Err(StorageError::Sqlite(error)),
        }
    }
}

fn validate_record(record: &TopologyRunRecord) -> StorageResult<()> {
    if !matches!(record.status.as_str(), "completed" | "failed" | "cancelled") {
        return Err(StorageError::Validation(
            "topology run status must be finalised".into(),
        ));
    }
    if !matches!(
        record.result.as_str(),
        "healthy" | "degraded" | "failed" | "unknown"
    ) {
        return Err(StorageError::Validation(
            "topology run result is not supported".into(),
        ));
    }
    if record.ended_at < record.started_at {
        return Err(StorageError::Validation(
            "topology run end precedes its start".into(),
        ));
    }
    if record.clock_ms < 0 {
        return Err(StorageError::Validation(
            "topology run clock must be non-negative".into(),
        ));
    }
    for (label, json) in [
        ("config", &record.config_json),
        ("counters", &record.counters_json),
        ("snapshot", &record.snapshot_json),
    ] {
        serde_json::from_str::<Value>(json).map_err(|_| {
            StorageError::Validation(format!("topology run {label} is not valid JSON"))
        })?;
    }
    if let Some(objectives) = &record.objectives_json {
        serde_json::from_str::<Value>(objectives).map_err(|_| {
            StorageError::Validation("topology run objectives are not valid JSON".into())
        })?;
    }
    if let Some(verdict) = &record.verdict {
        if !matches!(verdict.as_str(), "passed" | "failed" | "incomplete") {
            return Err(StorageError::Validation(
                "topology run verdict is not supported".into(),
            ));
        }
    }
    Ok(())
}

fn validate_evidence(item: &TopologyEvidenceRecord) -> StorageResult<()> {
    if !matches!(item.kind.as_str(), "event" | "log" | "metric" | "request") {
        return Err(StorageError::Validation(
            "topology evidence kind is not supported".into(),
        ));
    }
    if item.seq == 0 {
        return Err(StorageError::Validation(
            "topology evidence seq must be greater than zero".into(),
        ));
    }
    if item.at_ms < 0 {
        return Err(StorageError::Validation(
            "topology evidence time must be non-negative".into(),
        ));
    }
    serde_json::from_str::<Value>(&item.payload_json).map_err(|_| {
        StorageError::Validation("topology evidence payload is not valid JSON".into())
    })?;
    Ok(())
}

fn map_summary(row: &Row<'_>) -> rusqlite::Result<TopologyRunSummary> {
    Ok(TopologyRunSummary {
        id: codec::parse_id(&row.get::<_, String>(0)?, "run id")?,
        project_id: codec::parse_id(&row.get::<_, String>(1)?, "project id")?,
        topology_id: row.get(2)?,
        topology_name: row.get(3)?,
        status: row.get(4)?,
        result: row.get(5)?,
        started_at: TimestampUtc::from_millis(row.get(6)?),
        ended_at: TimestampUtc::from_millis(row.get(7)?),
        clock_ms: row.get(8)?,
        counters_json: row.get(9)?,
        scenario_name: row.get(10)?,
        verdict: row.get(11)?,
    })
}

fn map_record(row: &Row<'_>) -> rusqlite::Result<StorageResult<TopologyRunRecord>> {
    Ok((|| {
        Ok(TopologyRunRecord {
            id: codec::parse_id(&row.get::<_, String>(0)?, "run id")?,
            project_id: codec::parse_id(&row.get::<_, String>(1)?, "project id")?,
            topology_id: row.get(2)?,
            topology_name: row.get(3)?,
            topology_hash: row.get(4)?,
            seed: row.get(5)?,
            config_json: row.get(6)?,
            status: row.get(7)?,
            result: row.get(8)?,
            started_at: TimestampUtc::from_millis(row.get(9)?),
            ended_at: TimestampUtc::from_millis(row.get(10)?),
            clock_ms: row.get(11)?,
            counters_json: row.get(12)?,
            snapshot_json: row.get(13)?,
            scenario_key: row.get(14)?,
            scenario_name: row.get(15)?,
            scenario_hash: row.get(16)?,
            objectives_json: row.get(17)?,
            verdict: row.get(18)?,
        })
    })())
}
