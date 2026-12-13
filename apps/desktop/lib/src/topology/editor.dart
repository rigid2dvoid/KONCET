import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'models.dart';

/// The kinds of entity the editor can add.
enum TopologyEntityKind { zone, node, service, component }

/// Mutable editing facade over a topology v1 JSON document.
///
/// The document is kept as its original JSON map so fields the canvas does not
/// understand (certificates, metadata, component config) survive an edit. All
/// operations mutate that map in place and [toJson] serialises the result.
///
/// Layout is part of the document but excluded from the semantic hash, so
/// moving cards never changes the revision's meaning.
class TopologyEditor {
  TopologyEditor._(this._root, this._savedJson);

  factory TopologyEditor.fromJson(String json) {
    final root = jsonDecode(json);
    if (root is! Map<String, dynamic>) {
      throw const FormatException('topology JSON must be an object');
    }
    return TopologyEditor._(root, jsonEncode(root));
  }

  /// A blank document with one public zone and one node.
  factory TopologyEditor.blank({
    String? id,
    String name = 'Untitled topology',
  }) {
    final topologyId = id ?? 'top_${DateTime.now().microsecondsSinceEpoch}';
    final root = <String, dynamic>{
      'schema_version': 1,
      'id': topologyId,
      'name': name,
      'description': '',
      'zones': <dynamic>[
        {
          'id': 'zone_public',
          'name': 'Public',
          'kind': 'public',
          'parent_id': null,
          'network': {
            'default_ingress': 'deny',
            'rules': [
              {
                'action': 'allow',
                'protocol': 'tcp',
                'port': 8080,
                'source': 'internet',
              },
            ],
          },
        },
      ],
      'nodes': <dynamic>[
        {
          'id': 'node_app',
          'name': 'app-1',
          'zone_id': 'zone_public',
          'failure_domain': 'fd_a',
          'capacity': {'cpu': 8.0, 'memory_mb': 16384},
        },
      ],
      'services': <dynamic>[],
      'components': <dynamic>[],
      'certificates': <dynamic>[],
      'edges': <dynamic>[],
      'layout': {
        'zones': {
          'zone_public': {'x': 40.0, 'y': 40.0, 'w': 440.0, 'h': 520.0},
        },
        'items': <String, dynamic>{},
      },
    };
    return TopologyEditor._(root, jsonEncode(root));
  }

  final Map<String, dynamic> _root;
  String _savedJson;

  String get topologyId => _root['id'] as String? ?? '';
  String get name => _root['name'] as String? ?? '';
  String get description => _root['description'] as String? ?? '';

  bool get isDirty => toJson() != _savedJson;

  void markSaved() => _savedJson = toJson();

  String toJson() => jsonEncode(_root);

  TopologyDocument get document => TopologyDocument.parse(toJson());

  List<TopologyZone> get zones => document.zones;
  List<TopologyNode> get nodes => document.nodes;
  List<TopologyService> get services => document.services;
  List<TopologyComponent> get components => document.components;
  List<TopologyEdge> get edges => document.edges;

  /// The live JSON map for one entity, or `null` if the id is unknown.
  Map<String, dynamic>? rawEntity(String id) {
    for (final entry in _maps('zones')) {
      if (entry['id'] == id) return entry;
    }
    for (final entry in _maps('nodes')) {
      if (entry['id'] == id) return entry;
    }
    for (final entry in _maps('services')) {
      if (entry['id'] == id) return entry;
    }
    for (final entry in _maps('components')) {
      if (entry['id'] == id) return entry;
    }
    return null;
  }

  TopologyEntityKind? kindOf(String id) {
    if (_maps('zones').any((item) => item['id'] == id)) {
      return TopologyEntityKind.zone;
    }
    if (_maps('nodes').any((item) => item['id'] == id)) {
      return TopologyEntityKind.node;
    }
    if (_maps('services').any((item) => item['id'] == id)) {
      return TopologyEntityKind.service;
    }
    if (_maps('components').any((item) => item['id'] == id)) {
      return TopologyEntityKind.component;
    }
    return null;
  }

  // ---------------------------------------------------------------------
  // Document-level edits
  // ---------------------------------------------------------------------

  void rename(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('topology name must not be empty');
    }
    _root['name'] = trimmed;
  }

  void describe(String description) => _root['description'] = description;

  // ---------------------------------------------------------------------
  // Add entities
  // ---------------------------------------------------------------------

  String addZone({String? name, String kind = 'private', Rect? rect}) {
    final zoneId = _uniqueId('zone_', {
      for (final zone in _maps('zones'))
        if (zone['id'] is String) zone['id'] as String,
    });
    final zoneRect = rect ?? _nextZoneRect();
    _maps('zones').add({
      'id': zoneId,
      'name': name?.trim().isNotEmpty == true
          ? name!.trim()
          : 'Zone ${_maps('zones').length + 1}',
      'kind': kind,
      'parent_id': null,
      'network': {
        'default_ingress': 'deny',
        'rules': [
          {
            'action': 'allow',
            'protocol': 'tcp',
            'port': 8080,
            'source': 'internet',
          },
        ],
      },
    });
    _layoutZones()[zoneId] = {
      'x': zoneRect.left,
      'y': zoneRect.top,
      'w': zoneRect.width,
      'h': zoneRect.height,
    };
    return zoneId;
  }

  String addNode({
    required String zoneId,
    String? name,
    String failureDomain = 'fd_a',
  }) {
    _requireZone(zoneId);
    final nodeId = _uniqueId('node_', _knownIds());
    _maps('nodes').add({
      'id': nodeId,
      'name': name?.trim().isNotEmpty == true
          ? name!.trim()
          : 'node-${_maps('nodes').length + 1}',
      'zone_id': zoneId,
      'failure_domain': failureDomain,
      'capacity': {'cpu': 8.0, 'memory_mb': 16384},
    });
    return nodeId;
  }

  String addService({
    required String zoneId,
    String? name,
    String runtime = 'node-22',
    int replicas = 1,
    int port = 8080,
    String protocol = 'http',
  }) {
    _requireZone(zoneId);
    if (replicas < 1) {
      throw const FormatException('replicas must be at least 1');
    }
    if (port < 1 || port > 65535) {
      throw const FormatException('port must be between 1 and 65535');
    }
    final serviceId = _uniqueId('svc_', _knownIds());
    final serviceName = name?.trim().isNotEmpty == true
        ? name!.trim()
        : 'service-${_maps('services').length + 1}';
    _maps('services').add({
      'id': serviceId,
      'name': serviceName,
      'runtime': runtime,
      'replicas': replicas,
      'placement': {
        'zone_ids': [zoneId],
        'node_selector': {'failure_domain': 'any'},
      },
      'resources': {'cpu': 0.5, 'memory_mb': 512},
      'ports': [
        {'name': 'http', 'port': port, 'protocol': protocol},
      ],
      'health': {'path': '/health', 'interval_ms': 5000, 'timeout_ms': 1000},
      'restart_policy': 'on-failure',
    });
    _placeItem(serviceId, zoneId);
    return serviceId;
  }

  /// Adds a typed component. Some types need preceding entities:
  /// a load balancer needs a service to route to, a firewall needs its zone.
  String addComponent({
    required String type,
    required String zoneId,
    String? name,
  }) {
    _requireZone(zoneId);
    final componentId = _uniqueId('cmp_', _knownIds());
    final displayName = name?.trim().isNotEmpty == true
        ? name!.trim()
        : _defaultComponentName(type);
    final config = _componentConfig(type, zoneId);
    _maps('components').add({
      'type': type,
      'id': componentId,
      'name': displayName,
      'placement': {'zone_id': zoneId},
      'config': config,
    });
    _placeItem(componentId, zoneId);
    return componentId;
  }

  String addEdge({
    required String from,
    required String to,
    String kind = 'dependency',
  }) {
    if (!_knownIds().contains(from) || !_knownIds().contains(to)) {
      throw const FormatException('both edge endpoints must exist');
    }
    if (from == to) {
      throw const FormatException('an edge cannot point to itself');
    }
    if (kind != 'request' && kind != 'dependency') {
      throw const FormatException('edge kind must be request or dependency');
    }
    if (_maps('edges').any(
      (edge) =>
          edge['from'] == from && edge['to'] == to && edge['kind'] == kind,
    )) {
      throw const FormatException('this connection already exists');
    }
    final edgeId = _uniqueId('e_', _knownIds());
    final edge = <String, dynamic>{
      'id': edgeId,
      'kind': kind,
      'from': from,
      'to': to,
    };
    if (kind == 'request') {
      final target = _maps('services')
          .where((item) => item['id'] == to)
          .firstOrNull;
      if (target == null) {
        throw const FormatException('a request edge must point at a service');
      }
      final ports = target['ports'];
      if (ports is List && ports.length == 1) {
        final first = ports.first;
        if (first is Map && first['port'] is int) {
          edge['port'] = first['port'];
        }
      }
    }
    _maps('edges').add(edge);
    return edgeId;
  }

  // ---------------------------------------------------------------------
  // Edit entities
  // ---------------------------------------------------------------------

  /// Applies an arbitrary change to one entity. The callback receives the live
  /// JSON map, so callers can edit nested fields without losing the rest.
  void mutateEntity(String id, void Function(Map<String, dynamic> json) edit) {
    final entity = rawEntity(id);
    if (entity == null) {
      throw FormatException('unknown entity $id');
    }
    edit(entity);
  }

  void setEntityName(String id, String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('name must not be empty');
    }
    mutateEntity(id, (entity) => entity['name'] = trimmed);
  }

  void setServiceReplicas(String id, int replicas) {
    if (replicas < 1) {
      throw const FormatException('replicas must be at least 1');
    }
    mutateEntity(id, (entity) => entity['replicas'] = replicas);
  }

  void setServiceRuntime(String id, String runtime) {
    final trimmed = runtime.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('runtime must not be empty');
    }
    mutateEntity(id, (entity) => entity['runtime'] = trimmed);
  }

  void setServicePort(String id, int port) {
    if (port < 1 || port > 65535) {
      throw const FormatException('port must be between 1 and 65535');
    }
    mutateEntity(id, (entity) {
      final ports = entity['ports'];
      if (ports is List && ports.isNotEmpty && ports.first is Map) {
        (ports.first as Map)['port'] = port;
      } else {
        entity['ports'] = [
          {'name': 'http', 'port': port, 'protocol': 'http'},
        ];
      }
    });
  }

  void setEntityZone(String id, String zoneId) {
    _requireZone(zoneId);
    final kind = kindOf(id);
    switch (kind) {
      case TopologyEntityKind.node:
        mutateEntity(id, (entity) => entity['zone_id'] = zoneId);
      case TopologyEntityKind.service:
        mutateEntity(id, (entity) {
          final placement = entity['placement'];
          if (placement is Map) {
            placement['zone_ids'] = [zoneId];
          } else {
            entity['placement'] = {
              'zone_ids': [zoneId],
              'node_selector': {'failure_domain': 'any'},
            };
          }
        });
      case TopologyEntityKind.component:
        mutateEntity(id, (entity) {
          final placement = entity['placement'];
          if (placement is Map) {
            placement['zone_id'] = zoneId;
          } else {
            entity['placement'] = {'zone_id': zoneId};
          }
        });
      case TopologyEntityKind.zone:
        throw const FormatException('a zone cannot be moved into another zone');
      case null:
        throw FormatException('unknown entity $id');
    }
    _placeItem(id, zoneId);
  }

  void setNodeFailureDomain(String id, String domain) {
    final trimmed = domain.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('failure domain must not be empty');
    }
    mutateEntity(id, (entity) => entity['failure_domain'] = trimmed);
  }

  void setZoneKind(String id, String kind) {
    mutateEntity(id, (entity) => entity['kind'] = kind);
  }

  /// Updates one field inside a component's `config` object.
  void setComponentConfigValue(String id, String key, Object? value) {
    mutateEntity(id, (entity) {
      final config = entity['config'];
      if (config is! Map) {
        throw const FormatException('component has no config object');
      }
      config[key] = value;
    });
  }

  // ---------------------------------------------------------------------
  // Remove entities
  // ---------------------------------------------------------------------

  /// Removes an entity and any references that would otherwise be invalid.
  ///
  /// Zones are protected: removing one requires moving its nodes and services
  /// first. Databases that still have replicas are also protected.
  void removeEntity(String id) {
    final kind = kindOf(id);
    if (kind == null) return;
    switch (kind) {
      case TopologyEntityKind.zone:
        if (_zoneHasEntities(id)) {
          throw const FormatException(
            'this zone still contains nodes, services, or components',
          );
        }
        _maps('zones').removeWhere((zone) => zone['id'] == id);
      case TopologyEntityKind.node:
        for (final service in _maps('services')) {
          final placement = service['placement'];
          if (placement is Map) {
            final selector = placement['node_selector'];
            if (selector is Map && selector['node_id'] == id) {
              selector['node_id'] = null;
            }
          }
        }
        _maps('nodes').removeWhere((node) => node['id'] == id);
      case TopologyEntityKind.service:
        _removeServiceReferences(id);
        _maps('services').removeWhere((service) => service['id'] == id);
      case TopologyEntityKind.component:
        if (_isDatabaseWithReplicas(id)) {
          throw const FormatException(
            'this database still has replicas; remove them first',
          );
        }
        _removeComponentReferences(id);
        _maps('components').removeWhere((component) => component['id'] == id);
    }
    _layoutItems().remove(id);
  }

  // ---------------------------------------------------------------------
  // Layout
  // ---------------------------------------------------------------------

  void moveItem(String id, Offset position) {
    _layoutItems()[id] = {
      'x': math.max(0, position.dx),
      'y': math.max(0, position.dy),
    };
  }

  void moveZone(String id, Rect rect) {
    _layoutZones()[id] = {
      'x': math.max(0, rect.left),
      'y': math.max(0, rect.top),
      'w': math.max(120, rect.width),
      'h': math.max(120, rect.height),
    };
  }

  Rect zoneRect(String id) {
    final layout = _layoutZones()[id];
    if (layout is Map) {
      return Rect.fromLTWH(
        (layout['x'] as num?)?.toDouble() ?? 40,
        (layout['y'] as num?)?.toDouble() ?? 40,
        (layout['w'] as num?)?.toDouble() ?? 440,
        (layout['h'] as num?)?.toDouble() ?? 520,
      );
    }
    final index = _maps('zones').indexWhere((zone) => zone['id'] == id);
    return Rect.fromLTWH(40 + (index < 0 ? 0 : index) * 480, 40, 440, 520);
  }

  Offset itemPosition(String id) {
    final layout = _layoutItems()[id];
    if (layout is Map) {
      return Offset(
        (layout['x'] as num?)?.toDouble() ?? 40,
        (layout['y'] as num?)?.toDouble() ?? 80,
      );
    }
    final zoneId = _zoneOf(id);
    if (zoneId == null) return const Offset(40, 80);
    final rect = zoneRect(zoneId);
    final index = _itemsInZone(zoneId).indexWhere((item) => item['id'] == id);
    return Offset(
      rect.left + 30 + ((index < 0 ? 0 : index) % 2) * 200,
      rect.top + 70 + ((index < 0 ? 0 : index) ~/ 2) * 100,
    );
  }

  // ---------------------------------------------------------------------
  // Internals
  // ---------------------------------------------------------------------

  List<dynamic> _rawList(String key) {
    final value = _root[key];
    if (value is List) return value;
    final created = <dynamic>[];
    _root[key] = created;
    return created;
  }

  List<Map<String, dynamic>> _maps(String key) =>
      _rawList(key).cast<Map<String, dynamic>>();

  Map<String, dynamic> _layoutRoot() {
    final layout = _root['layout'];
    if (layout is Map<String, dynamic>) return layout;
    final created = <String, dynamic>{
      'zones': <String, dynamic>{},
      'items': <String, dynamic>{},
    };
    _root['layout'] = created;
    return created;
  }

  Map<String, dynamic> _layoutZones() {
    final layout = _layoutRoot();
    final zones = layout['zones'];
    if (zones is Map<String, dynamic>) return zones;
    final created = <String, dynamic>{};
    layout['zones'] = created;
    return created;
  }

  Map<String, dynamic> _layoutItems() {
    final layout = _layoutRoot();
    final items = layout['items'];
    if (items is Map<String, dynamic>) return items;
    final created = <String, dynamic>{};
    layout['items'] = created;
    return created;
  }

  Set<String> _knownIds() => {
    for (final key in const ['zones', 'nodes', 'services', 'components']) ...[
      for (final item in _maps(key))
        if (item['id'] is String) item['id'] as String,
    ],
    for (final item in _maps('edges'))
      if (item['id'] is String) item['id'] as String,
  };

  String _uniqueId(String prefix, Set<String> used) {
    var index = 1;
    while (used.contains('$prefix$index')) {
      index += 1;
    }
    return '$prefix$index';
  }

  void _requireZone(String zoneId) {
    if (!_maps('zones').any((zone) => zone['id'] == zoneId)) {
      throw FormatException('zone $zoneId does not exist');
    }
  }

  bool _zoneHasEntities(String zoneId) {
    final nodeInside = _maps('nodes').any((node) => node['zone_id'] == zoneId);
    if (nodeInside) return true;
    for (final service in _maps('services')) {
      final placement = service['placement'];
      if (placement is Map) {
        final zoneIds = placement['zone_ids'];
        if (zoneIds is List && zoneIds.contains(zoneId)) return true;
      }
    }
    for (final component in _maps('components')) {
      final placement = component['placement'];
      if (placement is Map && placement['zone_id'] == zoneId) return true;
    }
    return false;
  }

  bool _isDatabaseWithReplicas(String componentId) => _maps('components').any(
    (component) =>
        component['type'] == 'database' &&
        component['config'] is Map &&
        (component['config'] as Map)['replica_of'] == componentId,
  );

  String? _zoneOf(String id) {
    for (final service in _maps('services')) {
      if (service['id'] != id) continue;
      final placement = service['placement'];
      if (placement is Map) {
        final zoneIds = placement['zone_ids'];
        if (zoneIds is List && zoneIds.isNotEmpty) {
          return zoneIds.first as String?;
        }
      }
    }
    for (final component in _maps('components')) {
      if (component['id'] != id) continue;
      final placement = component['placement'];
      if (placement is Map) return placement['zone_id'] as String?;
    }
    return null;
  }

  List<Map<String, dynamic>> _itemsInZone(String zoneId) => [
    for (final service in _maps('services'))
      if (_zoneOf(service['id'] as String? ?? '') == zoneId) service,
    for (final component in _maps('components'))
      if (_zoneOf(component['id'] as String? ?? '') == zoneId) component,
  ];

  void _placeItem(String id, String zoneId) {
    final items = _itemsInZone(zoneId);
    final index = items.indexWhere((item) => item['id'] == id);
    final rect = zoneRect(zoneId);
    _layoutItems()[id] = {
      'x': rect.left + 30 + (index < 0 ? 0 : index % 2) * 200,
      'y': rect.top + 70 + (index < 0 ? 0 : index ~/ 2) * 100,
    };
  }

  Rect _nextZoneRect() {
    var right = 40.0;
    for (final zone in _maps('zones')) {
      final id = zone['id'];
      if (id is String) right = math.max(right, zoneRect(id).right + 40);
    }
    return Rect.fromLTWH(right, 40, 440, 520);
  }

  void _removeServiceReferences(String serviceId) {
    _maps('edges').removeWhere(
      (edge) => edge['from'] == serviceId || edge['to'] == serviceId,
    );
    for (final component in _maps('components')) {
      if (component['type'] != 'load_balancer') continue;
      final config = component['config'];
      if (config is Map) {
        final routes = config['routes'];
        if (routes is List) {
          routes.removeWhere(
            (route) => route is Map && route['upstream_ref'] == serviceId,
          );
        }
      }
    }
    for (final component in _maps('components')) {
      if (component['type'] != 'dns') continue;
      final config = component['config'];
      if (config is Map) {
        final records = config['records'];
        if (records is List) {
          records.removeWhere(
            (record) => record is Map && record['target_ref'] == serviceId,
          );
        }
      }
    }
  }

  void _removeComponentReferences(String componentId) {
    _maps('edges').removeWhere(
      (edge) => edge['from'] == componentId || edge['to'] == componentId,
    );
    for (final component in _maps('components')) {
      final config = component['config'];
      if (config is! Map) continue;
      if (config['replica_of'] == componentId) {
        config['replica_of'] = null;
        config['read_write_split'] = false;
      }
    }
    for (final component in _maps('components')) {
      if (component['type'] != 'dns') continue;
      final config = component['config'];
      if (config is Map) {
        final records = config['records'];
        if (records is List) {
          records.removeWhere(
            (record) => record is Map && record['target_ref'] == componentId,
          );
        }
      }
    }
    for (final component in _maps('components')) {
      if (component['type'] != 'firewall') continue;
      final config = component['config'];
      if (config is Map) {
        final appliesTo = config['applies_to'];
        if (appliesTo is List) appliesTo.remove(componentId);
      }
    }
    for (final zone in _maps('zones')) {
      final network = zone['network'];
      if (network is Map) {
        final rules = network['rules'];
        if (rules is List) {
          rules.removeWhere(
            (rule) => rule is Map && rule['source'] == componentId,
          );
        }
      }
    }
  }

  Map<String, dynamic> _componentConfig(String type, String zoneId) {
    switch (type) {
      case 'dns':
        return {
          'zone': 'app.koncet.local',
          'records': <dynamic>[],
          'resolver_cache': {'enabled': true, 'max_ttl_s': 300},
        };
      case 'load_balancer':
        final service = _maps('services').firstOrNull;
        final upstreamPort = service == null
            ? 8080
            : (((service['ports'] as List?)?.firstOrNull as Map?)?['port']
                      as int? ??
                  8080);
        final host = service == null
            ? 'api.koncet.local'
            : '${_slug(service['name'] as String? ?? 'api')}.koncet.local';
        return {
          'listeners': [
            {'port': 80, 'protocol': 'http'},
          ],
          'routes': service == null
              ? <dynamic>[]
              : [
                  {
                    'host': host,
                    'path': '/',
                    'upstream_ref': service['id'],
                    'upstream_port': upstreamPort,
                    'timeout_ms': 2000,
                    'retries': 2,
                  },
                ],
          'health_check': {
            'path': '/health',
            'interval_ms': 5000,
            'timeout_ms': 1000,
          },
        };
      case 'cache':
        return {
          'engine': 'redis-like',
          'capacity_mb': 256,
          'default_ttl_s': 60,
          'eviction': 'lru',
        };
      case 'database':
        return {
          'engine': 'postgres-like',
          'storage_gb': 20,
          'pool': {'max_connections': 10, 'acquire_timeout_ms': 500},
          'read_write_split': false,
        };
      case 'queue':
        return {
          'capacity': 1000,
          'visibility_timeout_s': 30,
          'max_retries': 3,
          'dead_letter': false,
        };
      case 'object_storage':
        return {'capacity_gb': 10, 'bandwidth_mbps': 100.0, 'error_rate': 0.0};
      case 'observability':
        return {
          'signals': ['logs', 'metrics'],
          'retention_s': 3600,
          'alerts': <dynamic>[],
        };
      case 'firewall':
        return {
          'applies_to': [zoneId],
          'default_policy': 'deny',
          'rules': <dynamic>[],
        };
      default:
        throw FormatException('unsupported component type $type');
    }
  }

  String _defaultComponentName(String type) => switch (type) {
    'dns' => 'dns',
    'load_balancer' => 'lb',
    'cache' => 'cache',
    'database' => 'primary',
    'queue' => 'queue',
    'object_storage' => 'objects',
    'observability' => 'telemetry',
    'firewall' => 'firewall',
    _ => type,
  };

  static String _slug(String value) {
    final slug = value
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9-]+'), '-')
        .replaceAll(RegExp(r'-+'), '-')
        .replaceAll(RegExp(r'^-|-$'), '');
    return slug.isEmpty ? 'api' : slug;
  }
}
