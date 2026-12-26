import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:koncet/src/app.dart';
import 'package:koncet/src/rust/frb_generated.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('open sandbox, switch lab scopes, run and lock baseline', (
    tester,
  ) async {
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

    await _waitFor(tester, find.text('Zone Loss'));
    expect(find.text('Campaign'), findsNothing);
    expect(find.text('Tutorial: Shared Fate'), findsNothing);
    expect(find.text('Shared Database Bottleneck'), findsWidgets);
    await _capture(tester, 'lab-home');

    await tester.tap(find.text('Open briefing').first);
    await _waitFor(tester, find.text('Briefing'));
    await _capture(tester, 'lab-scenario-briefing');
    await tester.tap(find.text('Back'));
    await _waitFor(tester, find.text('Lab'));
    await _waitFor(tester, find.text('Open sandbox'));

    await tester.tap(find.text('Open sandbox').first);
    await _waitFor(
      tester,
      find.text('Starter topology'),
      timeout: const Duration(seconds: 20),
    );
    await _waitFor(tester, find.text('System'));
    expect(find.text('SERVICES'), findsWidgets);
    expect(find.text('Learn loop'), findsWidgets);
    await _capture(tester, 'lab-system');

    await tester.tap(find.text('Dependency'));
    await _waitFor(tester, find.text('Shared Fate · Dependency scope'));
    expect(find.textContaining('dependent service'), findsWidgets);
    await _capture(tester, 'lab-dependency');

    await tester.tap(find.text('Internals'));
    await _waitFor(tester, find.text('Service Internals'));
    expect(find.text('Build'), findsWidgets);
    expect(find.text('Requests'), findsWidgets);
    await _capture(tester, 'lab-internals');

    await tester.tap(find.text('System'));
    await _waitFor(tester, find.text('SERVICES'));

    await tester.tap(find.text('Run').first);
    await _waitFor(
      tester,
      find.text('Running'),
      timeout: const Duration(seconds: 20),
    );
    await _settle(tester, const Duration(milliseconds: 1400));
    await _capture(tester, 'lab-live');
    await tester.tap(find.byTooltip('Stop run'));
    await _waitFor(
      tester,
      find.text('Stopped'),
      timeout: const Duration(seconds: 20),
    );
    await _waitFor(tester, find.text('Lock baseline'));
    await tester.tap(find.text('Lock baseline'));
    await _waitFor(tester, find.text('Baseline locked'));
    await _capture(tester, 'lab-stopped-baseline');

    // Desktop builds never expect an exception from the new Lab flows.
    expect(tester.takeException(), isNull);
  });
}

Future<void> _settle(WidgetTester tester, Duration duration) async {
  await tester.pump();
  await tester.runAsync(() => Future<void>.delayed(duration));
  await tester.pump(const Duration(milliseconds: 100));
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
      Platform.environment['KONCET_SCREENSHOT_DIR'] ?? '/tmp/koncet-lab-shots';
  final file = File('$directory/$name.png');
  file.parent.createSync(recursive: true);
  file.writeAsBytesSync(bytes.buffer.asUint8List());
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
