//! Deterministic topology placement for L1.
//!
//! Replicas are spread round-robin over the selected zone's nodes, ordered by
//! zone, failure domain, and node id. A service may pin a specific node.

use std::collections::BTreeMap;

use koncet_domain::topology::{Node, Topology};
use koncet_domain::DomainError;

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct InstancePlacement {
    pub instance_id: String,
    pub service_id: String,
    pub node_id: String,
    pub zone_id: String,
}

pub(crate) fn place(topology: &Topology) -> Result<Vec<InstancePlacement>, DomainError> {
    let nodes: BTreeMap<&str, &Node> = topology
        .nodes
        .iter()
        .map(|node| (node.id.as_str(), node))
        .collect();

    let mut placements = Vec::new();

    for (service_index, service) in topology.services.iter().enumerate() {
        let mut candidates: Vec<&Node> =
            if let Some(node_id) = service.placement.node_selector.node_id.as_deref() {
                vec![*nodes.get(node_id).ok_or_else(|| {
                    DomainError::validation(
                        "missing_reference",
                        format!("/services/{service_index}/placement/node_selector/node_id"),
                        format!("node `{node_id}` does not exist"),
                    )
                })?]
            } else {
                topology
                    .nodes
                    .iter()
                    .filter(|node| {
                        service
                            .placement
                            .zone_ids
                            .iter()
                            .any(|zone| zone == &node.zone_id)
                    })
                    .collect()
            };

        candidates.sort_by(|left, right| {
            (
                left.zone_id.as_str(),
                left.failure_domain.as_str(),
                left.id.as_str(),
            )
                .cmp(&(
                    right.zone_id.as_str(),
                    right.failure_domain.as_str(),
                    right.id.as_str(),
                ))
        });

        if candidates.is_empty() {
            return Err(DomainError::validation(
                "no_placement_node",
                format!("/services/{service_index}/placement"),
                "no node matches the service placement",
            ));
        }

        for replica in 0..service.replicas {
            let node = candidates[replica as usize % candidates.len()];
            placements.push(InstancePlacement {
                instance_id: format!("inst_{}_{:02}", service.id, replica),
                service_id: service.id.clone(),
                node_id: node.id.clone(),
                zone_id: node.zone_id.clone(),
            });
        }
    }

    Ok(placements)
}

#[cfg(test)]
mod tests {
    use super::*;
    use koncet_domain::topology::Topology;

    fn fixture() -> Topology {
        Topology::from_json(include_str!(
            "../../../koncet-domain/tests/fixtures/topology_minimal.json"
        ))
        .unwrap()
    }

    #[test]
    fn places_every_replica() {
        let topology = fixture();
        let placements = place(&topology).unwrap();
        assert_eq!(placements.len(), 1);
        assert_eq!(placements[0].service_id, "svc_api");
        assert_eq!(placements[0].node_id, "node_app");
        assert_eq!(placements[0].zone_id, "zone_public");
    }
}
