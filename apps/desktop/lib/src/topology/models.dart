import 'dart:convert';

import 'package:material_ui/material_ui.dart';

/// Minimal read model for the topology canvas.
class TopologyDocument {
  const TopologyDocument({
    required this.id,
    required this.name,
    required this.description,
    required this.zones,
    required this.nodes,
    required this.services,
    required this.components,
    required this.certificates,
    required this.edges,
    required this.zoneLayouts,
    required this.itemLayouts,
  });

  final String id;
  final String name;
  final String description;
  final List<TopologyZone> zones;
  final List<TopologyNode> nodes;
  final List<TopologyService> services;
  final List<TopologyComponent> components;
  final List<TopologyCertificate> certificates;
  final List<TopologyEdge> edges;
  final Map<String, Rect> zoneLayouts;
  final Map<String, Offset> itemLayouts;

  static TopologyDocument parse(String json) {
    final root = jsonDecode(json) as Map<String, dynamic>;
    return TopologyDocument(
      id: root['id'] as String? ?? '',
      name: root['name'] as String? ?? 'Topology',
      description: root['description'] as String? ?? '',
      zones: [
        for (final item in _list(root['zones']))
          TopologyZone.fromJson(item as Map<String, dynamic>),
      ],
      nodes: [
        for (final item in _list(root['nodes']))
          TopologyNode.fromJson(item as Map<String, dynamic>),
      ],
      services: [
        for (final item in _list(root['services']))
          TopologyService.fromJson(item as Map<String, dynamic>),
      ],
      components: [
        for (final item in _list(root['components']))
          TopologyComponent.fromJson(item as Map<String, dynamic>),
      ],
      certificates: [
        for (final item in _list(root['certificates']))
          TopologyCertificate.fromJson(item as Map<String, dynamic>),
      ],
      edges: [
        for (final item in _list(root['edges']))
          TopologyEdge.fromJson(item as Map<String, dynamic>),
      ],
      zoneLayouts: _zoneLayouts(root['layout']),
      itemLayouts: _itemLayouts(root['layout']),
    );
  }

  TopologyZone? zone(String id) =>
      zones.where((zone) => zone.id == id).firstOrNull;

  TopologyNode? node(String id) =>
      nodes.where((node) => node.id == id).firstOrNull;

  TopologyService? service(String id) =>
      services.where((service) => service.id == id).firstOrNull;

  TopologyComponent? component(String id) =>
      components.where((component) => component.id == id).firstOrNull;

  String? zoneOf(String entityId) {
    final node = this.node(entityId);
    if (node != null) return node.zoneId;
    final service = this.service(entityId);
    if (service != null) return service.zoneId;
    final component = this.component(entityId);
    if (component != null) return component.zoneId;
    return null;
  }

  String? displayName(String entityId) {
    final node = this.node(entityId);
    if (node != null) return node.name;
    final service = this.service(entityId);
    if (service != null) return service.name;
    final component = this.component(entityId);
    if (component != null) return component.name;
    return null;
  }
}

class TopologyZone {
  const TopologyZone({
    required this.id,
    required this.name,
    required this.kind,
    this.parentId,
  });

  final String id;
  final String name;
  final String kind;
  final String? parentId;

  factory TopologyZone.fromJson(Map<String, dynamic> json) => TopologyZone(
    id: json['id'] as String? ?? '',
    name: json['name'] as String? ?? 'Zone',
    kind: json['kind'] as String? ?? 'private',
    parentId: json['parent_id'] as String?,
  );
}

class TopologyNode {
  const TopologyNode({
    required this.id,
    required this.name,
    required this.zoneId,
    required this.failureDomain,
  });

  final String id;
  final String name;
  final String zoneId;
  final String failureDomain;

  factory TopologyNode.fromJson(Map<String, dynamic> json) => TopologyNode(
    id: json['id'] as String? ?? '',
    name: json['name'] as String? ?? 'Node',
    zoneId: json['zone_id'] as String? ?? '',
    failureDomain: json['failure_domain'] as String? ?? 'any',
  );
}

class TopologyService {
  const TopologyService({
    required this.id,
    required this.name,
    required this.runtime,
    required this.replicas,
    required this.zoneId,
    required this.ports,
    this.healthPath = '/health',
    this.rateLimitRps,
  });

  final String id;
  final String name;
  final String runtime;
  final int replicas;
  final String zoneId;
  final List<int> ports;
  final String healthPath;
  final int? rateLimitRps;

  factory TopologyService.fromJson(Map<String, dynamic> json) {
    final placement = json['placement'] as Map<String, dynamic>? ?? const {};
    final zoneIds = _list(placement['zone_ids']);
    final health = json['health'] as Map<String, dynamic>? ?? const {};
    return TopologyService(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'Service',
      runtime: json['runtime'] as String? ?? 'runtime',
      replicas: (json['replicas'] as num?)?.toInt() ?? 1,
      zoneId: zoneIds.isEmpty ? '' : zoneIds.first as String,
      ports: [
        for (final port in _list(json['ports']))
          (port as Map<String, dynamic>)['port'] as int? ?? 0,
      ],
      healthPath: health['path'] as String? ?? '/health',
      rateLimitRps: (json['rate_limit_rps'] as num?)?.toInt(),
    );
  }
}

class TopologyComponent {
  const TopologyComponent({
    required this.id,
    required this.type,
    required this.name,
    required this.zoneId,
    this.config = const {},
  });

  final String id;
  final String type;
  final String name;
  final String zoneId;
  final Map<String, dynamic> config;

  factory TopologyComponent.fromJson(Map<String, dynamic> json) {
    final placement = json['placement'] as Map<String, dynamic>? ?? const {};
    final config = json['config'];
    return TopologyComponent(
      id: json['id'] as String? ?? '',
      type: json['type'] as String? ?? 'component',
      name: json['name'] as String? ?? 'Component',
      zoneId: placement['zone_id'] as String? ?? '',
      config: config is Map<String, dynamic> ? config : const {},
    );
  }
}

class TopologyCertificate {
  const TopologyCertificate({
    required this.id,
    required this.commonName,
    required this.trusted,
    required this.expiresAtS,
  });

  final String id;
  final String commonName;
  final bool trusted;
  final int expiresAtS;

  factory TopologyCertificate.fromJson(Map<String, dynamic> json) =>
      TopologyCertificate(
        id: json['id'] as String? ?? '',
        commonName: json['common_name'] as String? ?? '',
        trusted: json['trusted'] as bool? ?? false,
        expiresAtS: (json['expires_at_s'] as num?)?.toInt() ?? 0,
      );
}

class TopologyEdge {
  const TopologyEdge({
    required this.id,
    required this.kind,
    required this.from,
    required this.to,
  });

  final String id;
  final String kind;
  final String from;
  final String to;

  factory TopologyEdge.fromJson(Map<String, dynamic> json) => TopologyEdge(
    id: json['id'] as String? ?? '',
    kind: json['kind'] as String? ?? 'dependency',
    from: json['from'] as String? ?? '',
    to: json['to'] as String? ?? '',
  );
}

List<dynamic> _list(Object? value) => value is List ? value : const [];

Map<String, Rect> _zoneLayouts(Object? layout) {
  if (layout is! Map<String, dynamic>) return const {};
  final zones = layout['zones'];
  if (zones is! Map<String, dynamic>) return const {};
  return {
    for (final entry in zones.entries)
      if (entry.value is Map<String, dynamic>)
        entry.key: Rect.fromLTWH(
          ((entry.value as Map<String, dynamic>)['x'] as num?)?.toDouble() ?? 0,
          ((entry.value as Map<String, dynamic>)['y'] as num?)?.toDouble() ?? 0,
          ((entry.value as Map<String, dynamic>)['w'] as num?)?.toDouble() ??
              360,
          ((entry.value as Map<String, dynamic>)['h'] as num?)?.toDouble() ??
              360,
        ),
  };
}

Map<String, Offset> _itemLayouts(Object? layout) {
  if (layout is! Map<String, dynamic>) return const {};
  final items = layout['items'];
  if (items is! Map<String, dynamic>) return const {};
  return {
    for (final entry in items.entries)
      if (entry.value is Map<String, dynamic>)
        entry.key: Offset(
          ((entry.value as Map<String, dynamic>)['x'] as num?)?.toDouble() ?? 0,
          ((entry.value as Map<String, dynamic>)['y'] as num?)?.toDouble() ?? 0,
        ),
  };
}
