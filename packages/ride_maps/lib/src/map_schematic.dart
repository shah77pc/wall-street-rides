import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:wall_street_design/wall_street_design.dart';

/// Decorative, offline map backdrop inspired by the Bazaar map visual system.
/// It does not depict any real geography or represent navigable roads.
class RideSchematicMap extends StatelessWidget {
  const RideSchematicMap({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: 'Offline schematic map backdrop; not actual streets.',
    child: RepaintBoundary(
      child: CustomPaint(
        painter: _SchematicPainter(context.ws),
        size: Size.infinite,
      ),
    ),
  );
}

class _SchematicPainter extends CustomPainter {
  final WsColors c;
  _SchematicPainter(this.c);

  Path _path(Size size, List<Offset> points) {
    final p = Path()
      ..moveTo(points.first.dx * size.width, points.first.dy * size.height);
    for (final point in points.skip(1)) {
      p.lineTo(point.dx * size.width, point.dy * size.height);
    }
    return p..close();
  }

  Path _curve(Size s, List<Offset> pts) {
    return Path()
      ..moveTo(pts[0].dx * s.width, pts[0].dy * s.height)
      ..cubicTo(
        pts[1].dx * s.width,
        pts[1].dy * s.height,
        pts[2].dx * s.width,
        pts[2].dy * s.height,
        pts[3].dx * s.width,
        pts[3].dy * s.height,
      );
  }

  void _district(
    Canvas canvas,
    Size size,
    Path boundary,
    double rotation,
    double gapX,
    double gapY,
  ) {
    canvas.save();
    canvas.clipPath(boundary);
    final center = size.center(Offset.zero);
    canvas.translate(center.dx, center.dy);
    canvas.rotate(rotation);
    canvas.translate(-center.dx, -center.dy);
    final span = math.max(size.width, size.height) * .30 + 60;
    final block = Paint()..color = Color.lerp(c.mapGround, c.mapStreet, .24)!;
    final smallRoad = Paint()
      ..color = c.mapStreet
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    final mediumRoad = Paint()
      ..color = c.mapStreetMajor
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    final columns = <double>[];
    final rows = <double>[];
    for (
      var x = -span, i = 0;
      x < size.width + span;
      x += gapX + (i % 3 - 1) * 6, i++
    ) {
      columns.add(x);
    }
    for (
      var y = -span, i = 0;
      y < size.height + span;
      y += gapY + (i % 4 - 1) * 4, i++
    ) {
      rows.add(y);
    }
    for (var i = 0; i < columns.length - 1; i++) {
      for (var j = 0; j < rows.length - 1; j++) {
        if ((i + j * 3) % 7 == 0) continue; // intermittent open squares.
        final rect = Rect.fromLTRB(
          columns[i] + 4,
          rows[j] + 4,
          columns[i + 1] - 4,
          rows[j + 1] - 4,
        );
        if (rect.width > 0 && rect.height > 0) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(rect, const Radius.circular(WsRadius.r100)),
            block,
          );
        }
      }
    }
    for (var i = 0; i < columns.length; i++) {
      canvas.drawLine(
        Offset(columns[i], -span),
        Offset(columns[i], size.height + span),
        i % 5 == 0 ? mediumRoad : smallRoad,
      );
    }
    for (var i = 0; i < rows.length; i++) {
      canvas.drawLine(
        Offset(-span, rows[i]),
        Offset(size.width + span, rows[i]),
        i % 4 == 0 ? mediumRoad : smallRoad,
      );
    }
    canvas.restore();
  }

  void _park(Canvas canvas, Size s, Rect normalized) {
    final rect = Rect.fromLTWH(
      normalized.left * s.width,
      normalized.top * s.height,
      normalized.width * s.width,
      normalized.height * s.height,
    );
    final rounded = RRect.fromRectAndRadius(
      rect,
      const Radius.circular(WsRadius.r200),
    );
    canvas.drawRRect(rounded, Paint()..color = c.mapPark);
    canvas.drawRRect(
      rounded,
      Paint()
        ..color = Color.lerp(c.mapPark, c.mapStreetMajor, .45)!
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    final path = Path()
      ..moveTo(rect.left + rect.width * .12, rect.top + rect.height * .65)
      ..quadraticBezierTo(
        rect.center.dx,
        rect.top + rect.height * .15,
        rect.right - rect.width * .12,
        rect.bottom - rect.height * .15,
      );
    canvas.drawPath(
      path,
      Paint()
        ..color = Color.lerp(c.mapPark, c.mapStreetMajor, .5)!
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  void _districtLabel(Canvas canvas, Size size, String label, Offset normalized) {
    // Abstract labels orient the decorative map only; no real geography.
    final painter = TextPainter(
      text: TextSpan(text: label, style: TextStyle(
        fontSize: (size.width / 45).clamp(8.0, 11.0).toDouble(),
        letterSpacing: 1.25, fontWeight: FontWeight.w600,
        fontFamily: 'packages/wall_street_design/Inter',
        color: Color.lerp(c.mapStreetMajor, c.contentSecondary, .72),
      )),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    painter.paint(canvas, Offset(size.width * normalized.dx - painter.width / 2,
        size.height * normalized.dy - painter.height / 2));
  }

  @override
  void paint(Canvas canvas, Size s) {
    if (s.width <= 0 ||
        s.height <= 0 ||
        !s.width.isFinite ||
        !s.height.isFinite) {
      return;
    }
    final bounds = Offset.zero & s;
    canvas.drawRect(bounds, Paint()..color = c.mapGround);
    final water = Path()
      ..moveTo(s.width * .78, s.height)
      ..cubicTo(
        s.width * .67,
        s.height * .88,
        s.width * .92,
        s.height * .72,
        s.width * .87,
        s.height * .56,
      )
      ..cubicTo(
        s.width * .84,
        s.height * .46,
        s.width * .98,
        s.height * .39,
        s.width,
        s.height * .31,
      )
      ..lineTo(s.width, s.height)
      ..close();
    final land = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(bounds)
      ..addPath(water, Offset.zero);
    canvas.save();
    canvas.clipPath(land);
    final north = _path(s, const [
      Offset(0, 0),
      Offset(1, 0),
      Offset(1, .34),
      Offset(.4, .55),
      Offset(0, .84),
    ]);
    final south = _path(s, const [
      Offset(0, .84),
      Offset(.4, .55),
      Offset(1, .34),
      Offset(1, 1),
      Offset(0, 1),
    ]);
    _district(canvas, s, north, -.18, 31, 28);
    _district(canvas, s, south, .17, 26, 34);
    _park(canvas, s, const Rect.fromLTWH(.57, .10, .22, .18));
    _park(canvas, s, const Rect.fromLTWH(.10, .67, .17, .19));
    _park(canvas, s, const Rect.fromLTWH(.38, .16, .11, .11));
    final arteries = [
      _curve(s, const [
        Offset(-.10, .42),
        Offset(.28, .33),
        Offset(.53, .64),
        Offset(1.10, .13),
      ]),
      _curve(s, const [
        Offset(.23, -.10),
        Offset(.35, .27),
        Offset(.24, .72),
        Offset(.55, 1.10),
      ]),
      _curve(s, const [
        Offset(-.10, .92),
        Offset(.26, .48),
        Offset(.65, .45),
        Offset(1.10, .69),
      ]),
      _curve(s, const [
        Offset(.69, -.10),
        Offset(.73, .17),
        Offset(.68, .46),
        Offset(.98, 1.10),
      ]),
    ];
    for (final road in arteries) {
      canvas.drawPath(
        road,
        Paint()
          ..color = c.mapGround
          ..style = PaintingStyle.stroke
          ..strokeWidth = 11
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawPath(
        road,
        Paint()
          ..color = c.mapStreetMajor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawPath(
        road,
        Paint()
          ..color = Color.lerp(c.mapStreetMajor, c.mapStreet, .4)!
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..strokeCap = StrokeCap.round,
      );
    }
    canvas.restore();
    canvas.drawPath(water, Paint()..color = c.mapWater);
    canvas.drawPath(
      water,
      Paint()
        ..color = Color.lerp(c.mapWater, c.mapStreetMajor, .35)!
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    final pier = _curve(s, const [
      Offset(.92, .46),
      Offset(.95, .44),
      Offset(.97, .42),
      Offset(1, .41),
    ]);
    canvas.drawPath(
      pier,
      Paint()
        ..color = c.mapStreetMajor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round,
    );
    // These are generic decorative districts, not navigational labels.
    if (s.width >= 320 && s.height >= 380) {
      _districtLabel(canvas, s, 'PARK DISTRICT', const Offset(.67, .34));
      _districtLabel(canvas, s, 'CITY CENTER', const Offset(.44, .48));
      _districtLabel(canvas, s, 'WATERFRONT', const Offset(.73, .64));
    }
  }

  @override
  bool shouldRepaint(covariant _SchematicPainter oldDelegate) =>
      oldDelegate.c != c;
}
