import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:koncet_ui/koncet_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../rust/dto.dart';
import '../state/providers.dart';

class TopologyHistoryScreen extends ConsumerWidget {
  const TopologyHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(topologyRunHistoryProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KoncetPageHeader(
          title: 'Topology runs',
          description:
              'Completed and stopped topology runs with their evidence.',
          actions: [
            KoncetButton(
              label: 'Deployment runs',
              icon: Icons.history,
              variant: KoncetButtonVariant.tertiary,
              onPressed: () => context.go('/runs'),
            ),
            KoncetButton(
              label: 'Refresh',
              icon: Icons.refresh,
              variant: KoncetButtonVariant.secondary,
              onPressed: () => ref.invalidate(topologyRunHistoryProvider),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Expanded(
          child: history.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, stack) => KoncetErrorState(
              title: 'Topology history could not be loaded',
              message: error.toString(),
              onRetry: () => ref.invalidate(topologyRunHistoryProvider),
            ),
            data: (runs) {
              if (runs.isEmpty) {
                return KoncetEmptyState(
                  icon: Icons.account_tree_outlined,
                  title: 'No topology runs yet',
                  message: 'Open a topology workspace and start a run. Completed and stopped runs appear here.',
                  action: KoncetButton(
                    label: 'Go to projects',
                    icon: Icons.folder_outlined,
                    onPressed: () => context.go('/projects'),
                  ),
                );
              }
              return Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    const _TopologyHistoryHeader(),
                    Divider(
                      height: 1,
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                    Expanded(
                      child: ListView.separated(
                        itemCount: runs.length,
                        separatorBuilder: (_, _) => Divider(
                          height: 1,
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                        itemBuilder: (context, index) =>
                            _TopologyHistoryRow(run: runs[index]),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _TopologyHistoryHeader extends StatelessWidget {
  const _TopologyHistoryHeader();

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          SizedBox(width: 124, child: Text('Result', style: style)),
          Expanded(child: Text('Topology', style: style)),
          SizedBox(width: 150, child: Text('Started', style: style)),
          SizedBox(width: 90, child: Text('Duration', style: style)),
          SizedBox(width: 90, child: Text('Requests', style: style)),
          SizedBox(width: 60, child: Text('', style: style)),
        ],
      ),
    );
  }
}

class _TopologyHistoryRow extends StatelessWidget {
  const _TopologyHistoryRow({required this.run});

  final TopologyRunHistoryItemDto run;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = switch (run.result) {
      'healthy' => KoncetStatusTone.healthy,
      'degraded' => KoncetStatusTone.warning,
      'failed' => KoncetStatusTone.danger,
      _ => KoncetStatusTone.stopped,
    };
    final duration = run.endedAtMs - run.startedAtMs;
    return InkWell(
      onTap: () => context.go('/topology-runs/${run.runId}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            SizedBox(
              width: 124,
              child: KoncetStatusBadge(
                label: run.result,
                tone: tone,
                dense: true,
                icon: run.status == 'cancelled'
                    ? Icons.stop_circle_outlined
                    : Icons.check_circle_outline,
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(run.topologyName, style: theme.textTheme.titleSmall),
                  Text(
                    run.scenarioName == null
                        ? run.status
                        : '${run.scenarioName} · ${run.status}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              width: 150,
              child: Text(
                formatTimestamp(run.startedAtMs),
                style: theme.textTheme.bodySmall,
              ),
            ),
            SizedBox(
              width: 90,
              child: Text(
                formatDurationMs(duration),
                style: theme.textTheme.bodySmall,
              ),
            ),
            SizedBox(
              width: 90,
              child: Text(
                '${run.counters.requests}',
                style: theme.textTheme.bodySmall,
              ),
            ),
            const Icon(Icons.chevron_right, size: 18),
          ],
        ),
      ),
    );
  }
}

class TopologyRunDetailScreen extends ConsumerWidget {
  const TopologyRunDetailScreen({super.key, required this.runId});

  final String runId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(topologyRunDetailProvider(runId));
    return detail.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stack) => KoncetErrorState(
        title: 'Topology run could not be loaded',
        message: error.toString(),
        onRetry: () => ref.invalidate(topologyRunDetailProvider(runId)),
      ),
      data: (value) {
        return DefaultTabController(
          length: 4,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KoncetPageHeader(
                breadcrumb: 'History / Topology',
                title: value.item.topologyName,
                description:
                    '${value.item.scenarioName ?? 'Sandbox'} · ${value.item.status} · ${value.item.result} · seed ${value.seed}',
                actions: [
                  TextButton.icon(
                    onPressed: () => context.go('/topology-runs'),
                    icon: const Icon(Icons.arrow_back, size: 18),
                    label: const Text('Back'),
                  ),
                  KoncetButton(
                    label: 'Delete run',
                    icon: Icons.delete_outline,
                    variant: KoncetButtonVariant.danger,
                    onPressed: () => _delete(context, ref),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (value.objectives != null) ...[
                _ObjectivesSummaryCard(report: value.objectives!),
                const SizedBox(height: 12),
              ],
              _SummaryCard(run: value),
              const SizedBox(height: 12),
              _SnapshotCard(snapshot: value.snapshot),
              const SizedBox(height: 12),
              const TabBar(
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
                    _EventList(runId: runId),
                    _LogList(runId: runId),
                    _MetricList(runId: runId),
                    _RequestList(runId: runId),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final confirmed = await showKoncetConfirm(
      context,
      title: 'Delete this topology run?',
      message: 'The run, its snapshot, events, logs, metrics, and request traces are removed permanently.',
      confirmLabel: 'Delete run',
    );
    if (!confirmed) return;
    await ref.read(apiProvider).deleteTopologyRun(runId);
    ref.invalidate(topologyRunHistoryProvider);
    if (context.mounted) context.go('/topology-runs');
  }
}

class _ObjectivesSummaryCard extends StatelessWidget {
  const _ObjectivesSummaryCard({required this.report});

  final ObjectiveReportDto report;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = switch (report.verdict) {
      'passed' => KoncetStatusTone.healthy,
      'failed' => KoncetStatusTone.danger,
      _ => KoncetStatusTone.warning,
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(report.scenarioName, style: theme.textTheme.titleSmall),
                const SizedBox(width: 10),
                KoncetStatusBadge(
                  label: report.verdict,
                  tone: tone,
                  dense: true,
                ),
                const Spacer(),
                Text(
                  '${report.met}/${report.total} met',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (final objective in report.objectives)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Icon(
                      objective.met
                          ? Icons.check_circle_outline
                          : Icons.cancel_outlined,
                      size: 16,
                      color: context.statusColors.foreground(
                        objective.met
                            ? KoncetStatusTone.healthy
                            : KoncetStatusTone.danger,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        objective.description ?? objective.id,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    Text(
                      '${objective.observed} / ${objective.target}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.run});

  final TopologyRunDetailDto run;

  @override
  Widget build(BuildContext context) {
    final shortHash = run.topologyHash.length > 12
        ? run.topologyHash.substring(0, 12)
        : run.topologyHash;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Wrap(
          spacing: 28,
          runSpacing: 12,
          children: [
            _Metric(label: 'Clock', value: '${run.item.clockMs} ms'),
            _Metric(label: 'Requests', value: '${run.item.counters.requests}'),
            _Metric(
              label: 'Succeeded',
              value: '${run.item.counters.succeeded}',
            ),
            _Metric(label: 'Failed', value: '${run.item.counters.failed}'),
            _Metric(
              label: 'Cache hits',
              value: '${run.item.counters.cacheHits}',
            ),
            _Metric(
              label: 'Cache misses',
              value: '${run.item.counters.cacheMisses}',
            ),
            _Metric(
              label: 'DB queries',
              value: '${run.item.counters.dbQueries}',
            ),
            _Metric(
              label: 'Started',
              value: formatTimestamp(run.item.startedAtMs),
            ),
            _Metric(label: 'Topology hash', value: shortHash),
          ],
        ),
      ),
    );
  }
}

class _SnapshotCard extends StatelessWidget {
  const _SnapshotCard({required this.snapshot});

  final TopologySnapshotDto snapshot;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Final health', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                for (final service in snapshot.services)
                  KoncetStatusBadge(
                    label:
                        '${service.serviceId} ${service.healthyInstances}/${service.totalInstances}',
                    tone: service.healthyInstances == 0
                        ? KoncetStatusTone.danger
                        : service.errors > 0
                        ? KoncetStatusTone.warning
                        : KoncetStatusTone.healthy,
                    dense: true,
                  ),
                for (final node in snapshot.nodes)
                  KoncetStatusBadge(
                    label: '${node.nodeId} ${node.healthy ? 'up' : 'down'}',
                    tone: node.healthy
                        ? KoncetStatusTone.neutral
                        : KoncetStatusTone.danger,
                    dense: true,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EventList extends ConsumerWidget {
  const _EventList({required this.runId});
  final String runId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final events = ref.watch(topologyRunEventsProvider(runId));
    return events.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stack) => Center(child: Text(error.toString())),
      data: (items) => ListView.builder(
        itemCount: items.length,
        itemBuilder: (context, index) {
          final event = items[index];
          return ListTile(
            dense: true,
            leading: Text('${event.simTimeMs}'),
            title: Text(event.eventType),
            subtitle: Text(event.severity.name),
          );
        },
      ),
    );
  }
}

class _LogList extends ConsumerWidget {
  const _LogList({required this.runId});
  final String runId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final logs = ref.watch(topologyRunLogsProvider(runId));
    return logs.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stack) => Center(child: Text(error.toString())),
      data: (items) => items.isEmpty
          ? const Center(child: Text('No logs in this run.'))
          : ListView.builder(
              itemCount: items.length,
              itemBuilder: (context, index) {
                final log = items[index];
                return ListTile(
                  dense: true,
                  leading: Text('${log.simTimeMs}'),
                  title: Text(log.message),
                  subtitle: Text(log.level.name),
                );
              },
            ),
    );
  }
}

class _MetricList extends ConsumerWidget {
  const _MetricList({required this.runId});
  final String runId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final metrics = ref.watch(topologyRunMetricsProvider(runId));
    return metrics.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stack) => Center(child: Text(error.toString())),
      data: (items) => ListView.builder(
        itemCount: items.length,
        itemBuilder: (context, index) {
          final metric = items[index];
          return ListTile(
            dense: true,
            leading: Text('${metric.simTimeMs}'),
            title: Text('${metric.entityId} · ${metric.metric}'),
            trailing: Text('${metric.value} ${metric.unit}'),
          );
        },
      ),
    );
  }
}

class _RequestList extends ConsumerWidget {
  const _RequestList({required this.runId});
  final String runId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final requests = ref.watch(topologyRunRequestsProvider(runId));
    return requests.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stack) => Center(child: Text(error.toString())),
      data: (items) => items.isEmpty
          ? const Center(child: Text('No requests in this run.'))
          : ListView.builder(
              itemCount: items.length,
              itemBuilder: (context, index) {
                final request = items[index];
                return ListTile(
                  dense: true,
                  leading: Text('${request.atMs}'),
                  title: Text(
                    '${request.status} ${request.host}${request.path}',
                  ),
                  subtitle: Text(
                    '${request.outcome} · ${request.latencyMs} ms',
                  ),
                );
              },
            ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        Text(value, style: theme.textTheme.titleSmall),
      ],
    );
  }
}
