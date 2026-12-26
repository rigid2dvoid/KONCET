import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:koncet/src/app.dart';
import 'package:koncet/src/rust/frb_generated.dart';

/// Full M1 loop: compose A (the trap), resolve, diagnose, apply isolation,
/// recompose B, resolve again.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('M1 puzzle compose, diagnose, repair, retry', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await RustLib.init();
    runApp(const ProviderScope(child: WindowLifecycle(child: KoncetApp())));
    await _waitFor(
      tester,
      find.text('Lab'),
      timeout: const Duration(seconds: 20),
    );

    final router = GoRouter.of(tester.element(find.byType(Scaffold).first));
    router.go('/puzzle');
    await _waitFor(tester, find.text('Turn 1 · Shared Fate'));
    await _settle(tester, const Duration(milliseconds: 500));
    await _capture(tester, '10-puzzle-compose');

    await tester.tap(find.text('List'));
    await _waitFor(tester, find.text('Bindings'));

    // Build A: three pieces on the shared database and an upgraded memory bank.
    await _tapKey(tester, 'install-rt-r2');
    await _tapKey(tester, 'install-mem-main');
    await tester.drag(find.byType(ListView), const Offset(0, 1200));
    await tester.pumpAndSettle();

    await _bind(tester, 'auth', 'runtime', 'R2 · rt-r2');
    await _bind(tester, 'auth', 'port', 'Port 8080');
    await _bind(tester, 'auth', 'memory', '1024 MB');
    await _bind(tester, 'auth', 'database', 'Shared DB · 3');

    await _bind(tester, 'catalog', 'runtime', 'R1 · rt-r1');
    await _bind(tester, 'catalog', 'port', 'Port 8081');
    await _bind(tester, 'catalog', 'memory', '1024 MB');
    await _bind(tester, 'catalog', 'database', 'Shared DB · 3');

    await _bind(tester, 'worker', 'runtime', 'R1 · rt-r1');
    await _bind(tester, 'worker', 'memory', '1024 MB');
    await _bind(tester, 'worker', 'database', 'Shared DB · 3');

    await _waitFor(tester, find.text('Points 80 / 80'));
    await _tapText(tester, 'Commit turn');
    await _waitFor(tester, find.text('Turn result'));
    await _waitFor(tester, find.text('0/3 targets met.'));
    await _capture(tester, '11-puzzle-result');

    await _tapText(tester, 'Shared database saturation');
    await _waitFor(tester, find.text('Correct diagnosis'));
    await _capture(tester, '12-puzzle-diagnosis');

    await _tapVisibleKey(tester, 'repair-fix-dedicated');
    await _waitFor(tester, find.text('Commit turn'));
    await _waitFor(tester, find.text('Points 105 / 80'));
    await _capture(tester, '13-puzzle-repair');

    // Recompose B: drop the worker and the memory upgrade, keep auth isolated.
    await _setOffline(tester, 'worker', 'runtime');
    await _setOffline(tester, 'worker', 'memory');
    await _setOffline(tester, 'worker', 'database');
    await _tapKey(tester, 'uninstall-mem-main');

    await _waitFor(tester, find.text('Points 65 / 80'));
    await _tapText(tester, 'Commit turn');
    await _waitFor(tester, find.text('Turn result'));
    await _waitFor(tester, find.text('2/3 targets met.'));
    await _capture(tester, '14-puzzle-retry');
  });
}

Future<void> _ensureVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

Future<void> _ensureInList(WidgetTester tester, Finder finder) async {
  final scrollable = find.descendant(
    of: find.byType(ListView),
    matching: find.byType(Scrollable),
  );
  if (scrollable.evaluate().isNotEmpty) {
    await tester.scrollUntilVisible(finder, 240, scrollable: scrollable);
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

Future<void> _tapVisibleKey(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  await _ensureVisible(tester, finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  await _ensureInList(tester, finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _tapText(WidgetTester tester, String text) async {
  final finder = find.text(text).last;
  await _ensureVisible(tester, finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _bind(
  WidgetTester tester,
  String piece,
  String need,
  String label,
) async {
  final finder = find.byKey(ValueKey('bind-$piece-$need'));
  await _ensureInList(tester, finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

Future<void> _setOffline(WidgetTester tester, String piece, String need) async {
  final finder = find.byKey(ValueKey('bind-$piece-$need'));
  await _ensureInList(tester, finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
  await tester.tap(find.text('— offline —').last);
  await tester.pumpAndSettle();
}

Future<void> _waitFor(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 15),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 100));
    if (finder.evaluate().isNotEmpty) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 150)),
    );
  }
  throw TestFailure('Timed out waiting for $finder');
}

Future<void> _settle(WidgetTester tester, Duration duration) async {
  await tester.pump();
  await tester.runAsync(() => Future<void>.delayed(duration));
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> _capture(WidgetTester tester, String name) async {
  await tester.pump();
  final view = RendererBinding.instance.renderViews.first;
  // ignore: invalid_use_of_protected_member
  final layer = view.layer! as OffsetLayer;
  final image = await layer.toImage(view.paintBounds);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  if (bytes == null) return;
  final directory =
      Platform.environment['KONCET_SCREENSHOT_DIR'] ??
      '../../docs/assets/screenshots';
  final file = File('$directory/$name.png');
  file.parent.createSync(recursive: true);
  file.writeAsBytesSync(bytes.buffer.asUint8List());
}
