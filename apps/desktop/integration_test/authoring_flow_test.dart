import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:koncet/src/app.dart';
import 'package:koncet/src/rust/frb_generated.dart';

/// Authoring loop: create a starter topology, add and rename a service,
/// connect it, save, run, and stop.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('compose topology, add service, connect, save and run', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await RustLib.init();
    runApp(const ProviderScope(child: WindowLifecycle(child: KoncetApp())));
    await _settle(tester, const Duration(seconds: 5));

    await _waitFor(tester, find.text('Start a simulation'));
    await tester.tap(find.text('Open sandbox').first);
    await _waitFor(tester, find.text('Create your first project'));

    await tester.tap(find.text('Create project').first);
    await _settle(tester, const Duration(milliseconds: 400));
    await _waitFor(tester, find.text('HTTP service'));
    await tester.tap(find.text('HTTP service'));
    await _settle(tester, const Duration(milliseconds: 300));
    await tester.enterText(find.byType(TextField).at(0), 'Authoring Lab');
    await tester.enterText(
      find.byType(TextField).at(1),
      'Topology authoring fixture',
    );
    await _settle(tester, const Duration(milliseconds: 300));
    await tester.tap(find.text('Create project').last);
    await _waitFor(tester, find.text('Start a run'));

    await tester.dragUntilVisible(
      find.text('Topologies'),
      find.byType(SingleChildScrollView).first,
      const Offset(0, -300),
    );
    await _waitFor(tester, find.text('Create topology'));
    await tester.tap(find.text('Create topology'));
    await _waitFor(tester, find.text('Starter L1'));
    await tester.tap(find.text('Starter L1'));
    await _waitFor(tester, find.text('Starter topology'));
    await _waitFor(tester, find.text('Design'));
    await _capture(tester, '20-topology-design');

    await tester.tap(find.byTooltip('Edit topology'));
    await _waitFor(tester, find.text('Editing'));

    await tester.tap(find.text('Add'));
    await _settle(tester, const Duration(milliseconds: 300));
    await tester.tap(find.text('Service').last);
    await _waitFor(tester, find.text('Editing · unsaved'));
    await _waitFor(tester, find.text('Edit service'));

    await tester.enterText(find.byType(TextFormField).first, 'edge-service');
    await _settle(tester, const Duration(milliseconds: 300));
    expect(find.text('edge-service'), findsWidgets);

    await tester.tap(find.text('Connect'));
    await _settle(tester, const Duration(milliseconds: 300));
    await tester.tap(find.text('api').first);
    await _settle(tester, const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('entity-card-svc_1')));
    await _settle(tester, const Duration(milliseconds: 300));
    expect(find.text('Select the target entity'), findsNothing);
    await _capture(tester, '21-topology-compose');

    await tester.tap(find.text('Save'));
    await _waitFor(
      tester,
      find.textContaining('Topology saved'),
      timeout: const Duration(seconds: 15),
    );
    await _waitFor(tester, find.text('Editing'));
    expect(find.text('Editing · unsaved'), findsNothing);

    await tester.tap(find.text('Run'));
    await _waitFor(
      tester,
      find.text('Running'),
      timeout: const Duration(seconds: 20),
    );
    await tester.tap(find.byTooltip('Stop run'));
    await _waitFor(
      tester,
      find.text('Stopped'),
      timeout: const Duration(seconds: 20),
    );
    await _capture(tester, '22-topology-stopped');

    await tester.tap(find.byTooltip('Back to project'));
    await _waitFor(tester, find.text('Topologies'));
    await _waitFor(tester, find.textContaining('2 services'));
    expect(find.text('Starter topology'), findsWidgets);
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
