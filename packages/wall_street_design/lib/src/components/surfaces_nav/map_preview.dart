import 'package:flutter/material.dart';

import '../../foundation/theme.dart';
import '../../foundation/tokens.g.dart';

/// A painted, offline stand-in for the map: streets, a park and water in the theme's map colors.
/// Used behind sheets and markers in the gallery, in tests, and as the app's map placeholder while
/// tiles load or when no map token is configured.
class WsMapPreview extends StatelessWidget {
  /// Creates a map stand-in, optionally with [child] laid over it.
  const WsMapPreview({super.key, this.child});

  /// Overlay content such as markers or a sheet; it keeps its own semantics.
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return Stack(fit: StackFit.expand, children: [
      // Only the painted map is labeled, so the overlay's controls stay separate nodes.
      // The boundary keeps markers and sheets animating over the map from repainting it.
      Semantics(container: true, label: 'Map', image: true, child: RepaintBoundary(child: CustomPaint(painter: _MapPainter(context.ws)))),
      ?child,
    ]);
  }
}

class _MapPainter extends CustomPainter {
  _MapPainter(this.c);

  final WsColors c;

  @override
  void paint(Canvas canvas, Size size) {
    final ground = c.mapGround;
    final street = c.mapStreet;
    final major = c.mapStreetMajor;
    final park = c.mapPark;
    final water = c.mapWater;
    canvas.drawRect(Offset.zero & size, Paint()..color = ground);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(size.width * 0.62, size.height * 0.12, size.width * 0.24, size.height * 0.2), const Radius.circular(WsRadius.r200)), Paint()..color = park);
    final path = Path()
      ..moveTo(0, size.height * 0.78)
      ..quadraticBezierTo(size.width * 0.3, size.height * 0.7, size.width * 0.55, size.height * 0.84)
      ..quadraticBezierTo(size.width * 0.8, size.height * 0.96, size.width, size.height * 0.88)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = water);
    final minor = Paint()
      ..color = street
      ..strokeWidth = 5;
    for (var x = 24.0; x < size.width; x += 64) {
      canvas.drawLine(Offset(x, 0), Offset(x + size.height * 0.08, size.height), minor);
    }
    for (var y = 30.0; y < size.height; y += 56) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y - size.width * 0.04), minor);
    }
    final big = Paint()
      ..color = major
      ..strokeWidth = 10;
    canvas.drawLine(Offset(0, size.height * 0.42), Offset(size.width, size.height * 0.36), big);
    canvas.drawLine(Offset(size.width * 0.34, 0), Offset(size.width * 0.42, size.height), big);
  }

  @override
  bool shouldRepaint(_MapPainter old) =>
      old.c.mapGround != c.mapGround ||
      old.c.mapStreet != c.mapStreet ||
      old.c.mapStreetMajor != c.mapStreetMajor ||
      old.c.mapPark != c.mapPark ||
      old.c.mapWater != c.mapWater;
}
