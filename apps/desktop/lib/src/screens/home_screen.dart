import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:koncet_ui/koncet_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../rust/dto.dart';
import '../state/providers.dart';
import '../topology/starter.dart';
import '../widgets/lab_views.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  bool _openingSandbox = false;

  Future<void> _openSandbox() async {
    if (_openingSandbox) return;
    setState(() => _openingSandbox = true);
    try {
      final api = ref.read(apiProvider);
      final now = DateTime.now();
      final stamp =
          '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
      final project = await api.createProject(
        name: 'Sandbox $stamp',
        description: 'Quick sandbox from Starter L1',
        template: ProjectTemplateDto.staticWeb,
      );
      final topology = await api.createTopology(
        projectId: project.id,
        topologyJson: starterTopologyJson(),
      );
      ref.invalidate(projectsProvider(false));
      if (!mounted) return;
      context.go('/topologies/${topology.id}');
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text('$error')));
      }
    } finally {
      if (mounted) setState(() => _openingSandbox = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = ref.watch(activeRunProvider);
    final projects = ref.watch(projectsProvider(false));
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const KoncetPageHeader(
            title: 'Lab',
            description: 'Compose, run, and diagnose—everything stays local.',
          ),
          const SizedBox(height: 16),
          if (active != null) ...[
            KoncetSectionCard(
              title: 'Continue',
              child: Row(
                children: [
                  Icon(
                    active.finalised ? Icons.check_circle_outline : Icons.bolt,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${active.handle.scenarioName} · seed ${active.handle.seed}',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                  KoncetButton(
                    label: 'Open run',
                    icon: Icons.open_in_new,
                    onPressed: () => context.go('/runs/${active.handle.runId}'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          KoncetSectionCard(
            title: 'Sandbox',
            description:
                'Open a ready-to-run Starter L1 topology in one click.',
            child: Row(
              children: [
                Icon(
                  Icons.architecture,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const Spacer(),
                KoncetButton(
                  label: 'Open sandbox',
                  icon: Icons.play_arrow,
                  busy: _openingSandbox,
                  onPressed: _openingSandbox ? null : _openSandbox,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const _ScenarioCatalog(),
          const SizedBox(height: 12),
          KoncetSectionCard(
            title: 'Recent projects',
            child: projects.when(
              loading: () => const LinearProgressIndicator(),
              error: (error, stack) => KoncetErrorState(
                title: 'Projects could not be loaded',
                message: error.toString(),
                onRetry: () => ref.invalidate(projectsProvider(false)),
              ),
              data: (items) {
                if (items.isEmpty) {
                  return Text(
                    'No projects yet. Open sandbox or start a scenario.',
                    style: Theme.of(context).textTheme.bodySmall,
                  );
                }
                return Column(
                  children: [
                    for (final project in items.take(5))
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.folder_outlined),
                        title: Text(project.name),
                        subtitle: project.description.isEmpty
                            ? null
                            : Text(
                                project.description,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.go('/projects/${project.id}'),
                      ),
                    if (items.length > 5)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: () => context.go('/projects'),
                          child: const Text('Open Library'),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ScenarioCatalog extends ConsumerWidget {
  const _ScenarioCatalog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(curatedScenariosProvider);
    return KoncetSectionCard(
      title: 'Scenarios',
      description: 'Briefing, fault, and objectives. Starting one creates a new project.',
      child: catalog.when(
        loading: () => const LinearProgressIndicator(),
        error: (error, stack) => KoncetErrorState(
          title: 'Scenarios could not be loaded',
          message: error.toString(),
          onRetry: () => ref.invalidate(curatedScenariosProvider),
        ),
        data: (items) => Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final item in items)
              SizedBox(width: 300, child: _ScenarioCard(item: item)),
          ],
        ),
      ),
    );
  }
}

class _ScenarioCard extends StatelessWidget {
  const _ScenarioCard({required this.item});

  final CuratedScenarioInfoDto item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final meta = curatedScenarioMeta[item.key];
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(item.name, style: theme.textTheme.titleSmall),
                ),
                KoncetStatusBadge(
                  label: item.difficulty,
                  tone: KoncetStatusTone.info,
                  dense: true,
                ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              item.description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                if (meta != null) _MiniBadge(label: 'Seed ${meta.seed}'),
                if (meta != null) _MiniBadge(label: '${meta.durationSeconds}s'),
                _MiniBadge(
                  label:
                      '${item.faultCount} fault${item.faultCount == 1 ? '' : 's'}',
                ),
                _MiniBadge(label: '${item.serviceCount} services'),
              ],
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: KoncetButton(
                label: 'Open briefing',
                icon: Icons.menu_book_outlined,
                variant: KoncetButtonVariant.secondary,
                onPressed: () => context.go('/scenarios/${item.key}'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniBadge extends StatelessWidget {
  const _MiniBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
