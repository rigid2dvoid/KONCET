import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bridge/api.dart';
import '../state/providers.dart';
import 'models.dart';

/// Owns the M1 turn through the Rust session. Every mutation returns the full
/// canonical state, so the UI never reconstructs loadout rules locally.
class PuzzleController extends AsyncNotifier<PuzzleState> {
  @override
  Future<PuzzleState> build() async {
    final raw = await ref.read(apiProvider).puzzleStartM1();
    return PuzzleState.decode(raw);
  }

  Future<void> _apply(Future<String> Function(KoncetApi api) action) async {
    final raw = await action(ref.read(apiProvider));
    state = AsyncData(PuzzleState.decode(raw));
  }

  Future<void> install(String socketId) =>
      _apply((api) => api.puzzleInstall(socketId));

  Future<void> uninstall(String socketId) =>
      _apply((api) => api.puzzleUninstall(socketId));

  Future<void> bind(String pieceId, String need, String socketId) => _apply(
    (api) => api.puzzleBind(pieceId: pieceId, need: need, socketId: socketId),
  );

  Future<void> unbind(String pieceId, String need) =>
      _apply((api) => api.puzzleUnbind(pieceId: pieceId, need: need));

  Future<void> reset() => _apply((api) => api.puzzleReset());

  Future<void> recompose() => _apply((api) => api.puzzleRecompose());

  Future<void> commit() => _apply((api) => api.puzzleCommit());

  Future<void> submitDiagnosis(String hypothesisId) =>
      _apply((api) => api.puzzleSubmitDiagnosis(hypothesisId));

  Future<void> applyRepair(String repairId) =>
      _apply((api) => api.puzzleApplyRepair(repairId));

  Future<void> restart() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final raw = await ref.read(apiProvider).puzzleStartM1();
      return PuzzleState.decode(raw);
    });
  }
}

final puzzleProvider = AsyncNotifierProvider<PuzzleController, PuzzleState>(
  PuzzleController.new,
);
