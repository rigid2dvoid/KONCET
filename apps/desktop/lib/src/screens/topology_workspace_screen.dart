import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:koncet_ui/koncet_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../rust/dto.dart';
import '../rust/error.dart';
import '../state/providers.dart';
import '../topology/editor.dart';
import '../topology/models.dart';
import '../widgets/lab_views.dart';

class TopologyWorkspaceScreen extends ConsumerStatefulWidget {
  const TopologyWorkspaceScreen({
    super.key,
    required this.topologyId,
    this.scenarioKey,
  });

  final String topologyId;
  final String? scenarioKey;

  @override
  ConsumerState<TopologyWorkspaceScreen> createState() =>
      _TopologyWorkspaceScreenState();
}

class _TopologyWorkspaceScreenState
    extends ConsumerState<TopologyWorkspaceScreen> {
  String? _selectedId;
  String? _runId;
  TopologyRunFrameDto? _frame;
  List<TopologyRequestDto> _requests = const [];
  List<EventDto> _events = const [];
  List<LogDto> _logs = const [];
  List<TopologyMetricDto> _metrics = const [];
  Timer? _timer;
  bool _busy = false;
  bool _ticking = false;
  bool _inspectorOpen = true;
  bool _drawerOpen = false;
  bool _showList = false;
  int _drawerTab = 3;
  TopologyEditor? _editor;
  int _editorRevision = -1;
  bool _compose = false;
  bool _saving = false;
  bool _connecting = false;
  String? _connectFrom;
  String _connectKind = 'dependency';
  ObjectiveReportDto? _objectives;
  String? _scenarioName;
  String? _activeScenarioKey;
  bool _scenarioStartRequested = false;
  LabScopeZoom _zoom = LabScopeZoom.system;
  String? _lockedSeed;
  String? _lastFaultKey;
  String? _lastAction;
  RunBaseline? _baseline;
  String? _firstErrorRequestId;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  bool get _active => _runId != null;

  TopologyEditor _ensureEditor(TopologyDetailDto detail) {
    final current = _editor;
    if (current == null ||
        current.topologyId != detail.id ||
        (!current.isDirty && _editorRevision != detail.revision)) {
      final editor = TopologyEditor.fromJson(detail.topologyJson);
      _editor = editor;
      _editorRevision = detail.revision;
      return editor;
    }
    return current;
  }

  Future<bool> _save({bool announce = true}) async {
    final editor = _editor;
    if (editor == null) return false;
    if (!editor.isDirty) return true;
    setState(() => _saving = true);
    try {
      final report = await ref
          .read(apiProvider)
          .validateTopology(editor.toJson());
      if (!mounted) return false;
      if (!report.valid) {
        await _showValidation(report);
        return false;
      }
      final updated = await ref
          .read(apiProvider)
          .updateTopology(
            topologyId: widget.topologyId,
            expectedRevision: _editorRevision,
            topologyJson: editor.toJson(),
          );
      editor.markSaved();
      _editorRevision = updated.revision;
      ref.invalidate(topologyProvider(widget.topologyId));
      ref.invalidate(projectTopologiesProvider(updated.projectId));
      if (!mounted) return true;
      if (announce) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('Topology saved · revision ${updated.revision}'),
            ),
          );
      }
      return true;
    } on BridgeError catch (error) {
      if (!mounted) return false;
      if (error.code == 'conflict') {
        final reload = await showKoncetConfirm(
          context,
          title: 'Topology changed elsewhere',
          message: 'Another edit saved a newer revision. Reload it and discard your unsaved changes?',
          confirmLabel: 'Reload latest',
        );
        if (reload && mounted) {
          setState(() {
            _editor = null;
            _connectFrom = null;
            _connecting = false;
            _compose = false;
          });
          ref.invalidate(topologyProvider(widget.topologyId));
        }
      } else {
        _showError(error);
      }
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _showValidation(ValidationReportDto report) async {
    if (!mounted) return;
    final errors = report.issues
        .where((issue) => issue.severity == 'error')
        .toList();
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Topology is not valid yet'),
        content: SizedBox(
          width: 520,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final issue in errors.take(8))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    '• ${issue.path.isEmpty ? '' : '${issue.path} — '}${issue.message}',
                  ),
                ),
              if (errors.length > 8)
                Text('and ${errors.length - 8} more issue(s)'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _toggleCompose() async {
    if (!_compose) {
      setState(() {
        _compose = true;
        _zoom = LabScopeZoom.system;
      });
      return;
    }
    final editor = _editor;
    if (editor?.isDirty == true) {
      final discard = await showKoncetConfirm(
        context,
        title: 'Discard unsaved changes?',
        message: 'The topology has edits that are not saved yet. Leaving editing mode drops them.',
        confirmLabel: 'Discard changes',
      );
      if (!discard || !mounted) return;
      setState(() {
        _editor = null;
        _compose = false;
        _connecting = false;
        _connectFrom = null;
      });
      ref.invalidate(topologyProvider(widget.topologyId));
      return;
    }
    setState(() {
      _compose = false;
      _connecting = false;
      _connectFrom = null;
    });
  }

  void _setZoom(LabScopeZoom zoom) {
    if (_zoom == zoom) return;
    setState(() {
      _zoom = zoom;
      if (zoom == LabScopeZoom.internals) {
        final document = _editor?.document;
        if (document != null &&
            (_selectedId == null || document.service(_selectedId!) == null)) {
          _selectedId = document.services.firstOrNull?.id;
        }
      }
    });
  }

  void _openInternals(String serviceId) {
    setState(() {
      _selectedId = serviceId;
      _zoom = LabScopeZoom.internals;
    });
  }

  void _swapEntities(String first, String second) {
    final editor = _editor;
    if (editor == null || first == second) return;
    final firstPos = editor.itemPosition(first);
    final secondPos = editor.itemPosition(second);
    setState(() {
      editor.moveItem(first, secondPos);
      editor.moveItem(second, firstPos);
    });
  }

  void _addEntity(String type) {
    final editor = _editor;
    if (editor == null) return;
    try {
      if (type == 'zone') {
        final id = editor.addZone();
        setState(() {
          _selectedId = id;
          _compose = true;
        });
        return;
      }
      final zoneId = editor.zones.firstOrNull?.id ?? editor.addZone();
      final id = switch (type) {
        'service' => editor.addService(zoneId: zoneId),
        'node' => editor.addNode(zoneId: zoneId),
        _ => editor.addComponent(type: type, zoneId: zoneId),
      };
      setState(() {
        _selectedId = id;
        _compose = true;
      });
    } on FormatException catch (error) {
      _showError(error.message);
    }
  }

  void _connectTo(String target) {
    final editor = _editor;
    if (editor == null) return;
    final from = _connectFrom;
    if (from == null) {
      setState(() => _connectFrom = target);
      return;
    }
    if (from == target) {
      setState(() => _connectFrom = null);
      return;
    }
    try {
      editor.addEdge(from: from, to: target, kind: _connectKind);
      setState(() {
        _connecting = false;
        _connectFrom = null;
        _selectedId = target;
      });
    } on FormatException catch (error) {
      _showError(error.message);
    }
  }

  Future<void> _deleteSelected() async {
    final editor = _editor;
    final id = _selectedId;
    if (editor == null || id == null) return;
    final name = editor.document.displayName(id) ?? id;
    final confirmed = await showKoncetConfirm(
      context,
      title: 'Remove $name?',
      message: 'Connections and references that depend on it are cleaned up. The change is not saved until you press Save.',
      confirmLabel: 'Remove',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    try {
      editor.removeEntity(id);
      setState(() {
        _selectedId = null;
        _connectFrom = null;
      });
    } on FormatException catch (error) {
      _showError(error.message);
    }
  }

  Future<void> _startRun({String? fault}) async {
    setState(() => _busy = true);
    try {
      if (_editor?.isDirty == true) {
        final saved = await _save(announce: false);
        if (!saved) {
          if (mounted) setState(() => _busy = false);
          return;
        }
      }
      final detail = await ref.read(topologyProvider(widget.topologyId).future);
      final document = TopologyDocument.parse(detail.topologyJson);
      final config = _runConfigFor(document, fault);
      if (fault != null && config.faults.isEmpty) {
        setState(() => _busy = false);
        _showError(
          'This topology has no matching target for the selected failure.',
        );
        return;
      }
      final handle = await ref
          .read(apiProvider)
          .startTopologyRun(
            topologyId: widget.topologyId,
            seed: _lockedSeed,
            config: config,
          );
      final frame = await ref.read(apiProvider).getActiveTopologyFrame();
      if (!mounted) return;
      setState(() {
        _runId = handle.runId;
        _lockedSeed = handle.seed;
        _lastFaultKey = fault;
        _activeScenarioKey = null;
        _lastAction = fault == null
            ? 'Baseline'
            : 'Fault · ${faultOptions[fault] ?? fault}';
        _firstErrorRequestId = null;
        _frame = frame;
        _requests = const [];
        _events = const [];
        _logs = const [];
        _metrics = const [];
        _compose = false;
        _connecting = false;
        _connectFrom = null;
        _objectives = null;
        _scenarioName = null;
        _busy = false;
      });
      _timer?.cancel();
      _timer = Timer.periodic(
        const Duration(milliseconds: 100),
        (_) => _tick(),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      _showError(error);
    }
  }

  Future<void> _startScenario(String key) async {
    setState(() => _busy = true);
    try {
      final info = await ref.read(apiProvider).getCuratedScenario(key);
      final handle = await ref
          .read(apiProvider)
          .startCuratedScenarioRun(
            topologyId: widget.topologyId,
            key: key,
            seed: _lockedSeed,
          );
      final frame = await ref.read(apiProvider).getActiveTopologyFrame();
      if (!mounted) return;
      setState(() {
        _runId = handle.runId;
        _lockedSeed = handle.seed;
        _lastFaultKey = 'scenario';
        _activeScenarioKey = key;
        _lastAction = 'Scenario · ${info.name}';
        _firstErrorRequestId = null;
        _frame = frame;
        _requests = const [];
        _events = const [];
        _logs = const [];
        _metrics = const [];
        _objectives = null;
        _scenarioName = info.name;
        _compose = false;
        _connecting = false;
        _connectFrom = null;
        _busy = false;
      });
      _timer?.cancel();
      _timer = Timer.periodic(
        const Duration(milliseconds: 100),
        (_) => _tick(),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      _showError(error);
    }
  }

  Future<void> _loadObjectives(String runId) async {
    try {
      final report = await ref
          .read(apiProvider)
          .getTopologyRunObjectives(runId);
      if (!mounted) return;
      setState(() => _objectives = report);
    } catch (_) {
      // A missing verdict never blocks reading the rest of the evidence.
    }
  }

  TopologyRunConfigDto _runConfigFor(TopologyDocument document, String? fault) {
    final service = document.services.firstOrNull;
    final node = document.nodes.firstOrNull;
    final database = document.components
        .where((component) => component.type == 'database')
        .firstOrNull;
    final cache = document.components
        .where((component) => component.type == 'cache')
        .firstOrNull;
    final certificate = document.certificates.firstOrNull;
    final entry = switch (fault) {
      'service' when service != null => TopologyFaultDto(
        atMs: 3_000,
        durationMs: 4_000,
        kind: TopologyFaultKindDto.serviceDown,
        target: service.id,
      ),
      'node' when node != null => TopologyFaultDto(
        atMs: 3_000,
        durationMs: 4_000,
        kind: TopologyFaultKindDto.nodeDown,
        target: node.id,
      ),
      'database' when database != null => TopologyFaultDto(
        atMs: 3_000,
        durationMs: 4_000,
        kind: TopologyFaultKindDto.databaseLatency,
        target: database.id,
        value: 300,
      ),
      'cache' when cache != null => TopologyFaultDto(
        atMs: 3_000,
        durationMs: 4_000,
        kind: TopologyFaultKindDto.cacheFlush,
        target: cache.id,
      ),
      'network' when service != null => TopologyFaultDto(
        atMs: 3_000,
        durationMs: 4_000,
        kind: TopologyFaultKindDto.networkDeny,
        target: service.id,
      ),
      'tls' when certificate != null => TopologyFaultDto(
        atMs: 3_000,
        durationMs: 4_000,
        kind: TopologyFaultKindDto.certificateExpiry,
        target: certificate.id,
      ),
      _ => null,
    };
    return TopologyRunConfigDto(
      maxSimSeconds: 30,
      requestsPerSecond: 10,
      warmupMs: 200,
      faults: entry == null ? const [] : [entry],
    );
  }

  Future<void> _tick() async {
    if (_ticking || _runId == null) return;
    _ticking = true;
    try {
      final update = await ref.read(apiProvider).advanceTopologyRun(100);
      if (!mounted || update == null) return;
      final finishedRunId = update.finalised ? _runId : null;
      setState(() {
        _frame = update.frame;
        if (update.requests.isNotEmpty) {
          _requests = [
            ...update.requests.reversed,
            ..._requests,
          ].take(200).toList();
        }
        if (update.events.isNotEmpty) {
          _events = [...update.events.reversed, ..._events].take(500).toList();
        }
        if (update.logs.isNotEmpty) {
          _logs = [...update.logs.reversed, ..._logs].take(1000).toList();
        }
        if (update.metrics.isNotEmpty) {
          _metrics = [
            ...update.metrics.reversed,
            ..._metrics,
          ].take(1000).toList();
        }
        if (update.finalised) {
          _runId = null;
        }
      });
      if (update.finalised) {
        _timer?.cancel();
        _timer = null;
        if (finishedRunId != null) {
          await _loadObjectives(finishedRunId);
        }
      }
    } catch (error) {
      _timer?.cancel();
      _timer = null;
      if (mounted) _showError(error);
    } finally {
      _ticking = false;
    }
  }

  Future<void> _pauseOrResume() async {
    final runId = _runId;
    if (runId == null) return;
    try {
      final update = (_frame?.paused ?? false)
          ? await ref.read(apiProvider).resumeTopologyRun(runId)
          : await ref.read(apiProvider).pauseTopologyRun(runId);
      if (!mounted) return;
      setState(() => _frame = update.frame);
    } catch (error) {
      if (mounted) _showError(error);
    }
  }

  Future<void> _stop() async {
    final runId = _runId;
    if (runId == null) return;
    try {
      final update = await ref.read(apiProvider).stopTopologyRun(runId);
      _timer?.cancel();
      _timer = null;
      if (!mounted) return;
      setState(() {
        _frame = update.frame;
        _runId = null;
      });
      await _loadObjectives(runId);
    } catch (error) {
      if (mounted) _showError(error);
    }
  }

  Future<void> _setSpeed(int speed) async {
    final runId = _runId;
    if (runId == null) return;
    try {
      final update = await ref
          .read(apiProvider)
          .setTopologyRunSpeed(runId, speed);
      if (!mounted) return;
      setState(() => _frame = update.frame);
    } catch (error) {
      if (mounted) _showError(error);
    }
  }

  RunBaseline? get _currentBaseline {
    final frame = _frame;
    if (frame == null) return null;
    return RunBaseline.capture(
      seed: _lockedSeed ?? '—',
      label: _lastAction ?? 'Run',
      snapshot: frame.snapshot,
      requests: _requests,
    );
  }

  void _lockBaseline() {
    final current = _currentBaseline;
    if (current == null) return;
    setState(() => _baseline = current);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'Baseline locked · ${current.label} · seed ${current.seed}',
          ),
        ),
      );
  }

  Future<void> _runBaseline() => _startRun();

  Future<void> _rerunSameSeed() async {
    final scenarioKey = _activeScenarioKey;
    if (scenarioKey != null) {
      await _startScenario(scenarioKey);
    } else {
      await _startRun(fault: _lastFaultKey);
    }
  }

  void _jumpToFirstError() {
    final failed = _requests.where((request) => request.status != 200).toList()
      ..sort((a, b) => a.atMs.compareTo(b.atMs));
    if (failed.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('No failing request in this run.')),
        );
      return;
    }
    final first = failed.first;
    final targetId =
        first.serviceId ?? first.hops.map((hop) => hop.componentId).firstOrNull;
    setState(() {
      _firstErrorRequestId = first.id;
      _drawerOpen = true;
      _drawerTab = 3;
      _inspectorOpen = true;
      if (targetId != null) _selectedId = targetId;
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'First error: ${first.status} ${first.host}${first.path} · ${first.outcome}',
          ),
        ),
      );
  }

  String? get _scenarioDurationLabel {
    final meta = curatedScenarioMeta[_activeScenarioKey ?? widget.scenarioKey];
    if (meta != null) return '${meta.durationSeconds}s';
    if (_frame != null) return '30s';
    return null;
  }

  String? get _scenarioFaultsLabel {
    if (_activeScenarioKey != null || widget.scenarioKey != null) {
      final meta =
          curatedScenarioMeta[_activeScenarioKey ?? widget.scenarioKey];
      return meta?.faultLabel;
    }
    if (_lastFaultKey != null) return faultOptions[_lastFaultKey];
    return _frame != null ? 'None' : null;
  }

  void _showError(Object error) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(error.toString())));
  }

  @override
  Widget build(BuildContext context) {
    final topology = ref.watch(topologyProvider(widget.topologyId));
    return topology.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (error, stack) => Scaffold(
        appBar: AppBar(title: const Text('Topology')),
        body: KoncetErrorState(
          title: 'Topology could not be loaded',
          message: error.toString(),
          onRetry: () => ref.invalidate(topologyProvider(widget.topologyId)),
        ),
      ),
      data: (detail) {
        final editor = _ensureEditor(detail);
        final document = editor.document;
        final scenarioKey = widget.scenarioKey;
        if (scenarioKey != null && !_scenarioStartRequested && !_active) {
          _scenarioStartRequested = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _startScenario(scenarioKey);
          });
        }
        return Scaffold(
          appBar: _buildAppBar(context, detail, editor),
          body: Column(
            children: [
              LabScopeBar(
                zoom: _zoom,
                onChanged: _setZoom,
                seed:
                    _lockedSeed ??
                    curatedScenarioMeta[widget.scenarioKey]?.seed,
                durationLabel: _scenarioDurationLabel,
                faultsLabel: _scenarioFaultsLabel,
                lastAction: _lastAction,
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final inspectorWidth = constraints.maxWidth >= 1440
                        ? 380.0
                        : 340.0;
                    final diagnosis = _diagnose(_frame, _requests);
                    final composing = _compose && !_active;
                    void selectEntity(String id) {
                      if (composing && _connecting) {
                        _connectTo(id);
                      } else {
                        setState(() => _selectedId = id);
                      }
                    }

                    Widget center;
                    if (_showList) {
                      center = _TopologyList(
                        document: document,
                        frame: _frame,
                        selectedId: _selectedId,
                        onSelect: selectEntity,
                      );
                    } else {
                      center = switch (_zoom) {
                        LabScopeZoom.system => Stack(
                          children: [
                            Positioned.fill(
                              child: SystemBoard(
                                document: document,
                                frame: _frame,
                                selectedId: _selectedId,
                                compose: composing,
                                onSelect: selectEntity,
                                onSwap: composing ? _swapEntities : null,
                              ),
                            ),
                            if (composing)
                              Positioned(
                                left: 12,
                                bottom: 12,
                                child: _ComposeBar(
                                  connecting: _connecting,
                                  connectFrom: _connectFrom,
                                  connectKind: _connectKind,
                                  onAdd: _addEntity,
                                  onToggleConnect: () => setState(() {
                                    _connecting = !_connecting;
                                    _connectFrom = null;
                                  }),
                                  onConnectKind: (kind) =>
                                      setState(() => _connectKind = kind),
                                ),
                              ),
                          ],
                        ),
                        LabScopeZoom.dependency => DependencyBoard(
                          document: document,
                          frame: _frame,
                          selectedId: _selectedId,
                          onSelect: selectEntity,
                          onOpenInternals: _openInternals,
                        ),
                        LabScopeZoom.internals => ServiceInternalsView(
                          document: document,
                          frame: _frame,
                          selectedId: _selectedId,
                          events: _events,
                          logs: _logs,
                          metrics: _metrics,
                          requests: _requests,
                          onSelectService: selectEntity,
                          highlightRequestId: _firstErrorRequestId,
                        ),
                      };
                    }

                    return Column(
                      children: [
                        Expanded(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: center),
                              if (_inspectorOpen)
                                SizedBox(
                                  width: inspectorWidth,
                                  child: _Inspector(
                                    document: document,
                                    selectedId: _selectedId,
                                    frame: _frame,
                                    requests: _requests,
                                    diagnosis: diagnosis,
                                    objectives: _objectives,
                                    compose: composing,
                                    editor: composing ? editor : null,
                                    seed: _lockedSeed,
                                    lastAction: _lastAction,
                                    baseline: _baseline,
                                    currentBaseline: _currentBaseline,
                                    running: _active,
                                    busy: _busy,
                                    hasFirstError: _requests.any(
                                      (request) => request.status != 200,
                                    ),
                                    onRunBaseline: _runBaseline,
                                    onLockBaseline: _frame == null
                                        ? null
                                        : _lockBaseline,
                                    onRunFault: (fault) =>
                                        _startRun(fault: fault),
                                    onRerunSameSeed: _rerunSameSeed,
                                    onJumpFirstError: _jumpToFirstError,
                                    onEditorChanged: () => setState(() {}),
                                    onDelete: _deleteSelected,
                                    onClose: () =>
                                        setState(() => _inspectorOpen = false),
                                  ),
                                )
                              else
                                _InspectorStrip(
                                  onOpen: () =>
                                      setState(() => _inspectorOpen = true),
                                ),
                            ],
                          ),
                        ),
                        if (_drawerOpen)
                          _EvidenceDrawer(
                            tab: _drawerTab,
                            onTab: (tab) => setState(() => _drawerTab = tab),
                            onClose: () => setState(() => _drawerOpen = false),
                            events: _events,
                            logs: _logs,
                            metrics: _metrics,
                            requests: _requests,
                            highlightRequestId: _firstErrorRequestId,
                          ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  PreferredSizeWidget _buildAppBar(
    BuildContext context,
    TopologyDetailDto detail,
    TopologyEditor editor,
  ) {
    final theme = Theme.of(context);
    final frame = _frame;
    final status = frame?.stopped == true
        ? 'Stopped'
        : frame?.snapshot.status == TopologyRunStatusDto.completed
        ? 'Completed'
        : frame?.paused == true
        ? 'Paused'
        : _active
        ? 'Running'
        : _compose
        ? editor.isDirty
              ? 'Editing · unsaved'
              : 'Editing'
        : 'Design';
    final tone = frame?.stopped == true
        ? KoncetStatusTone.stopped
        : frame?.snapshot.status == TopologyRunStatusDto.completed
        ? KoncetStatusTone.healthy
        : frame?.paused == true
        ? KoncetStatusTone.warning
        : _active
        ? KoncetStatusTone.active
        : _compose && editor.isDirty
        ? KoncetStatusTone.warning
        : KoncetStatusTone.neutral;
    return AppBar(
      toolbarHeight: 56,
      leading: IconButton(
        tooltip: 'Back to project',
        onPressed: () => context.go('/projects/${detail.projectId}'),
        icon: const Icon(Icons.arrow_back),
      ),
      titleSpacing: 0,
      title: Row(
        children: [
          Flexible(
            child: Text(
              editor.name.isEmpty ? detail.name : editor.name,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            _scenarioName ?? 'Topology',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          tooltip: _showList ? 'Show canvas' : 'Show list',
          onPressed: () => setState(() => _showList = !_showList),
          icon: Icon(
            _showList ? Icons.account_tree_outlined : Icons.table_rows_outlined,
          ),
        ),
        IconButton(
          tooltip: _drawerOpen ? 'Hide evidence' : 'Show evidence',
          onPressed: () => setState(() => _drawerOpen = !_drawerOpen),
          icon: Icon(
            _drawerOpen ? Icons.expand_more : Icons.receipt_long_outlined,
          ),
        ),
        if (!_active) ...[
          const SizedBox(width: 4),
          if (_compose) ...[
            if (editor.isDirty)
              KoncetButton(
                label: 'Save',
                icon: Icons.save_outlined,
                busy: _saving,
                onPressed: _saving ? null : () => _save(),
              ),
            IconButton(
              tooltip: 'Leave editing mode',
              onPressed: _saving ? null : _toggleCompose,
              icon: const Icon(Icons.edit_off_outlined),
            ),
          ] else
            IconButton(
              tooltip: 'Edit topology',
              onPressed: _toggleCompose,
              icon: const Icon(Icons.edit_outlined),
            ),
        ],
        const SizedBox(width: 4),
        KoncetStatusBadge(
          label: status,
          tone: tone,
          dense: true,
          icon: _active ? Icons.bolt : Icons.edit_outlined,
        ),
        const SizedBox(width: 8),
        KoncetSimClock(
          elapsedMs: frame?.snapshot.clockMs ?? 0,
          speed: frame?.speed ?? 1,
          paused: frame?.paused ?? false,
        ),
        const SizedBox(width: 8),
        DropdownButton<int>(
          value: frame?.speed ?? 1,
          underline: const SizedBox.shrink(),
          onChanged: _active
              ? (value) {
                  if (value != null) _setSpeed(value);
                }
              : null,
          items: const [
            DropdownMenuItem(value: 1, child: Text('1×')),
            DropdownMenuItem(value: 2, child: Text('2×')),
            DropdownMenuItem(value: 4, child: Text('4×')),
            DropdownMenuItem(value: 8, child: Text('8×')),
          ],
        ),
        const SizedBox(width: 8),
        if (_active) ...[
          IconButton(
            tooltip: frame?.paused == true ? 'Resume' : 'Pause',
            onPressed: _pauseOrResume,
            icon: Icon(frame?.paused == true ? Icons.play_arrow : Icons.pause),
          ),
          IconButton(
            tooltip: 'Stop run',
            onPressed: _stop,
            icon: const Icon(Icons.stop),
          ),
        ] else ...[
          KoncetButton(
            label: 'Run',
            icon: Icons.play_arrow,
            busy: _busy,
            onPressed: _busy ? null : () => _startRun(),
          ),
          PopupMenuButton<String>(
            tooltip: 'Run with failure',
            enabled: !_busy,
            onSelected: (fault) => _startRun(fault: fault),
            icon: const Icon(Icons.bug_report_outlined),
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'service', child: Text('Service down')),
              PopupMenuItem(value: 'node', child: Text('Node down')),
              PopupMenuItem(value: 'database', child: Text('Database latency')),
              PopupMenuItem(value: 'cache', child: Text('Cache flush')),
              PopupMenuItem(value: 'network', child: Text('Network deny')),
              PopupMenuItem(value: 'tls', child: Text('TLS expiry')),
            ],
          ),
          const SizedBox(width: 8),
        ],
        const SizedBox(width: 8),
        const KoncetSimulatedTag(compact: true),
        const SizedBox(width: 12),
      ],
    );
  }
}

// ignore: unused_element
class _CanvasView extends StatelessWidget {
  const _CanvasView({
    required this.document,
    required this.frame,
    required this.selectedId,
    required this.glow,
    required this.compose,
    required this.connecting,
    required this.connectFrom,
    required this.connectKind,
    required this.onSelect,
    required this.onMoveItem,
    required this.onConnectKind,
    required this.onToggleConnect,
    required this.onAdd,
    required this.onGlow,
  });

  final TopologyDocument document;
  final TopologyRunFrameDto? frame;
  final String? selectedId;
  final Offset? glow;
  final bool compose;
  final bool connecting;
  final String? connectFrom;
  final String connectKind;
  final ValueChanged<String> onSelect;
  final void Function(String id, Offset delta) onMoveItem;
  final ValueChanged<String> onConnectKind;
  final VoidCallback onToggleConnect;
  final ValueChanged<String> onAdd;
  final ValueChanged<Offset?> onGlow;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final layout = _TopologyLayout.compute(document);
    return Stack(
      children: [
        Positioned.fill(
          child: ClipRect(
            child: InteractiveViewer(
              constrained: false,
              panEnabled: !compose,
              boundaryMargin: const EdgeInsets.all(400),
              minScale: 0.4,
              maxScale: 2.0,
              child: MouseRegion(
                onHover: (event) => onGlow(event.localPosition),
                onExit: (_) => onGlow(null),
                child: SizedBox(
                  width: layout.size.width,
                  height: layout.size.height,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _DotGridPainter(
                            color: theme.colorScheme.outlineVariant.withValues(
                              alpha: 0.35,
                            ),
                          ),
                        ),
                      ),
                      if (glow != null)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: CustomPaint(
                              painter: _GlowPainter(
                                position: glow!,
                                color: theme.colorScheme.primary,
                              ),
                            ),
                          ),
                        ),
                      Positioned.fill(
                        child: IgnorePointer(
                          child: CustomPaint(
                            painter: _EdgePainter(
                              document: document,
                              layout: layout,
                              color: theme.colorScheme.outline,
                              accent: theme.colorScheme.primary,
                            ),
                          ),
                        ),
                      ),
                      for (final zone in document.zones)
                        Positioned.fromRect(
                          rect:
                              layout.zones[zone.id] ??
                              Rect.fromLTWH(40, 40, 380, 480),
                          child: _ZoneBox(
                            zone: zone,
                            document: document,
                            frame: frame,
                            selected: selectedId == zone.id,
                            onTap: compose ? () => onSelect(zone.id) : null,
                          ),
                        ),
                      for (final service in document.services)
                        _positioned(
                          layout,
                          service.id,
                          _EntityCard(
                            id: service.id,
                            title: service.name,
                            subtitle:
                                '${service.runtime} · ${service.replicas} replica',
                            icon: Icons.rocket_launch_outlined,
                            selected:
                                selectedId == service.id ||
                                connectFrom == service.id,
                            tone: _serviceTone(frame, service.id),
                            onTap: () => onSelect(service.id),
                            onDrag: compose
                                ? (delta) => onMoveItem(service.id, delta)
                                : null,
                          ),
                        ),
                      for (final component in document.components)
                        _positioned(
                          layout,
                          component.id,
                          _EntityCard(
                            id: component.id,
                            title: component.name,
                            subtitle: component.type.replaceAll('_', ' '),
                            icon: _componentIcon(component.type),
                            selected:
                                selectedId == component.id ||
                                connectFrom == component.id,
                            tone: KoncetStatusTone.info,
                            onTap: () => onSelect(component.id),
                            onDrag: compose
                                ? (delta) => onMoveItem(component.id, delta)
                                : null,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        if (compose)
          Positioned(
            left: 12,
            bottom: 12,
            child: _ComposeBar(
              connecting: connecting,
              connectFrom: connectFrom,
              connectKind: connectKind,
              onAdd: onAdd,
              onToggleConnect: onToggleConnect,
              onConnectKind: onConnectKind,
            ),
          ),
      ],
    );
  }

  static Widget _positioned(_TopologyLayout layout, String id, Widget child) {
    final position = layout.items[id] ?? const Offset(40, 80);
    return Positioned(left: position.dx, top: position.dy, child: child);
  }

  static KoncetStatusTone _serviceTone(
    TopologyRunFrameDto? frame,
    String serviceId,
  ) {
    final service = frame?.snapshot.services
        .where((item) => item.serviceId == serviceId)
        .firstOrNull;
    if (service == null) return KoncetStatusTone.neutral;
    if (service.healthyInstances == 0) return KoncetStatusTone.danger;
    if (frame?.snapshot.status == TopologyRunStatusDto.completed) {
      return service.healthyInstances == service.totalInstances
          ? KoncetStatusTone.healthy
          : KoncetStatusTone.warning;
    }
    if (service.errors > 0) return KoncetStatusTone.warning;
    return KoncetStatusTone.healthy;
  }

  static IconData _componentIcon(String type) {
    switch (type) {
      case 'load_balancer':
        return Icons.alt_route;
      case 'cache':
        return Icons.bolt_outlined;
      case 'database':
        return Icons.storage_outlined;
      case 'dns':
        return Icons.dns_outlined;
      case 'queue':
        return Icons.queue_outlined;
      case 'object_storage':
        return Icons.folder_outlined;
      case 'observability':
        return Icons.monitor_heart_outlined;
      case 'firewall':
        return Icons.shield_outlined;
      default:
        return Icons.widgets_outlined;
    }
  }
}

class _ComposeBar extends StatelessWidget {
  const _ComposeBar({
    required this.connecting,
    required this.connectFrom,
    required this.connectKind,
    required this.onAdd,
    required this.onToggleConnect,
    required this.onConnectKind,
  });

  final bool connecting;
  final String? connectFrom;
  final String connectKind;
  final ValueChanged<String> onAdd;
  final VoidCallback onToggleConnect;
  final ValueChanged<String> onConnectKind;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      elevation: 3,
      borderRadius: BorderRadius.circular(12),
      color: theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                PopupMenuButton<String>(
                  tooltip: 'Add an entity',
                  onSelected: onAdd,
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: 'service', child: Text('Service')),
                    PopupMenuItem(value: 'node', child: Text('Node')),
                    PopupMenuItem(value: 'zone', child: Text('Zone')),
                    PopupMenuDivider(),
                    PopupMenuItem(
                      value: 'load_balancer',
                      child: Text('Load balancer'),
                    ),
                    PopupMenuItem(value: 'cache', child: Text('Cache')),
                    PopupMenuItem(value: 'database', child: Text('Database')),
                    PopupMenuItem(value: 'firewall', child: Text('Firewall')),
                    PopupMenuDivider(),
                    PopupMenuItem(
                      value: 'dns',
                      enabled: false,
                      child: Text('DNS · L2 preview'),
                    ),
                    PopupMenuItem(
                      value: 'queue',
                      enabled: false,
                      child: Text('Queue · L2 preview'),
                    ),
                    PopupMenuItem(
                      value: 'object_storage',
                      enabled: false,
                      child: Text('Object storage · L2 preview'),
                    ),
                    PopupMenuItem(
                      value: 'observability',
                      enabled: false,
                      child: Text('Observability · L2 preview'),
                    ),
                  ],
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.add, size: 18),
                        SizedBox(width: 6),
                        Text('Add'),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                TextButton.icon(
                  onPressed: onToggleConnect,
                  icon: Icon(
                    connecting ? Icons.close : Icons.polyline_outlined,
                    size: 18,
                  ),
                  label: Text(connecting ? 'Cancel' : 'Connect'),
                ),
              ],
            ),
            if (connecting)
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 2, 10, 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      connectFrom == null
                          ? 'Select the source entity'
                          : 'Select the target entity',
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(width: 12),
                    DropdownButton<String>(
                      value: connectKind,
                      underline: const SizedBox.shrink(),
                      isDense: true,
                      onChanged: (value) {
                        if (value != null) onConnectKind(value);
                      },
                      items: const [
                        DropdownMenuItem(
                          value: 'dependency',
                          child: Text('Dependency'),
                        ),
                        DropdownMenuItem(
                          value: 'request',
                          child: Text('Request'),
                        ),
                      ],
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

class _TopologyLayout {
  const _TopologyLayout({
    required this.zones,
    required this.items,
    required this.size,
  });

  final Map<String, Rect> zones;
  final Map<String, Offset> items;
  final Size size;

  static _TopologyLayout compute(TopologyDocument document) {
    final zones = <String, Rect>{};
    final items = <String, Offset>{};
    var x = 40.0;
    for (final zone in document.zones) {
      final rect =
          document.zoneLayouts[zone.id] ?? Rect.fromLTWH(x, 40, 400, 500);
      zones[zone.id] = rect;
      x = math.max(x, rect.right + 40);
    }

    final counts = <String, int>{};
    final entities = <({String id, String zoneId})>[
      for (final service in document.services)
        (id: service.id, zoneId: service.zoneId),
      for (final component in document.components)
        (id: component.id, zoneId: component.zoneId),
    ];
    for (final entity in entities) {
      final zone = zones[entity.zoneId];
      if (zone == null) continue;
      final index = counts[entity.zoneId] ?? 0;
      counts[entity.zoneId] = index + 1;
      final defaultPosition = Offset(
        zone.left + 30 + (index % 2) * 200,
        zone.top + 70 + (index ~/ 2) * 100,
      );
      items[entity.id] = document.itemLayouts[entity.id] ?? defaultPosition;
    }

    var width = 900.0;
    var height = 700.0;
    for (final zone in zones.values) {
      width = math.max(width, zone.right + 200);
      height = math.max(height, zone.bottom + 200);
    }
    for (final item in items.values) {
      width = math.max(width, item.dx + 240);
      height = math.max(height, item.dy + 160);
    }
    return _TopologyLayout(
      zones: zones,
      items: items,
      size: Size(width, height),
    );
  }
}

class _ZoneBox extends StatelessWidget {
  const _ZoneBox({
    required this.zone,
    required this.document,
    required this.frame,
    required this.selected,
    this.onTap,
  });

  final TopologyZone zone;
  final TopologyDocument document;
  final TopologyRunFrameDto? frame;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final nodes = document.nodes
        .where((node) => node.zoneId == zone.id)
        .toList();
    final unhealthy = nodes.where((node) {
      final snapshot = frame?.snapshot.nodes
          .where((item) => item.nodeId == node.id)
          .firstOrNull;
      return snapshot != null && !snapshot.healthy;
    }).length;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerLow.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected
                ? theme.colorScheme.primary
                : theme.colorScheme.outlineVariant,
            width: selected ? 2 : 1,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Align(
            alignment: Alignment.topLeft,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  zone.name,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${nodes.length} node${nodes.length == 1 ? '' : 's'}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (unhealthy > 0) ...[
                  const SizedBox(width: 8),
                  Icon(
                    Icons.warning_amber_rounded,
                    size: 14,
                    color: context.statusColors.foreground(
                      KoncetStatusTone.warning,
                    ),
                  ),
                  Text(
                    '$unhealthy down',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: context.statusColors.foreground(
                        KoncetStatusTone.warning,
                      ),
                    ),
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

class _EntityCard extends StatelessWidget {
  const _EntityCard({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.tone,
    required this.onTap,
    this.onDrag,
  });

  final String id;
  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final KoncetStatusTone tone;
  final VoidCallback onTap;
  final ValueChanged<Offset>? onDrag;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = context.statusColors;
    return GestureDetector(
      key: ValueKey('entity-card-$id'),
      behavior: HitTestBehavior.opaque,
      onPanUpdate: onDrag == null ? null : (details) => onDrag!(details.delta),
      child: Material(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            width: 180,
            height: 78,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selected
                    ? theme.colorScheme.primary
                    : theme.colorScheme.outlineVariant,
                width: selected ? 2 : 1,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 20, color: status.foreground(tone)),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const Spacer(),
                      Row(
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: status.foreground(tone),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            tone == KoncetStatusTone.danger
                                ? 'down'
                                : tone == KoncetStatusTone.warning
                                ? 'degraded'
                                : tone == KoncetStatusTone.healthy
                                ? 'healthy'
                                : 'simulated',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Inspector extends StatelessWidget {
  const _Inspector({
    required this.document,
    required this.selectedId,
    required this.frame,
    required this.requests,
    required this.diagnosis,
    required this.objectives,
    required this.compose,
    required this.editor,
    required this.onEditorChanged,
    required this.onDelete,
    required this.onClose,
    required this.seed,
    required this.lastAction,
    required this.baseline,
    required this.currentBaseline,
    required this.running,
    required this.busy,
    required this.hasFirstError,
    this.onRunBaseline,
    this.onLockBaseline,
    this.onRunFault,
    this.onRerunSameSeed,
    this.onJumpFirstError,
  });

  final TopologyDocument document;
  final String? selectedId;
  final TopologyRunFrameDto? frame;
  final List<TopologyRequestDto> requests;
  final _Diagnosis? diagnosis;
  final ObjectiveReportDto? objectives;
  final bool compose;
  final TopologyEditor? editor;
  final VoidCallback onEditorChanged;
  final VoidCallback onDelete;
  final VoidCallback onClose;
  final String? seed;
  final String? lastAction;
  final RunBaseline? baseline;
  final RunBaseline? currentBaseline;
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
    final service = selectedId == null ? null : document.service(selectedId!);
    final component = selectedId == null
        ? null
        : document.component(selectedId!);
    final node = selectedId == null ? null : document.node(selectedId!);
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        border: Border(
          left: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 6, 10),
            child: Row(
              children: [
                Text('Inspector', style: theme.textTheme.titleSmall),
                const Spacer(),
                IconButton(
                  tooltip: 'Collapse inspector',
                  onPressed: onClose,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: theme.colorScheme.outlineVariant),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (diagnosis != null) ...[
                    KoncetReasonCallout(
                      title: diagnosis!.title,
                      message: diagnosis!.message,
                      tone: diagnosis!.tone,
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (objectives != null) ...[
                    _ObjectivesCard(report: objectives!),
                    const SizedBox(height: 12),
                  ],
                  LearningLoopPanel(
                    seed: seed,
                    lastAction: lastAction,
                    baseline: baseline,
                    current: currentBaseline,
                    running: running,
                    busy: busy,
                    hasFirstError: hasFirstError,
                    onRunBaseline: onRunBaseline,
                    onLockBaseline: onLockBaseline,
                    onRunFault: onRunFault,
                    onRerunSameSeed: onRerunSameSeed,
                    onJumpFirstError: onJumpFirstError,
                  ),
                  const SizedBox(height: 12),
                  if (service != null)
                    _ServiceDetails(
                      service: service,
                      document: document,
                      frame: frame,
                    )
                  else if (component != null)
                    _ComponentDetails(component: component, document: document)
                  else if (node != null)
                    _NodeDetails(node: node)
                  else
                    _TopologySummary(document: document, frame: frame),
                  if (editor != null) ...[
                    const SizedBox(height: 12),
                    _EntityEditorCard(
                      key: ValueKey(selectedId ?? 'topology'),
                      editor: editor!,
                      document: document,
                      selectedId: selectedId,
                      onChanged: onEditorChanged,
                    ),
                  ],
                  const SizedBox(height: 16),
                  _EvidenceList(requests: requests),
                  if (compose && selectedId != null) ...[
                    const SizedBox(height: 12),
                    KoncetButton(
                      label: 'Remove entity',
                      icon: Icons.delete_outline,
                      variant: KoncetButtonVariant.danger,
                      onPressed: onDelete,
                    ),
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

class _ObjectivesCard extends StatelessWidget {
  const _ObjectivesCard({required this.report});

  final ObjectiveReportDto report;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = switch (report.verdict) {
      'passed' => KoncetStatusTone.healthy,
      'failed' => KoncetStatusTone.danger,
      _ => KoncetStatusTone.warning,
    };
    return KoncetSectionCard(
      title: report.scenarioName,
      description: 'Scenario verdict',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              KoncetStatusBadge(label: report.verdict, tone: tone, dense: true),
              const Spacer(),
              Text(
                '${report.met}/${report.total} met',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final objective in report.objectives)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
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
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          objective.description ?? objective.id,
                          style: theme.textTheme.bodySmall,
                        ),
                        Text(
                          '${objective.observed} · target ${objective.target}${objective.required_ ? ' · required' : ''}',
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
        ],
      ),
    );
  }
}

class _EntityEditorCard extends StatelessWidget {
  const _EntityEditorCard({
    super.key,
    required this.editor,
    required this.document,
    required this.selectedId,
    required this.onChanged,
  });

  final TopologyEditor editor;
  final TopologyDocument document;
  final String? selectedId;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final id = selectedId;
    final kind = id == null ? null : editor.kindOf(id);
    final raw = id == null ? null : editor.rawEntity(id);
    if (id == null || kind == null || raw == null) {
      return KoncetSectionCard(
        title: 'Topology settings',
        description: 'The name is saved with the document.',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _EditorField(
              label: 'Name',
              value: editor.name,
              onChanged: (value) {
                if (value.trim().isNotEmpty) {
                  _apply(context, () => editor.rename(value));
                }
              },
            ),
            _EditorField(
              label: 'Description',
              value: editor.description,
              maxLines: 2,
              onChanged: (value) =>
                  _apply(context, () => editor.describe(value)),
            ),
          ],
        ),
      );
    }

    final name = raw['name'] as String? ?? '';
    final zones = editor.zones;
    final zoneId = _zoneOf(raw, kind);
    return KoncetSectionCard(
      title: 'Edit ${_kindLabel(kind)}',
      description: 'Changes stay local until you press Save.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _EditorField(
            label: 'Name',
            value: name,
            onChanged: (value) {
              if (value.trim().isNotEmpty) {
                _apply(context, () => editor.setEntityName(id, value));
              }
            },
          ),
          if (kind != TopologyEntityKind.zone && zones.isNotEmpty) ...[
            _ZoneField(
              zones: zones,
              value: zoneId,
              onChanged: (value) {
                if (value != null) {
                  _apply(context, () => editor.setEntityZone(id, value));
                }
              },
            ),
          ],
          ..._kindFields(context, id, kind, raw),
        ],
      ),
    );
  }

  List<Widget> _kindFields(
    BuildContext context,
    String id,
    TopologyEntityKind kind,
    Map<String, dynamic> raw,
  ) {
    switch (kind) {
      case TopologyEntityKind.zone:
        return [
          _StringField(
            label: 'Kind',
            value: raw['kind'] as String? ?? 'private',
            options: const ['public', 'private', 'data', 'management'],
            onChanged: (value) =>
                _apply(context, () => editor.setZoneKind(id, value)),
          ),
        ];
      case TopologyEntityKind.node:
        return [
          _EditorField(
            label: 'Failure domain',
            value: raw['failure_domain'] as String? ?? 'fd_a',
            onChanged: (value) {
              if (value.trim().isNotEmpty) {
                _apply(context, () => editor.setNodeFailureDomain(id, value));
              }
            },
          ),
        ];
      case TopologyEntityKind.service:
        final replicas = (raw['replicas'] as num?)?.toInt() ?? 1;
        final ports = raw['ports'];
        final port = ports is List && ports.isNotEmpty && ports.first is Map
            ? ((ports.first as Map)['port'] as num?)?.toInt()
            : 8080;
        return [
          Row(
            children: [
              Expanded(
                child: _EditorField(
                  label: 'Replicas',
                  value: '$replicas',
                  numeric: true,
                  onChanged: (value) {
                    final parsed = int.tryParse(value.trim());
                    if (parsed != null && parsed > 0) {
                      _apply(
                        context,
                        () => editor.setServiceReplicas(id, parsed),
                      );
                    }
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _EditorField(
                  label: 'Port',
                  value: '${port ?? 8080}',
                  numeric: true,
                  onChanged: (value) {
                    final parsed = int.tryParse(value.trim());
                    if (parsed != null && parsed > 0 && parsed <= 65535) {
                      _apply(context, () => editor.setServicePort(id, parsed));
                    }
                  },
                ),
              ),
            ],
          ),
          _EditorField(
            label: 'Runtime',
            value: raw['runtime'] as String? ?? 'node-22',
            onChanged: (value) {
              if (value.trim().isNotEmpty) {
                _apply(context, () => editor.setServiceRuntime(id, value));
              }
            },
          ),
          _EditorField(
            label: 'Rate limit (req/s)',
            value: raw['rate_limit_rps']?.toString() ?? '',
            numeric: true,
            onChanged: (value) {
              final trimmed = value.trim();
              if (trimmed.isEmpty) {
                _apply(
                  context,
                  () => editor.mutateEntity(
                    id,
                    (entity) => entity.remove('rate_limit_rps'),
                  ),
                );
                return;
              }
              final parsed = int.tryParse(trimmed);
              if (parsed != null && parsed > 0) {
                _apply(
                  context,
                  () => editor.mutateEntity(
                    id,
                    (entity) => entity['rate_limit_rps'] = parsed,
                  ),
                );
              }
            },
          ),
        ];
      case TopologyEntityKind.component:
        final type = raw['type'] as String? ?? '';
        final config = raw['config'] is Map
            ? raw['config'] as Map
            : const <String, dynamic>{};
        return [
          ..._componentFields(context, id, type, config),
          if (type == 'firewall')
            _StringField(
              label: 'Default policy',
              value: config['default_policy'] as String? ?? 'deny',
              options: const ['deny', 'allow'],
              onChanged: (value) => _apply(
                context,
                () =>
                    editor.setComponentConfigValue(id, 'default_policy', value),
              ),
            ),
        ];
    }
  }

  List<Widget> _componentFields(
    BuildContext context,
    String id,
    String type,
    Map config,
  ) {
    Widget field(String key, String label, {bool decimal = false}) {
      final value = config[key];
      return _EditorField(
        label: label,
        value: value is num ? '$value' : '',
        numeric: true,
        onChanged: (input) {
          if (decimal) {
            final parsed = double.tryParse(input.trim());
            if (parsed != null) {
              _apply(
                context,
                () => editor.setComponentConfigValue(id, key, parsed),
              );
            }
          } else {
            final parsed = int.tryParse(input.trim());
            if (parsed != null) {
              _apply(
                context,
                () => editor.setComponentConfigValue(id, key, parsed),
              );
            }
          }
        },
      );
    }

    Widget poolField(String key, String label) {
      final pool = config['pool'] is Map ? config['pool'] as Map : const {};
      final value = pool[key];
      return _EditorField(
        label: label,
        value: value is num ? '${value.toInt()}' : '',
        numeric: true,
        onChanged: (input) {
          final parsed = int.tryParse(input.trim());
          if (parsed == null) return;
          _apply(context, () {
            editor.mutateEntity(id, (entity) {
              final config = entity['config'];
              if (config is! Map) return;
              final pool = config['pool'];
              if (pool is Map) pool[key] = parsed;
            });
          });
        },
      );
    }

    switch (type) {
      case 'cache':
        return [
          field('capacity_mb', 'Capacity MB'),
          field('default_ttl_s', 'Default TTL (s)'),
        ];
      case 'database':
        return [
          field('storage_gb', 'Storage GB'),
          poolField('max_connections', 'Pool connections'),
          poolField('acquire_timeout_ms', 'Pool acquire (ms)'),
        ];
      case 'queue':
        return [
          field('capacity', 'Capacity'),
          field('max_retries', 'Max retries'),
        ];
      case 'object_storage':
        return [
          field('capacity_gb', 'Capacity GB'),
          field('bandwidth_mbps', 'Bandwidth Mbps', decimal: true),
        ];
      case 'observability':
        return [field('retention_s', 'Retention (s)')];
      case 'dns':
        return [
          _EditorField(
            label: 'Zone',
            value: config['zone'] as String? ?? 'app.koncet.local',
            onChanged: (value) {
              if (value.trim().isNotEmpty) {
                _apply(
                  context,
                  () =>
                      editor.setComponentConfigValue(id, 'zone', value.trim()),
                );
              }
            },
          ),
        ];
      case 'load_balancer':
        final routes = config['routes'];
        final route = routes is List && routes.isNotEmpty && routes.first is Map
            ? routes.first as Map
            : null;
        if (route == null) return const [];
        void editRoute(void Function(Map<String, dynamic> route) edit) {
          editor.mutateEntity(id, (entity) {
            final entityConfig = entity['config'];
            if (entityConfig is! Map) return;
            final entityRoutes = entityConfig['routes'];
            if (entityRoutes is List &&
                entityRoutes.isNotEmpty &&
                entityRoutes.first is Map) {
              edit(entityRoutes.first as Map<String, dynamic>);
            }
          });
        }

        return [
          _EditorField(
            label: 'Route host',
            value: route['host']?.toString() ?? '',
            onChanged: (value) {
              final trimmed = value.trim();
              if (trimmed.isEmpty) return;
              _apply(context, () {
                editRoute((route) => route['host'] = trimmed);
              });
            },
          ),
          _EditorField(
            label: 'Route path',
            value: route['path']?.toString() ?? '/',
            onChanged: (value) {
              final trimmed = value.trim();
              if (trimmed.isEmpty || !trimmed.startsWith('/')) return;
              _apply(context, () {
                editRoute((route) => route['path'] = trimmed);
              });
            },
          ),
          Row(
            children: [
              Expanded(
                child: _EditorField(
                  label: 'Timeout (ms)',
                  value: route['timeout_ms']?.toString() ?? '2000',
                  numeric: true,
                  onChanged: (value) {
                    final parsed = int.tryParse(value.trim());
                    if (parsed == null || parsed <= 0) return;
                    _apply(context, () {
                      editRoute((route) => route['timeout_ms'] = parsed);
                    });
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _EditorField(
                  label: 'Retries',
                  value: route['retries']?.toString() ?? '0',
                  numeric: true,
                  onChanged: (value) {
                    final parsed = int.tryParse(value.trim());
                    if (parsed == null || parsed < 0 || parsed > 10) return;
                    _apply(context, () {
                      editRoute((route) => route['retries'] = parsed);
                    });
                  },
                ),
              ),
            ],
          ),
        ];
      default:
        return const [];
    }
  }

  void _apply(BuildContext context, VoidCallback action) {
    try {
      action();
      onChanged();
    } on FormatException catch (error) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  static String? _zoneOf(Map<String, dynamic> raw, TopologyEntityKind kind) {
    if (kind == TopologyEntityKind.node) {
      return raw['zone_id'] as String?;
    }
    final placement = raw['placement'];
    if (placement is! Map) return null;
    if (kind == TopologyEntityKind.service) {
      final zoneIds = placement['zone_ids'];
      if (zoneIds is List && zoneIds.isNotEmpty) {
        return zoneIds.first as String?;
      }
      return null;
    }
    return placement['zone_id'] as String?;
  }

  static String _kindLabel(TopologyEntityKind kind) => switch (kind) {
    TopologyEntityKind.zone => 'zone',
    TopologyEntityKind.node => 'node',
    TopologyEntityKind.service => 'service',
    TopologyEntityKind.component => 'component',
  };
}

class _EditorField extends StatelessWidget {
  const _EditorField({
    required this.label,
    required this.value,
    required this.onChanged,
    this.numeric = false,
    this.maxLines = 1,
  });

  final String label;
  final String value;
  final ValueChanged<String> onChanged;
  final bool numeric;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextFormField(
        initialValue: value,
        maxLines: maxLines,
        keyboardType: numeric
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        decoration: InputDecoration(
          labelText: label,
          isDense: true,
          border: const OutlineInputBorder(),
        ),
        onChanged: onChanged,
      ),
    );
  }
}

class _StringField extends StatelessWidget {
  const _StringField({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String label;
  final String value;
  final List<String> options;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DropdownButtonFormField<String>(
        initialValue: options.contains(value) ? value : options.first,
        decoration: InputDecoration(
          labelText: label,
          isDense: true,
          border: const OutlineInputBorder(),
        ),
        items: [
          for (final option in options)
            DropdownMenuItem(value: option, child: Text(option)),
        ],
        onChanged: (next) {
          if (next != null) onChanged(next);
        },
      ),
    );
  }
}

class _ZoneField extends StatelessWidget {
  const _ZoneField({
    required this.zones,
    required this.value,
    required this.onChanged,
  });

  final List<TopologyZone> zones;
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final valid = zones.any((zone) => zone.id == value);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DropdownButtonFormField<String>(
        initialValue: valid ? value : zones.first.id,
        decoration: const InputDecoration(
          labelText: 'Zone',
          isDense: true,
          border: OutlineInputBorder(),
        ),
        items: [
          for (final zone in zones)
            DropdownMenuItem(value: zone.id, child: Text(zone.name)),
        ],
        onChanged: onChanged,
      ),
    );
  }
}

class _ServiceDetails extends StatelessWidget {
  const _ServiceDetails({
    required this.service,
    required this.document,
    required this.frame,
  });

  final TopologyService service;
  final TopologyDocument document;
  final TopologyRunFrameDto? frame;

  @override
  Widget build(BuildContext context) {
    final stats = frame?.snapshot.services
        .where((item) => item.serviceId == service.id)
        .firstOrNull;
    final dependencies = document.edges
        .where((edge) => edge.from == service.id)
        .map((edge) => document.displayName(edge.to) ?? edge.to)
        .toList();
    return KoncetSectionCard(
      title: service.name,
      description: 'Service · ${service.runtime}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _DetailRow(label: 'Replicas', value: '${service.replicas}'),
          _DetailRow(
            label: 'Healthy',
            value: stats == null
                ? '—'
                : '${stats.healthyInstances}/${stats.totalInstances}',
          ),
          _DetailRow(
            label: 'Ports',
            value: service.ports.isEmpty ? 'none' : service.ports.join(', '),
          ),
          _DetailRow(
            label: 'Requests',
            value: stats == null ? '—' : '${stats.requests}',
          ),
          _DetailRow(
            label: 'Errors',
            value: stats == null ? '—' : '${stats.errors}',
          ),
          _DetailRow(
            label: 'Cache',
            value: stats == null
                ? '—'
                : '${stats.cacheHits} hit / ${stats.cacheMisses} miss',
          ),
          _DetailRow(
            label: 'DB queries',
            value: stats == null ? '—' : '${stats.dbQueries}',
          ),
          if (dependencies.isNotEmpty)
            _DetailRow(label: 'Depends on', value: dependencies.join(', ')),
        ],
      ),
    );
  }
}

class _ComponentDetails extends StatelessWidget {
  const _ComponentDetails({required this.component, required this.document});

  final TopologyComponent component;
  final TopologyDocument document;

  @override
  Widget build(BuildContext context) {
    return KoncetSectionCard(
      title: component.name,
      description: component.type.replaceAll('_', ' '),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _DetailRow(label: 'ID', value: component.id),
          _DetailRow(
            label: 'Zone',
            value: document.zone(component.zoneId)?.name ?? component.zoneId,
          ),
        ],
      ),
    );
  }
}

class _NodeDetails extends StatelessWidget {
  const _NodeDetails({required this.node});

  final TopologyNode node;

  @override
  Widget build(BuildContext context) {
    return KoncetSectionCard(
      title: node.name,
      description: 'Logical node',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _DetailRow(label: 'ID', value: node.id),
          _DetailRow(label: 'Zone', value: node.zoneId),
          _DetailRow(label: 'Failure domain', value: node.failureDomain),
        ],
      ),
    );
  }
}

class _TopologySummary extends StatelessWidget {
  const _TopologySummary({required this.document, required this.frame});

  final TopologyDocument document;
  final TopologyRunFrameDto? frame;

  @override
  Widget build(BuildContext context) {
    final counters = frame?.snapshot.counters;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KoncetSectionCard(
          title: 'Topology',
          description: document.description.isEmpty
              ? 'Select a node to inspect it.'
              : document.description,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _DetailRow(label: 'Zones', value: '${document.zones.length}'),
              _DetailRow(label: 'Nodes', value: '${document.nodes.length}'),
              _DetailRow(
                label: 'Services',
                value: '${document.services.length}',
              ),
              _DetailRow(
                label: 'Components',
                value: '${document.components.length}',
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        KoncetSectionCard(
          title: 'Live run',
          description: counters == null
              ? 'Start a run to observe requests.'
              : 'Requests and health from the active topology.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _DetailRow(
                label: 'Clock',
                value: frame == null ? '—' : '${frame!.snapshot.clockMs} ms',
              ),
              _DetailRow(
                label: 'Requests',
                value: counters == null ? '—' : '${counters.requests}',
              ),
              _DetailRow(
                label: 'Succeeded',
                value: counters == null ? '—' : '${counters.succeeded}',
              ),
              _DetailRow(
                label: 'Failed',
                value: counters == null ? '—' : '${counters.failed}',
              ),
              _DetailRow(
                label: 'Cache',
                value: counters == null
                    ? '—'
                    : '${counters.cacheHits} hit / ${counters.cacheMisses} miss',
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _EvidenceList extends StatelessWidget {
  const _EvidenceList({required this.requests});

  final List<TopologyRequestDto> requests;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return KoncetSectionCard(
      title: 'Requests',
      description: requests.isEmpty
          ? 'No requests yet.'
          : 'Newest first. Select a node for details.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final request in requests.take(12))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Icon(
                    request.status == 200
                        ? Icons.check_circle_outline
                        : Icons.error_outline,
                    size: 15,
                    color: request.status == 200
                        ? context.statusColors.foreground(
                            KoncetStatusTone.healthy,
                          )
                        : context.statusColors.foreground(
                            KoncetStatusTone.danger,
                          ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${request.status} · ${request.host}${request.path}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  Text(
                    '${request.latencyMs} ms',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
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

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 108,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(child: Text(value, style: theme.textTheme.bodySmall)),
        ],
      ),
    );
  }
}

class _InspectorStrip extends StatelessWidget {
  const _InspectorStrip({required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onOpen,
      child: Container(
        width: 32,
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerLow,
          border: Border(
            left: BorderSide(color: theme.colorScheme.outlineVariant),
          ),
        ),
        child: Center(
          child: RotatedBox(
            quarterTurns: 3,
            child: Text(
              'Inspector',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Diagnosis {
  const _Diagnosis(this.title, this.message, this.tone);

  final String title;
  final String message;
  final KoncetStatusTone tone;
}

_Diagnosis? _diagnose(
  TopologyRunFrameDto? frame,
  List<TopologyRequestDto> requests,
) {
  if (frame == null) return null;
  if (frame.stopped) {
    return const _Diagnosis(
      'Run stopped',
      'The run ended before its limit. The evidence is preserved in topology history.',
      KoncetStatusTone.stopped,
    );
  }
  final completed = frame.snapshot.status == TopologyRunStatusDto.completed;
  final finalHealthy =
      frame.snapshot.services.isNotEmpty &&
      frame.snapshot.services.every(
        (service) =>
            service.totalInstances > 0 &&
            service.healthyInstances == service.totalInstances,
      );
  if (completed && finalHealthy) {
    if (frame.snapshot.counters.failed > 0) {
      return const _Diagnosis(
        'Recovered with failures',
        'The topology ended healthy, but some requests failed during the run. Open the evidence drawer to see where.',
        KoncetStatusTone.warning,
      );
    }
    return const _Diagnosis(
      'Healthy',
      'The topology completed with no failed requests.',
      KoncetStatusTone.healthy,
    );
  }
  if (completed && !finalHealthy) {
    final unhealthy = frame.snapshot.services
        .where((service) => service.healthyInstances == 0)
        .map((service) => service.serviceId)
        .toList();
    return _Diagnosis(
      'No healthy instance',
      unhealthy.isEmpty
          ? 'The run completed with degraded services. Check node, service, and component faults.'
          : 'Service ${unhealthy.join(', ')} has no healthy replica at the end of the run.',
      KoncetStatusTone.danger,
    );
  }
  final failed = requests.where((request) => request.status != 200).toList();
  if (failed.isEmpty) {
    if (frame.snapshot.counters.failed > 0) {
      return const _Diagnosis(
        'Failures observed',
        'Some requests failed earlier in the run. Open the evidence drawer for the request traces.',
        KoncetStatusTone.warning,
      );
    }
    return const _Diagnosis(
      'Healthy',
      'No failing requests in the current window.',
      KoncetStatusTone.healthy,
    );
  }
  final statuses = failed.map((request) => request.status).toSet();
  if (statuses.contains(403)) {
    return const _Diagnosis(
      'Traffic blocked',
      '403 responses indicate a firewall or network policy denial. Check zone rules and dependency edges.',
      KoncetStatusTone.danger,
    );
  }
  if (statuses.contains(503)) {
    final unhealthy = frame.snapshot.services
        .where((service) => service.healthyInstances == 0)
        .map((service) => service.serviceId)
        .toList();
    return _Diagnosis(
      'No healthy instance',
      unhealthy.isEmpty
          ? 'Requests returned 503. Check node and service faults.'
          : 'Service ${unhealthy.join(', ')} has no healthy replica. Check node/zone faults and service placement.',
      KoncetStatusTone.danger,
    );
  }
  if (statuses.contains(429)) {
    return const _Diagnosis(
      'Requests throttled',
      '429 responses indicate a service rate limit was reached. Check the service rate_limit_rps value.',
      KoncetStatusTone.warning,
    );
  }
  if (statuses.contains(495)) {
    return const _Diagnosis(
      'TLS handshake failed',
      '495 responses indicate a certificate problem (expired, untrusted, or a TLS expiry fault).',
      KoncetStatusTone.danger,
    );
  }
  if (statuses.contains(504)) {
    return const _Diagnosis(
      'Requests timed out',
      'Latency exceeded the route timeout. Check database latency, cache misses, and service saturation.',
      KoncetStatusTone.warning,
    );
  }
  return _Diagnosis(
    'Requests failing',
    '${failed.length} recent requests returned non-200 statuses.',
    KoncetStatusTone.warning,
  );
}

class _TopologyList extends StatelessWidget {
  const _TopologyList({
    required this.document,
    required this.frame,
    required this.selectedId,
    required this.onSelect,
  });

  final TopologyDocument document;
  final TopologyRunFrameDto? frame;
  final String? selectedId;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('List view', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            'Table parity for the canvas. Select a row to inspect it.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              showCheckboxColumn: false,
              columns: const [
                DataColumn(label: Text('Name')),
                DataColumn(label: Text('Kind')),
                DataColumn(label: Text('Health')),
                DataColumn(label: Text('Requests')),
                DataColumn(label: Text('Errors')),
                DataColumn(label: Text('Cache')),
                DataColumn(label: Text('DB')),
              ],
              rows: [
                for (final service in document.services)
                  DataRow(
                    selected: selectedId == service.id,
                    onSelectChanged: (_) => onSelect(service.id),
                    cells: [
                      DataCell(Text(service.name)),
                      const DataCell(Text('service')),
                      DataCell(Text(_serviceHealth(frame, service.id))),
                      DataCell(
                        Text(
                          '${_serviceStats(frame, service.id)?.requests ?? 0}',
                        ),
                      ),
                      DataCell(
                        Text(
                          '${_serviceStats(frame, service.id)?.errors ?? 0}',
                        ),
                      ),
                      DataCell(
                        Text(
                          '${_serviceStats(frame, service.id)?.cacheHits ?? 0}/${_serviceStats(frame, service.id)?.cacheMisses ?? 0}',
                        ),
                      ),
                      DataCell(
                        Text(
                          '${_serviceStats(frame, service.id)?.dbQueries ?? 0}',
                        ),
                      ),
                    ],
                  ),
                for (final component in document.components)
                  DataRow(
                    selected: selectedId == component.id,
                    onSelectChanged: (_) => onSelect(component.id),
                    cells: [
                      DataCell(Text(component.name)),
                      DataCell(Text(component.type.replaceAll('_', ' '))),
                      const DataCell(Text('simulated')),
                      const DataCell(Text('—')),
                      const DataCell(Text('—')),
                      const DataCell(Text('—')),
                      const DataCell(Text('—')),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static TopologyServiceDto? _serviceStats(
    TopologyRunFrameDto? frame,
    String serviceId,
  ) => frame?.snapshot.services
      .where((service) => service.serviceId == serviceId)
      .firstOrNull;

  static String _serviceHealth(TopologyRunFrameDto? frame, String serviceId) {
    final stats = _serviceStats(frame, serviceId);
    if (stats == null) return '—';
    if (stats.healthyInstances == 0) return 'down';
    if (stats.errors > 0) return 'degraded';
    return 'healthy';
  }
}

class _EvidenceDrawer extends StatelessWidget {
  const _EvidenceDrawer({
    required this.tab,
    required this.onTab,
    required this.onClose,
    required this.events,
    required this.logs,
    required this.metrics,
    required this.requests,
    this.highlightRequestId,
  });

  final int tab;
  final ValueChanged<int> onTab;
  final VoidCallback onClose;
  final List<EventDto> events;
  final List<LogDto> logs;
  final List<TopologyMetricDto> metrics;
  final List<TopologyRequestDto> requests;
  final String? highlightRequestId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      height: 238,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        border: Border(
          top: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
            child: Row(
              children: [
                _DrawerTab(
                  label: 'Events ${events.length}',
                  selected: tab == 0,
                  onTap: () => onTab(0),
                ),
                _DrawerTab(
                  label: 'Logs ${logs.length}',
                  selected: tab == 1,
                  onTap: () => onTab(1),
                ),
                _DrawerTab(
                  label: 'Metrics ${metrics.length}',
                  selected: tab == 2,
                  onTap: () => onTab(2),
                ),
                _DrawerTab(
                  label: 'Requests ${requests.length}',
                  selected: tab == 3,
                  onTap: () => onTab(3),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Hide evidence',
                  onPressed: onClose,
                  icon: const Icon(Icons.expand_more),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: theme.colorScheme.outlineVariant),
          Expanded(child: _buildBody(context)),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    final theme = Theme.of(context);
    if (tab == 0) {
      if (events.isEmpty) return const _DrawerEmpty(label: 'No events yet.');
      return ListView.builder(
        itemCount: events.length,
        itemBuilder: (context, index) {
          final event = events[index];
          return ListTile(
            dense: true,
            leading: Text(
              '${event.simTimeMs}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            title: Text(event.eventType),
            subtitle: Text(event.severity.name),
          );
        },
      );
    }
    if (tab == 1) {
      if (logs.isEmpty) return const _DrawerEmpty(label: 'No logs yet.');
      return ListView.builder(
        itemCount: logs.length,
        itemBuilder: (context, index) {
          final log = logs[index];
          return ListTile(
            dense: true,
            leading: Text(
              '${log.simTimeMs}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            title: Text(log.message),
            subtitle: Text(log.level.name),
          );
        },
      );
    }
    if (tab == 2) {
      if (metrics.isEmpty) return const _DrawerEmpty(label: 'No metrics yet.');
      return ListView.builder(
        itemCount: metrics.length,
        itemBuilder: (context, index) {
          final metric = metrics[index];
          return ListTile(
            dense: true,
            leading: Text(
              '${metric.simTimeMs}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            title: Text('${metric.entityId} · ${metric.metric}'),
            trailing: Text('${metric.value} ${metric.unit}'),
          );
        },
      );
    }
    if (requests.isEmpty) return const _DrawerEmpty(label: 'No requests yet.');
    return ListView.builder(
      itemCount: requests.length,
      itemBuilder: (context, index) {
        final request = requests[index];
        final highlight = request.id == highlightRequestId;
        return Container(
          color: highlight
              ? context.statusColors.container(KoncetStatusTone.danger)
              : null,
          child: ListTile(
            dense: true,
            leading: Icon(
              request.status == 200
                  ? Icons.check_circle_outline
                  : Icons.error_outline,
              size: 16,
              color: request.status == 200
                  ? context.statusColors.foreground(KoncetStatusTone.healthy)
                  : context.statusColors.foreground(KoncetStatusTone.danger),
            ),
            title: Text(
              '${request.status} ${request.host}${request.path}',
              style: highlight
                  ? const TextStyle(fontWeight: FontWeight.w700)
                  : null,
            ),
            subtitle: Text('${request.outcome} · ${request.latencyMs} ms'),
          ),
        );
      },
    );
  }
}

class _DrawerTab extends StatelessWidget {
  const _DrawerTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: selected
            ? Theme.of(context).colorScheme.primary
            : Theme.of(context).colorScheme.onSurfaceVariant,
        textStyle: Theme.of(context).textTheme.labelMedium,
      ),
      child: Text(label),
    );
  }
}

class _DrawerEmpty extends StatelessWidget {
  const _DrawerEmpty({required this.label});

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

class _DotGridPainter extends CustomPainter {
  _DotGridPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    const step = 24.0;
    for (var x = 0.0; x < size.width; x += step) {
      for (var y = 0.0; y < size.height; y += step) {
        canvas.drawCircle(Offset(x, y), 1.2, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DotGridPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _GlowPainter extends CustomPainter {
  _GlowPainter({required this.position, required this.color});

  final Offset position;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [color.withValues(alpha: 0.08), color.withValues(alpha: 0)],
      ).createShader(Rect.fromCircle(center: position, radius: 140));
    canvas.drawCircle(position, 140, paint);
  }

  @override
  bool shouldRepaint(covariant _GlowPainter oldDelegate) =>
      oldDelegate.position != position || oldDelegate.color != color;
}

class _EdgePainter extends CustomPainter {
  _EdgePainter({
    required this.document,
    required this.layout,
    required this.color,
    required this.accent,
  });

  final TopologyDocument document;
  final _TopologyLayout layout;
  final Color color;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    for (final edge in document.edges) {
      final from = layout.items[edge.from];
      final to = layout.items[edge.to];
      if (from == null || to == null) continue;
      final start = from + const Offset(90, 39);
      final end = to + const Offset(90, 39);
      final paint = Paint()
        ..color = edge.kind == 'request' ? accent : color
        ..strokeWidth = edge.kind == 'request' ? 2 : 1.4
        ..style = PaintingStyle.stroke;
      if (edge.kind != 'request') {
        // A dashed line is drawn as short segments for dependency edges.
        const dash = 6.0;
        final distance = (end - start).distance;
        final direction = (end - start) / distance;
        for (var offset = 0.0; offset < distance; offset += dash * 2) {
          final a = start + direction * offset;
          final b = start + direction * math.min(offset + dash, distance);
          canvas.drawLine(a, b, paint);
        }
      } else {
        canvas.drawLine(start, end, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _EdgePainter oldDelegate) => true;
}
