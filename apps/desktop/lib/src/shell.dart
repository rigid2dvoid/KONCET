import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:koncet_ui/koncet_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'rust/error.dart';
import 'screens/startup.dart';
import 'state/providers.dart';

class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bootstrap = ref.watch(bootstrapProvider);
    return Scaffold(
      appBar: bootstrap.hasValue ? _buildTopBar(context, ref) : null,
      body: bootstrap.when(
        data: (_) => _buildContent(context, ref),
        loading: () => const SplashScreen(),
        error: (error, stack) => RecoveryScreen(error: error),
      ),
    );
  }

  PreferredSizeWidget _buildTopBar(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return AppBar(
      toolbarHeight: 56,
      titleSpacing: 16,
      title: Row(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: () => context.go('/home'),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Text(
                'KONCET',
                style: theme.textTheme.titleLarge?.copyWith(
                  letterSpacing: 0.08 * 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(width: 22),
          _NavLink(label: 'Library', path: '/projects', location: location),
          _NavLink(
            label: 'History',
            path: '/topology-runs',
            location: location,
          ),
        ],
      ),
      actions: [
        const _ActiveRunIndicator(),
        const SizedBox(width: 8),
        const KoncetSimulatedTag(compact: true),
        IconButton(
          tooltip: 'Help',
          onPressed: () => showDialog<void>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('KONCET'),
              content: const Text(
                'An offline infrastructure simulator. Everything is simulated—no real containers, network, cloud, or telemetry. Open Sandbox for Starter L1, or History for topology runs.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Close'),
                ),
              ],
            ),
          ),
          icon: const Icon(Icons.help_outline),
        ),
        IconButton(
          tooltip: 'Settings',
          onPressed: () => context.go('/settings'),
          icon: const Icon(Icons.settings_outlined),
        ),
        const SizedBox(width: 8),
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Divider(height: 1, color: theme.colorScheme.outlineVariant),
      ),
    );
  }

  Widget _buildContent(BuildContext context, WidgetRef ref) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1440),
        child: Padding(
          padding: EdgeInsets.all(
            MediaQuery.sizeOf(context).width >= 1440 ? 32 : 24,
          ),
          child: child,
        ),
      ),
    );
  }
}

class _NavLink extends StatelessWidget {
  const _NavLink({
    required this.label,
    required this.path,
    required this.location,
  });

  final String label;
  final String path;
  final String location;

  @override
  Widget build(BuildContext context) {
    final selected = location.startsWith(path);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: TextButton(
        onPressed: () => context.go(path),
        style: TextButton.styleFrom(
          foregroundColor: selected
              ? theme.colorScheme.primary
              : theme.colorScheme.onSurfaceVariant,
        ),
        child: Text(
          label,
          style: theme.textTheme.labelLarge?.copyWith(
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _ActiveRunIndicator extends ConsumerWidget {
  const _ActiveRunIndicator();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(activeRunProvider);
    if (active == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final tone = active.finalised
        ? KoncetStatusTone.stopped
        : (active.frame?.paused == true
              ? KoncetStatusTone.warning
              : KoncetStatusTone.active);
    final label = active.finalised
        ? 'Run finished'
        : active.frame?.paused == true
        ? 'Paused'
        : 'Run active';
    return Tooltip(
      message: 'Open the active simulation run',
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () => context.go('/runs/${active.handle.runId}'),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: context.statusColors.container(tone),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: context.statusColors
                  .foreground(tone)
                  .withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: context.statusColors.foreground(tone),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 7),
              Text(
                active.finalised
                    ? '${active.handle.scenarioName} finished'
                    : active.frame == null
                    ? label
                    : '${active.handle.scenarioName}  ${KoncetSimClock.formatDuration(active.frame!.clockMs)}',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: context.statusColors.foreground(tone),
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.chevron_right,
                size: 15,
                color: context.statusColors.foreground(tone),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Snackbar helper used by bridge error handlers across screens.
void showAppError(BuildContext context, Object error) {
  final message = switch (error) {
    BridgeError() => '${error.message} (${error.code})',
    StateError() => error.message,
    _ => error.toString(),
  };
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message), duration: const Duration(seconds: 6)),
  );
}
