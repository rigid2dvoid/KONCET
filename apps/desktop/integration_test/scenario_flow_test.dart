import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:koncet/src/app.dart';
import 'package:koncet/src/rust/frb_generated.dart';

/// Scenario loop: open a curated briefing, start it in a new project, and
/// confirm the run reaches a stored objective verdict.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('start curated scenario and read the verdict', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await RustLib.init();
    runApp(const ProviderScope(child: WindowLifecycle(child: KoncetApp())));
    await _settle(tester, const Duration(seconds: 5));

    await _waitFor(
      tester,
      find.text('Lab'),
      timeout: const Duration(seconds: 20),
    );
    await _waitFor(tester, find.text('Zone Loss'));
    await _capture(tester, '23-home-scenarios');
    await tester.tap(find.text('Open briefing').first);
    await _waitFor(tester, find.text('Briefing'));
    expect(find.text('Zone Loss'), findsWidgets);
    await _capture(tester, '24-scenario-briefing');

    await tester.tap(find.text('Start in a new project'));
    await _waitFor(
      tester,
      find.text('Running'),
      timeout: const Duration(seconds: 30),
    );
    await _capture(tester, '25-scenario-running');

    await tester.tap(find.byType(DropdownButton<int>).first);
    await _settle(tester, const Duration(milliseconds: 300));
    await tester.tap(find.text('8×').last);
    await _settle(tester, const Duration(milliseconds: 300));

    await _waitFor(
      tester,
      find.text('passed'),
      timeout: const Duration(seconds: 40),
    );
    await _settle(tester, const Duration(milliseconds: 500));
    expect(find.text('Zone Loss'), findsWidgets);
    expect(find.textContaining('met'), findsWidgets);
    await _capture(tester, '26-scenario-verdict');
  });
}

Future<void> _settle(WidgetTester tester, Duration duration) async {
  await tester.pump();
  await tester.runAsync(() => Future<void>.delayed(duration));
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> _waitFor(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 12),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 100));
    if (finder.evaluate().isNotEmpty) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 150)),
    );
  }
  final texts = tester
      .widgetList<Text>(find.byType(Text))
      .map((text) => text.data ?? text.textSpan?.toPlainText())
      .whereType<String>()
      .toList();
  throw TestFailure('Timed out waiting for $finder. Visible texts: $texts');
}

Future<void> _capture(WidgetTester tester, String name) async {
  if (Platform.environment['KONCET_CAPTURE_SCREENSHOTS'] != '1') return;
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
