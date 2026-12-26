import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:koncet_ui/koncet_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../puzzle/models.dart';
import '../puzzle/puzzle_controller.dart';
import '../widgets/puzzle_canvas.dart';

class PuzzleScreen extends ConsumerStatefulWidget {
  const PuzzleScreen({super.key});

  @override
  ConsumerState<PuzzleScreen> createState() => _PuzzleScreenState();
}

class _PuzzleScreenState extends ConsumerState<PuzzleScreen> {
  bool _listView = false;
  bool _busy = false;
  String? _error;

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  PuzzleController get _controller => ref.read(puzzleProvider.notifier);

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(puzzleProvider);
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stack) => KoncetErrorState(
        title: 'The M1 turn could not start',
        message: error.toString(),
        onRetry: () => ref.invalidate(puzzleProvider),
      ),
      data: (state) => _buildScreen(context, state),
    );
  }

  Widget _buildScreen(BuildContext context, PuzzleState state) {
    final theme = Theme.of(context);
    final resolved = state.isResolved;
    final canvasBusy = _busy || resolved;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KoncetPageHeader(
          title: 'Turn ${state.turn.meta.index} · ${state.turn.meta.title}',
          description:
              'A simulator, not a game. Place pieces into sockets, commit, then diagnose. Seed ${state.turn.seed}.',
          actions: [
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(
                  value: false,
                  label: Text('Canvas'),
                  icon: Icon(Icons.hub_outlined, size: 16),
                ),
                ButtonSegment(
                  value: true,
                  label: Text('List'),
                  icon: Icon(Icons.table_rows_outlined, size: 16),
                ),
              ],
              selected: {_listView},
              onSelectionChanged: _busy
                  ? null
                  : (value) => setState(() => _listView = value.first),
            ),
            KoncetButton(
              label: 'Restart',
              icon: Icons.restart_alt,
              variant: KoncetButtonVariant.tertiary,
              onPressed: _busy ? null : () => _run(_controller.restart),
            ),
          ],
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          KoncetReasonCallout(
            title: 'Action failed',
            message: _error!,
            tone: KoncetStatusTone.danger,
          ),
        ],
        const SizedBox(height: 16),
        _MeterRow(state: state),
        const SizedBox(height: 16),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _listView
                    ? KoncetSectionCard(
                        title: 'Bindings',
                        description: 'Accessible representation of the canvas. Every binding can be made here.',
                        padding: const EdgeInsets.all(12),
                        child: Expanded(
                          child: PuzzleListView(
                            key: const ValueKey('puzzle-list'),
                            state: state,
                            busy: canvasBusy,
                            onBind: (piece, need, socket) => _run(
                              () => _controller.bind(piece, need, socket),
                            ),
                            onUnbind: (piece, need) =>
                                _run(() => _controller.unbind(piece, need)),
                            onInstall: (socket) =>
                                _run(() => _controller.install(socket)),
                            onUninstall: (socket) =>
                                _run(() => _controller.uninstall(socket)),
                          ),
                        ),
                      )
                    : PuzzleCanvas(
                        state: state,
                        busy: canvasBusy,
                        onBind: (piece, need, socket) =>
                            _run(() => _controller.bind(piece, need, socket)),
                        onUnbind: (piece, need) =>
                            _run(() => _controller.unbind(piece, need)),
                        onInstall: (socket) =>
                            _run(() => _controller.install(socket)),
                      ),
              ),
              const SizedBox(width: 16),
              SizedBox(
                width: 372,
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _BriefingCard(state: state),
                      const SizedBox(height: 12),
                      if (resolved)
                        _ResultPanel(
                          state: state,
                          busy: _busy,
                          onSubmitDiagnosis: (id) =>
                              _run(() => _controller.submitDiagnosis(id)),
                          onRepair: (id) =>
                              _run(() => _controller.applyRepair(id)),
                          onRecompose: () => _run(_controller.recompose),
                          onRestart: () => _run(_controller.restart),
                        )
                      else ...[
                        _ValidationPanel(state: state),
                        const SizedBox(height: 12),
                        _CommitCard(
                          state: state,
                          busy: _busy,
                          onCommit: () => _run(_controller.commit),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Text(
                        'Points are a per-turn allowance. They reset each turn; there is no permanent balance.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MeterRow extends StatelessWidget {
  const _MeterRow({required this.state});

  final PuzzleState state;

  @override
  Widget build(BuildContext context) {
    final result = state.result;
    final targets = state.turn.targets;
    return Row(
      children: [
        Expanded(
          child: _MeterCard(
            label: 'Uptime',
            value: result == null ? '—' : formatBasisPoints(result.uptime),
            caption: result == null
                ? 'Resolve to measure'
                : 'Target ≥ ${formatBasisPoints(targets.uptime)}',
            met: result == null ? null : result.uptime >= targets.uptime,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _MeterCard(
            label: 'Flow',
            value: result == null ? '—' : formatBasisPoints(result.flow),
            caption: result == null
                ? 'Resolve to measure'
                : 'Target ≥ ${formatBasisPoints(targets.flow)}',
            met: result == null ? null : result.flow >= targets.flow,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _MeterCard(
            label: 'Points',
            value: '${state.pointsSpent}/${state.turn.pointAllowance}',
            caption: state.pointsLeft < 0
                ? '${state.pointsLeft.abs()} points short'
                : 'Remaining ${state.pointsLeft} · target ≥ ${targets.pointsLeft}',
            met: state.pointsLeft >= targets.pointsLeft,
            danger: state.pointsLeft < 0,
          ),
        ),
      ],
    );
  }
}

class _MeterCard extends StatelessWidget {
  const _MeterCard({
    required this.label,
    required this.value,
    required this.caption,
    required this.met,
    this.danger = false,
  });

  final String label;
  final String value;
  final String caption;
  final bool? met;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = danger
        ? KoncetStatusTone.danger
        : met == null
        ? KoncetStatusTone.neutral
        : met!
        ? KoncetStatusTone.healthy
        : KoncetStatusTone.warning;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: met == false || danger
              ? context.statusColors.foreground(tone).withValues(alpha: 0.5)
              : theme.colorScheme.outlineVariant,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: KoncetMetricTile(
              label: label,
              value: value,
              caption: caption,
            ),
          ),
          if (met != null)
            Icon(
              met! ? Icons.check_circle : Icons.error_outline,
              size: 18,
              color: context.statusColors.foreground(tone),
            ),
        ],
      ),
    );
  }
}

class _BriefingCard extends StatelessWidget {
  const _BriefingCard({required this.state});

  final PuzzleState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final targets = state.turn.targets;
    return KoncetSectionCard(
      title: 'Briefing',
      description: 'Every event is announced. No gotchas.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final event in state.turn.events) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  event.kind == 'db_latency_spike'
                      ? Icons.dns_outlined
                      : Icons.trending_up,
                  size: 16,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(event.title, style: theme.textTheme.labelMedium),
                      Text(event.detail, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          const Divider(height: 16),
          Text('Turn targets', style: theme.textTheme.labelMedium),
          const SizedBox(height: 4),
          Text(
            'Uptime ≥ ${formatBasisPoints(targets.uptime)} · '
            'Flow ≥ ${formatBasisPoints(targets.flow)} · '
            'Remaining points ≥ ${targets.pointsLeft}',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _ValidationPanel extends StatelessWidget {
  const _ValidationPanel({required this.state});

  final PuzzleState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final issues = state.validation.issues;
    return KoncetSectionCard(
      title: 'Composition contract',
      description: state.validation.isValid
          ? 'No blocking conflicts.'
          : '${state.validation.errors.length} blocking conflict${state.validation.errors.length == 1 ? '' : 's'}.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (issues.isEmpty)
            Row(
              children: [
                Icon(
                  Icons.check_circle_outline,
                  size: 18,
                  color: context.statusColors.healthy,
                ),
                const SizedBox(width: 8),
                const Text('Ready to commit.'),
              ],
            )
          else
            for (final issue in issues)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      issue.isError
                          ? Icons.error_outline
                          : Icons.warning_amber_outlined,
                      size: 16,
                      color: issue.isError
                          ? context.statusColors.danger
                          : context.statusColors.warning,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        issue.message,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

class _CommitCard extends StatelessWidget {
  const _CommitCard({
    required this.state,
    required this.busy,
    required this.onCommit,
  });

  final PuzzleState state;
  final bool busy;
  final VoidCallback onCommit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return KoncetSectionCard(
      title: 'Commit turn',
      description:
          'Deterministic resolution: ${state.turn.meta.resolveSeconds} simulated seconds.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Points ${state.pointsSpent} / ${state.turn.pointAllowance}',
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: 4),
          Text(
            state.pointsLeft < 0
                ? '${state.pointsLeft.abs()} points short. Remove something or cancel an install.'
                : '${state.pointsLeft} points remaining.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          KoncetButton(
            label: 'Commit turn',
            icon: Icons.play_arrow,
            busy: busy,
            onPressed: state.validation.isValid ? onCommit : null,
          ),
          if (!state.validation.isValid) ...[
            const SizedBox(height: 8),
            Text(
              'Resolve blocking conflicts before committing.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: context.statusColors.danger,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ResultPanel extends StatelessWidget {
  const _ResultPanel({
    required this.state,
    required this.busy,
    required this.onSubmitDiagnosis,
    required this.onRepair,
    required this.onRecompose,
    required this.onRestart,
  });

  final PuzzleState state;
  final bool busy;
  final ValueChanged<String> onSubmitDiagnosis;
  final ValueChanged<String> onRepair;
  final VoidCallback onRecompose;
  final VoidCallback onRestart;

  @override
  Widget build(BuildContext context) {
    final result = state.result;
    if (result == null) return const SizedBox.shrink();
    final diagnosis = state.diagnosis;
    final outcome = state.diagnosisOutcome;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KoncetSectionCard(
          title: 'Turn result',
          description:
              '${result.targetsMet}/${result.targetsTotal} targets met.',
          actions: [
            Icon(
              result.targetsMet == result.targetsTotal
                  ? Icons.check_circle
                  : Icons.info_outline,
              size: 18,
              color: result.targetsMet == result.targetsTotal
                  ? context.statusColors.healthy
                  : context.statusColors.info,
            ),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _ResultRow(
                label: 'Uptime',
                value: formatBasisPoints(result.uptime),
                met: result.uptime >= state.turn.targets.uptime,
              ),
              _ResultRow(
                label: 'Flow',
                value: formatBasisPoints(result.flow),
                met: result.flow >= state.turn.targets.flow,
              ),
              _ResultRow(
                label: 'Points left',
                value: '${result.pointsLeft}',
                met: result.pointsLeft >= state.turn.targets.pointsLeft,
              ),
              if (result.primaryReason != null) ...[
                const SizedBox(height: 10),
                Text(
                  'Primary cause: ${result.primaryReason}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: 12),
              SizedBox(
                height: 72,
                child: CustomPaint(painter: _SparklinePainter(result.samples)),
              ),
              const SizedBox(height: 6),
              for (final piece in result.pieces)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    children: [
                      Expanded(child: Text(piece.piece)),
                      Text(
                        piece.placed
                            ? '${formatBasisPoints(piece.availability)} · ${formatBasisPoints(piece.flow)}'
                            : 'offline',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        if (diagnosis != null) ...[
          const SizedBox(height: 12),
          _DiagnosisPanel(
            diagnosis: diagnosis,
            outcome: outcome,
            busy: busy,
            onSubmitDiagnosis: onSubmitDiagnosis,
            onRepair: onRepair,
          ),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: KoncetButton(
                label: 'Recompose',
                icon: Icons.tune,
                variant: KoncetButtonVariant.secondary,
                onPressed: busy ? null : onRecompose,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: KoncetButton(
                label: 'Restart',
                icon: Icons.restart_alt,
                variant: KoncetButtonVariant.tertiary,
                onPressed: busy ? null : onRestart,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow({
    required this.label,
    required this.value,
    required this.met,
  });

  final String label;
  final String value;
  final bool met;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(
            met ? Icons.check_circle : Icons.cancel_outlined,
            size: 16,
            color: met
                ? context.statusColors.healthy
                : context.statusColors.warning,
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(label)),
          Text(value, style: context.mono.medium),
        ],
      ),
    );
  }
}

class _DiagnosisPanel extends StatelessWidget {
  const _DiagnosisPanel({
    required this.diagnosis,
    required this.outcome,
    required this.busy,
    required this.onSubmitDiagnosis,
    required this.onRepair,
  });

  final DiagnosisReport diagnosis;
  final DiagnosisOutcome? outcome;
  final bool busy;
  final ValueChanged<String> onSubmitDiagnosis;
  final ValueChanged<String> onRepair;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return KoncetSectionCard(
      title: 'Diagnosis',
      description: diagnosis.symptom,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final item in diagnosis.evidence)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(_iconFor(item.source), size: 15),
                  const SizedBox(width: 7),
                  if (item.atS != null) ...[
                    Text('${item.atS}s', style: theme.textTheme.labelSmall),
                    const SizedBox(width: 6),
                  ],
                  Expanded(
                    child: Text(item.message, style: theme.textTheme.bodySmall),
                  ),
                ],
              ),
            ),
          if (diagnosis.active) ...[
            const Divider(height: 20),
            Text('Most likely cause?', style: theme.textTheme.labelMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final hypothesis in diagnosis.hypotheses)
                  OutlinedButton(
                    onPressed: busy
                        ? null
                        : () => onSubmitDiagnosis(hypothesis.id),
                    child: Text(hypothesis.label),
                  ),
              ],
            ),
          ],
          if (outcome != null) ...[
            const SizedBox(height: 12),
            KoncetReasonCallout(
              title: outcome!.correct
                  ? 'Correct diagnosis'
                  : 'Not the primary cause',
              message: outcome!.explanation,
              tone: outcome!.correct
                  ? KoncetStatusTone.healthy
                  : KoncetStatusTone.warning,
            ),
          ],
          if (outcome?.correct == true) ...[
            const SizedBox(height: 12),
            if (diagnosis.repairs.isEmpty)
              Text(
                'No repair is available for this configuration. Recompose manually.',
                style: theme.textTheme.bodySmall,
              )
            else
              for (final repair in diagnosis.repairs)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: theme.colorScheme.outlineVariant,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                repair.label,
                                style: theme.textTheme.labelMedium,
                              ),
                            ),
                            Text('${repair.points} points'),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(repair.effect, style: theme.textTheme.bodySmall),
                        const SizedBox(height: 6),
                        Align(
                          alignment: Alignment.centerRight,
                          child: KoncetButton(
                            key: ValueKey('repair-${repair.id}'),
                            label: 'Apply & retry',
                            icon: Icons.build_circle_outlined,
                            variant: KoncetButtonVariant.secondary,
                            busy: busy,
                            onPressed: () => onRepair(repair.id),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
          ],
        ],
      ),
    );
  }

  IconData _iconFor(String source) => switch (source) {
    'event' => Icons.bolt,
    'log' => Icons.article_outlined,
    'metric' => Icons.show_chart,
    _ => Icons.visibility_outlined,
  };
}

class _SparklinePainter extends CustomPainter {
  const _SparklinePainter(this.samples);

  final List<MeterSample> samples;

  @override
  void paint(Canvas canvas, Size size) {
    if (samples.isEmpty) return;
    final background = Paint()
      ..color = const Color(0x14000000)
      ..strokeWidth = 1;
    for (var i = 1; i < 4; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), background);
    }
    final uptime = Paint()
      ..color = const Color(0xFF00696E)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    final flow = Paint()
      ..color = const Color(0xFF8A5A00)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    canvas.drawPath(_path(samples, (sample) => sample.uptime, size), uptime);
    canvas.drawPath(_path(samples, (sample) => sample.flow, size), flow);
  }

  Path _path(
    List<MeterSample> samples,
    int Function(MeterSample) value,
    Size size,
  ) {
    final path = Path();
    for (var i = 0; i < samples.length; i++) {
      final x = samples.length == 1
          ? 0.0
          : size.width * i / (samples.length - 1);
      final y =
          size.height -
          (math.min(10_000, math.max(0, value(samples[i]))) / 10_000) *
              size.height;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    return path;
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) =>
      oldDelegate.samples != samples;
}
