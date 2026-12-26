import 'dart:math' as math;

import 'package:koncet_ui/koncet_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../puzzle/models.dart';

/// Free-form composition canvas for the M1 turn.
///
/// Pieces can be dragged by their header. Needs are bound either by dragging a
/// plug chip onto a socket or by tapping a plug and then a socket. A socket is
/// a drop target roughly 28 logical pixels in radius, matching the M1 spec.
class PuzzleCanvas extends StatefulWidget {
  const PuzzleCanvas({
    super.key,
    required this.state,
    required this.busy,
    required this.onBind,
    required this.onUnbind,
    required this.onInstall,
  });

  final PuzzleState state;
  final bool busy;
  final Future<void> Function(String piece, String need, String socket) onBind;
  final Future<void> Function(String piece, String need) onUnbind;
  final Future<void> Function(String socket) onInstall;

  @override
  State<PuzzleCanvas> createState() => _PuzzleCanvasState();
}

class _PuzzleCanvasState extends State<PuzzleCanvas> {
  static const _socketPositions = <String, Offset>{
    'rt-r1': Offset(0.10, 0.16),
    'rt-r2': Offset(0.10, 0.33),
    'port-8080': Offset(0.88, 0.16),
    'port-8081': Offset(0.88, 0.33),
    'mem-main': Offset(0.10, 0.60),
    'db-shared': Offset(0.84, 0.56),
    'db-dedicated': Offset(0.84, 0.78),
  };

  final _positions = <String, Offset>{};
  final _offline = <String>{};
  _PlugSelection? _selected;

  @override
  void initState() {
    super.initState();
    _syncPositions();
  }

  @override
  void didUpdateWidget(covariant PuzzleCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncPositions();
    final ids = widget.state.turn.pieces.map((piece) => piece.id).toSet();
    _offline.removeWhere((id) => !ids.contains(id));
    if (_selected != null && !ids.contains(_selected!.pieceId)) {
      _selected = null;
    }
  }

  void _syncPositions() {
    for (var index = 0; index < widget.state.turn.pieces.length; index++) {
      final piece = widget.state.turn.pieces[index];
      _positions.putIfAbsent(piece.id, () => _defaultPosition(index));
    }
  }

  Offset _defaultPosition(int index) => switch (index) {
    0 => const Offset(0.42, 0.16),
    1 => const Offset(0.56, 0.45),
    2 => const Offset(0.45, 0.72),
    _ => Offset(0.35 + 0.08 * (index % 5), 0.20 + 0.12 * (index % 4)),
  };

  SocketOption? _socketOption(String socketId) {
    for (final need in const ['runtime', 'port', 'memory', 'database']) {
      for (final option in widget.state.socketOptions(need)) {
        if (option.id == socketId) return option;
      }
    }
    return null;
  }

  bool _compatible(_PlugSelection selection, String socketId) {
    final piece = widget.state.turn.piece(selection.pieceId);
    if (piece == null) return false;
    if (!widget.state.turn.requiredNeeds(piece).contains(selection.need)) {
      return false;
    }
    final option = _socketOption(socketId);
    if (option == null || option.kind != selection.need) return false;
    if (option.kind == 'runtime' && option.version != piece.needs.runtime) {
      return false;
    }
    return option.active;
  }

  Future<void> _acceptDrop(_PlugSelection selection, String socketId) async {
    if (!_compatible(selection, socketId)) return;
    setState(() => _selected = null);
    await widget.onBind(selection.pieceId, selection.need, socketId);
  }

  Future<void> _takeOffline(AppPiece piece, bool online) async {
    if (!online) {
      for (final need in widget.state.turn.requiredNeeds(piece)) {
        if (widget.state.bindingFor(piece.id, need) != null) {
          await widget.onUnbind(piece.id, need);
        }
      }
      setState(() => _offline.add(piece.id));
    } else {
      setState(() => _offline.remove(piece.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pieces = widget.state.turn.pieces
        .where((piece) => !_offline.contains(piece.id))
        .toList();
    final offline = widget.state.turn.pieces
        .where((piece) => _offline.contains(piece.id))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final size = Size(constraints.maxWidth, constraints.maxHeight);
              Offset toPixels(Offset normalized) => Offset(
                normalized.dx * size.width,
                normalized.dy * size.height,
              );

              final socketPixels = <String, Offset>{};
              for (final entry in _socketPositions.entries) {
                socketPixels[entry.key] = toPixels(entry.value);
              }

              final edges = <_Edge>[];
              for (final binding in widget.state.loadout.bindings) {
                final piecePosition = _positions[binding.piece];
                final socketPosition = socketPixels[binding.socket];
                if (piecePosition == null || socketPosition == null) continue;
                final piece = widget.state.turn.piece(binding.piece);
                if (piece == null || _offline.contains(piece.id)) continue;
                edges.add(
                  _Edge(
                    from: toPixels(piecePosition),
                    to: socketPosition,
                    need: binding.need,
                    invalid:
                        widget.state.pieceHasIssue(piece.id) ||
                        widget.state.socketHasIssue(binding.socket),
                  ),
                );
              }

              return Container(
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: theme.colorScheme.outlineVariant),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: CustomPaint(painter: const _GridPainter()),
                    ),
                    Positioned.fill(
                      child: CustomPaint(painter: _EdgePainter(edges)),
                    ),
                    for (final entry in socketPixels.entries)
                      _socketNode(entry.key, entry.value),
                    for (final piece in pieces)
                      _pieceNode(piece, size, _positions[piece.id]!),
                  ],
                ),
              );
            },
          ),
        ),
        if (offline.isNotEmpty) ...[
          const SizedBox(height: 10),
          _OfflineTray(
            pieces: offline,
            busy: widget.busy,
            onPlace: (piece) => _takeOffline(piece, true),
          ),
        ],
      ],
    );
  }

  Widget _socketNode(String socketId, Offset center) {
    final option = _socketOption(socketId);
    if (option == null) return const SizedBox.shrink();
    final selection = _selected;
    final highlighted = selection != null && _compatible(selection, socketId);
    return Positioned(
      left: center.dx - 75,
      top: center.dy - 36,
      width: 150,
      height: 72,
      child: DragTarget<String>(
        onWillAcceptWithDetails: (details) {
          final selection = _PlugSelection.parse(details.data);
          return selection != null && _compatible(selection, socketId);
        },
        onAcceptWithDetails: (details) {
          final selection = _PlugSelection.parse(details.data);
          if (selection != null) {
            _acceptDrop(selection, socketId);
          }
        },
        builder: (context, candidate, rejected) {
          return _SocketCard(
            key: ValueKey('socket-$socketId'),
            option: option,
            highlighted: highlighted || candidate.isNotEmpty,
            busy: widget.busy,
            onTap: () {
              final selection = _selected;
              if (selection != null && _compatible(selection, socketId)) {
                _acceptDrop(selection, socketId);
              } else if (!option.active || option.upgradeAvailable) {
                widget.onInstall(socketId);
              }
            },
            onInstall: !option.active || option.upgradeAvailable
                ? () => widget.onInstall(socketId)
                : null,
            used: option.used,
          );
        },
      ),
    );
  }

  Widget _pieceNode(AppPiece piece, Size canvasSize, Offset position) {
    final width = 208.0;
    final pixel = Offset(
      position.dx * canvasSize.width,
      position.dy * canvasSize.height,
    );
    final left = (pixel.dx - width / 2)
        .clamp(8.0, math.max(8.0, canvasSize.width - width - 8))
        .toDouble();
    final top = (pixel.dy - 28)
        .clamp(8.0, math.max(8.0, canvasSize.height - 210))
        .toDouble();
    return Positioned(
      left: left,
      top: top,
      width: width,
      child: _PieceCard(
        key: ValueKey('piece-${piece.id}'),
        piece: piece,
        state: widget.state,
        busy: widget.busy,
        selected: _selected,
        onSelect: (selection) => setState(() => _selected = selection),
        onBindDrop: _acceptDrop,
        onUnbind: (need) => widget.onUnbind(piece.id, need),
        onDrag: (delta) {
          final current = _positions[piece.id]!;
          setState(() {
            _positions[piece.id] = Offset(
              (current.dx + delta.dx / canvasSize.width).clamp(0.08, 0.92),
              (current.dy + delta.dy / canvasSize.height).clamp(0.08, 0.92),
            );
          });
        },
        onOffline: () => _takeOffline(piece, false),
      ),
    );
  }
}

/// List view fallback with the same semantics as the canvas.
class PuzzleListView extends StatelessWidget {
  const PuzzleListView({
    super.key,
    required this.state,
    required this.busy,
    required this.onBind,
    required this.onUnbind,
    required this.onInstall,
    required this.onUninstall,
  });

  final PuzzleState state;
  final bool busy;
  final Future<void> Function(String piece, String need, String socket) onBind;
  final Future<void> Function(String piece, String need) onUnbind;
  final Future<void> Function(String socket) onInstall;
  final Future<void> Function(String socket) onUninstall;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      children: [
        for (final piece in state.turn.pieces) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          piece.name,
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      Text(
                        'weight ${(piece.weight / 100).toStringAsFixed(2)}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  for (final need in state.turn.requiredNeeds(piece))
                    _ListBindingRow(
                      state: state,
                      piece: piece,
                      need: need,
                      busy: busy,
                      onBind: onBind,
                      onUnbind: onUnbind,
                      onInstall: onInstall,
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
        const SizedBox(height: 4),
        Text('Inactive sockets', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final need in const ['runtime', 'memory', 'database'])
              for (final option in state.socketOptions(need))
                if (!option.active || option.upgradeAvailable)
                  OutlinedButton.icon(
                    key: ValueKey('install-${option.id}'),
                    onPressed: busy ? null : () => onInstall(option.id),
                    icon: const Icon(Icons.add_link, size: 16),
                    label: Text(
                      option.upgradeAvailable
                          ? '${option.id} +${option.upgradeMb ?? 0} MB · ${option.points} points'
                          : '${option.id} · ${option.points} points',
                    ),
                  ),
          ],
        ),
        if (state.loadout.installs.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('Installed', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final install in state.loadout.installs)
                OutlinedButton.icon(
                  key: ValueKey('uninstall-${install.socket}'),
                  onPressed: busy ? null : () => onUninstall(install.socket),
                  icon: const Icon(Icons.remove_circle_outline, size: 16),
                  label: Text('uninstall ${install.socket}'),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _ListBindingRow extends StatelessWidget {
  const _ListBindingRow({
    required this.state,
    required this.piece,
    required this.need,
    required this.busy,
    required this.onBind,
    required this.onUnbind,
    required this.onInstall,
  });

  final PuzzleState state;
  final AppPiece piece;
  final String need;
  final bool busy;
  final Future<void> Function(String piece, String need, String socket) onBind;
  final Future<void> Function(String piece, String need) onUnbind;
  final Future<void> Function(String socket) onInstall;

  @override
  Widget build(BuildContext context) {
    final options = state.socketOptions(need);
    final binding = state.bindingFor(piece.id, need);
    final selected = binding?.socket;
    SocketOption? selectedOption;
    for (final option in options) {
      if (option.id == selected) {
        selectedOption = option;
        break;
      }
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          SizedBox(
            width: 88,
            child: Text(need, style: Theme.of(context).textTheme.labelMedium),
          ),
          Expanded(
            child: DropdownButtonFormField<String>(
              key: ValueKey('bind-${piece.id}-$need'),
              initialValue: selected ?? '',
              decoration: const InputDecoration(isDense: true),
              items: [
                const DropdownMenuItem(value: '', child: Text('— offline —')),
                for (final option in options)
                  DropdownMenuItem(
                    value: option.id,
                    child: Text(
                      '${option.label}${option.active ? '' : ' (install)'}',
                    ),
                  ),
              ],
              onChanged: busy
                  ? null
                  : (value) {
                      if (value == null || value.isEmpty) {
                        onUnbind(piece.id, need);
                      } else {
                        final option = options.firstWhere(
                          (candidate) => candidate.id == value,
                        );
                        if (!option.active) {
                          onInstall(value);
                        } else {
                          onBind(piece.id, need, value);
                        }
                      }
                    },
            ),
          ),
          if (selectedOption != null && !selectedOption.active)
            IconButton(
              tooltip: 'Install ${selectedOption.id}',
              onPressed: busy ? null : () => onInstall(selectedOption!.id),
              icon: const Icon(Icons.add_link),
            ),
        ],
      ),
    );
  }
}

class _OfflineTray extends StatelessWidget {
  const _OfflineTray({
    required this.pieces,
    required this.busy,
    required this.onPlace,
  });

  final List<AppPiece> pieces;
  final bool busy;
  final Future<void> Function(AppPiece piece) onPlace;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('Offline:', style: Theme.of(context).textTheme.labelMedium),
        for (final piece in pieces)
          ActionChip(
            avatar: const Icon(Icons.power_settings_new, size: 16),
            label: Text(
              '${piece.name} · weight ${(piece.weight / 100).toStringAsFixed(2)}',
            ),
            onPressed: busy ? null : () => onPlace(piece),
          ),
      ],
    );
  }
}

class _SocketCard extends StatelessWidget {
  const _SocketCard({
    super.key,
    required this.option,
    required this.highlighted,
    required this.busy,
    required this.onTap,
    required this.onInstall,
    required this.used,
  });

  final SocketOption option;
  final bool highlighted;
  final bool busy;
  final VoidCallback onTap;
  final VoidCallback? onInstall;
  final int used;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = switch (option.kind) {
      'runtime' => KoncetStatusTone.info,
      'port' => KoncetStatusTone.active,
      'memory' => KoncetStatusTone.warning,
      _ => KoncetStatusTone.healthy,
    };
    final active = option.active;
    final color = active
        ? context.statusColors.foreground(tone)
        : theme.colorScheme.outline;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: busy ? null : onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: highlighted
                ? context.statusColors.container(tone)
                : theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: highlighted ? color : theme.colorScheme.outlineVariant,
              width: highlighted ? 2 : 1,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(_iconFor(option.kind), size: 14, color: color),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      option.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: color,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                option.upgradeAvailable
                    ? '+${option.upgradeMb ?? 0} MB · ${option.points} points'
                    : !active
                    ? (onInstall == null
                          ? 'inactive'
                          : 'install · ${option.points} points')
                    : '${option.id} · $used/${option.capacity}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _iconFor(String kind) => switch (kind) {
    'runtime' => Icons.memory,
    'port' => Icons.settings_ethernet,
    'memory' => Icons.storage,
    _ => Icons.dns_outlined,
  };
}

class _PieceCard extends StatelessWidget {
  const _PieceCard({
    super.key,
    required this.piece,
    required this.state,
    required this.busy,
    required this.selected,
    required this.onSelect,
    required this.onBindDrop,
    required this.onUnbind,
    required this.onDrag,
    required this.onOffline,
  });

  final AppPiece piece;
  final PuzzleState state;
  final bool busy;
  final _PlugSelection? selected;
  final ValueChanged<_PlugSelection?> onSelect;
  final Future<void> Function(_PlugSelection selection, String socket)
  onBindDrop;
  final Future<void> Function(String need) onUnbind;
  final ValueChanged<Offset> onDrag;
  final VoidCallback onOffline;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final invalid = state.pieceHasIssue(piece.id);
    final needs = state.turn.requiredNeeds(piece);
    return Material(
      elevation: 1,
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: invalid
                ? theme.colorScheme.error
                : theme.colorScheme.outlineVariant,
            width: invalid ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanUpdate: busy ? null : (details) => onDrag(details.delta),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 6, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        piece.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelLarge,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.secondaryContainer,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        (piece.weight / 100).toStringAsFixed(2),
                        style: theme.textTheme.labelSmall,
                      ),
                    ),
                    IconButton(
                      key: ValueKey('offline-${piece.id}'),
                      tooltip: 'Take offline',
                      visualDensity: VisualDensity.compact,
                      onPressed: busy ? null : onOffline,
                      icon: const Icon(Icons.power_settings_new, size: 15),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
              child: Wrap(
                spacing: 5,
                runSpacing: 5,
                children: [
                  for (final need in needs)
                    _PlugChip(
                      piece: piece,
                      need: need,
                      binding: state.bindingFor(piece.id, need),
                      selected:
                          selected?.pieceId == piece.id &&
                          selected?.need == need,
                      busy: busy,
                      onSelect: () => onSelect(_PlugSelection(piece.id, need)),
                      onClear: () => onUnbind(need),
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

class _PlugChip extends StatelessWidget {
  const _PlugChip({
    required this.piece,
    required this.need,
    required this.binding,
    required this.selected,
    required this.busy,
    required this.onSelect,
    required this.onClear,
  });

  final AppPiece piece;
  final String need;
  final Binding? binding;
  final bool selected;
  final bool busy;
  final VoidCallback onSelect;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = _toneFor(need);
    final color = context.statusColors.foreground(tone);
    final label = binding?.socket ?? need;
    final chip = Container(
      constraints: const BoxConstraints(maxWidth: 118),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: selected
            ? context.statusColors.container(tone)
            : theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: selected ? color : theme.colorScheme.outlineVariant,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall,
            ),
          ),
          if (binding != null) ...[
            const SizedBox(width: 2),
            GestureDetector(
              onTap: busy ? null : onClear,
              child: Icon(Icons.close, size: 12, color: color),
            ),
          ],
        ],
      ),
    );

    if (binding != null) {
      return GestureDetector(
        key: ValueKey('plug-${piece.id}-$need'),
        onTap: busy ? null : onSelect,
        child: chip,
      );
    }

    return Draggable<String>(
      key: ValueKey('plug-${piece.id}-$need'),
      data: '${piece.id}|$need',
      maxSimultaneousDrags: busy ? 0 : 1,
      feedback: Material(
        color: Colors.transparent,
        child: _PlugChip(
          piece: piece,
          need: need,
          binding: binding,
          selected: true,
          busy: true,
          onSelect: () {},
          onClear: () {},
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.4, child: chip),
      child: GestureDetector(onTap: busy ? null : onSelect, child: chip),
    );
  }

  KoncetStatusTone _toneFor(String need) => switch (need) {
    'runtime' => KoncetStatusTone.info,
    'port' => KoncetStatusTone.active,
    'memory' => KoncetStatusTone.warning,
    _ => KoncetStatusTone.healthy,
  };
}

class _PlugSelection {
  const _PlugSelection(this.pieceId, this.need);

  final String pieceId;
  final String need;

  static _PlugSelection? parse(String value) {
    final index = value.indexOf('|');
    if (index <= 0 || index == value.length - 1) return null;
    return _PlugSelection(
      value.substring(0, index),
      value.substring(index + 1),
    );
  }
}

class _Edge {
  const _Edge({
    required this.from,
    required this.to,
    required this.need,
    required this.invalid,
  });

  final Offset from;
  final Offset to;
  final String need;
  final bool invalid;
}

class _EdgePainter extends CustomPainter {
  const _EdgePainter(this.edges);

  final List<_Edge> edges;

  @override
  void paint(Canvas canvas, Size size) {
    for (final edge in edges) {
      final color = edge.invalid
          ? const Color(0xFFB3261E)
          : switch (edge.need) {
              'runtime' => const Color(0xFF00696E),
              'port' => const Color(0xFF0061A4),
              'memory' => const Color(0xFF8A5A00),
              _ => const Color(0xFF1B7F4B),
            };
      final paint = Paint()
        ..color = color.withValues(alpha: 0.75)
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke;
      final dx = (edge.to.dx - edge.from.dx).abs() * 0.45;
      final path = Path()
        ..moveTo(edge.from.dx, edge.from.dy)
        ..cubicTo(
          edge.from.dx + dx,
          edge.from.dy,
          edge.to.dx - dx,
          edge.to.dy,
          edge.to.dx,
          edge.to.dy,
        );
      canvas.drawPath(path, paint);
      canvas.drawCircle(edge.from, 3, Paint()..color = color);
      canvas.drawCircle(edge.to, 3, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _EdgePainter oldDelegate) =>
      oldDelegate.edges != edges;
}

class _GridPainter extends CustomPainter {
  const _GridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0x14000000)
      ..strokeWidth = 1;
    const step = 24.0;
    for (var x = 0.0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var y = 0.0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _GridPainter oldDelegate) => false;
}
