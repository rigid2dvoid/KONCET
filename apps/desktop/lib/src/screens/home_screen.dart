import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:koncet_ui/koncet_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../state/providers.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(activeRunProvider);
    final projects = ref.watch(projectsProvider(false));
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KoncetPageHeader(
            title: 'Start a simulation',
            description: 'Compose a topology, run it live, and diagnose what fails. Everything stays on this machine.',
          ),
          const SizedBox(height: 20),
          if (active != null) ...[
            KoncetSectionCard(
              title: 'Continue',
              description: active.finalised
                  ? 'The last run is finished. Review its evidence or start again.'
                  : 'A run is active. Resume the workspace where you left it.',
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
            const SizedBox(height: 16),
          ],
          Wrap(
            spacing: 16,
            runSpacing: 16,
            children: [
              _ModeCard(
                title: 'Sandbox',
                description: 'Build a topology from a starter or template and run it live.',
                icon: Icons.architecture,
                action: 'Open sandbox',
                onPressed: () => context.go('/projects'),
              ),
              _ModeCard(
                title: 'Campaign',
                description: 'A progression of scenarios from request flow to failure domains. Arriving with L3.',
                icon: Icons.route_outlined,
                action: 'Coming next',
              ),
            ],
          ),
          const SizedBox(height: 16),
          const _ScenarioCatalog(),
          const SizedBox(height: 16),
          KoncetSectionCard(
            title: 'Tutorial: Shared Fate',
            description: 'The M1 composition turn, kept as an introductory exercise about shared resources and correlated failure.',
            child: Align(
              alignment: Alignment.centerLeft,
              child: KoncetButton(
                label: 'Open tutorial',
                icon: Icons.extension_outlined,
                variant: KoncetButtonVariant.secondary,
                onPressed: () => context.go('/puzzle'),
              ),
            ),
          ),
          const SizedBox(height: 16),
          KoncetSectionCard(
            title: 'Recent projects',
            description:
                'Open a project to compose its topology or start a run.',
            child: projects.when(
              loading: () => const LinearProgressIndicator(),
              error: (error, stack) => KoncetErrorState(
                title: 'Projects could not be loaded',
                message: error.toString(),
                onRetry: () => ref.invalidate(projectsProvider(false)),
              ),
              data: (items) {
                if (items.isEmpty) {
                  return KoncetEmptyState(
                    icon: Icons.folder_outlined,
                    title: 'No projects yet',
                    message:
                        'Create a project, then open its topology workspace.',
                    action: KoncetButton(
                      label: 'Open Library',
                      icon: Icons.folder_outlined,
                      onPressed: () => context.go('/projects/new'),
                    ),
                  );
                }
                return Column(
                  children: [
                    for (final project in items.take(5))
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.folder_outlined),
                        title: Text(project.name),
                        subtitle: Text(
                          project.description.isEmpty
                              ? 'Project'
                              : project.description,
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
    final theme = Theme.of(context);
    return KoncetSectionCard(
      title: 'Scenarios',
      description: 'Curated v2 exercises: a briefing, a topology, a fault window, and objective targets. Starting one creates a new project.',
      child: catalog.when(
        loading: () => const LinearProgressIndicator(),
        error: (error, stack) => KoncetErrorState(
          title: 'Scenarios could not be loaded',
          message: error.toString(),
          onRetry: () => ref.invalidate(curatedScenariosProvider),
        ),
        data: (items) => Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            for (final item in items)
              SizedBox(
                width: 320,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                item.name,
                                style: theme.textTheme.titleSmall,
                              ),
                            ),
                            KoncetStatusBadge(
                              label: item.difficulty,
                              tone: KoncetStatusTone.info,
                              dense: true,
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          item.description,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          '${item.objectiveCount} objectives · ${item.faultCount} faults · ${item.serviceCount} services',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerRight,
                          child: KoncetButton(
                            label: 'Open briefing',
                            icon: Icons.menu_book_outlined,
                            variant: KoncetButtonVariant.secondary,
                            onPressed: () =>
                                context.go('/scenarios/${item.key}'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ModeCard extends StatelessWidget {
  const _ModeCard({
    required this.title,
    required this.description,
    required this.icon,
    required this.action,
    this.onPressed,
  });

  final String title;
  final String description;
  final IconData icon;
  final String action;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 320,
      child: KoncetSectionCard(
        title: title,
        description: description,
        child: Row(
          children: [
            Icon(icon, color: theme.colorScheme.primary),
            const Spacer(),
            KoncetButton(
              label: action,
              variant: onPressed == null
                  ? KoncetButtonVariant.tertiary
                  : KoncetButtonVariant.secondary,
              onPressed: onPressed,
            ),
          ],
        ),
      ),
    );
  }
}
