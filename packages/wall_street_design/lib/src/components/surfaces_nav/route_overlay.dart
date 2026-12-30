import 'package:flutter/widgets.dart';

import '../../foundation/theme.dart';
import '../../foundation/tokens.g.dart';

/// A provider-agnostic straight-line route drawn over a map: a dashed line from [origin] to
/// [destination], a soft origin dot ("you are here"), a destination pin, and an optional [label]
/// (a pre-formatted distance such as "2.4 km") on a pill at the midpoint.
///
/// Positions are [Alignment]s inside the overlay's box (-1 to 1 on each axis), so the caller places
/// the two ends however it projects them — over the painted [WsMapPreview] stand-in, or over a live
/// map's frame while it loads. It draws nothing itself beyond the line, the two markers and the
/// pill; it holds no map. Lay it over a map with `WsMapPreview(child: WsStraightRoute(...))`.
/// Positions are map geometry, so they are not mirrored in right-to-left layouts. An end whose
/// position is not finite (NaN or infinite) is left out, together with the line and the pill.
class WsStraightRoute extends StatelessWidget {
  /// Creates the overlay from [origin] to [destination].
  const WsStraightRoute({
    super.key,
    required this.origin,
    required this.destination,
    this.label,
    this.semanticLabel,
  });

  /// Where the "you are here" dot sits, as an [Alignment] in the box.
  final Alignment origin;

  /// Where the destination pin sits, as an [Alignment] in the box.
  final Alignment destination;

  /// A pre-formatted distance for the midpoint pill (e.g. "2.4 km"); null or empty shows no pill.
  final String? label;

  /// Spoken label for the whole route, or null to leave it unlabeled.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final showOrigin = _placeable(origin);
    final showDestination = _placeable(destination);
    final showLine = showOrigin && showDestination;
    final overlay = Stack(fit: StackFit.expand, children: [
      // The dashed line sits behind the markers.
      if (showLine) Positioned.fill(child: CustomPaint(painter: _LinePainter(origin: origin, destination: destination, color: c.mapRoute))),
      if (showOrigin) Align(alignment: origin, child: _OriginDot(color: c.mapRoute, ring: c.backgroundPrimary)),
      if (showDestination) Align(alignment: destination, child: _DestinationPin(color: c.mapMarker, ring: c.backgroundPrimary)),
      if (label case final l? when l.isNotEmpty && showLine)
        Align(
          alignment: Alignment((origin.x + destination.x) / 2, (origin.y + destination.y) / 2),
          child: _DistanceBadge(label: l),
        ),
    ]);
    if (semanticLabel == null) return ExcludeSemantics(child: overlay);
    return Semantics(container: true, label: semanticLabel, image: true, child: ExcludeSemantics(child: overlay));
  }

  static bool _placeable(Alignment a) => a.x.isFinite && a.y.isFinite;
}

class _LinePainter extends CustomPainter {
  _LinePainter({required this.origin, required this.destination, required this.color});

  final Alignment origin;
  final Alignment destination;
  final Color color;

  static const double _dash = 7;
  static const double _gap = 5;
  static const double _stroke = 3;

  @override
  void paint(Canvas canvas, Size size) {
    final a = origin.alongSize(size);
    final b = destination.alongSize(size);
    final delta = b - a;
    final length = delta.distance;
    if (!length.isFinite || length <= 0) return;
    // Only dashes near the box are drawn, so ends placed far outside it cannot stall the frame.
    final visible = _clip(a, delta, length, (Offset.zero & size).inflate(size.longestSide + _stroke));
    if (visible == null) return;
    const step = _dash + _gap;
    final dir = delta / length;
    final paint = Paint()
      ..color = color
      ..strokeWidth = _stroke
      ..strokeCap = StrokeCap.round;
    // Start on a whole dash so the pattern stays anchored at the origin.
    for (var d = (visible.$1 / step).floor() * step; d < visible.$2; d += step) {
      final start = a + dir * d;
      final end = a + dir * (d + _dash).clamp(0.0, length);
      canvas.drawLine(start, end, paint);
    }
  }

  // The stretch of the line from [a] along [delta] that lies inside [r], as distances from [a],
  // or null when the line misses [r].
  static (double, double)? _clip(Offset a, Offset delta, double length, Rect r) {
    var t0 = 0.0;
    var t1 = 1.0;
    for (final (p, q) in [
      (-delta.dx, a.dx - r.left),
      (delta.dx, r.right - a.dx),
      (-delta.dy, a.dy - r.top),
      (delta.dy, r.bottom - a.dy),
    ]) {
      if (p == 0) {
        if (q < 0) return null;
        continue;
      }
      final t = q / p;
      if (p < 0) {
        if (t > t1) return null;
        if (t > t0) t0 = t;
      } else {
        if (t < t0) return null;
        if (t < t1) t1 = t;
      }
    }
    return (t0 * length, t1 * length);
  }

  @override
  bool shouldRepaint(_LinePainter old) => old.origin != origin || old.destination != destination || old.color != color;
}

// The "you are here" origin: a filled dot inside a soft ground-colored ring.
class _OriginDot extends StatelessWidget {
  const _OriginDot({required this.color, required this.ring});

  final Color color;
  final Color ring;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(shape: BoxShape.circle, color: ring),
      alignment: Alignment.center,
      child: Container(width: 10, height: 10, decoration: BoxDecoration(shape: BoxShape.circle, color: color)),
    );
  }
}

// The destination: a filled marker circle with a ground-colored ring and a white center.
class _DestinationPin extends StatelessWidget {
  const _DestinationPin({required this.color, required this.ring});

  final Color color;
  final Color ring;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(shape: BoxShape.circle, color: ring),
      alignment: Alignment.center,
      child: Container(
        width: 16,
        height: 16,
        decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        alignment: Alignment.center,
        child: Container(width: 6, height: 6, decoration: BoxDecoration(shape: BoxShape.circle, color: ring)),
      ),
    );
  }
}

class _DistanceBadge extends StatelessWidget {
  const _DistanceBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: WsSpace.s200, vertical: WsSpace.s100),
      decoration: BoxDecoration(
        color: c.backgroundPrimary,
        borderRadius: BorderRadius.circular(WsRadius.pill),
        border: Border.all(color: c.borderOpaque),
      ),
      child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.labelSmall.copyWith(color: c.contentPrimary)),
    );
  }
}
