import 'dart:convert';

/// Read models for the M1 puzzle turn. The Rust bridge sends one canonical
/// JSON state; these classes are a thin, testable view over it.

Map<String, dynamic> _map(Object? value) => value as Map<String, dynamic>;

List<dynamic> _list(Object? value) => value as List<dynamic>;

String _string(Object? value) => value as String;

int _int(Object? value) => (value as num).toInt();

bool _bool(Object? value) => value as bool;

class PuzzleState {
  const PuzzleState({
    required this.turn,
    required this.loadout,
    required this.phase,
    required this.allocation,
    required this.pointsSpent,
    required this.pointsLeft,
    required this.validation,
    required this.result,
    required this.diagnosis,
    required this.diagnosisOutcome,
    required this.attempt,
    required this.maxAttempts,
  });

  factory PuzzleState.fromJson(Map<String, dynamic> json) => PuzzleState(
    turn: PuzzleTurn.fromJson(_map(json['turn'])),
    loadout: Loadout.fromJson(_map(json['loadout'])),
    phase: _string(json['phase']),
    allocation: json['allocation'] == null
        ? null
        : Allocation.fromJson(_map(json['allocation'])),
    pointsSpent: _int(json['points_spent']),
    pointsLeft: _int(json['points_left']),
    validation: ValidationReport.fromJson(_map(json['validation'])),
    result: json['result'] == null
        ? null
        : TurnResult.fromJson(_map(json['result'])),
    diagnosis: json['diagnosis'] == null
        ? null
        : DiagnosisReport.fromJson(_map(json['diagnosis'])),
    diagnosisOutcome: json['diagnosis_outcome'] == null
        ? null
        : DiagnosisOutcome.fromJson(_map(json['diagnosis_outcome'])),
    attempt: _int(json['attempt']),
    maxAttempts: json['max_attempts'] == null
        ? null
        : _int(json['max_attempts']),
  );

  static PuzzleState decode(String raw) =>
      PuzzleState.fromJson(_map(jsonDecode(raw)));

  final PuzzleTurn turn;
  final Loadout loadout;
  final String phase;
  final Allocation? allocation;
  final int pointsSpent;
  final int pointsLeft;
  final ValidationReport validation;
  final TurnResult? result;
  final DiagnosisReport? diagnosis;
  final DiagnosisOutcome? diagnosisOutcome;
  final int attempt;
  final int? maxAttempts;

  bool get isResolved => phase == 'resolved';

  bool isInstalled(String socketId) =>
      loadout.installs.any((install) => install.socket == socketId);

  Binding? bindingFor(String pieceId, String need) {
    for (final binding in loadout.bindings) {
      if (binding.piece == pieceId && binding.need == need) return binding;
    }
    return null;
  }

  PlacedPiece? placedPiece(String pieceId) {
    final allocation = this.allocation;
    if (allocation == null) return null;
    for (final piece in allocation.placed) {
      if (piece.id == pieceId) return piece;
    }
    return null;
  }

  bool isPieceOnline(String pieceId) => placedPiece(pieceId) != null;

  bool socketHasIssue(String socketId) => validation.issues.any(
    (issue) => issue.path.contains(socketId) && issue.isError,
  );

  bool pieceHasIssue(String pieceId) => validation.issues.any(
    (issue) => issue.path.contains(pieceId) && issue.isError,
  );

  List<SocketOption> socketOptions(String need) {
    final options = <SocketOption>[];
    switch (need) {
      case 'runtime':
        for (final socket in turn.sockets.runtime) {
          options.add(
            SocketOption(
              id: socket.id,
              kind: need,
              label: '${socket.version} · ${socket.id}',
              active: socket.active || isInstalled(socket.id),
              points: socket.installPoints,
              capacity: socket.capacity,
              used:
                  allocation?.placed
                      .where((piece) => piece.runtimeSocket == socket.id)
                      .length ??
                  0,
              version: socket.version,
            ),
          );
        }
      case 'port':
        for (final socket in turn.sockets.ports) {
          options.add(
            SocketOption(
              id: socket.id,
              kind: need,
              label: 'Port ${socket.port}',
              active: true,
              points: 0,
              capacity: 1,
              used:
                  allocation?.placed
                      .where((piece) => piece.portSocket == socket.id)
                      .length ??
                  0,
            ),
          );
        }
      case 'memory':
        for (final socket in turn.sockets.memory) {
          options.add(
            SocketOption(
              id: socket.id,
              kind: need,
              label: '${socket.capacityMb} MB',
              active: true,
              points: socket.upgrade?.points ?? 0,
              capacity: allocation?.memoryCapacityMb ?? socket.capacityMb,
              used: allocation?.memoryUsedMb ?? 0,
              upgradeAvailable:
                  socket.upgrade != null && !isInstalled(socket.id),
              upgradeMb: socket.upgrade?.mb,
            ),
          );
        }
      case 'database':
        for (final socket in turn.sockets.database) {
          options.add(
            SocketOption(
              id: socket.id,
              kind: need,
              label: socket.mode == 'shared'
                  ? 'Shared DB · ${socket.capacity}'
                  : 'Dedicated DB',
              active: socket.active || isInstalled(socket.id),
              points: socket.points,
              capacity: socket.capacity,
              used:
                  allocation?.placed
                      .where((piece) => piece.databaseSocket == socket.id)
                      .length ??
                  0,
            ),
          );
        }
    }
    return options;
  }
}

class PuzzleTurn {
  const PuzzleTurn({
    required this.schemaVersion,
    required this.seed,
    required this.meta,
    required this.pointAllowance,
    required this.pieces,
    required this.sockets,
    required this.opsPer128Mb,
    required this.events,
    required this.targets,
  });

  factory PuzzleTurn.fromJson(Map<String, dynamic> json) => PuzzleTurn(
    schemaVersion: _int(json['schema_version']),
    seed: _string(json['seed']),
    meta: TurnMeta.fromJson(_map(json['turn'])),
    pointAllowance: _int(json['point_allowance']),
    pieces: _list(json['pieces'])
        .map((value) => AppPiece.fromJson(_map(value)))
        .toList(),
    sockets: SocketSet.fromJson(_map(json['sockets'])),
    opsPer128Mb: _int(_map(json['point_costs'])['ops_per_128mb']),
    events: _list(json['events'])
        .map((value) => TurnEvent.fromJson(_map(value)))
        .toList(),
    targets: TurnTargets.fromJson(_map(json['targets'])),
  );

  final int schemaVersion;
  final String seed;
  final TurnMeta meta;
  final int pointAllowance;
  final List<AppPiece> pieces;
  final SocketSet sockets;
  final int opsPer128Mb;
  final List<TurnEvent> events;
  final TurnTargets targets;

  AppPiece? piece(String id) {
    for (final piece in pieces) {
      if (piece.id == id) return piece;
    }
    return null;
  }

  List<String> requiredNeeds(AppPiece piece, {bool includePort = true}) => [
    'runtime',
    'memory',
    if (includePort && piece.needs.port != null) 'port',
    if (piece.needs.database) 'database',
  ];
}

class TurnMeta {
  const TurnMeta({
    required this.index,
    required this.title,
    required this.resolveSeconds,
  });

  factory TurnMeta.fromJson(Map<String, dynamic> json) => TurnMeta(
    index: _int(json['index']),
    title: _string(json['title']),
    resolveSeconds: _int(json['resolve_seconds']),
  );

  final int index;
  final String title;
  final int resolveSeconds;
}

class AppPiece {
  const AppPiece({
    required this.id,
    required this.name,
    required this.weight,
    required this.needs,
  });

  factory AppPiece.fromJson(Map<String, dynamic> json) => AppPiece(
    id: _string(json['id']),
    name: _string(json['name']),
    weight: _int(json['weight']),
    needs: PieceNeeds.fromJson(_map(json['needs'])),
  );

  final String id;
  final String name;
  final int weight;
  final PieceNeeds needs;
}

class PieceNeeds {
  const PieceNeeds({
    required this.runtime,
    required this.port,
    required this.memoryMb,
    required this.database,
  });

  factory PieceNeeds.fromJson(Map<String, dynamic> json) => PieceNeeds(
    runtime: _string(json['runtime']),
    port: json['port'] == null ? null : _int(json['port']),
    memoryMb: _int(json['memory_mb']),
    database: _string(json['database'] ?? 'none') == 'required',
  );

  final String runtime;
  final int? port;
  final int memoryMb;
  final bool database;
}

class SocketSet {
  const SocketSet({
    required this.runtime,
    required this.ports,
    required this.memory,
    required this.database,
  });

  factory SocketSet.fromJson(Map<String, dynamic> json) => SocketSet(
    runtime: _list(json['runtime'])
        .map((value) => RuntimeSocket.fromJson(_map(value)))
        .toList(),
    ports: _list(json['ports'])
        .map((value) => PortSocket.fromJson(_map(value)))
        .toList(),
    memory: _list(json['memory'])
        .map((value) => MemorySocket.fromJson(_map(value)))
        .toList(),
    database: _list(json['database'])
        .map((value) => DatabaseSocket.fromJson(_map(value)))
        .toList(),
  );

  final List<RuntimeSocket> runtime;
  final List<PortSocket> ports;
  final List<MemorySocket> memory;
  final List<DatabaseSocket> database;
}

class RuntimeSocket {
  const RuntimeSocket({
    required this.id,
    required this.version,
    required this.capacity,
    required this.active,
    required this.installPoints,
  });

  factory RuntimeSocket.fromJson(Map<String, dynamic> json) => RuntimeSocket(
    id: _string(json['id']),
    version: _string(json['version']),
    capacity: _int(json['capacity']),
    active: _bool(json['active']),
    installPoints: _int(json['install_points']),
  );

  final String id;
  final String version;
  final int capacity;
  final bool active;
  final int installPoints;
}

class PortSocket {
  const PortSocket({required this.id, required this.port});

  factory PortSocket.fromJson(Map<String, dynamic> json) =>
      PortSocket(id: _string(json['id']), port: _int(json['port']));

  final String id;
  final int port;
}

class MemorySocket {
  const MemorySocket({
    required this.id,
    required this.capacityMb,
    required this.upgrade,
  });

  factory MemorySocket.fromJson(Map<String, dynamic> json) => MemorySocket(
    id: _string(json['id']),
    capacityMb: _int(json['capacity_mb']),
    upgrade: json['upgrade'] == null
        ? null
        : MemoryUpgrade.fromJson(_map(json['upgrade'])),
  );

  final String id;
  final int capacityMb;
  final MemoryUpgrade? upgrade;
}

class MemoryUpgrade {
  const MemoryUpgrade({
    required this.mb,
    required this.points,
    required this.max,
  });

  factory MemoryUpgrade.fromJson(Map<String, dynamic> json) => MemoryUpgrade(
    mb: _int(json['mb']),
    points: _int(json['points']),
    max: _int(json['max']),
  );

  final int mb;
  final int points;
  final int max;
}

class DatabaseSocket {
  const DatabaseSocket({
    required this.id,
    required this.mode,
    required this.capacity,
    required this.active,
    required this.points,
  });

  factory DatabaseSocket.fromJson(Map<String, dynamic> json) => DatabaseSocket(
    id: _string(json['id']),
    mode: _string(json['mode']),
    capacity: _int(json['capacity']),
    active: _bool(json['active']),
    points: _int(json['points']),
  );

  final String id;
  final String mode;
  final int capacity;
  final bool active;
  final int points;
}

class TurnTargets {
  const TurnTargets({
    required this.uptime,
    required this.flow,
    required this.pointsLeft,
  });

  factory TurnTargets.fromJson(Map<String, dynamic> json) => TurnTargets(
    uptime: _int(json['uptime']),
    flow: _int(json['flow']),
    pointsLeft: _int(json['points_left']),
  );

  final int uptime;
  final int flow;
  final int pointsLeft;
}

class TurnEvent {
  const TurnEvent({
    required this.kind,
    required this.id,
    required this.target,
    required this.startS,
    required this.endS,
    required this.offeredPercent,
    required this.availabilityPercent,
  });

  factory TurnEvent.fromJson(Map<String, dynamic> json) => TurnEvent(
    kind: _string(json['kind']),
    id: _string(json['id']),
    target: _string(json['target']),
    startS: _int(json['start_s']),
    endS: _int(json['end_s']),
    offeredPercent: json['offered_percent'] == null
        ? null
        : _int(json['offered_percent']),
    availabilityPercent: json['availability_percent'] == null
        ? null
        : _int(json['availability_percent']),
  );

  final String kind;
  final String id;
  final String target;
  final int startS;
  final int endS;
  final int? offeredPercent;
  final int? availabilityPercent;

  String get title => switch (kind) {
    'traffic_surge' => 'Traffic surge · $target',
    'db_latency_spike' => 'Database latency · $target',
    _ => kind,
  };

  String get detail => switch (kind) {
    'traffic_surge' =>
      'Offered load ${offeredPercent ?? 100}% from ${startS}s to ${endS}s',
    'db_latency_spike' =>
      'Availability ${availabilityPercent ?? 100}% from ${startS}s to ${endS}s',
    _ => '${startS}s–${endS}s',
  };
}

class Loadout {
  const Loadout({required this.installs, required this.bindings});

  factory Loadout.fromJson(Map<String, dynamic> json) => Loadout(
    installs: _list(json['installs'])
        .map((value) => InstallAction.fromJson(_map(value)))
        .toList(),
    bindings: _list(json['bindings'])
        .map((value) => Binding.fromJson(_map(value)))
        .toList(),
  );

  final List<InstallAction> installs;
  final List<Binding> bindings;
}

class InstallAction {
  const InstallAction({required this.kind, required this.socket});

  factory InstallAction.fromJson(Map<String, dynamic> json) => InstallAction(
    kind: _string(json['kind']),
    socket: _string(json['socket']),
  );

  final String kind;
  final String socket;
}

class Binding {
  const Binding({
    required this.piece,
    required this.need,
    required this.socket,
  });

  factory Binding.fromJson(Map<String, dynamic> json) => Binding(
    piece: _string(json['piece']),
    need: _string(json['need']),
    socket: _string(json['socket']),
  );

  final String piece;
  final String need;
  final String socket;
}

class Allocation {
  const Allocation({
    required this.placed,
    required this.pointsSpent,
    required this.pointsLeft,
    required this.memoryCapacityMb,
    required this.memoryUsedMb,
    required this.activeRuntime,
    required this.activeDatabase,
  });

  factory Allocation.fromJson(Map<String, dynamic> json) => Allocation(
    placed: _list(json['placed'])
        .map((value) => PlacedPiece.fromJson(_map(value)))
        .toList(),
    pointsSpent: _int(json['points_spent']),
    pointsLeft: _int(json['points_left']),
    memoryCapacityMb: _int(json['memory_capacity_mb']),
    memoryUsedMb: _int(json['memory_used_mb']),
    activeRuntime: _map(json['active_runtime'])
        .map((key, value) => MapEntry(key, _string(value))),
    activeDatabase: _list(json['active_database'])
        .map((value) => _string(value))
        .toList(),
  );

  final List<PlacedPiece> placed;
  final int pointsSpent;
  final int pointsLeft;
  final int memoryCapacityMb;
  final int memoryUsedMb;
  final Map<String, String> activeRuntime;
  final List<String> activeDatabase;

  bool runtimeActive(String socketId) => activeRuntime.containsKey(socketId);

  bool databaseActive(String socketId) => activeDatabase.contains(socketId);
}

class PlacedPiece {
  const PlacedPiece({
    required this.id,
    required this.weight,
    required this.memoryMb,
    required this.runtimeSocket,
    required this.portSocket,
    required this.memorySocket,
    required this.databaseSocket,
  });

  factory PlacedPiece.fromJson(Map<String, dynamic> json) => PlacedPiece(
    id: _string(json['id']),
    weight: _int(json['weight']),
    memoryMb: _int(json['memory_mb']),
    runtimeSocket: _string(json['runtime_socket']),
    portSocket: json['port_socket'] == null
        ? null
        : _string(json['port_socket']),
    memorySocket: _string(json['memory_socket']),
    databaseSocket: json['database_socket'] == null
        ? null
        : _string(json['database_socket']),
  );

  final String id;
  final int weight;
  final int memoryMb;
  final String runtimeSocket;
  final String? portSocket;
  final String memorySocket;
  final String? databaseSocket;
}

class ValidationReport {
  const ValidationReport({required this.issues});

  factory ValidationReport.fromJson(Map<String, dynamic> json) =>
      ValidationReport(
        issues: _list(json['issues'])
            .map((value) => ValidationIssue.fromJson(_map(value)))
            .toList(),
      );

  final List<ValidationIssue> issues;

  bool get isValid => !issues.any((issue) => issue.isError);

  List<ValidationIssue> get errors =>
      issues.where((issue) => issue.isError).toList();

  List<ValidationIssue> get warnings =>
      issues.where((issue) => !issue.isError).toList();
}

class ValidationIssue {
  const ValidationIssue({
    required this.code,
    required this.path,
    required this.message,
    required this.severity,
  });

  factory ValidationIssue.fromJson(Map<String, dynamic> json) =>
      ValidationIssue(
        code: _string(json['code']),
        path: _string(json['path']),
        message: _string(json['message']),
        severity: _string(json['severity']),
      );

  final String code;
  final String path;
  final String message;
  final String severity;

  bool get isError => severity == 'error';
}

class TurnResult {
  const TurnResult({
    required this.uptime,
    required this.flow,
    required this.pointsSpent,
    required this.pointsLeft,
    required this.targetsMet,
    required this.targetsTotal,
    required this.primaryReason,
    required this.pieces,
    required this.samples,
    required this.events,
  });

  factory TurnResult.fromJson(Map<String, dynamic> json) => TurnResult(
    uptime: _int(json['uptime']),
    flow: _int(json['flow']),
    pointsSpent: _int(json['points_spent']),
    pointsLeft: _int(json['points_left']),
    targetsMet: _int(json['targets_met']),
    targetsTotal: _int(json['targets_total']),
    primaryReason: json['primary_reason'] == null
        ? null
        : _string(json['primary_reason']),
    pieces: _list(json['pieces'])
        .map((value) => PieceResult.fromJson(_map(value)))
        .toList(),
    samples: _list(json['samples'])
        .map((value) => MeterSample.fromJson(_map(value)))
        .toList(),
    events: _list(json['events'])
        .map((value) => ResolvedEvent.fromJson(_map(value)))
        .toList(),
  );

  final int uptime;
  final int flow;
  final int pointsSpent;
  final int pointsLeft;
  final int targetsMet;
  final int targetsTotal;
  final String? primaryReason;
  final List<PieceResult> pieces;
  final List<MeterSample> samples;
  final List<ResolvedEvent> events;
}

class PieceResult {
  const PieceResult({
    required this.piece,
    required this.weight,
    required this.placed,
    required this.availability,
    required this.flow,
  });

  factory PieceResult.fromJson(Map<String, dynamic> json) => PieceResult(
    piece: _string(json['piece']),
    weight: _int(json['weight']),
    placed: _bool(json['placed']),
    availability: _int(json['availability']),
    flow: _int(json['flow']),
  );

  final String piece;
  final int weight;
  final bool placed;
  final int availability;
  final int flow;
}

class MeterSample {
  const MeterSample({
    required this.atS,
    required this.uptime,
    required this.flow,
  });

  factory MeterSample.fromJson(Map<String, dynamic> json) => MeterSample(
    atS: _int(json['at_s']),
    uptime: _int(json['uptime']),
    flow: _int(json['flow']),
  );

  final int atS;
  final int uptime;
  final int flow;
}

class ResolvedEvent {
  const ResolvedEvent({
    required this.id,
    required this.kind,
    required this.atS,
    required this.message,
  });

  factory ResolvedEvent.fromJson(Map<String, dynamic> json) => ResolvedEvent(
    id: _string(json['id']),
    kind: _string(json['kind']),
    atS: _int(json['at_s']),
    message: _string(json['message']),
  );

  final String id;
  final String kind;
  final int atS;
  final String message;
}

class DiagnosisReport {
  const DiagnosisReport({
    required this.active,
    required this.symptom,
    required this.evidence,
    required this.hypotheses,
    required this.repairs,
    required this.correctHypothesis,
    required this.explanation,
  });

  factory DiagnosisReport.fromJson(Map<String, dynamic> json) =>
      DiagnosisReport(
        active: _bool(json['active']),
        symptom: _string(json['symptom']),
        evidence: _list(json['evidence'])
            .map((value) => EvidenceItem.fromJson(_map(value)))
            .toList(),
        hypotheses: _list(json['hypotheses'])
            .map((value) => Hypothesis.fromJson(_map(value)))
            .toList(),
        repairs: _list(json['repairs'])
            .map((value) => RepairOption.fromJson(_map(value)))
            .toList(),
        correctHypothesis: json['correct_hypothesis'] == null
            ? null
            : _string(json['correct_hypothesis']),
        explanation: _string(json['explanation']),
      );

  final bool active;
  final String symptom;
  final List<EvidenceItem> evidence;
  final List<Hypothesis> hypotheses;
  final List<RepairOption> repairs;
  final String? correctHypothesis;
  final String explanation;
}

class EvidenceItem {
  const EvidenceItem({
    required this.id,
    required this.source,
    required this.atS,
    required this.message,
  });

  factory EvidenceItem.fromJson(Map<String, dynamic> json) => EvidenceItem(
    id: _string(json['id']),
    source: _string(json['source']),
    atS: json['at_s'] == null ? null : _int(json['at_s']),
    message: _string(json['message']),
  );

  final String id;
  final String source;
  final int? atS;
  final String message;
}

class Hypothesis {
  const Hypothesis({required this.id, required this.label});

  factory Hypothesis.fromJson(Map<String, dynamic> json) =>
      Hypothesis(id: _string(json['id']), label: _string(json['label']));

  final String id;
  final String label;
}

class RepairOption {
  const RepairOption({
    required this.id,
    required this.label,
    required this.points,
    required this.effect,
    required this.targetPiece,
    required this.socket,
  });

  factory RepairOption.fromJson(Map<String, dynamic> json) => RepairOption(
    id: _string(json['id']),
    label: _string(json['label']),
    points: _int(json['points']),
    effect: _string(json['effect']),
    targetPiece: json['target_piece'] == null
        ? null
        : _string(json['target_piece']),
    socket: json['socket'] == null ? null : _string(json['socket']),
  );

  final String id;
  final String label;
  final int points;
  final String effect;
  final String? targetPiece;
  final String? socket;
}

class DiagnosisOutcome {
  const DiagnosisOutcome({
    required this.correct,
    required this.explanation,
    required this.recommendedRepair,
  });

  factory DiagnosisOutcome.fromJson(Map<String, dynamic> json) =>
      DiagnosisOutcome(
        correct: _bool(json['correct']),
        explanation: _string(json['explanation']),
        recommendedRepair: json['recommended_repair'] == null
            ? null
            : _string(json['recommended_repair']),
      );

  final bool correct;
  final String explanation;
  final String? recommendedRepair;
}

class SocketOption {
  const SocketOption({
    required this.id,
    required this.kind,
    required this.label,
    required this.active,
    required this.points,
    required this.capacity,
    required this.used,
    this.upgradeAvailable = false,
    this.upgradeMb,
    this.version,
  });

  final String id;
  final String kind;
  final String label;
  final bool active;
  final int points;
  final int capacity;
  final int used;
  final bool upgradeAvailable;
  final int? upgradeMb;
  final String? version;

  bool get hasCapacity => used < capacity;
}

String formatBasisPoints(int value) {
  final percent = value / 100;
  if (percent == percent.roundToDouble()) {
    return '${percent.toStringAsFixed(0)}%';
  }
  return '${percent.toStringAsFixed(1)}%';
}
