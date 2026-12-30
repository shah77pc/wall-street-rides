import 'dart:math' as math;

import 'geo.dart';

/// A configured local client-side service area. A dispatch server must still
/// validate authoritative boundaries; this package is not a security boundary.
/// Polygon areas are intended for city-scale geographic boundaries, not polar
/// or hemispheric polygons.
abstract class ServiceArea {
  final String id;
  final String name;

  ServiceArea({required this.id, required this.name}) {
    if (id.trim().isEmpty || name.trim().isEmpty) {
      throw ArgumentError('Service area id and name are required.');
    }
  }

  bool contains(GeoPoint point);
  Map<String, dynamic> toJson();

  factory ServiceArea.fromJson(Map<String, dynamic> json) {
    try {
      final id = json['id'];
      final name = json['name'];
      if (id is! String || name is! String) {
        throw const FormatException('Missing area id or name.');
      }
      if (json['type'] == 'circle') {
        final radius = json['radiusMeters'];
        if (radius is! num) {
          throw const FormatException('Missing circle radius.');
        }
        return CircleServiceArea(
          id: id,
          name: name,
          center: GeoPoint.fromJson(
            Map<String, dynamic>.from(json['center'] as Map),
          ),
          radiusMeters: radius.toDouble(),
        );
      }
      if (json['type'] == 'polygon') {
        final vertices = json['vertices'];
        if (vertices is! List) {
          throw const FormatException('Missing polygon vertices.');
        }
        return PolygonServiceArea(
          id: id,
          name: name,
          vertices: vertices
              .map(
                (point) =>
                    GeoPoint.fromJson(Map<String, dynamic>.from(point as Map)),
              )
              .toList(),
        );
      }
      throw const FormatException('Unsupported service area type.');
    } on TypeError {
      throw const FormatException('Invalid service area configuration.');
    } on ArgumentError {
      throw const FormatException('Invalid service area geometry.');
    }
  }
}

/// Circle boundary includes the exact edge.
class CircleServiceArea extends ServiceArea {
  final GeoPoint center;
  final double radiusMeters;

  CircleServiceArea({
    required super.id,
    required super.name,
    required this.center,
    required this.radiusMeters,
  }) {
    if (!radiusMeters.isFinite ||
        radiusMeters <= 0 ||
        !_valid(center) ||
        radiusMeters > 10000000) {
      throw ArgumentError('Circle radius must be positive and valid.');
    }
  }

  @override
  bool contains(GeoPoint point) =>
      _valid(point) && distanceMeters(center, point) <= radiusMeters;

  @override
  Map<String, dynamic> toJson() => {
    'type': 'circle',
    'id': id,
    'name': name,
    'center': center.toJson(),
    'radiusMeters': radiusMeters,
  };
}

bool _valid(GeoPoint point) =>
    point.latitude.isFinite &&
    point.longitude.isFinite &&
    point.latitude >= -90 &&
    point.latitude <= 90 &&
    point.longitude >= -180 &&
    point.longitude <= 180;

double _relativeLon(double lon, double anchor) =>
    ((lon - anchor + 540) % 360) - 180;

class _XY {
  final double x, y;
  const _XY(this.x, this.y);
}

double _orientation(_XY a, _XY b, _XY c) =>
    (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x);

bool _onSegment(_XY a, _XY b, _XY p) {
  const tolerance = 1e-10;
  return _orientation(a, b, p).abs() <= tolerance &&
      p.x >= math.min(a.x, b.x) - tolerance &&
      p.x <= math.max(a.x, b.x) + tolerance &&
      p.y >= math.min(a.y, b.y) - tolerance &&
      p.y <= math.max(a.y, b.y) + tolerance;
}

bool _intersect(_XY a, _XY b, _XY c, _XY d) {
  final abC = _orientation(a, b, c);
  final abD = _orientation(a, b, d);
  final cdA = _orientation(c, d, a);
  final cdB = _orientation(c, d, b);
  return ((abC > 0 && abD < 0 || abC < 0 && abD > 0) &&
          (cdA > 0 && cdB < 0 || cdA < 0 && cdB > 0)) ||
      _onSegment(a, b, c) ||
      _onSegment(a, b, d) ||
      _onSegment(c, d, a) ||
      _onSegment(c, d, b);
}

/// Simple polygon with an inclusive boundary and antimeridian support. Closing
/// the outer ring by repeating the first vertex is optional; holes are not
/// supported. Intersecting/degenerate rings are rejected.
class PolygonServiceArea extends ServiceArea {
  final List<GeoPoint> vertices;
  late final List<_XY> _points;
  late final double _anchor;

  PolygonServiceArea({
    required super.id,
    required super.name,
    required List<GeoPoint> vertices,
  }) : vertices = List.unmodifiable(_openRing(vertices)) {
    if (this.vertices.length < 3 ||
        this.vertices.length > 512 ||
        this.vertices.any((point) => !_valid(point)) ||
        this.vertices.toSet().length != this.vertices.length) {
      throw ArgumentError('Polygon needs 3–512 distinct valid vertices.');
    }
    _anchor = this.vertices.first.longitude;
    _points = this.vertices
        .map(
          (point) =>
              _XY(_relativeLon(point.longitude, _anchor), point.latitude),
        )
        .toList();
    double minX = _points.first.x;
    double maxX = minX;
    double twiceArea = 0;
    for (var i = 0; i < _points.length; i++) {
      final p = _points[i];
      final q = _points[(i + 1) % _points.length];
      minX = math.min(minX, p.x);
      maxX = math.max(maxX, p.x);
      twiceArea += p.x * q.y - q.x * p.y;
    }
    if (maxX - minX >= 180 || twiceArea.abs() <= 1e-10) {
      throw ArgumentError(
        'Polygon exceeds the city-scale longitude span or is degenerate.',
      );
    }
    final n = _points.length;
    for (var i = 0; i < n; i++) {
      for (var j = i + 1; j < n; j++) {
        // Adjacent segments share a vertex by definition.
        if (j == i + 1 || (i == 0 && j == n - 1)) continue;
        if (_intersect(
          _points[i],
          _points[(i + 1) % n],
          _points[j],
          _points[(j + 1) % n],
        )) {
          throw ArgumentError('Polygon boundary intersects itself.');
        }
      }
    }
  }

  static List<GeoPoint> _openRing(List<GeoPoint> ring) =>
      ring.length > 1 && ring.first == ring.last
      ? ring.sublist(0, ring.length - 1)
      : List.of(ring);

  @override
  bool contains(GeoPoint point) {
    if (!_valid(point)) return false;
    final p = _XY(_relativeLon(point.longitude, _anchor), point.latitude);
    var inside = false;
    for (var i = 0; i < _points.length; i++) {
      final a = _points[i];
      final b = _points[(i + 1) % _points.length];
      if (_onSegment(a, b, p)) return true;
      if ((a.y > p.y) != (b.y > p.y) &&
          p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x) {
        inside = !inside;
      }
    }
    return inside;
  }

  @override
  Map<String, dynamic> toJson() => {
    'type': 'polygon',
    'id': id,
    'name': name,
    'vertices': vertices.map((point) => point.toJson()).toList(),
  };
}

enum ServiceAreaCoverage { allowed, pickupOutside, dropoffOutside, bothOutside }

/// Client-side booking service-area policy. Empty enabled areas deny booking;
/// a deployment that does not use service areas must explicitly disable the
/// policy (the default). Both endpoints can be allowed by different areas.
class ServiceAreaPolicy {
  final bool enabled;
  final List<ServiceArea> areas;

  ServiceAreaPolicy({this.enabled = false, List<ServiceArea> areas = const []})
    : areas = List.unmodifiable(areas) {
    if (this.areas.map((area) => area.id).toSet().length != this.areas.length) {
      throw ArgumentError('Service area ids must be unique.');
    }
  }

  factory ServiceAreaPolicy.fromJson(Map<String, dynamic> json) {
    final enabled = json['enabled'];
    final areas = json['areas'];
    if (enabled is! bool || areas is! List) {
      throw const FormatException('Invalid service area policy.');
    }
    try {
      return ServiceAreaPolicy(
        enabled: enabled,
        areas: areas
            .map(
              (area) =>
                  ServiceArea.fromJson(Map<String, dynamic>.from(area as Map)),
            )
            .toList(),
      );
    } on TypeError {
      throw const FormatException('Invalid service area.');
    } on ArgumentError {
      throw const FormatException('Invalid service area configuration.');
    }
  }

  bool allowsPoint(GeoPoint point) =>
      _valid(point) && (!enabled || areas.any((area) => area.contains(point)));

  ServiceAreaCoverage checkTrip(GeoPoint pickup, GeoPoint dropoff) {
    final p = allowsPoint(pickup);
    final d = allowsPoint(dropoff);
    if (p && d) return ServiceAreaCoverage.allowed;
    if (!p && !d) return ServiceAreaCoverage.bothOutside;
    return !p
        ? ServiceAreaCoverage.pickupOutside
        : ServiceAreaCoverage.dropoffOutside;
  }

  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'areas': areas.map((area) => area.toJson()).toList(),
  };
}
