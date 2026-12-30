import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wall_street_design/wall_street_design.dart';

import '../helpers/ws_golden.dart';
import '../helpers/ws_test_app.dart';

/// Signals a strip's subject listens to: [phase] changes at the cue (and in `prepare`), and [nav]
/// drives a navigator subject.
class FilmCue {
  /// 0 until the strip changes it.
  final ValueNotifier<int> phase = ValueNotifier<int>(0);

  /// Key for a navigator inside the subject.
  final GlobalKey<NavigatorState> nav = GlobalKey<NavigatorState>();
}

/// One row of a filmstrip golden: [subject] captured at 0, 25, 50, 75 and 100% of [duration].
class FilmStrip {
  /// Describes a strip.
  const FilmStrip({required this.title, required this.detail, required this.duration, required this.subject, this.cue, this.prepare, this.height = 112, this.reduce = false});

  /// "WsAppear: fade up".
  final String title;

  /// Timing and curve, in words.
  final String detail;

  /// The motion's length; frames are taken at each quarter of it.
  final Duration duration;

  /// The widget under test.
  final Widget Function(FilmCue cue) subject;

  /// Starts the motion. Null when the motion starts as the subject mounts.
  final void Function(FilmCue cue)? cue;

  /// Untimed set-up before the cue, such as pushing the route a pop strip pops.
  final void Function(FilmCue cue)? prepare;

  /// Height of the subject area of each frame.
  final double height;

  /// Renders under reduced motion.
  final bool reduce;
}

const double _frameWidth = 168;
const double _gap = 12;
const double _margin = 24;
const double _headHeight = 40;
const double _captionHeight = 22;
const double _stripGap = 20;
const double _rowWidth = 5 * _frameWidth + 4 * _gap;

String _caption(int quarter, Duration d) {
  final ms = d.inMicroseconds * quarter / 4 / 1000;
  final shown = ms == ms.roundToDouble() ? ms.toStringAsFixed(0) : ms.toStringAsFixed(1);
  return 't = ${quarter * 25}%  ·  $shown ms';
}

class _Scene extends StatelessWidget {
  const _Scene({super.key, required this.brightness, required this.strip, required this.cue, required this.caption, required this.headKey, required this.frameKey});

  final Brightness brightness;
  final FilmStrip strip;
  final FilmCue cue;
  final ValueNotifier<String> caption;
  final GlobalKey headKey;
  final GlobalKey frameKey;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: wsTestTheme(brightness),
      home: Builder(builder: (context) {
        final c = context.ws;
        Widget subject = Builder(builder: (_) => strip.subject(cue));
        if (strip.reduce) subject = MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: true), child: subject);
        return Material(
          color: c.backgroundPrimary,
          child: Padding(
            padding: const EdgeInsets.all(_margin),
            child: Align(
              alignment: Alignment.topLeft,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                RepaintBoundary(
                  key: headKey,
                  child: Container(
                    width: _rowWidth,
                    height: _headHeight,
                    color: c.backgroundPrimary,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(strip.title, style: WsType.labelMedium.copyWith(color: c.contentPrimary)),
                      Text(strip.detail, style: WsType.paragraphXsmall.copyWith(color: c.contentSecondary)),
                    ]),
                  ),
                ),
                RepaintBoundary(
                  key: frameKey,
                  child: Container(
                    width: _frameWidth,
                    height: strip.height + _captionHeight,
                    color: c.backgroundPrimary,
                    child: Column(children: [
                      Container(
                        height: strip.height,
                        foregroundDecoration: BoxDecoration(border: Border.all(color: c.borderOpaque), borderRadius: BorderRadius.circular(WsRadius.r200)),
                        child: ClipRRect(borderRadius: BorderRadius.circular(WsRadius.r200), child: subject),
                      ),
                      SizedBox(
                        height: _captionHeight,
                        child: Align(
                          alignment: Alignment.bottomLeft,
                          child: ValueListenableBuilder<String>(
                            valueListenable: caption,
                            builder: (context, v, _) => Text(v, style: WsType.paragraphXsmall.copyWith(color: c.contentSecondary)),
                          ),
                        ),
                      ),
                    ]),
                  ),
                ),
              ]),
            ),
          ),
        );
      }),
    );
  }
}

Future<ui.Image> _capture(WidgetTester t, GlobalKey key) async => (await t.runAsync(() => captureImage(key.currentContext! as Element)))!;

/// Renders each strip at 0, 25, 50, 75 and 100% of its duration, side by side, in light and
/// dark, and compares them with `goldens/<name>_light.png` and `goldens/<name>_dark.png`.
/// Time only moves through `pump(Duration)`, so every frame is deterministic.
Future<void> filmstripGolden(WidgetTester tester, String name, List<FilmStrip> strips) async {
  await loadWsFonts();
  final tallest = strips.map((s) => s.height).reduce(math.max);
  wsSetViewSize(tester, Size(_rowWidth + 2 * _margin, _headHeight + tallest + _captionHeight + 2 * _margin));
  // Real blurred shadows, as in wsGolden; restored before the test ends.
  debugDisableShadows = false;
  try {
    for (final b in Brightness.values.reversed) {
      final rows = <(ui.Image, List<ui.Image>, double)>[];
      for (var i = 0; i < strips.length; i++) {
        final s = strips[i];
        final cue = FilmCue();
        final caption = ValueNotifier<String>(_caption(0, s.duration));
        addTearDown(cue.phase.dispose);
        addTearDown(caption.dispose);
        final head = GlobalKey();
        final frame = GlobalKey();
        await tester.pumpWidget(_Scene(key: ValueKey((b, i)), brightness: b, strip: s, cue: cue, caption: caption, headKey: head, frameKey: frame));
        if (s.cue != null) {
          if (s.prepare != null) {
            s.prepare!(cue);
            await tester.pump();
          }
          await tester.pump(const Duration(seconds: 1));
          s.cue!(cue);
          await tester.pump();
        }
        final frames = <ui.Image>[await _capture(tester, frame)];
        final step = s.duration ~/ 4;
        for (var k = 1; k <= 4; k++) {
          caption.value = _caption(k, s.duration);
          await tester.pump(step);
          frames.add(await _capture(tester, frame));
        }
        rows.add((await _capture(tester, head), frames, s.height + _captionHeight));
      }
      // Leave the scene so no ticker outlives the strip that started it.
      await tester.pumpWidget(const SizedBox());

      final width = (_rowWidth + 2 * _margin).round();
      final height = (2 * _margin + rows.fold<double>(0, (a, r) => a + _headHeight + r.$3) + _stripGap * (rows.length - 1)).round();
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawRect(Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()), Paint()..color = wsTestColors(b).backgroundPrimary);
      var y = _margin;
      for (final (head, frames, frameHeight) in rows) {
        canvas.drawImage(head, Offset(_margin, y), Paint());
        y += _headHeight;
        for (var k = 0; k < frames.length; k++) {
          canvas.drawImage(frames[k], Offset(_margin + k * (_frameWidth + _gap), y), Paint());
        }
        y += frameHeight + _stripGap;
      }
      final picture = recorder.endRecording();
      final image = (await tester.runAsync(() => picture.toImage(width, height)))!;
      picture.dispose();
      await expectLater(image, matchesGoldenFile('goldens/${name}_${b.name}.png'));
      image.dispose();
      for (final (head, frames, _) in rows) {
        head.dispose();
        for (final f in frames) {
          f.dispose();
        }
      }
    }
  } finally {
    debugDisableShadows = true;
  }
}
