//! Topology authoring, validation, revision handling, and persistence.

use koncet_domain::topology::{Topology, TopologyRecord};
use koncet_domain::{ProjectId, ValidationReport};
use koncet_storage::{TopologySummary, MAX_LIST_LIMIT};

use crate::app::App;
use crate::error::{AppError, AppResult};
use crate::projects::copy_name;

impl App {
    pub fn list_topologies(&self, project_id: ProjectId) -> AppResult<Vec<TopologySummary>> {
        Ok(self.database.list_topologies(project_id, MAX_LIST_LIMIT)?)
    }

    pub fn get_topology(&self, topology_id: &str) -> AppResult<TopologyRecord> {
        self.database
            .load_topology(topology_id)?
            .ok_or_else(|| AppError::not_found("topology"))
    }

    /// Parses a topology document without saving it.
    pub fn parse_topology_json(&self, json: &str) -> AppResult<Topology> {
        Ok(Topology::from_json(json)?)
    }

    /// Validates a topology document and returns all findings.
    pub fn validate_topology(&self, topology: &Topology) -> ValidationReport {
        topology.validate()
    }

    /// Rebuilds the canonical JSON after an external mapper produced a topology.
    pub fn canonical_topology_json(&self, topology: &Topology) -> String {
        topology.canonical_json()
    }

    /// Creates the project's topology. The prd allows one topology per project.
    pub fn create_topology(
        &mut self,
        project_id: ProjectId,
        mut topology: Topology,
    ) -> AppResult<TopologyRecord> {
        let project = self.get_project(project_id)?;
        project.project.ensure_editable()?;
        if !self.list_topologies(project_id)?.is_empty() {
            return Err(AppError::conflict(
                "topology_exists",
                "this project already has a topology",
            ));
        }

        topology.id = self.unique_topology_id(project_id, topology.id)?;
        topology.name = self.unique_topology_name(project_id, topology.name.trim().to_string())?;
        let report = topology.validate();
        if !report.is_valid() {
            return Err(AppError::Validation(report));
        }
        let now = self.clock.now();
        let record = TopologyRecord::new(project_id, topology, now)?;
        self.database.create_topology(&record)?;
        tracing::info!(topology = %record.id, project = %project_id, "created topology");
        Ok(record)
    }

    /// Saves an edit using optimistic concurrency.
    pub fn update_topology(
        &mut self,
        topology_id: &str,
        expected_revision: u32,
        mut topology: Topology,
    ) -> AppResult<TopologyRecord> {
        let mut record = self.get_topology(topology_id)?;
        let project = self.get_project(record.project_id)?;
        project.project.ensure_editable()?;
        if topology.id != record.id {
            return Err(AppError::conflict(
                "topology_id_mismatch",
                "the topology id cannot be changed",
            ));
        }
        topology.name = topology.name.trim().to_string();
        let report = topology.validate();
        if !report.is_valid() {
            return Err(AppError::Validation(report));
        }
        let now = self.clock.now();
        record.revision = expected_revision
            .checked_add(1)
            .ok_or_else(|| AppError::conflict("revision_overflow", "topology revision overflow"))?;
        record.refresh(topology, now)?;
        self.database.update_topology(&record, expected_revision)?;
        Ok(record)
    }

    /// Deletes the project's topology after an explicit confirmation in the UI.
    pub fn delete_topology(&mut self, topology_id: &str) -> AppResult<()> {
        let record = self.get_topology(topology_id)?;
        let project = self.get_project(record.project_id)?;
        project.project.ensure_editable()?;
        self.database.delete_topology(topology_id)?;
        Ok(())
    }

    fn unique_topology_id(&self, project_id: ProjectId, desired: String) -> AppResult<String> {
        let desired = desired.trim();
        if !desired.is_empty() {
            return Ok(desired.to_string());
        }
        let base = format!("top_{}", project_id.short());
        if self.database.load_topology(&base)?.is_none() {
            return Ok(base);
        }
        for counter in 2..=999u32 {
            let candidate = format!("top_{}_{counter}", project_id.short());
            if self.database.load_topology(&candidate)?.is_none() {
                return Ok(candidate);
            }
        }
        Err(AppError::conflict(
            "topology_id_taken",
            "too many generated topology ids",
        ))
    }

    fn unique_topology_name(&self, project_id: ProjectId, desired: String) -> AppResult<String> {
        let existing: Vec<String> = self
            .database
            .list_topologies(project_id, MAX_LIST_LIMIT)?
            .into_iter()
            .map(|summary| summary.name.trim().to_string())
            .collect();
        let desired = truncate_name(&desired, 80);
        if !existing.iter().any(|name| name == &desired) {
            return Ok(desired);
        }
        for counter in 2..=999u32 {
            let candidate = copy_name(&desired, &format!(" {counter}"));
            if !existing.iter().any(|name| name == &candidate) {
                return Ok(candidate);
            }
        }
        Err(AppError::conflict(
            "topology_name_taken",
            "too many topologies use this name",
        ))
    }
}

fn truncate_name(name: &str, max: usize) -> String {
    let trimmed = name.trim();
    let truncated: String = trimmed.chars().take(max).collect();
    if truncated.is_empty() {
        "Untitled topology".to_string()
    } else {
        truncated
    }
}
