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
                title: 'Scenarios',
                description: 'Curated exercises with constraints, faults, and targets. Arriving with L2.',
                icon: Icons.science_outlined,
                action: 'Coming next',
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
