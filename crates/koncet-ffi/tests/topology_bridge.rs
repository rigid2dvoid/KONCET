//! Bridge round trip for topology storage and authoring commands.

use std::fs;

use koncet_ffi::api::*;
use koncet_ffi::dto::ProjectTemplateDto;

fn fixture() -> String {
    include_str!("../../koncet-domain/tests/fixtures/topology_minimal.json").to_string()
}

#[test]
fn topology_bridge_flow() {
    let root = std::env::temp_dir().join(format!("koncet-ffi-topology-{}", std::process::id()));
    let _ = fs::remove_dir_all(&root);
    fs::create_dir_all(&root).unwrap();

    let info = init_app_at(root.to_string_lossy().to_string(), false).unwrap();
    assert_eq!(info.schema_version, 4);

    let project = create_project(
        "Bridge topology".into(),
        "fixture".into(),
        ProjectTemplateDto::StaticWeb,
    )
    .unwrap();

    let created = create_topology(project.id.clone(), fixture()).unwrap();
    assert_eq!(created.id, "top_fixture");
    assert_eq!(created.revision, 1);
    assert_eq!(created.service_count, 1);
    assert!(!created.canonical_json.is_empty());
    assert_eq!(created.document_hash, created.document_hash.to_lowercase());

    let summaries = list_topologies(project.id.clone()).unwrap();
    assert_eq!(summaries.len(), 1);
    assert_eq!(summaries[0].name, "Fixture topology");

    let loaded = get_topology(created.id.clone()).unwrap();
    assert_eq!(loaded.revision, 1);
    assert_eq!(loaded.project_id, project.id);

    let mut value: serde_json::Value = serde_json::from_str(&loaded.topology_json).unwrap();
    value["name"] = serde_json::json!("Bridge edited");
    let edited = serde_json::to_string(&value).unwrap();
    let updated = update_topology(created.id.clone(), 1, edited.clone()).unwrap();
    assert_eq!(updated.revision, 2);
    assert_eq!(updated.name, "Bridge edited");

    let report = validate_topology(edited.clone()).unwrap();
    assert!(report.valid, "{report:?}");
    assert!(report.issues.is_empty());

    let canonical = canonical_topology_json(edited).unwrap();
    assert!(canonical.ends_with('\n'));
    assert!(canonical.contains("\"name\": \"Bridge edited\""));

    delete_topology(created.id.clone()).unwrap();
    assert!(get_topology(created.id).is_err());
}
