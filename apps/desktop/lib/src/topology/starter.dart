import 'dart:convert';

/// A valid L1 starter topology with two API replicas, a cache, and a database.
String starterTopologyJson() {
  final id = 'top_${DateTime.now().microsecondsSinceEpoch}';
  return jsonEncode({
    'schema_version': 1,
    'id': id,
    'name': 'Starter topology',
    'description': 'Two API replicas with a cache and a database.',
    'zones': [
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
              'port': 443,
              'source': 'internet',
            },
            {
              'action': 'allow',
              'protocol': 'tcp',
              'port': 8080,
              'source': 'zone_public',
            },
          ],
        },
      },
    ],
    'nodes': [
      {
        'id': 'node_app',
        'name': 'app-1',
        'zone_id': 'zone_public',
        'failure_domain': 'fd_a',
        'capacity': {'cpu': 8.0, 'memory_mb': 16384},
      },
    ],
    'services': [
      {
        'id': 'svc_api',
        'name': 'api',
        'runtime': 'node-22',
        'replicas': 2,
        'placement': {
          'zone_ids': ['zone_public'],
          'node_selector': {'failure_domain': 'any'},
        },
        'resources': {'cpu': 0.5, 'memory_mb': 512},
        'ports': [
          {'name': 'http', 'port': 8080, 'protocol': 'http'},
        ],
        'health': {'path': '/health', 'interval_ms': 5000, 'timeout_ms': 1000},
        'restart_policy': 'on-failure',
      },
    ],
    'components': [
      {
        'type': 'load_balancer',
        'id': 'cmp_lb',
        'name': 'lb',
        'placement': {'zone_id': 'zone_public'},
        'config': {
          'listeners': [
            {
              'port': 443,
              'protocol': 'https',
              'certificate_id': 'cert_starter',
            },
          ],
          'routes': [
            {
              'host': 'api.starter.koncet.local',
              'path': '/',
              'upstream_ref': 'svc_api',
              'upstream_port': 8080,
              'timeout_ms': 2000,
              'retries': 2,
            },
          ],
          'health_check': {
            'path': '/health',
            'interval_ms': 5000,
            'timeout_ms': 1000,
          },
        },
      },
      {
        'type': 'cache',
        'id': 'cmp_cache',
        'name': 'session-cache',
        'placement': {'zone_id': 'zone_public'},
        'config': {
          'engine': 'redis-like',
          'capacity_mb': 256,
          'default_ttl_s': 60,
          'eviction': 'lru',
        },
      },
      {
        'type': 'database',
        'id': 'cmp_db',
        'name': 'primary',
        'placement': {'zone_id': 'zone_public'},
        'config': {
          'engine': 'postgres-like',
          'storage_gb': 20,
          'pool': {'max_connections': 10, 'acquire_timeout_ms': 500},
          'read_write_split': false,
        },
      },
    ],
    'certificates': [
      {
        'id': 'cert_starter',
        'common_name': 'api.starter.koncet.local',
        'sans': <String>[],
        'issued_at_s': 0,
        'expires_at_s': 7776000,
        'trusted': true,
      },
    ],
    'edges': [
      {
        'id': 'e_lb_api',
        'kind': 'request',
        'from': 'cmp_lb',
        'to': 'svc_api',
        'port': 8080,
      },
      {
        'id': 'e_api_cache',
        'kind': 'dependency',
        'from': 'svc_api',
        'to': 'cmp_cache',
      },
      {
        'id': 'e_api_db',
        'kind': 'dependency',
        'from': 'svc_api',
        'to': 'cmp_db',
      },
    ],
  });
}
