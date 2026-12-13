import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:koncet/src/topology/editor.dart';
import 'package:koncet/src/topology/models.dart';
import 'package:koncet/src/topology/starter.dart';

Map<String, dynamic> _root(TopologyEditor editor) =>
    jsonDecode(editor.toJson()) as Map<String, dynamic>;

void main() {
  test('adding entities preserves untouched fields', () {
    final editor = TopologyEditor.fromJson(starterTopologyJson());
    final serviceId = editor.addService(zoneId: 'zone_public', name: 'worker');
    editor.addNode(zoneId: 'zone_public', name: 'app-2');
    editor.addComponent(type: 'queue', zoneId: 'zone_public', name: 'jobs');
    editor.addEdge(from: serviceId, to: 'cmp_db');

    final root = _root(editor);
    final certificates = root['certificates'] as List;
    expect(certificates, hasLength(1));
    expect((certificates.first as Map)['id'], 'cert_starter');

    final lb = (root['components'] as List)
        .cast<Map<String, dynamic>>()
        .firstWhere((component) => component['type'] == 'load_balancer');
    expect((lb['config'] as Map)['listeners'], hasLength(1));

    final document = TopologyDocument.parse(editor.toJson());
    expect(document.services, hasLength(2));
    expect(document.nodes, hasLength(2));
    expect(document.components, hasLength(4));
    expect(document.edges, hasLength(4));
  });

  test('layout moves are stored without touching semantics', () {
    final editor = TopologyEditor.fromJson(starterTopologyJson());
    final before = editor.document.services.first;

    editor.moveItem('svc_api', const Offset(320, 240));
    editor.moveZone('zone_public', const Rect.fromLTWH(80, 60, 520, 600));

    final document = editor.document;
    final after = document.services.first;
    expect(after.id, before.id);
    expect(after.name, before.name);
    expect(after.replicas, before.replicas);
    expect(document.itemLayouts['svc_api'], const Offset(320, 240));
    expect(document.zoneLayouts['zone_public']?.width, 520);
  });

  test('request edges inherit the target port and duplicates are rejected', () {
    final editor = TopologyEditor.fromJson(starterTopologyJson());
    final serviceId = editor.addService(
      zoneId: 'zone_public',
      name: 'reporting',
      port: 9090,
    );
    final edgeId = editor.addEdge(
      from: 'cmp_lb',
      to: serviceId,
      kind: 'request',
    );

    final edge = _root(editor)['edges'].cast<Map<String, dynamic>>().firstWhere(
      (item) => item['id'] == edgeId,
    );
    expect(edge['port'], 9090);

    expect(
      () => editor.addEdge(from: 'cmp_lb', to: serviceId, kind: 'request'),
      throwsFormatException,
    );
    expect(
      () => editor.addEdge(from: serviceId, to: serviceId),
      throwsFormatException,
    );
  });

  test('removing a service cleans up edges and load-balancer routes', () {
    final editor = TopologyEditor.fromJson(starterTopologyJson());
    final lb = editor.components.firstWhere(
      (component) => component.type == 'load_balancer',
    );
    final routesBefore =
        (editor.rawEntity(lb.id)!['config'] as Map)['routes'] as List;
    expect(routesBefore, hasLength(1));

    editor.removeEntity('svc_api');

    final root = _root(editor);
    expect(
      (root['edges'] as List).where(
        (edge) => (edge as Map)['from'] == 'svc_api' || edge['to'] == 'svc_api',
      ),
      isEmpty,
    );
    final routesAfter =
        (editor.rawEntity(lb.id)!['config'] as Map)['routes'] as List;
    expect(routesAfter, isEmpty);
    expect(editor.document.itemLayouts.containsKey('svc_api'), isFalse);
  });

  test('zones with entities cannot be removed', () {
    final editor = TopologyEditor.fromJson(starterTopologyJson());
    expect(() => editor.removeEntity('zone_public'), throwsFormatException);

    editor.removeEntity('svc_api');
    editor.removeEntity('cmp_lb');
    editor.removeEntity('cmp_cache');
    editor.removeEntity('cmp_db');
    editor.removeEntity('node_app');
    editor.removeEntity('zone_public');

    final document = editor.document;
    expect(document.zones, isEmpty);
    expect(document.nodes, isEmpty);
    expect(document.services, isEmpty);
    expect(document.components, isEmpty);
  });

  test('dirty state follows edits and markSaved', () {
    final editor = TopologyEditor.fromJson(starterTopologyJson());
    expect(editor.isDirty, isFalse);

    editor.addService(zoneId: 'zone_public');
    expect(editor.isDirty, isTrue);

    editor.markSaved();
    expect(editor.isDirty, isFalse);

    editor.moveItem('svc_api', const Offset(10, 10));
    expect(editor.isDirty, isTrue);
  });

  test('load balancer routes to the first service', () {
    final editor = TopologyEditor.fromJson(starterTopologyJson());
    final id = editor.addComponent(
      type: 'load_balancer',
      zoneId: 'zone_public',
    );
    final config = editor.rawEntity(id)!['config'] as Map;
    final routes = config['routes'] as List;
    expect(routes, hasLength(1));
    expect((routes.first as Map)['upstream_ref'], 'svc_api');
  });

  test('unsupported component types are rejected', () {
    final editor = TopologyEditor.fromJson(starterTopologyJson());
    expect(
      () => editor.addComponent(type: 'blockchain', zoneId: 'zone_public'),
      throwsFormatException,
    );
  });

  test('blank editor starts with a usable zone and node', () {
    final editor = TopologyEditor.blank();
    final document = editor.document;
    expect(document.zones, hasLength(1));
    expect(document.nodes, hasLength(1));
    expect(document.services, isEmpty);
    expect(editor.isDirty, isFalse);

    final serviceId = editor.addService(zoneId: 'zone_public');
    expect(editor.document.service(serviceId), isNotNull);
  });
}
