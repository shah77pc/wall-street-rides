import 'dart:math' as math;

import 'package:flutter/animation.dart' show Curve;
import 'package:flutter/foundation.dart' show immutable;

import '../foundation/tokens.g.dart';
import 'motion_specs.dart';

// Pure map motion: no map package, no widgets. Positions are WGS 84 degrees; screen geometry is
// Web Mercator, so straight lines here are straight lines on the map.

/// A position on the map, in degrees.
@immutable
class WsGeoPoint {
  /// Creates a point at [latitude], [longitude].
  const WsGeoPoint(this.latitude, this.longitude);

  /// Degrees north, -90 to 90.
  final double latitude;

  /// Degrees east, -180 to 180.
  final double longitude;

  @override
  bool operator ==(Object other) => other is WsGeoPoint && other.latitude == latitude && other.longitude == longitude;

  @override
  int get hashCode => Object.hash(latitude, longitude);

  @override
  String toString() => 'WsGeoPoint(${latitude.toStringAsFixed(6)}, ${longitude.toStringAsFixed(6)})';
}

/// A correction from a new carrier scan glides only when it moves the marker more than this far;
/// closer corrections jump, because at tracking zoom they stay inside the marker's own disc.
const double wsSnapThresholdMeters = 200;

const double _meanEarthRadius = 6371008.8;
const double _mercatorEarthRadius = 6378137;
const double _maxMercatorLatitude = 85.05112878;

// Web Mercator world coordinates in [0, 1): x grows east, y grows south.
({double x, double y}) _project(WsGeoPoint p) {
  final lat = p.latitude.clamp(-_maxMercatorLatitude, _maxMercatorLatitude) * math.pi / 180;
  return (x: (p.longitude + 180) / 360, y: (1 - math.log(math.tan(lat) + 1 / math.cos(lat)) / math.pi) / 2);
}

WsGeoPoint _unproject(double x, double y) {
  final n = math.pi * (1 - 2 * y);
  final lat = math.atan((math.exp(n) - math.exp(-n)) / 2) * 180 / math.pi;
  var lon = (x * 360 - 180) % 360;
  if (lon >= 180) lon -= 360;
  return WsGeoPoint(lat, lon);
}

// Whether [p] has real coordinates: NaN or infinite degrees cannot be placed on the map.
bool _isReal(WsGeoPoint p) => p.latitude.isFinite && p.longitude.isFinite;

// The short way across the antimeridian: an east-west world delta in [-0.5, 0.5].
double _shortDx(double dx) => dx > 0.5 ? dx - 1 : (dx < -0.5 ? dx + 1 : dx);

/// [p] in Web Mercator world coordinates, each 0 to 1: x grows east from the antimeridian, y
/// grows south from the top of the map. Multiply by `tileSize * 2^zoom` for pixels.
({double x, double y}) wsMercator(WsGeoPoint p) => _project(p);

/// The point at Web Mercator world coordinates ([x], [y]); x wraps around the world.
WsGeoPoint wsFromMercator(double x, double y) => _unproject(x, y);

/// Great-circle distance between [a] and [b] in meters.
double wsDistanceMeters(WsGeoPoint a, WsGeoPoint b) {
  const rad = math.pi / 180;
  final dLat = (b.latitude - a.latitude) * rad;
  final dLon = (b.longitude - a.longitude) * rad;
  final h = math.pow(math.sin(dLat / 2), 2) + math.cos(a.latitude * rad) * math.cos(b.latitude * rad) * math.pow(math.sin(dLon / 2), 2);
  return 2 * _meanEarthRadius * math.asin(math.sqrt(h.clamp(0.0, 1.0)));
}

/// Ground meters covered by one logical pixel at [latitude] and web-map [zoom], for maps whose
/// zoom 0 shows the world in one [tileSize] tile (256; maps built on 512px tiles pass 512).
double wsMetersPerPixel(double latitude, double zoom, {double tileSize = 256}) =>
    2 * math.pi * _mercatorEarthRadius * math.cos(latitude * math.pi / 180) / (tileSize * math.pow(2, zoom));

/// [radians] wrapped into (-pi, pi].
double wsWrapAngle(double radians) {
  final a = radians % (2 * math.pi);
  return a > math.pi ? a - 2 * math.pi : a;
}

/// The angle [t] of the way from [from] to [to], turning the short way round: from 170 degrees
/// to -170 degrees passes through 180, never through 0. The result is wrapped into (-pi, pi].
double wsLerpAngle(double from, double to, double t) => wsWrapAngle(from + wsWrapAngle(to - from) * t);

/// The screen heading from [from] to [to] in radians, clockwise from east (0 east, pi/2 south,
/// pi west, -pi/2 north): the convention of `WsVehicleMarker.heading`. 0 when they coincide, or
/// when either has no real coordinates.
double wsHeading(WsGeoPoint from, WsGeoPoint to) {
  final a = _project(from);
  final b = _project(to);
  final dx = _shortDx(b.x - a.x);
  final dy = b.y - a.y;
  final h = math.atan2(dy, dx);
  return (dx == 0 && dy == 0) || h.isNaN ? 0 : wsWrapAngle(h);
}

// A move costing this many "doublings" (log2 of screens travelled, plus half the zoom change)
// takes the whole duration-camera: about seven screen widths, or six zoom levels.
const double _fullCameraEffort = 3;

/// How long a camera move takes, from the [screens] it travels (distance divided by viewport
/// width, measured at the wider of the two zooms) and the zoom levels it changes ([zoomDelta]).
///
/// Perceived effort grows with the logarithm of distance, so the time does too: a nudge takes
/// `duration-moderate` (300ms), a move of one screen about 500ms, and flights of about seven
/// screens or six zoom levels the full `duration-camera` (900ms). Nothing takes longer, and a
/// move that goes nowhere (or cannot be measured, such as NaN [screens]) takes zero. Under reduced
/// motion every move is instant.
Duration wsCameraDuration({required double screens, double zoomDelta = 0, bool reduceMotion = false}) {
  if (reduceMotion) return Duration.zero;
  final effort = math.log(1 + screens.abs()) / math.ln2 + zoomDelta.abs() / 2;
  if (effort.isNaN || effort <= 0) return Duration.zero;
  final f = (effort / _fullCameraEffort).clamp(0.0, 1.0);
  final min = WsDuration.moderate.inMicroseconds;
  final max = WsMotion.camera.duration.inMicroseconds;
  return Duration(microseconds: (min + (max - min) * f).round());
}

/// One camera move from ([from], [fromZoom]) to ([to], [toZoom]) in a viewport [viewportWidth]
/// logical pixels wide: its distance-aware [duration], its curve ([WsMotion.camera]'s
/// `easing-morph`), and the camera at any point of the way for maps you drive frame by frame.
///
/// Flights longer than the screen pull back at the midpoint just enough that both ends fit in
/// 80% of the viewport, then settle in, so the customer never loses the destination. Moves cross
/// the antimeridian the short way. For a map that animates itself, pass [duration] and [curve] to
/// its camera call instead.
///
/// ```dart
/// final move = WsCameraMove(from: camera.center, fromZoom: camera.zoom, to: routeCenter, toZoom: fitZoom,
///     viewportWidth: size.width, reduceMotion: context.wsReduceMotion);
/// controller.duration = move.duration;
/// controller.addListener(() => map.moveTo(move.centerAt(controller.value), move.zoomAt(controller.value)));
/// ```
@immutable
class WsCameraMove {
  /// Plans a camera move.
  factory WsCameraMove({
    required WsGeoPoint from,
    required WsGeoPoint to,
    required double fromZoom,
    required double toZoom,
    required double viewportWidth,
    double tileSize = 256,
    bool reduceMotion = false,
  }) {
    final a = _project(from);
    final b = _project(to);
    final dx = _shortDx(b.x - a.x);
    final dy = b.y - a.y;
    final world = math.sqrt(dx * dx + dy * dy);
    final wide = math.min(fromZoom, toZoom);
    final screens = viewportWidth <= 0 ? 0.0 : world * tileSize * math.pow(2, wide) / viewportWidth;
    var dip = 0.0;
    if (world > 0 && viewportWidth > 0) {
      // The zoom at which the whole move spans the fit share of the viewport.
      final fitZoom = math.log(_fitShare * viewportWidth / (world * tileSize)) / math.ln2;
      final over = (fromZoom + toZoom) / 2 - fitZoom;
      dip = over.isNaN ? 0.0 : math.max(0.0, over);
    }
    return WsCameraMove._(
      from: from,
      to: to,
      fromZoom: fromZoom,
      toZoom: toZoom,
      screens: screens,
      duration: wsCameraDuration(screens: screens, zoomDelta: toZoom - fromZoom, reduceMotion: reduceMotion),
      dx: dx,
      dy: dy,
      origin: a,
      dip: dip,
    );
  }

  const WsCameraMove._({
    required this.from,
    required this.to,
    required this.fromZoom,
    required this.toZoom,
    required this.screens,
    required this.duration,
    required double dx,
    required double dy,
    required ({double x, double y}) origin,
    required double dip,
  })  : _dx = dx,
        _dy = dy,
        _origin = origin,
        _dip = dip;

  // Mid-flight the camera may pull back so both ends fit in this share of the viewport.
  static const double _fitShare = 0.8;

  /// Where the camera starts.
  final WsGeoPoint from;

  /// Where the camera ends.
  final WsGeoPoint to;

  /// The starting zoom.
  final double fromZoom;

  /// The final zoom.
  final double toZoom;

  /// Viewport widths travelled, measured at the wider of the two zooms.
  final double screens;

  /// How long the move takes; see [wsCameraDuration].
  final Duration duration;

  final double _dx;
  final double _dy;
  final ({double x, double y}) _origin;
  final double _dip;

  /// The camera curve: `easing-morph`.
  Curve get curve => WsMotion.camera.curve;

  /// How many zoom levels the camera pulls back at the midpoint; 0 for moves that fit.
  double get pullBack => _dip;

  /// The camera center at linear progress [t] (0 to 1), eased by [curve].
  WsGeoPoint centerAt(double t) {
    if (t <= 0) return from;
    if (t >= 1) return to;
    final e = curve.transform(t);
    return _unproject(_origin.x + _dx * e, _origin.y + _dy * e);
  }

  /// The camera zoom at linear progress [t] (0 to 1), eased by [curve], including the
  /// mid-flight pull back.
  double zoomAt(double t) {
    if (t <= 0) return fromZoom;
    if (t >= 1) return toZoom;
    final e = curve.transform(t);
    return fromZoom + (toZoom - fromZoom) * e - _dip * 4 * e * (1 - e);
  }
}

/// The resting camera (centre and zoom) that frames [points] inside a [viewportWidth] by
/// [viewportHeight] logical-pixel viewport, keeping [padding] logical pixels clear on every side.
/// A single point, or points that coincide, settle at [maxZoom]. Zoom is clamped to [[minZoom],
/// [maxZoom]]. Built for the same web maps as [WsCameraMove] (zoom 0 shows the world in one
/// [tileSize] tile; maps built on 512px tiles pass 512). Longitudes are unwrapped from the first
/// point, so a pair that straddles the antimeridian frames the short way. Points without real
/// coordinates (NaN or infinite) are skipped; with none left the fit shows the whole world, centred
/// on (0, 0) at [minZoom].
///
/// ```dart
/// final fit = WsCameraFit(points: [me, listing], viewportWidth: size.width, viewportHeight: size.height);
/// map.jumpTo(center: fit.center, zoom: fit.zoom);
/// ```
@immutable
class WsCameraFit {
  /// Plans the fit.
  factory WsCameraFit({
    required List<WsGeoPoint> points,
    required double viewportWidth,
    required double viewportHeight,
    double padding = 48,
    double tileSize = 256,
    double maxZoom = 18,
    double minZoom = 0,
  }) {
    final usable = points.where(_isReal).toList();
    if (usable.isEmpty) return WsCameraFit._(center: const WsGeoPoint(0, 0), zoom: minZoom);
    final first = _project(usable.first);
    var minX = first.x, maxX = first.x, minY = first.y, maxY = first.y;
    for (final p in usable.skip(1)) {
      final q = _project(p);
      final x = first.x + _shortDx(q.x - first.x);
      if (x < minX) minX = x;
      if (x > maxX) maxX = x;
      if (q.y < minY) minY = q.y;
      if (q.y > maxY) maxY = q.y;
    }
    final center = _unproject((minX + maxX) / 2, (minY + maxY) / 2);
    final spanX = maxX - minX;
    final spanY = maxY - minY;
    // World units times tileSize times 2^zoom are pixels, so the fitting zoom is a log2.
    final availW = math.max(1.0, viewportWidth - 2 * padding);
    final availH = math.max(1.0, viewportHeight - 2 * padding);
    double zoomFor(double span, double avail) => span <= 0 ? maxZoom : math.log(avail / (span * tileSize)) / math.ln2;
    final zoom = spanX <= 0 && spanY <= 0 ? maxZoom : math.min(zoomFor(spanX, availW), zoomFor(spanY, availH));
    // A viewport that cannot be measured (NaN) falls back to the widest view.
    return WsCameraFit._(center: center, zoom: zoom.isNaN ? minZoom : zoom.clamp(minZoom, maxZoom).toDouble());
  }

  const WsCameraFit._({required this.center, required this.zoom});

  /// The camera centre that frames the points.
  final WsGeoPoint center;

  /// The zoom that fits the points with [padding] kept clear, clamped to the zoom range.
  final double zoom;
}

/// The vehicle marker travelling along [path]: where it is and which way it faces at any point
/// of [duration].
///
/// Between estimates the marker moves at constant speed (`easing-linear`) for exactly the time
/// until the next estimate, then waits at the end of the path until that estimate arrives: it
/// never runs ahead of the data. It turns toward each new leg over [turnDuration]
/// (`duration-moderate`, `easing-standard`) the short way round, starting from [fromHeading], so
/// the truck never snaps around or spins through 360 degrees. Headings follow
/// `WsVehicleMarker.heading` (radians clockwise from east).
///
/// Use [WsMarkerGlide.toEstimate] for the next leg and [WsMarkerGlide.correction] when a scan
/// moves the marker. Under reduced motion both jump to the end.
///
/// ```dart
/// final glide = WsMarkerGlide.toEstimate(from: shown, to: next.position, via: next.routePoints,
///     untilNextEstimate: next.at.difference(now), fromHeading: shownHeading, reduceMotion: context.wsReduceMotion);
/// controller.duration = glide.duration;
/// // in build: WsVehicleMarker(heading: glide.headingAt(controller.value)), placed at glide.positionAt(controller.value)
/// ```
@immutable
class WsMarkerGlide {
  /// A glide along [path] over [duration], eased by [curve]. Points without real coordinates
  /// (NaN or infinite) are skipped, a single point holds the marker there, and a negative
  /// [duration] jumps. With no real point left (an empty [path] included) the marker holds at
  /// (0, 0), as [WsCameraFit] does.
  factory WsMarkerGlide({
    required List<WsGeoPoint> path,
    required Duration duration,
    double? fromHeading,
    Curve curve = WsEasing.linear,
    Duration turnDuration = WsDuration.moderate,
    bool turns = true,
  }) {
    final usable = path.where(_isReal).toList();
    final route = usable.isEmpty ? const [WsGeoPoint(0, 0)] : usable;
    if (duration.isNegative) duration = Duration.zero;
    final pts = <({double x, double y})>[];
    for (final p in route.length == 1 ? [route.first, route.first] : route) {
      final q = _project(p);
      // Unwrap longitude so every leg takes the short way across the antimeridian.
      pts.add(pts.isEmpty ? q : (x: pts.last.x + _shortDx(q.x - pts.last.x), y: q.y));
    }
    final lengths = <double>[];
    var total = 0.0;
    for (var i = 0; i + 1 < pts.length; i++) {
      final dx = pts[i + 1].x - pts[i].x;
      final dy = pts[i + 1].y - pts[i].y;
      final l = math.sqrt(dx * dx + dy * dy);
      lengths.add(l);
      total += l;
    }
    final at = <double>[0];
    var run = 0.0;
    for (final l in lengths) {
      run += l;
      at.add(total == 0 ? 1 : run / total);
    }
    at[at.length - 1] = 1;
    final window = duration == Duration.zero ? 0.0 : turnDuration.inMicroseconds / duration.inMicroseconds;
    // Each leg's own direction, and the heading actually shown when the marker reaches it, so a
    // turn that is still under way when the next leg begins carries on smoothly.
    final travel = _firstHeading(pts, lengths);
    final legHeading = <double>[];
    final startHeading = <double>[];
    var shown = fromHeading ?? travel;
    for (var i = 0; i < lengths.length; i++) {
      startHeading.add(shown);
      final h = lengths[i] == 0 ? shown : wsWrapAngle(math.atan2(pts[i + 1].y - pts[i].y, pts[i + 1].x - pts[i].x));
      legHeading.add(h);
      shown = _turned(shown, h, at[i + 1] - at[i], window);
    }
    return WsMarkerGlide._(
      path: List.unmodifiable(route),
      duration: duration,
      curve: curve,
      turnDuration: turnDuration,
      turns: turns,
      heldHeading: wsWrapAngle(fromHeading ?? travel),
      points: pts,
      at: at,
      legHeading: legHeading,
      startHeading: startHeading,
      window: window,
    );
  }

  /// The next leg toward a new estimate: from [from] through [via] (route points, in order) to
  /// [to], at constant speed for [untilNextEstimate] ([WsMotion.glide]).
  factory WsMarkerGlide.toEstimate({
    required WsGeoPoint from,
    required WsGeoPoint to,
    List<WsGeoPoint> via = const [],
    required Duration untilNextEstimate,
    double? fromHeading,
    bool reduceMotion = false,
  }) {
    final spec = WsMotion.glide(untilNextEstimate).resolveFor(reduceMotion: reduceMotion);
    return WsMarkerGlide(path: [from, ...via, to], duration: spec.duration, curve: spec.curve, fromHeading: fromHeading);
  }

  /// A scan moved the marker from [from] to [to]. More than [wsSnapThresholdMeters] away it
  /// travels there over `duration-slow` on `easing-standard`; closer, it jumps. The marker keeps
  /// its [heading] either way: it slides to the scanned position instead of turning around.
  factory WsMarkerGlide.correction({required WsGeoPoint from, required WsGeoPoint to, double? heading, bool reduceMotion = false}) {
    final far = wsDistanceMeters(from, to) > wsSnapThresholdMeters;
    return WsMarkerGlide(
      path: [from, to],
      duration: far && !reduceMotion ? WsDuration.slow : Duration.zero,
      fromHeading: heading,
      curve: WsEasing.standard,
      turns: false,
    );
  }

  const WsMarkerGlide._({
    required this.path,
    required this.duration,
    required this.curve,
    required this.turnDuration,
    required this.turns,
    required double heldHeading,
    required List<({double x, double y})> points,
    required List<double> at,
    required List<double> legHeading,
    required List<double> startHeading,
    required double window,
  })  : _heldHeading = heldHeading,
        _points = points,
        _at = at,
        _legHeading = legHeading,
        _startHeading = startHeading,
        _window = window;

  static double _firstHeading(List<({double x, double y})> pts, List<double> lengths) {
    for (var i = 0; i < lengths.length; i++) {
      if (lengths[i] > 0) return math.atan2(pts[i + 1].y - pts[i].y, pts[i + 1].x - pts[i].x);
    }
    return 0;
  }

  // The heading shown [span] of the glide after a leg starts facing [from] and turns to [to].
  static double _turned(double from, double to, double span, double window) {
    if (window <= 0) return to;
    final p = (span / window).clamp(0.0, 1.0);
    return wsLerpAngle(from, to, WsEasing.standard.transform(p));
  }

  /// The points the marker travels through, in order.
  final List<WsGeoPoint> path;

  /// How long the glide takes; zero jumps straight to the end.
  final Duration duration;

  /// Progress curve: `easing-linear` between estimates, `easing-standard` for corrections.
  final Curve curve;

  /// How long the marker takes to face a new leg.
  final Duration turnDuration;

  /// Whether the marker turns to face its legs. Corrections keep their heading.
  final bool turns;

  // The heading a glide that does not turn keeps throughout.
  final double _heldHeading;
  final List<({double x, double y})> _points;
  final List<double> _at;
  final List<double> _legHeading;
  final List<double> _startHeading;
  final double _window;

  /// Where the glide starts.
  WsGeoPoint get start => path.first;

  /// Where the glide ends and the marker waits.
  WsGeoPoint get end => path.last;

  /// True when the glide has no duration: the marker is placed at [end] at once.
  bool get isJump => duration == Duration.zero;

  /// Ground length of the path in meters.
  double get lengthMeters {
    var m = 0.0;
    for (var i = 0; i + 1 < path.length; i++) {
      m += wsDistanceMeters(path[i], path[i + 1]);
    }
    return m;
  }

  // The leg holding eased progress [e], skipping legs of zero length.
  int _leg(double e) {
    var i = 0;
    while (i < _legHeading.length - 1 && (e >= _at[i + 1] || _at[i + 1] == _at[i])) {
      i++;
    }
    return i;
  }

  /// The marker position at linear progress [t] (0 to 1). Past 1 it stays at [end].
  WsGeoPoint positionAt(double t) {
    if (isJump || t >= 1) return end;
    if (t <= 0) return start;
    final e = curve.transform(t);
    final i = _leg(e);
    final span = _at[i + 1] - _at[i];
    final local = span == 0 ? 1.0 : ((e - _at[i]) / span).clamp(0.0, 1.0);
    final a = _points[i];
    final b = _points[i + 1];
    return _unproject(a.x + (b.x - a.x) * local, a.y + (b.y - a.y) * local);
  }

  /// The marker heading at linear progress [t] (0 to 1), in radians clockwise from east, wrapped
  /// into (-pi, pi].
  double headingAt(double t) {
    if (!turns) return _heldHeading;
    if (isJump) return _legHeading.last;
    final e = curve.transform(t.clamp(0.0, 1.0));
    final i = _leg(e);
    return wsWrapAngle(_turned(_startHeading[i], _legHeading[i], e - _at[i], _window));
  }

  /// The heading when the glide ends: pass it as the next glide's `fromHeading`.
  double get endHeading => headingAt(1);
}
