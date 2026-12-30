import 'package:flutter/material.dart';

import '../foundation/theme.dart';
import '../foundation/tokens.g.dart';
import 'motion_specs.dart';

// Documentation widgets for the Motion gallery section and its goldens. Not exported from the
// package barrel.

/// One easing token as the docs describe it.
@immutable
class WsEasingDoc {
  /// Describes [curve], named [name] in tokens.json, paired with [durationName] ([duration]).
  const WsEasingDoc(this.name, this.curve, this.durationName, this.duration, this.use);

  /// tokens.json name: `easing-standard`.
  final String name;

  /// The curve from [WsEasing].
  final Curve curve;

  /// The duration token it pairs with: `duration-fast`.
  final String durationName;

  /// That duration; null when the length comes from data (the marker glide).
  final Duration? duration;

  /// What it is for, in a few words.
  final String use;

  /// Every easing token with its usual duration, in token order.
  static const List<WsEasingDoc> all = [
    WsEasingDoc('easing-standard', WsEasing.standard, 'duration-fast', WsDuration.fast, 'Changes that stay on screen'),
    WsEasingDoc('easing-enter', WsEasing.enter, 'duration-moderate', WsDuration.moderate, 'Arrivals: decelerates into place'),
    WsEasingDoc('easing-exit', WsEasing.exit, 'duration-fast', WsDuration.fast, 'Departures: accelerates away'),
    WsEasingDoc('easing-sheet', WsEasing.sheet, 'duration-sheet', WsDuration.sheet, 'Sheet snap: quick start, soft landing'),
    WsEasingDoc('easing-morph', WsEasing.morph, 'duration-slow', WsDuration.slow, 'Theme morph, shared element, camera'),
    WsEasingDoc('easing-linear', WsEasing.linear, 'time to next estimate', null, 'Marker glide, real-time progress'),
  ];

  /// The CSS form of the curve: `cubic-bezier(0.2, 0, 0, 1)` or `linear`.
  String get css {
    final c = curve;
    if (c is! Cubic) return 'linear';
    String n(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();
    return 'cubic-bezier(${n(c.a)}, ${n(c.b)}, ${n(c.c)}, ${n(c.d)})';
  }
}

/// The tokens.json name of a [WsEasing] curve, or `custom`.
String wsEasingName(Curve curve) {
  for (final e in WsEasingDoc.all) {
    if (identical(e.curve, curve)) return e.name;
  }
  return 'custom';
}

/// Every `easing` token plotted as a small multiple: progress (0 to 100%) against time (0 to its
/// paired duration) on a labeled grid, with the Bezier handles shown faintly, the CSS value and
/// the duration it pairs with.
class WsEasingChart extends StatelessWidget {
  /// Creates the chart.
  const WsEasingChart({super.key});

  /// Width of one tile: two tiles to a 600px row, wide enough for the CSS value on one line.
  static const double tileWidth = 276;

  /// Height of one plot.
  static const double plotHeight = 150;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    return Wrap(
      spacing: WsSpace.s600,
      runSpacing: WsSpace.s600,
      children: [
        for (final e in WsEasingDoc.all)
          SizedBox(
            width: tileWidth,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(e.name, style: WsType.labelMedium.copyWith(color: c.contentPrimary)),
              Text(e.css, style: WsType.monoSmall.copyWith(color: c.contentSecondary)),
              const SizedBox(height: WsSpace.s200),
              // The plot is a picture; assistive tech reads the CSS value above and the text below.
              ExcludeSemantics(
                child: SizedBox(
                  height: plotHeight,
                  child: CustomPaint(size: Size.infinite, painter: _EasingPlot(e, c, MediaQuery.textScalerOf(context))),
                ),
              ),
              const SizedBox(height: WsSpace.s200),
              Text(
                e.duration == null ? 'Length: ${e.durationName}' : '${e.durationName} · ${e.duration!.inMilliseconds} ms',
                style: WsType.labelSmall.copyWith(color: c.contentPrimary),
              ),
              Text(e.use, maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.paragraphXsmall.copyWith(color: c.contentSecondary)),
            ]),
          ),
      ],
    );
  }
}

class _EasingPlot extends CustomPainter {
  _EasingPlot(this.doc, this.c, this.scaler);

  final WsEasingDoc doc;
  final WsColors c;
  final TextScaler scaler;

  // Room for the y labels on the left and the x labels below.
  static const double _left = 30;
  static const double _bottom = 18;
  static const double _top = 6;
  static const double _right = 6;

  void _label(Canvas canvas, String text, Offset at, {Alignment align = Alignment.center}) {
    final p = TextPainter(
      text: TextSpan(text: text, style: WsType.paragraphXsmall.copyWith(color: c.contentSecondary)),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout();
    p.paint(canvas, at - Offset((align.x + 1) / 2 * p.width, (align.y + 1) / 2 * p.height));
    p.dispose();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final plot = Rect.fromLTRB(_left, _top, size.width - _right, size.height - _bottom);
    Offset at(double t, double v) => Offset(plot.left + plot.width * t, plot.bottom - plot.height * v);
    final grid = Paint()
      ..color = c.borderOpaque
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final f = i / 4;
      canvas.drawLine(at(f, 0), at(f, 1), grid);
      canvas.drawLine(at(0, f), at(1, f), grid);
    }
    _label(canvas, '100%', at(0, 1) - const Offset(WsSpace.s100, 0), align: Alignment.centerRight);
    _label(canvas, '50%', at(0, 0.5) - const Offset(WsSpace.s100, 0), align: Alignment.centerRight);
    _label(canvas, '0', at(0, 0) - const Offset(WsSpace.s100, 0), align: Alignment.centerRight);
    final d = doc.duration;
    _label(canvas, '0', at(0, 0) + const Offset(0, WsSpace.s100), align: Alignment.topLeft);
    if (d == null) {
      _label(canvas, 'next estimate', at(1, 0) + const Offset(0, WsSpace.s100), align: Alignment.topRight);
    } else {
      _label(canvas, '${d.inMilliseconds ~/ 2}', at(0.5, 0) + const Offset(0, WsSpace.s100), align: Alignment.topCenter);
      _label(canvas, '${d.inMilliseconds} ms', at(1, 0) + const Offset(0, WsSpace.s100), align: Alignment.topRight);
    }
    final curve = doc.curve;
    if (curve is Cubic) {
      final handle = Paint()
        ..color = c.contentTertiary
        ..strokeWidth = 1;
      final p1 = at(curve.a, curve.b);
      final p2 = at(curve.c, curve.d);
      canvas.drawLine(at(0, 0), p1, handle);
      canvas.drawLine(at(1, 1), p2, handle);
      canvas.drawCircle(p1, 3, Paint()..color = c.contentTertiary);
      canvas.drawCircle(p2, 3, Paint()..color = c.contentTertiary);
    }
    final path = Path()..moveTo(at(0, 0).dx, at(0, 0).dy);
    for (var i = 1; i <= 96; i++) {
      final t = i / 96;
      final p = at(t, curve.transform(t));
      path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = c.contentPrimary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_EasingPlot old) => old.doc != doc || old.c != c || old.scaler != scaler;
}

/// Every `duration` token as a bar on one shared millisecond axis, shortest first, so their
/// relative lengths read at a glance.
class WsDurationScale extends StatelessWidget {
  /// Creates the scale.
  const WsDurationScale({super.key});

  /// The duration tokens, shortest first.
  static const List<(String, Duration)> tokens = [
    ('duration-stagger', WsDuration.stagger),
    ('duration-instant', WsDuration.instant),
    ('duration-fast', WsDuration.fast),
    ('duration-sheet', WsDuration.sheet),
    ('duration-moderate', WsDuration.moderate),
    ('duration-number', WsDuration.number),
    ('duration-slow', WsDuration.slow),
    ('duration-camera', WsDuration.camera),
    ('duration-pulse', WsDuration.pulse),
  ];

  /// Height of one bar row.
  static const double rowHeight = 24;

  @override
  Widget build(BuildContext context) {
    // The bars are painted, so the scale reads as one list of tokens to assistive tech.
    return Semantics(
      container: true,
      label: [for (final (name, d) in tokens) '$name, ${d.inMilliseconds} ms'].join('; '),
      child: SizedBox(
        // The axis labels sit below the rows.
        height: tokens.length * rowHeight + WsSpace.s600,
        child: CustomPaint(size: Size.infinite, painter: _ScalePainter(context.ws, MediaQuery.textScalerOf(context))),
      ),
    );
  }
}

class _ScalePainter extends CustomPainter {
  _ScalePainter(this.c, this.scaler);

  final WsColors c;
  final TextScaler scaler;

  static const double _labels = 132;
  static const double _valueRoom = 56;
  // The axis ends at the longest token.
  static final double _maxMs = WsDuration.pulse.inMilliseconds.toDouble();
  static const double _bar = 8;

  TextPainter _text(String s, TextStyle style) => TextPainter(text: TextSpan(text: s, style: style), textDirection: TextDirection.ltr, textScaler: scaler)..layout();

  @override
  void paint(Canvas canvas, Size size) {
    final rows = WsDurationScale.tokens.length * WsDurationScale.rowHeight;
    final x0 = _labels;
    final x1 = size.width - _valueRoom;
    double x(double ms) => x0 + (x1 - x0) * ms / _maxMs;
    final grid = Paint()
      ..color = c.borderOpaque
      ..strokeWidth = 1;
    for (var ms = 0; ms <= _maxMs; ms += 400) {
      canvas.drawLine(Offset(x(ms.toDouble()), 0), Offset(x(ms.toDouble()), rows), grid);
      final t = _text(ms == 0 ? '0' : '$ms ms', WsType.paragraphXsmall.copyWith(color: c.contentSecondary));
      t.paint(canvas, Offset(x(ms.toDouble()) - (ms == 0 ? 0 : t.width / 2), rows + WsSpace.s100));
      t.dispose();
    }
    for (var i = 0; i < WsDurationScale.tokens.length; i++) {
      final (name, d) = WsDurationScale.tokens[i];
      final cy = i * WsDurationScale.rowHeight + WsDurationScale.rowHeight / 2;
      final label = _text(name, WsType.monoSmall.copyWith(color: c.contentPrimary));
      label.paint(canvas, Offset(0, cy - label.height / 2));
      label.dispose();
      final end = x(d.inMilliseconds.toDouble());
      // The data end is rounded; the baseline end stays square.
      canvas.drawRRect(
        RRect.fromRectAndCorners(Rect.fromLTRB(x0, cy - _bar / 2, end, cy + _bar / 2), topRight: const Radius.circular(_bar / 2), bottomRight: const Radius.circular(_bar / 2)),
        Paint()..color = c.contentPrimary,
      );
      final value = _text('${d.inMilliseconds} ms', WsType.paragraphXsmall.copyWith(color: c.contentSecondary));
      value.paint(canvas, Offset(end + WsSpace.s200, cy - value.height / 2));
      value.dispose();
    }
  }

  @override
  bool shouldRepaint(_ScalePainter old) => old.c != c || old.scaler != scaler;
}

/// The [WsMotion] catalog as a table: each spec's enter and exit timing, its curve, and what it
/// becomes under reduced motion.
class WsMotionSpecTable extends StatelessWidget {
  /// Creates the table.
  const WsMotionSpecTable({super.key});

  /// The named specs, in catalog order.
  static const List<(String, WsMotionSpec)> specs = [
    ('press', WsMotion.press),
    ('hover', WsMotion.hover),
    ('fade', WsMotion.fade),
    ('enter', WsMotion.enter),
    ('exit', WsMotion.exit),
    ('emphasize', WsMotion.emphasize),
    ('expand', WsMotion.expand),
    ('sheet', WsMotion.sheet),
    ('sheetRise', WsMotion.sheetRise),
    ('page', WsMotion.page),
    ('fadeThrough', WsMotion.fadeThrough),
    ('sharedAxis', WsMotion.sharedAxis),
    ('number', WsMotion.number),
    ('camera', WsMotion.camera),
    ('themeMorph', WsMotion.themeMorph),
    ('grow', WsMotion.grow),
    ('pulse', WsMotion.pulse),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final head = WsType.labelCaps.copyWith(color: c.contentSecondary);
    final mono = WsType.monoSmall.copyWith(color: c.contentPrimary);
    final body = WsType.paragraphSmall.copyWith(color: c.contentPrimary);
    final quiet = WsType.paragraphSmall.copyWith(color: c.contentSecondary);
    String ms(Duration d) => '${d.inMilliseconds} ms';
    String curve(Curve a, Curve b) {
      final x = wsEasingName(a).replaceFirst('easing-', '');
      final y = wsEasingName(b).replaceFirst('easing-', '');
      return x == y ? x : '$x / $y';
    }

    TableRow row(List<Widget> cells, {bool header = false}) => TableRow(
          decoration: header ? null : BoxDecoration(border: Border(top: BorderSide(color: c.borderOpaque))),
          children: [for (final cell in cells) Padding(padding: const EdgeInsets.symmetric(vertical: WsSpace.s100 + WsSpace.s0), child: cell)],
        );

    return Table(
      columnWidths: const {0: FlexColumnWidth(1.4), 1: FlexColumnWidth(0.9), 2: FlexColumnWidth(0.9), 3: FlexColumnWidth(1.4), 4: FlexColumnWidth(1.3)},
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        row([for (final h in ['SPEC', 'IN', 'OUT', 'CURVE', 'REDUCED']) Text(h, style: head)], header: true),
        for (final (name, s) in specs)
          row([
            Text(name, style: mono),
            Text(ms(s.duration), style: body),
            // An exit that matches the enter is shown quietly; a shorter exit reads in full color.
            Text(ms(s.exitDuration), style: s.exitDuration == s.duration ? quiet : body),
            Text(curve(s.curve, s.exitCurve), style: body),
            Text(name == 'pulse' ? 'Static ring' : (s.reduced == WsReducedMotion.cut ? 'Instant' : 'Fade ${ms(WsDuration.instant)}'), style: quiet),
          ]),
      ],
    );
  }
}
