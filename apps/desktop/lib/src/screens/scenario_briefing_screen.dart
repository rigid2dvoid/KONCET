import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:koncet_ui/koncet_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../rust/dto.dart';
import '../state/providers.dart';
import '../shell.dart';

class ScenarioBriefingScreen extends ConsumerStatefulWidget {
  const ScenarioBriefingScreen({super.key, required this.scenarioKey});

  final String scenarioKey;

  @override
  ConsumerState<ScenarioBriefingScreen> createState() =>
      _ScenarioBriefingScreenState();
}

class _ScenarioBriefingScreenState
    extends ConsumerState<ScenarioBriefingScreen> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final scenario = ref.watch(curatedScenarioProvider(widget.scenarioKey));
    return scenario.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stack) => KoncetErrorState(
        title: 'Scenario could not be loaded',
        message: error.toString(),
        onRetry: () =>
            ref.invalidate(curatedScenarioProvider(widget.scenarioKey)),
      ),
      data: (info) => SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            KoncetPageHeader(
              breadcrumb: 'Scenarios',
              title: info.name,
              description: info.description,
              actions: [
                TextButton.icon(
                  onPressed: () => context.go('/home'),
                  icon: const Icon(Icons.arrow_back, size: 18),
                  label: const Text('Back'),
                ),
                KoncetButton(
                  label: 'Start in a new project',
                  icon: Icons.play_arrow,
                  busy: _busy,
                  onPressed: _busy ? null : () => _start(info),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                KoncetStatusBadge(
                  label: info.difficulty,
                  tone: KoncetStatusTone.info,
                  dense: true,
                ),
                KoncetStatusBadge(
                  label: '${info.objectiveCount} objectives',
                  tone: KoncetStatusTone.neutral,
                  dense: true,
                ),
                KoncetStatusBadge(
                  label: '${info.faultCount} faults',
                  tone: KoncetStatusTone.warning,
                  dense: true,
                ),
                if (info.fixedTopology)
                  const KoncetStatusBadge(
                    label: 'Fixed topology',
                    tone: KoncetStatusTone.warning,
                    dense: true,
                  ),
                for (final tag in info.tags)
                  KoncetStatusBadge(
                    label: tag,
                    tone: KoncetStatusTone.neutral,
                    dense: true,
                  ),
              ],
            ),
            const SizedBox(height: 16),
            KoncetSectionCard(
              title: 'Briefing',
              description: 'Read this before starting. The run is deterministic for the recorded seed.',
              child: Text(info.briefing),
            ),
            const SizedBox(height: 16),
            KoncetSectionCard(
              title: 'How starting works',
              description: 'A completed run stores its topology, scenario, seed, evidence, and objective verdict.',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Starting this scenario creates a new project in the Library with its own topology. Existing projects and runs are never modified.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'The run starts automatically in the topology workspace. You can pause, change speed, stop, and read the evidence.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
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

  Future<void> _start(CuratedScenarioInfoDto info) async {
    setState(() => _busy = true);
    try {
      final prepared = await ref
          .read(apiProvider)
          .prepareCuratedScenario(info.key);
      if (!mounted) return;
      context.go(
        '/topologies/${prepared.topologyId}?scenario=${prepared.scenarioKey}',
      );
    } catch (error) {
      if (!mounted) return;
      showAppError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}
