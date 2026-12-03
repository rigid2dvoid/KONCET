import 'package:flutter_test/flutter_test.dart';
import 'package:koncet/src/puzzle/models.dart';
import 'package:koncet/src/widgets/puzzle_canvas.dart';
import 'package:koncet_ui/koncet_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'puzzle_fixture.dart';

Future<void> pumpCanvas(
  WidgetTester tester, {
  required void Function(String piece, String need, String socket) onBind,
  required void Function(String socket) onInstall,
  required void Function(String piece, String need) onUnbind,
}) async {
  tester.view.physicalSize = const Size(1200, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final PuzzleState state = fixturePuzzleState();
  await tester.pumpWidget(
    MaterialApp(
      theme: koncetTheme(Brightness.light),
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 1000,
            height: 700,
            child: PuzzleCanvas(
              state: state,
              busy: false,
              onBind: (piece, need, socket) async =>
                  onBind(piece, need, socket),
              onUnbind: (piece, need) async => onUnbind(piece, need),
              onInstall: (socket) async => onInstall(socket),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('dragging a plug onto a socket binds it', (tester) async {
    String? bound;
    await pumpCanvas(
      tester,
      onBind: (piece, need, socket) => bound = '$piece|$need|$socket',
      onInstall: (_) {},
      onUnbind: (_, _) {},
    );

    final source = tester.getCenter(
      find.byKey(const ValueKey('plug-auth-memory')),
    );
    final target = tester.getCenter(
      find.byKey(const ValueKey('socket-mem-main')),
    );
    await tester.dragFrom(source, target - source);
    await tester.pumpAndSettle();

    expect(bound, 'auth|memory|mem-main');
  });

  testWidgets('a runtime version mismatch is not a drop target', (
    tester,
  ) async {
    String? bound;
    await pumpCanvas(
      tester,
      onBind: (piece, need, socket) => bound = '$piece|$need|$socket',
      onInstall: (_) {},
      onUnbind: (_, _) {},
    );

    final source = tester.getCenter(
      find.byKey(const ValueKey('plug-auth-runtime')),
    );
    final target = tester.getCenter(find.byKey(const ValueKey('socket-rt-r1')));
    await tester.dragFrom(source, target - source);
    await tester.pumpAndSettle();

    expect(bound, isNull);
  });

  testWidgets('tapping an inactive socket installs it', (tester) async {
    String? installed;
    await pumpCanvas(
      tester,
      onBind: (_, _, _) {},
      onInstall: (socket) => installed = socket,
      onUnbind: (_, _) {},
    );

    await tester.tap(find.byKey(const ValueKey('socket-rt-r2')));
    await tester.pumpAndSettle();

    expect(installed, 'rt-r2');
  });

  testWidgets('taking a piece offline moves it to the tray', (tester) async {
    final unbound = <String>[];
    await pumpCanvas(
      tester,
      onBind: (_, _, _) {},
      onInstall: (_) {},
      onUnbind: (piece, need) => unbound.add('$piece|$need'),
    );

    await tester.tap(find.byKey(const ValueKey('offline-auth')));
    await tester.pumpAndSettle();

    expect(unbound, isEmpty);
    expect(find.textContaining('Auth Service'), findsOneWidget);
    expect(find.text('Offline:'), findsOneWidget);
  });
}
