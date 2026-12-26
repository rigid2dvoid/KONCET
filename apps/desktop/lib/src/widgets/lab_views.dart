import 'package:koncet_ui/koncet_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../rust/dto.dart';
import '../topology/models.dart';

enum LabScopeZoom { system, dependency, internals }

extension LabScopeZoomLabel on LabScopeZoom {
  String get label => switch (this) {
    LabScopeZoom.system => 'System',
    LabScopeZoom.dependency => 'Dependency',
    LabScopeZoom.internals => 'Internals',
  };
}

class ScenarioMeta {
  const ScenarioMeta({
    required this.seed,
    required this.durationSeconds,
    required this.faultLabel,
  });

  final String seed;
  final int durationSeconds;
  final String faultLabel;
}

const curatedScenarioMeta = <String, ScenarioMeta>{
  'scn_zone_loss': ScenarioMeta(
    seed: '42',
    durationSeconds: 20,
    faultLabel: 'Node down',
  ),
  'scn_cache_storm': ScenarioMeta(
    seed: '7',
    durationSeconds: 15,
    faultLabel: 'Cache flush',
  ),
  'scn_locked_down': ScenarioMeta(
    seed: '11',
    durationSeconds: 15,
    faultLabel: 'Network deny',
  ),
  'scn_shared_db': ScenarioMeta(
    seed: '23',
    durationSeconds: 15,
    faultLabel: 'DB latency',
  ),
};

const faultOptions = <String, String>{
  'service': 'Service down',
  'node': 'Node down',
  'database': 'DB latency',
  'cache': 'Cache flush',
  'network': 'Network deny',
  'tls': 'TLS expiry',
};

class RunBaseline {
  const RunBaseline({
    required this.seed,
    required this.label,
    required this.requests,
    required this.succeeded,
    required this.failed,
    required this.blocked,
    required this.cacheHits,
    required this.cacheMisses,
    required this.dbQueries,
    required this.errorRate,
    required this.p95Ms,
    required this.health,
    required this.clockMs,
  });

  final String seed;
  final String label;
  final int requests;
  final int succeeded;
  final int failed;
  final int blocked;
  final int cacheHits;
  final int cacheMisses;
  final int dbQueries;
  final double errorRate;
  final double p95Ms;
  final String health;
  final int clockMs;

  factory RunBaseline.capture({
    required String seed,
    required String label,
    required TopologySnapshotDto snapshot,
    required List<TopologyRequestDto> requests,
  }) {
    final counters = snapshot.counters;
    final total = counters.requests;
    final sorted = requests.map((request) => request.latencyMs).toList()
      ..sort();
    final p95 = sorted.isEmpty
        ? 0.0
        : sorted[((sorted.length * 0.95).ceil() - 1).clamp(
                0,
                sorted.length - 1,
              )]
              .toDouble();
    final health =
        snapshot.services.isNotEmpty &&
            snapshot.services.every(
              (service) =>
                  service.totalInstances > 0 &&
                  service.healthyInstances == service.totalInstances,
            )
        ? 'healthy'
        : 'degraded';
    return RunBaseline(
      seed: seed,
      label: label,
      requests: total,
      succeeded: counters.succeeded,
      failed: counters.failed,
      blocked: counters.blocked,
      cacheHits: counters.cacheHits,
      cacheMisses: counters.cacheMisses,
      dbQueries: counters.dbQueries,
      errorRate: total == 0 ? 0 : counters.failed / total,
      p95Ms: p95,
      health: health,
      clockMs: snapshot.clockMs,
    );
  }
}

class LabScopeBar extends StatelessWidget {
  const LabScopeBar({
    super.key,
    required this.zoom,
    required this.onChanged,
    this.seed,
    this.durationLabel,
    this.faultsLabel,
    this.lastAction,
  });

  final LabScopeZoom zoom;
  final ValueChanged<LabScopeZoom> onChanged;
  final String? seed;
  final String? durationLabel;
  final String? faultsLabel;
  final String? lastAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        border: Border(
          bottom: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final item in LabScopeZoom.values)
                  _ScopeButton(
                    item: item,
                    selected: zoom == item,
                    onTap: () => onChanged(item),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  if (seed != null) _MetaBadge(label: 'Seed $seed'),
                  if (durationLabel != null) ...[
                    const SizedBox(width: 6),
                    _MetaBadge(label: 'Duration $durationLabel'),
                  ],
                  if (faultsLabel != null) ...[
                    const SizedBox(width: 6),
                    _MetaBadge(label: 'Faults $faultsLabel'),
                  ],
                  if (lastAction != null) ...[
                    const SizedBox(width: 6),
                    _MetaBadge(label: lastAction!, icon: Icons.flag_outlined),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScopeButton extends StatelessWidget {
  const _ScopeButton({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final LabScopeZoom item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? theme.colorScheme.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          item.label,
          style: theme.textTheme.labelMedium?.copyWith(
            color: selected
                ? theme.colorScheme.onPrimary
                : theme.colorScheme.onSurfaceVariant,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _MetaBadge extends StatelessWidget {
  const _MetaBadge({required this.label, this.icon});

  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _BlockStatus {
  const _BlockStatus(this.label, this.tone, this.icon);

  final String label;
  final KoncetStatusTone tone;
  final IconData icon;
}

class SystemBoard extends StatelessWidget {
  const SystemBoard({
    super.key,
    required this.document,
    required this.frame,
    required this.selectedId,
    required this.onSelect,
    this.compose = false,
    this.onSwap,
  });

  final TopologyDocument document;
  final TopologyRunFrameDto? frame;
  final String? selectedId;
  final ValueChanged<String> onSelect;
  final bool compose;
  final void Function(String first, String second)? onSwap;

  @override
  Widget build(BuildContext context) {
    final snap = frame?.snapshot;
    final edgeComponents = document.components
        .where(
          (component) =>
              component.type == 'load_balancer' ||
              component.type == 'firewall' ||
              component.type == 'dns',
        )
        .toList();
    final dataComponents = document.components
        .where(
          (component) =>
              component.type != 'load_balancer' &&
              component.type != 'firewall' &&
              component.type != 'dns',
        )
        .toList();
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (document.nodes.isNotEmpty) ...[
            _NodeStrip(document: document, snapshot: snap),
            const SizedBox(height: 12),
          ],
          _HintLine(
            compose: compose,
            text: compose
                ? 'Editing: drag a block onto another to swap slots, or select a block to edit it.'
                : 'Select a block for details, or use Break one thing in the inspector to inject a fault.',
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _BoardLane(
                  title: 'Edge',
                  subtitle: 'LB · Firewall · DNS',
                  emptyLabel: 'No edge component',
                  children: [
                    for (final component in _orderedComponents(
                      edgeComponents,
                      document,
                    ))
                      _blockForComponent(component, snap),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _BoardLane(
                  title: 'Services',
                  subtitle: 'Replicas and request path',
                  emptyLabel: 'Add a service to start',
                  children: [
                    for (final service in _orderedServices(
                      document.services,
                      document,
                    ))
                      _blockForService(service, snap),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _BoardLane(
                  title: 'Data & Platform',
                  subtitle: 'Cache · DB · Supporting',
                  emptyLabel: 'No data component',
                  children: [
                    for (final component in _orderedComponents(
                      dataComponents,
                      document,
                    ))
                      _blockForComponent(component, snap),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _blockForService(TopologyService service, TopologySnapshotDto? snap) {
    final stats = snap?.services
        .where((item) => item.serviceId == service.id)
        .firstOrNull;
    final status = _serviceStatus(stats, frame);
    final depends = _dependencyNames(service.id);
    return _DraggableBlock(
      id: service.id,
      selected: selectedId == service.id,
      compose: compose,
      onSwap: onSwap,
      onTap: () => onSelect(service.id),
      child: _LabBlock(
        id: service.id,
        icon: Icons.rocket_launch_outlined,
        title: service.name,
        subtitle:
            '${service.runtime} · ${service.replicas} replica${service.replicas == 1 ? '' : 's'}'
            '${service.rateLimitRps == null ? '' : ' · limit ${service.rateLimitRps} rps'}',
        status: status,
        lines: [
          if (stats != null)
            '${stats.healthyInstances}/${stats.totalInstances} healthy · ${stats.requests} req · ${stats.errors} err',
          if (depends.isNotEmpty) 'Depends on ${depends.join(', ')}',
        ],
      ),
    );
  }

  Widget _blockForComponent(
    TopologyComponent component,
    TopologySnapshotDto? snap,
  ) {
    final status = _componentStatus(component, frame, snap);
    final depends = _dependencyNames(component.id);
    final routed = _requestTargets(component.id);
    final lines = <String>[
      'Zone ${_zoneName(component.zoneId)}',
      if (component.type == 'load_balancer')
        _routeSummary(component) ?? 'Routes requests to a service',
      if (routed.isNotEmpty) 'Routes to ${routed.join(', ')}',
      if (component.type == 'cache') _cacheSummary(component) ?? 'TTL cache',
      if (component.type == 'database')
        _databaseSummary(component) ?? 'Query store',
      if (component.type == 'firewall')
        'Default policy ${_configString(component, 'default_policy') ?? 'deny'}',
      if (component.type == 'queue' ||
          component.type == 'object_storage' ||
          component.type == 'observability' ||
          component.type == 'dns')
        'L2 preview · not simulated fully yet',
      if (depends.isNotEmpty) 'Depends on ${depends.join(', ')}',
    ];
    return _DraggableBlock(
      id: component.id,
      selected: selectedId == component.id,
      compose: compose,
      onSwap: onSwap,
      onTap: () => onSelect(component.id),
      child: _LabBlock(
        id: component.id,
        icon: _componentIcon(component.type),
        title: component.name,
        subtitle: _componentLabel(component.type),
        status: status,
        lines: lines,
      ),
    );
  }

  List<String> _dependencyNames(String id) {
    return [
      for (final edge in document.edges)
        if (edge.kind == 'dependency' && edge.from == id)
          document.displayName(edge.to) ?? edge.to,
    ];
  }

  List<String> _requestTargets(String id) {
    return [
      for (final edge in document.edges)
        if (edge.kind == 'request' && edge.from == id)
          document.displayName(edge.to) ?? edge.to,
    ];
  }

  String _zoneName(String id) =>
      document.zone(id)?.name ?? (id.isEmpty ? 'Unplaced' : id);

  String? _routeSummary(TopologyComponent component) {
    final route = _configMap(component, 'routes');
    if (route is List && route.isNotEmpty && route.first is Map) {
      final first = route.first as Map;
      final host = first['host'];
      final upstream = first['upstream_ref'];
      if (host != null || upstream != null) {
        final upstreamName = upstream is String
            ? document.displayName(upstream) ?? upstream
            : 'service';
        return 'Route ${host ?? '*'} → $upstreamName';
      }
    }
    return null;
  }

  String? _cacheSummary(TopologyComponent component) {
    final ttl = component.config['default_ttl_s'];
    final capacity = component.config['capacity_mb'];
    if (ttl == null && capacity == null) return null;
    return 'TTL ${ttl ?? '—'}s · ${capacity ?? '—'} MB';
  }

  String? _databaseSummary(TopologyComponent component) {
    final pool = component.config['pool'];
    if (pool is Map) {
      return 'Pool ${pool['max_connections'] ?? '—'} · acquire ${pool['acquire_timeout_ms'] ?? '—'} ms';
    }
    return null;
  }

  static String? _configString(TopologyComponent component, String key) =>
      component.config[key]?.toString();

  static Object? _configMap(TopologyComponent component, String key) =>
      component.config[key];

  _BlockStatus _serviceStatus(
    TopologyServiceDto? stats,
    TopologyRunFrameDto? frame,
  ) {
    if (frame == null) {
      return const _BlockStatus(
        'Idle',
        KoncetStatusTone.neutral,
        Icons.radio_button_unchecked,
      );
    }
    if (stats == null) {
      return const _BlockStatus(
        'No data',
        KoncetStatusTone.neutral,
        Icons.help_outline,
      );
    }
    if (stats.totalInstances == 0) {
      return const _BlockStatus(
        'Down',
        KoncetStatusTone.danger,
        Icons.cancel_outlined,
      );
    }
    if (stats.healthyInstances == 0) {
      return const _BlockStatus(
        'Down',
        KoncetStatusTone.danger,
        Icons.cancel_outlined,
      );
    }
    if (stats.healthyInstances < stats.totalInstances) {
      return const _BlockStatus(
        'Degraded',
        KoncetStatusTone.warning,
        Icons.warning_amber_rounded,
      );
    }
    if (frame.snapshot.status == TopologyRunStatusDto.completed) {
      return const _BlockStatus(
        'Healthy',
        KoncetStatusTone.healthy,
        Icons.check_circle_outline,
      );
    }
    return const _BlockStatus('Running', KoncetStatusTone.active, Icons.bolt);
  }

  _BlockStatus _componentStatus(
    TopologyComponent component,
    TopologyRunFrameDto? frame,
    TopologySnapshotDto? snap,
  ) {
    if (frame == null) {
      return const _BlockStatus(
        'Ready',
        KoncetStatusTone.neutral,
        Icons.radio_button_unchecked,
      );
    }
    final counters = snap?.counters;
    if (component.type == 'cache' && counters != null) {
      return _BlockStatus(
        '${counters.cacheHits} hit · ${counters.cacheMisses} miss',
        KoncetStatusTone.info,
        Icons.bolt_outlined,
      );
    }
    if (component.type == 'database' && counters != null) {
      return _BlockStatus(
        '${counters.dbQueries} queries',
        KoncetStatusTone.info,
        Icons.storage_outlined,
      );
    }
    if (frame.snapshot.status == TopologyRunStatusDto.completed) {
      return const _BlockStatus(
        'Observed',
        KoncetStatusTone.healthy,
        Icons.check_circle_outline,
      );
    }
    return const _BlockStatus('Active', KoncetStatusTone.active, Icons.bolt);
  }

  static IconData _componentIcon(String type) => switch (type) {
    'load_balancer' => Icons.alt_route,
    'cache' => Icons.bolt_outlined,
    'database' => Icons.storage_outlined,
    'dns' => Icons.dns_outlined,
    'queue' => Icons.queue_outlined,
    'object_storage' => Icons.folder_outlined,
    'observability' => Icons.monitor_heart_outlined,
    'firewall' => Icons.shield_outlined,
    _ => Icons.widgets_outlined,
  };

  static String _componentLabel(String type) => switch (type) {
    'load_balancer' => 'Load balancer',
    'cache' => 'Cache',
    'database' => 'Database',
    'dns' => 'DNS · L2 preview',
    'queue' => 'Queue · L2 preview',
    'object_storage' => 'Object storage · L2 preview',
    'observability' => 'Observability · L2 preview',
    'firewall' => 'Firewall',
    _ => type,
  };

  List<TopologyService> _orderedServices(
    List<TopologyService> items,
    TopologyDocument document,
  ) {
    final copy = [...items];
    copy.sort((a, b) => _compareLayout(document, a.id, b.id));
    return copy;
  }

  List<TopologyComponent> _orderedComponents(
    List<TopologyComponent> items,
    TopologyDocument document,
  ) {
    final copy = [...items];
    copy.sort((a, b) => _compareLayout(document, a.id, b.id));
    return copy;
  }

  static int _compareLayout(TopologyDocument document, String a, String b) {
    final pa = document.itemLayouts[a];
    final pb = document.itemLayouts[b];
    final ay = pa?.dy ?? 0;
    final by = pb?.dy ?? 0;
    if (ay != by) return ay.compareTo(by);
    final ax = pa?.dx ?? 0;
    final bx = pb?.dx ?? 0;
    return ax.compareTo(bx);
  }
}

class _DraggableBlock extends StatelessWidget {
  const _DraggableBlock({
    required this.id,
    required this.selected,
    required this.compose,
    required this.onTap,
    required this.child,
    this.onSwap,
  });

  final String id;
  final bool selected;
  final bool compose;
  final VoidCallback onTap;
  final Widget child;
  final void Function(String first, String second)? onSwap;

  @override
  Widget build(BuildContext context) {
    final tappable = _BlockTapScope(onTap: onTap, child: child);
    if (!compose || onSwap == null) return tappable;
    return DragTarget<String>(
      onWillAcceptWithDetails: (details) => details.data != id,
      onAcceptWithDetails: (details) => onSwap!(details.data, id),
      builder: (context, candidate, rejected) {
        final active = candidate.isNotEmpty;
        return Draggable<String>(
          data: id,
          feedback: Material(
            color: Colors.transparent,
            child: SizedBox(
              width: 220,
              child: Opacity(opacity: 0.92, child: tappable),
            ),
          ),
          childWhenDragging: Opacity(opacity: 0.35, child: tappable),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: active
                  ? Border.all(
                      color: Theme.of(context).colorScheme.primary,
                      width: 2,
                    )
                  : null,
            ),
            child: tappable,
          ),
        );
      },
    );
  }
}

class _LabBlock extends StatelessWidget {
  const _LabBlock({
    required this.id,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.status,
    required this.lines,
  });

  final String id;
  final IconData icon;
  final String title;
  final String subtitle;
  final _BlockStatus status;
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.statusColors;
    final toneColor = colors.foreground(status.tone);
    return Card(
      key: ValueKey('entity-card-$id'),
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _selectCall(context),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 18, color: theme.colorScheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      title,
                      style: theme.textTheme.titleSmall,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: colors.container(status.tone),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(status.icon, size: 13, color: toneColor),
                        const SizedBox(width: 4),
                        Text(
                          status.label,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: toneColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              for (final line in lines.where(
                (line) => line.trim().isNotEmpty,
              )) ...[
                const SizedBox(height: 5),
                Text(
                  line,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _selectCall(BuildContext context) {
    final callback = _BlockTapScope.maybeOf(context);
    callback?.call();
  }
}

/// A lightweight way to give blocks an onTap without changing their visual
/// constructor when they are reused inside larger board widgets.
class _BlockTapScope extends InheritedWidget {
  const _BlockTapScope({required this.onTap, required super.child});

  final VoidCallback onTap;

  static VoidCallback? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_BlockTapScope>()?.onTap;

  @override
  bool updateShouldNotify(_BlockTapScope oldWidget) => oldWidget.onTap != onTap;
}

class _NodeStrip extends StatelessWidget {
  const _NodeStrip({required this.document, required this.snapshot});

  final TopologyDocument document;
  final TopologySnapshotDto? snapshot;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.statusColors;
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        for (final node in document.nodes)
          Builder(
            builder: (context) {
              final state = snapshot?.nodes
                  .where((item) => item.nodeId == node.id)
                  .firstOrNull;
              final healthy = state?.healthy;
              final tone = healthy == null
                  ? KoncetStatusTone.neutral
                  : healthy
                  ? KoncetStatusTone.healthy
                  : KoncetStatusTone.danger;
              final label = healthy == null
                  ? 'idle'
                  : healthy
                  ? '${state?.instances ?? 0} inst · healthy'
                  : 'down';
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: colors.container(tone),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      healthy == false
                          ? Icons.cancel_outlined
                          : Icons.dns_outlined,
                      size: 14,
                      color: colors.foreground(tone),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      '${node.name} · ${node.failureDomain} · $label',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.foreground(tone),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}

class _HintLine extends StatelessWidget {
  const _HintLine({required this.compose, required this.text});

  final bool compose;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(
          compose ? Icons.edit_outlined : Icons.touch_app_outlined,
          size: 15,
          color: theme.colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

class _BoardLane extends StatelessWidget {
  const _BoardLane({
    required this.title,
    required this.subtitle,
    required this.emptyLabel,
    required this.children,
  });

  final String title;
  final String subtitle;
  final String emptyLabel;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title.toUpperCase(),
            style: theme.textTheme.labelSmall?.copyWith(
              letterSpacing: 0.09 * 11,
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          if (children.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 8),
              alignment: Alignment.center,
              child: Text(
                emptyLabel,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else
            ...children,
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Dependency / Shared Fate view
// ---------------------------------------------------------------------------

class DependencyBoard extends StatefulWidget {
  const DependencyBoard({
    super.key,
    required this.document,
    required this.frame,
    required this.selectedId,
    required this.onSelect,
    required this.onOpenInternals,
  });

  final TopologyDocument document;
  final TopologyRunFrameDto? frame;
  final String? selectedId;
  final ValueChanged<String> onSelect;
  final ValueChanged<String> onOpenInternals;

  @override
  State<DependencyBoard> createState() => _DependencyBoardState();
}

class _DependencyBoardState extends State<DependencyBoard> {
  String? _resourceId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final resources = [...widget.document.components]
      ..sort((a, b) {
        int rank(TopologyComponent c) => switch (c.type) {
          'database' => 0,
          'cache' => 1,
          'firewall' => 2,
          'load_balancer' => 3,
          _ => 4,
        };
        return rank(a).compareTo(rank(b));
      });
    final selectedResource = resources
        .where(
          (resource) =>
              resource.id ==
              (_resourceId ??
                  (widget.selectedId != null &&
                          resources.any((r) => r.id == widget.selectedId)
                      ? widget.selectedId
                      : resources.firstOrNull?.id)),
        )
        .firstOrNull;
    final dependents = <String>{
      for (final edge in widget.document.edges)
        if (edge.kind == 'dependency' &&
            selectedResource != null &&
            edge.to == selectedResource.id)
          edge.from,
    };
    final allServices = widget.document.services;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Shared Fate · Dependency scope',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            'Select a shared resource to see every service that depends on it and the blast radius.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final resource in resources)
                _ResourceCard(
                  component: resource,
                  selected: selectedResource?.id == resource.id,
                  dependents: widget.document.edges
                      .where(
                        (edge) =>
                            edge.kind == 'dependency' && edge.to == resource.id,
                      )
                      .map((edge) => edge.from)
                      .toSet()
                      .length,
                  onTap: () {
                    setState(() => _resourceId = resource.id);
                    widget.onSelect(resource.id);
                  },
                ),
            ],
          ),
          if (selectedResource == null) ...[
            const SizedBox(height: 16),
            const KoncetEmptyState(
              icon: Icons.account_tree_outlined,
              title: 'No shared resources',
              message: 'Add a cache, database, or firewall to inspect shared dependencies.',
            ),
          ] else ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: theme.colorScheme.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.hub_outlined,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${selectedResource.name} is shared by ${dependents.length} service${dependents.length == 1 ? '' : 's'}',
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    dependents.isEmpty
                        ? 'No service depends on this resource yet. Connect a service dependency edge in Edit mode.'
                        : 'Blast radius: ${dependents.map((id) => widget.document.displayName(id) ?? id).join(', ')}.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Text('Services', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final service in allServices)
                  SizedBox(
                    width: 280,
                    child: _ServiceDependencyCard(
                      service: service,
                      highlighted: dependents.contains(service.id),
                      selected: widget.selectedId == service.id,
                      frame: widget.frame,
                      dependencyNames: [
                        for (final edge in widget.document.edges)
                          if (edge.from == service.id &&
                              edge.kind == 'dependency')
                            widget.document.displayName(edge.to) ?? edge.to,
                      ],
                      onTap: () => widget.onSelect(service.id),
                      onOpenInternals: () => widget.onOpenInternals(service.id),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ResourceCard extends StatelessWidget {
  const _ResourceCard({
    required this.component,
    required this.selected,
    required this.dependents,
    required this.onTap,
  });

  final TopologyComponent component;
  final bool selected;
  final int dependents;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        width: 190,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected
              ? theme.colorScheme.primaryContainer
              : theme.colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? theme.colorScheme.primary
                : theme.colorScheme.outlineVariant,
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  _componentIcon(component.type),
                  size: 18,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    component.name,
                    style: theme.textTheme.titleSmall,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              component.type.replaceAll('_', ' '),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '$dependents dependent service${dependents == 1 ? '' : 's'}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static IconData _componentIcon(String type) => switch (type) {
    'cache' => Icons.bolt_outlined,
    'database' => Icons.storage_outlined,
    'firewall' => Icons.shield_outlined,
    'load_balancer' => Icons.alt_route,
    'dns' => Icons.dns_outlined,
    'queue' => Icons.queue_outlined,
    'object_storage' => Icons.folder_outlined,
    'observability' => Icons.monitor_heart_outlined,
    _ => Icons.widgets_outlined,
  };
}

class _ServiceDependencyCard extends StatelessWidget {
  const _ServiceDependencyCard({
    required this.service,
    required this.highlighted,
    required this.selected,
    required this.frame,
    required this.dependencyNames,
    required this.onTap,
    required this.onOpenInternals,
  });

  final TopologyService service;
  final bool highlighted;
  final bool selected;
  final TopologyRunFrameDto? frame;
  final List<String> dependencyNames;
  final VoidCallback onTap;
  final VoidCallback onOpenInternals;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stats = frame?.snapshot.services
        .where((item) => item.serviceId == service.id)
        .firstOrNull;
    final status = stats == null
        ? const _BlockStatus(
            'Idle',
            KoncetStatusTone.neutral,
            Icons.radio_button_unchecked,
          )
        : stats.healthyInstances == 0
        ? const _BlockStatus(
            'Down',
            KoncetStatusTone.danger,
            Icons.cancel_outlined,
          )
        : stats.healthyInstances < stats.totalInstances
        ? const _BlockStatus(
            'Degraded',
            KoncetStatusTone.warning,
            Icons.warning_amber_rounded,
          )
        : const _BlockStatus(
            'Healthy',
            KoncetStatusTone.healthy,
            Icons.check_circle_outline,
          );
    return Opacity(
      opacity: highlighted ? 1 : 0.55,
      child: Card(
        key: ValueKey('dependency-service-${service.id}'),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: selected
                ? theme.colorScheme.primary
                : highlighted
                ? theme.colorScheme.primary.withValues(alpha: 0.55)
                : theme.colorScheme.outlineVariant,
            width: selected ? 2 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.rocket_launch_outlined,
                      size: 18,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        service.name,
                        style: theme.textTheme.titleSmall,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Open internals',
                      visualDensity: VisualDensity.compact,
                      onPressed: onOpenInternals,
                      icon: const Icon(Icons.open_in_new, size: 16),
                    ),
                  ],
                ),
                Text(
                  '${service.runtime} · ${service.replicas} replica${service.replicas == 1 ? '' : 's'}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    KoncetStatusBadge(
                      label: status.label,
                      tone: status.tone,
                      icon: status.icon,
                      dense: true,
                    ),
                    if (highlighted) ...[
                      const SizedBox(width: 6),
                      const KoncetStatusBadge(
                        label: 'Affected',
                        tone: KoncetStatusTone.warning,
                        dense: true,
                      ),
                    ],
                  ],
                ),
                if (dependencyNames.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Depends on ${dependencyNames.join(', ')}',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Service Internals (Zoom 3)
// ---------------------------------------------------------------------------

class ServiceInternalsView extends StatelessWidget {
  const ServiceInternalsView({
    super.key,
    required this.document,
    required this.frame,
    required this.selectedId,
    required this.events,
    required this.logs,
    required this.metrics,
    required this.requests,
    required this.onSelectService,
    this.highlightRequestId,
  });

  final TopologyDocument document;
  final TopologyRunFrameDto? frame;
  final String? selectedId;
  final List<EventDto> events;
  final List<LogDto> logs;
  final List<TopologyMetricDto> metrics;
  final List<TopologyRequestDto> requests;
  final ValueChanged<String> onSelectService;
  final String? highlightRequestId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final service =
        document.services.where((item) => item.id == selectedId).firstOrNull ??
        document.services.firstOrNull;
    if (service == null) {
      return const Center(
        child: KoncetEmptyState(
          icon: Icons.rocket_launch_outlined,
          title: 'No service to inspect',
          message:
              'Add a service in System scope, then open Service Internals.',
        ),
      );
    }
    final stats = frame?.snapshot.services
        .where((item) => item.serviceId == service.id)
        .firstOrNull;
    final serviceRequests = requests
        .where(
          (request) =>
              request.serviceId == service.id ||
              request.hops.any((hop) => hop.componentId == service.id),
        )
        .toList();
    final serviceEvents = events
        .where(
          (event) =>
              event.payloadJson.contains(service.id) ||
              event.payloadJson.contains(service.name),
        )
        .toList();
    final serviceLogs = logs
        .where(
          (log) =>
              log.message.contains(service.id) ||
              log.message.contains(service.name) ||
              log.contextJson.contains(service.id),
        )
        .toList();
    final serviceMetrics = metrics
        .where(
          (metric) =>
              metric.entityId == service.id ||
              metric.entityId.startsWith('${service.id}_'),
        )
        .toList();
    final healthy =
        stats != null &&
        stats.totalInstances > 0 &&
        stats.healthyInstances == stats.totalInstances;
    final hasRun = frame != null;
    final stages = <KoncetStageView>[
      KoncetStageView(
        label: 'Build',
        status: hasRun
            ? KoncetStageStatus.succeeded
            : KoncetStageStatus.pending,
        detail: hasRun
            ? 'Simulated build from topology snapshot'
            : 'Not run yet',
      ),
      KoncetStageView(
        label: 'Image',
        status: hasRun
            ? KoncetStageStatus.succeeded
            : KoncetStageStatus.pending,
        detail: hasRun ? 'Immutable simulated image' : 'Not run yet',
      ),
      KoncetStageView(
        label: 'Container',
        status: !hasRun
            ? KoncetStageStatus.pending
            : healthy
            ? KoncetStageStatus.succeeded
            : KoncetStageStatus.failed,
        detail: stats == null
            ? 'Not run yet'
            : '${stats.healthyInstances}/${stats.totalInstances} healthy instance${stats.totalInstances == 1 ? '' : 's'}',
      ),
      KoncetStageView(
        label: 'Health check',
        status: !hasRun
            ? KoncetStageStatus.pending
            : healthy
            ? KoncetStageStatus.succeeded
            : KoncetStageStatus.failed,
        detail: hasRun
            ? '${service.healthPath} · ${healthy ? 'passing' : 'failing'}'
            : 'Not run yet',
      ),
    ];
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Service Internals',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'One block, one pipeline, one evidence view.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (document.services.length > 1)
                SizedBox(
                  width: 210,
                  child: DropdownButtonFormField<String>(
                    initialValue: service.id,
                    decoration: const InputDecoration(
                      labelText: 'Service',
                      isDense: true,
                    ),
                    items: [
                      for (final item in document.services)
                        DropdownMenuItem(
                          value: item.id,
                          child: Text(
                            item.name,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) onSelectService(value);
                    },
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: theme.colorScheme.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.rocket_launch_outlined,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${service.name} · ${service.runtime}',
                            style: theme.textTheme.titleSmall,
                          ),
                        ),
                        KoncetStatusBadge(
                          label: stats == null
                              ? 'Idle'
                              : healthy
                              ? 'Healthy'
                              : 'Degraded',
                          tone: stats == null
                              ? KoncetStatusTone.neutral
                              : healthy
                              ? KoncetStatusTone.healthy
                              : KoncetStatusTone.warning,
                          icon: stats == null
                              ? Icons.radio_button_unchecked
                              : healthy
                              ? Icons.check_circle_outline
                              : Icons.warning_amber_rounded,
                          dense: true,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        SizedBox(
                          width: 132,
                          child: KoncetMetricTile(
                            label: 'Requests',
                            value: '${stats?.requests ?? 0}',
                          ),
                        ),
                        SizedBox(
                          width: 132,
                          child: KoncetMetricTile(
                            label: 'Errors',
                            value: '${stats?.errors ?? 0}',
                          ),
                        ),
                        SizedBox(
                          width: 132,
                          child: KoncetMetricTile(
                            label: 'Healthy',
                            value: stats == null
                                ? '—'
                                : '${stats.healthyInstances}/${stats.totalInstances}',
                          ),
                        ),
                        SizedBox(
                          width: 132,
                          child: KoncetMetricTile(
                            label: 'Cache hit/miss',
                            value:
                                '${stats?.cacheHits ?? 0}/${stats?.cacheMisses ?? 0}',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    KoncetPipeline(stages: stages),
                    const SizedBox(height: 10),
                    Divider(height: 1, color: theme.colorScheme.outlineVariant),
                    const SizedBox(height: 6),
                    Expanded(
                      child: DefaultTabController(
                        length: 4,
                        child: Column(
                          children: [
                            const TabBar(
                              isScrollable: true,
                              tabAlignment: TabAlignment.start,
                              tabs: [
                                Tab(text: 'Events'),
                                Tab(text: 'Logs'),
                                Tab(text: 'Metrics'),
                                Tab(text: 'Requests'),
                              ],
                            ),
                            Expanded(
                              child: TabBarView(
                                children: [
                                  _EventList(events: serviceEvents),
                                  _LogList(logs: serviceLogs),
                                  _MetricList(metrics: serviceMetrics),
                                  _RequestList(
                                    requests: serviceRequests,
                                    highlightRequestId: highlightRequestId,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EventList extends StatelessWidget {
  const _EventList({required this.events});

  final List<EventDto> events;

  @override
  Widget build(BuildContext context) {
    if (events.isEmpty) {
      return const _EmptyEvidence(label: 'No events for this service yet.');
    }
    return ListView.separated(
      itemCount: events.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final event = events[index];
        return ListTile(
          dense: true,
          leading: Text('${event.simTimeMs ~/ 1000}s'),
          title: Text(event.eventType),
          subtitle: Text(event.severity.name),
        );
      },
    );
  }
}

class _LogList extends StatelessWidget {
  const _LogList({required this.logs});

  final List<LogDto> logs;

  @override
  Widget build(BuildContext context) {
    if (logs.isEmpty) {
      return const _EmptyEvidence(label: 'No logs for this service yet.');
    }
    return ListView.separated(
      itemCount: logs.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final log = logs[index];
        return ListTile(
          dense: true,
          leading: Text('${log.simTimeMs ~/ 1000}s'),
          title: Text(log.message),
          subtitle: Text(log.level.name),
        );
      },
    );
  }
}

class _MetricList extends StatelessWidget {
  const _MetricList({required this.metrics});

  final List<TopologyMetricDto> metrics;

  @override
  Widget build(BuildContext context) {
    if (metrics.isEmpty) {
      return const _EmptyEvidence(label: 'No metrics for this service yet.');
    }
    return ListView.separated(
      itemCount: metrics.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final metric = metrics[index];
        return ListTile(
          dense: true,
          title: Text('${metric.entityId} · ${metric.metric}'),
          subtitle: Text('${metric.simTimeMs ~/ 1000}s · ${metric.entityKind}'),
          trailing: Text('${metric.value} ${metric.unit}'),
        );
      },
    );
  }
}

class _RequestList extends StatelessWidget {
  const _RequestList({required this.requests, this.highlightRequestId});

  final List<TopologyRequestDto> requests;
  final String? highlightRequestId;

  @override
  Widget build(BuildContext context) {
    if (requests.isEmpty) {
      return const _EmptyEvidence(label: 'No requests for this service yet.');
    }
    final theme = Theme.of(context);
    return ListView.separated(
      itemCount: requests.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final request = requests[index];
        final highlight = request.id == highlightRequestId;
        final hops = request.hops
            .map((hop) => '${hop.componentId}:${hop.outcome}')
            .join(' → ');
        return Container(
          color: highlight
              ? context.statusColors.container(KoncetStatusTone.danger)
              : null,
          child: ListTile(
            dense: true,
            title: Text(
              '${request.status} ${request.host}${request.path}',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: highlight ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
            subtitle: Text(
              '${request.outcome} · ${request.latencyMs} ms · $hops',
            ),
          ),
        );
      },
    );
  }
}

class _EmptyEvidence extends StatelessWidget {
  const _EmptyEvidence({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        label,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Learn loop panel (A -> B -> C)
// ---------------------------------------------------------------------------

class LearningLoopPanel extends StatelessWidget {
  const LearningLoopPanel({
    super.key,
    required this.seed,
    required this.lastAction,
    required this.baseline,
    required this.current,
    required this.running,
    required this.busy,
    required this.hasFirstError,
    this.onRunBaseline,
    this.onLockBaseline,
    this.onRunFault,
    this.onRerunSameSeed,
    this.onJumpFirstError,
  });

  final String? seed;
  final String? lastAction;
  final RunBaseline? baseline;
  final RunBaseline? current;
  final bool running;
  final bool busy;
  final bool hasFirstError;
  final VoidCallback? onRunBaseline;
  final VoidCallback? onLockBaseline;
  final void Function(String fault)? onRunFault;
  final VoidCallback? onRerunSameSeed;
  final VoidCallback? onJumpFirstError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canRun = !running && !busy;
    return KoncetSectionCard(
      title: 'Learn loop',
      description: 'A Baseline → B Fault → C Fix & compare',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              KoncetStatusBadge(
                label: 'Seed ${seed ?? 'auto'}',
                tone: KoncetStatusTone.neutral,
                dense: true,
              ),
              if (lastAction != null)
                KoncetStatusBadge(
                  label: lastAction!,
                  tone: KoncetStatusTone.info,
                  icon: Icons.flag_outlined,
                  dense: true,
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'A · Baseline: run Starter L1 clean and lock the reference result.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              KoncetButton(
                label: 'Run baseline',
                icon: Icons.play_arrow,
                variant: KoncetButtonVariant.secondary,
                onPressed: canRun ? onRunBaseline : null,
              ),
              KoncetButton(
                label: baseline == null ? 'Lock baseline' : 'Baseline locked',
                icon: baseline == null
                    ? Icons.push_pin_outlined
                    : Icons.push_pin,
                variant: KoncetButtonVariant.tertiary,
                onPressed: canRun ? onLockBaseline : null,
              ),
            ],
          ),
          if (baseline != null) ...[
            const SizedBox(height: 6),
            Text(
              'Reference: ${baseline!.label} · seed ${baseline!.seed} · ${baseline!.health}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Text(
            'B · Fault: break one thing and jump to the first error.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final entry in faultOptions.entries)
                KoncetButton(
                  label: entry.value,
                  variant: KoncetButtonVariant.tertiary,
                  onPressed: canRun ? () => onRunFault?.call(entry.key) : null,
                ),
            ],
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: KoncetButton(
              label: 'Jump to first error',
              icon: Icons.error_outline,
              variant: KoncetButtonVariant.secondary,
              onPressed: hasFirstError ? onJumpFirstError : null,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'C · Fix & compare: change one config, then re-run the same seed.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: KoncetButton(
              label: 'Re-run same seed',
              icon: Icons.replay,
              variant: KoncetButtonVariant.secondary,
              onPressed: canRun && seed != null ? onRerunSameSeed : null,
            ),
          ),
          if (baseline != null && current != null) ...[
            const SizedBox(height: 12),
            _DiffTable(baseline: baseline!, current: current!),
          ],
        ],
      ),
    );
  }
}

class _DiffTable extends StatelessWidget {
  const _DiffTable({required this.baseline, required this.current});

  final RunBaseline baseline;
  final RunBaseline current;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mismatch = baseline.seed != current.seed;
    final rows = <List<String>>[
      [
        'Requests',
        '${baseline.requests}',
        '${current.requests}',
        _delta(current.requests - baseline.requests),
      ],
      [
        'Failed',
        '${baseline.failed}',
        '${current.failed}',
        _delta(current.failed - baseline.failed),
      ],
      [
        'Blocked',
        '${baseline.blocked}',
        '${current.blocked}',
        _delta(current.blocked - baseline.blocked),
      ],
      [
        'Error rate',
        _percent(baseline.errorRate),
        _percent(current.errorRate),
        _deltaPct(current.errorRate - baseline.errorRate),
      ],
      [
        'p95 latency',
        _ms(baseline.p95Ms),
        _ms(current.p95Ms),
        _deltaMs(current.p95Ms - baseline.p95Ms),
      ],
      ['Health', baseline.health, current.health, '—'],
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              'Baseline vs current',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const Spacer(),
            if (mismatch)
              Text(
                'Seed differs',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: context.statusColors.foreground(
                    KoncetStatusTone.warning,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Table(
          columnWidths: const {
            0: FlexColumnWidth(1.2),
            1: FlexColumnWidth(1),
            2: FlexColumnWidth(1),
            3: FlexColumnWidth(1),
          },
          border: TableBorder(
            horizontalInside: BorderSide(
              color: theme.colorScheme.outlineVariant,
            ),
          ),
          children: [
            TableRow(
              children: [
                for (final header in ['Metric', 'Base', 'Now', 'Δ'])
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      header,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
            for (final row in rows)
              TableRow(
                children: [
                  for (final cell in row)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text(cell, style: theme.textTheme.bodySmall),
                    ),
                ],
              ),
          ],
        ),
      ],
    );
  }

  static String _percent(double value) =>
      '${(value * 100).toStringAsFixed(1)}%';
  static String _ms(double value) => '${value.toStringAsFixed(0)} ms';
  static String _delta(int value) =>
      value == 0 ? '0' : '${value > 0 ? '+' : ''}$value';
  static String _deltaPct(double value) =>
      '${value > 0 ? '+' : ''}${(value * 100).toStringAsFixed(1)}%';
  static String _deltaMs(double value) =>
      '${value == 0
          ? ''
          : value > 0
          ? '+'
          : ''}${value.toStringAsFixed(0)} ms';
}
