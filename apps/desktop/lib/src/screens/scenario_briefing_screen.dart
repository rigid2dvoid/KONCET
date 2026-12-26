import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:koncet_ui/koncet_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../rust/dto.dart';
import '../state/providers.dart';
import '../shell.dart';
import '../widgets/lab_views.dart';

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
        child: Builder(
          builder: (context) {
            final meta = curatedScenarioMeta[info.key];
            return Column(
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
                    if (meta != null)
                      KoncetStatusBadge(
                        label: 'Seed ${meta.seed}',
                        tone: KoncetStatusTone.neutral,
                        dense: true,
                      ),
                    if (meta != null)
                      KoncetStatusBadge(
                        label: '${meta.durationSeconds}s',
                        tone: KoncetStatusTone.neutral,
                        dense: true,
                      ),
                    KoncetStatusBadge(
                      label: '${info.objectiveCount} objectives',
                      tone: KoncetStatusTone.neutral,
                      dense: true,
                    ),
                    KoncetStatusBadge(
                      label:
                          '${info.faultCount} fault${info.faultCount == 1 ? '' : 's'}',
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
                  child: Text(info.briefing),
                ),
                const SizedBox(height: 12),
                Text(
                  'Starting creates a new project and starts the run automatically. Existing projects are not modified.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            );
          },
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
