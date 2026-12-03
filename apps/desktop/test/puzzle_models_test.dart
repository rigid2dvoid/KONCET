import 'package:flutter_test/flutter_test.dart';
import 'package:koncet/src/puzzle/models.dart';

import 'puzzle_fixture.dart';

void main() {
  test('M1 seed parses into the compose state', () {
    final state = fixturePuzzleState();

    expect(state.turn.meta.title, 'Shared Fate');
    expect(state.turn.pieces, hasLength(3));
    expect(state.turn.pointAllowance, 80);
    expect(state.pointsLeft, 80);
    expect(state.validation.isValid, isTrue);
    expect(state.isResolved, isFalse);
  });

  test('runtime sockets expose version and activation state', () {
    final state = fixturePuzzleState();
    final options = state.socketOptions('runtime');

    expect(options, hasLength(2));
    final r1 = options.firstWhere((option) => option.id == 'rt-r1');
    final r2 = options.firstWhere((option) => option.id == 'rt-r2');
    expect(r1.active, isTrue);
    expect(r1.version, 'R1');
    expect(r2.active, isFalse);
    expect(r2.version, 'R2');
    expect(r2.points, 15);
  });

  test('memory upgrade is offered only while not installed', () {
    final state = fixturePuzzleState();
    final memory = state.socketOptions('memory').single;

    expect(memory.active, isTrue);
    expect(memory.upgradeAvailable, isTrue);
    expect(memory.upgradeMb, 256);
    expect(memory.points, 20);
  });

  test('database sockets distinguish shared and dedicated', () {
    final state = fixturePuzzleState();
    final options = state.socketOptions('database');

    final shared = options.firstWhere((option) => option.id == 'db-shared');
    final dedicated = options.firstWhere(
      (option) => option.id == 'db-dedicated',
    );
    expect(shared.active, isTrue);
    expect(shared.capacity, 3);
    expect(dedicated.active, isFalse);
    expect(dedicated.points, 25);
  });

  test('basis points format without trailing noise', () {
    expect(formatBasisPoints(0), '0%');
    expect(formatBasisPoints(7500), '75%');
    expect(formatBasisPoints(7970), '79.7%');
    expect(formatBasisPoints(10000), '100%');
  });
}
