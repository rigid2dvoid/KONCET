import 'dart:convert';
import 'dart:io';

import 'package:koncet/src/puzzle/models.dart';

/// Builds a compose-phase state from the canonical Rust seed asset.
PuzzleState fixturePuzzleState() {
  final turn = jsonDecode(
    File('../../crates/koncet-app/assets/m1_shared_fate.json')
        .readAsStringSync(),
  ) as Map<String, dynamic>;
  return PuzzleState.fromJson({
    'turn': turn,
    'loadout': {'installs': <Object>[], 'bindings': <Object>[]},
    'phase': 'compose',
    'allocation': null,
    'points_spent': 0,
    'points_left': 80,
    'validation': {'issues': <Object>[]},
    'result': null,
    'diagnosis': null,
    'diagnosis_outcome': null,
    'attempt': 0,
    'max_attempts': null,
  });
}
