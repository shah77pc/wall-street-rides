import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wall_street_design/wall_street_design.dart';

import 'ws_test_app.dart';

bool _fontsLoaded = false;

/// Loads the real Wall Street fonts and Material icons so goldens show actual type, not test boxes.
Future<void> loadWsFonts() async {
  if (_fontsLoaded) return;
  _fontsLoaded = true;
  Future<void> load(String family, String path) async {
    final bytes = File(path).readAsBytesSync();
    final loader = FontLoader(family)..addFont(Future.value(ByteData.view(bytes.buffer)));
    await loader.load();
  }

  final pkg = Directory.current.path;
  await load('packages/wall_street_design/Inter', '$pkg/fonts/Inter-Variable.ttf');
  await load('packages/wall_street_design/InterTight', '$pkg/fonts/InterTight-Variable.ttf');
  await load('packages/wall_street_design/IBMPlexMono', '$pkg/fonts/IBMPlexMono-Medium.ttf');
  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? (throw StateError('Set FLUTTER_ROOT to your Flutter SDK directory for golden tests'));
  await load('MaterialIcons', '$flutterRoot/bin/cache/artifacts/material_fonts/materialicons-regular.otf');
}

/// Hosts [child] in a Wall Street theme the way the app does.
class WsGoldenFrame extends StatelessWidget {
  const WsGoldenFrame({super.key, required this.brightness, this.morph, required this.child});

  final Brightness brightness;
  final Color? morph;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: wsThemeData(brightness, morph: morph),
      home: Builder(
        builder: (context) => Material(
          color: context.ws.backgroundPrimary,
          child: Padding(
            padding: const EdgeInsets.all(WsSpace.s600),
            child: Align(alignment: Alignment.topLeft, child: child),
          ),
        ),
      ),
    );
  }
}

/// Renders every example of a gallery [entry] stacked with captions, in dark and light,
/// as `goldens/<snake name>_dark.png` / `_light.png`.
Future<void> wsGalleryGolden(WidgetTester tester, WsGalleryEntry entry) async {
  const captionGap = 28.0;
  final width = entry.examples.map((e) => e.width).fold<double>(0, (a, b) => a > b ? a : b) + 48;
  final height = entry.examples.fold<double>(0, (a, e) => a + e.height + captionGap + 16) + 48;
  final snake = entry.name.replaceFirst('Ws', '').replaceAllMapped(RegExp('(?<=[a-z0-9])([A-Z])'), (m) => '_${m[1]}').toLowerCase();
  await wsGolden(
    tester,
    snake,
    (context) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final e in entry.examples) ...[
          SizedBox(height: captionGap, child: WsCaption(e.label)),
          SizedBox(width: e.width, height: e.height, child: Builder(builder: e.builder)),
          const SizedBox(height: 16),
        ],
      ],
    ),
    size: Size(width, height),
  );
}

/// Renders [builder] in dark and light at [size] and writes
/// `goldens/<name>_dark.png` and `goldens/<name>_light.png` next to the calling test.
/// Run through `node tool/golden.mjs <test path>` (adds --update-goldens and serializes runs).
/// [pump] advances fake time after the first frame; infinite animations (pulse, shimmer, spinner)
/// are fine because nothing waits for them to settle.
Future<void> wsGolden(
  WidgetTester tester,
  String name,
  WidgetBuilder builder, {
  Size size = const Size(480, 320),
  Color? morph,
  Duration pump = const Duration(milliseconds: 800),
}) async {
  await loadWsFonts();
  wsSetViewSize(tester, size);
  // flutter_test draws shadows as solid blocks by default; render real blurred shadows so the
  // goldens show what customers see. The flag must be restored before the test ends (the framework
  // checks it before tear-downs run), hence try/finally rather than addTearDown.
  debugDisableShadows = false;
  try {
    for (final b in Brightness.values.reversed) {
      await tester.pumpWidget(WsGoldenFrame(key: ValueKey(b), brightness: b, morph: morph, child: Builder(builder: builder)));
      await tester.pump();
      await tester.pump(pump);
      await expectLater(find.byType(WsGoldenFrame), matchesGoldenFile('goldens/${name}_${b.name}.png'));
    }
  } finally {
    debugDisableShadows = true;
  }
}
