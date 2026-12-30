import 'dart:math' as math;

/// Immutable WGS84 latitude/longitude pair. Degrees, not radians.
class GeoPoint {
  final double latitude;
  final double longitude;

  const GeoPoint(this.latitude, this.longitude)
    : assert(latitude >= -90 && latitude <= 90),
      assert(longitude >= -180 && longitude <= 180);

  factory GeoPoint.fromJson(Map<String, dynamic> json) {
    final latitude = _number(json['latitude'] ?? json['lat']);
    final longitude = _number(json['longitude'] ?? json['lng'] ?? json['lon']);
    if (latitude < -90 ||
        latitude > 90 ||
        longitude < -180 ||
        longitude > 180) {
      throw const FormatException('Coordinate is outside valid WGS84 ranges.');
    }
    return GeoPoint(latitude, longitude);
  }

  Map<String, double> toJson() => {
    'latitude': latitude,
    'longitude': longitude,
  };

  @override
  bool operator ==(Object other) =>
      other is GeoPoint &&
      latitude == other.latitude &&
      longitude == other.longitude;

  @override
  int get hashCode => Object.hash(latitude, longitude);

  @override
  String toString() => 'GeoPoint($latitude, $longitude)';
}

double _number(dynamic value) {
  final number = value is num ? value.toDouble() : double.tryParse('$value');
  if (number == null || !number.isFinite) {
    throw const FormatException('Invalid numeric coordinate.');
  }
  return number;
}

/// Estimated great-circle distance on the earth (not road distance).
double distanceMeters(GeoPoint a, GeoPoint b) {
  const earthRadius = 6371008.8;
  const degreesToRadians = math.pi / 180;
  final aLat = a.latitude * degreesToRadians;
  final bLat = b.latitude * degreesToRadians;
  final deltaLat = (b.latitude - a.latitude) * degreesToRadians;
  final deltaLon = (b.longitude - a.longitude) * degreesToRadians;
  final h =
      math.pow(math.sin(deltaLat / 2), 2) +
      math.cos(aLat) * math.cos(bLat) * math.pow(math.sin(deltaLon / 2), 2);
  return earthRadius * 2 * math.asin(math.sqrt(h.clamp(0, 1)));
}

/// Approximate duration at a stated average speed. This does not model traffic.
Duration estimateTravelTime(double meters, {double speedKmh = 30}) {
  if (!meters.isFinite || meters < 0 || !speedKmh.isFinite || speedKmh <= 0) {
    throw ArgumentError('Distance must be non-negative and speed positive.');
  }
  return Duration(seconds: (meters * 3.6 / speedKmh).ceil());
}

/// Search result indicating whether its location is an offline demo fixture.
class PlaceResult {
  final String id;
  final String name;
  final String address;
  final GeoPoint point;
  final bool simulated;
  final bool storageAllowed;
  final String? source;

  const PlaceResult({
    required this.id,
    required this.name,
    required this.address,
    required this.point,
    required this.simulated,
    this.storageAllowed = true,
    this.source,
  });
}

/// A maneuver and travel segment supplied by the configured routing provider.
/// No steps are collected from location sensors; nothing is automatically read
/// aloud or used as an instruction to a real driver in demo mode.
class RouteStep {
  final String instruction;
  final String maneuverType;
  final String? modifier;
  final String? roadName;
  final GeoPoint location;
  final double distanceMeters;
  final int durationSeconds;
  final bool simulated;
  final int? exitNumber;
  final List<GeoPoint> points;

  RouteStep({
    required this.instruction,
    required this.maneuverType,
    required this.location,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.simulated,
    this.modifier,
    this.roadName,
    this.exitNumber,
    List<GeoPoint> points = const [],
  }) : points = List.unmodifiable(points) {
    if (instruction.trim().isEmpty ||
        maneuverType.trim().isEmpty ||
        !distanceMeters.isFinite ||
        distanceMeters < 0 ||
        durationSeconds < 0 ||
        (exitNumber != null && exitNumber! <= 0)) {
      throw ArgumentError('Invalid route step.');
    }
    if (simulated && !instruction.startsWith('Demo only:')) {
      throw ArgumentError(
        'Simulated instruction must carry a visible demo label.',
      );
    }
  }
}

/// A route between two successive waypoints. The provider owns leg totals;
/// individual step metrics may differ by rounding.
class RouteLeg {
  final String summary;
  final double distanceMeters;
  final int durationSeconds;
  final bool simulated;
  final List<RouteStep> steps;

  RouteLeg({
    required this.summary,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.simulated,
    List<RouteStep> steps = const [],
  }) : steps = List.unmodifiable(steps) {
    if (!distanceMeters.isFinite ||
        distanceMeters < 0 ||
        durationSeconds < 0 ||
        this.steps.any((step) => step.simulated != simulated)) {
      throw ArgumentError('Invalid route leg.');
    }
  }
}

/// Route returned by a provider. A simulated route is not a driving instruction.
class RouteResult {
  final List<GeoPoint> points;
  final double distanceMeters;
  final int durationSeconds;
  final bool simulated;
  final String source;
  final List<RouteLeg> legs;

  RouteResult({
    required List<GeoPoint> points,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.simulated,
    required this.source,
    List<RouteLeg> legs = const [],
  }) : points = List.unmodifiable(points),
       legs = List.unmodifiable(legs) {
    if (this.points.length < 2 ||
        !distanceMeters.isFinite ||
        distanceMeters < 0 ||
        durationSeconds < 0 ||
        this.legs.any((leg) => leg.simulated != simulated)) {
      throw ArgumentError('Route metrics or geometry are invalid.');
    }
  }

  Duration get duration => Duration(seconds: durationSeconds);

  /// Maneuvers in route order. A geometry-only route may have no steps.
  List<RouteStep> get steps =>
      List.unmodifiable(legs.expand((leg) => leg.steps));

  bool get hasInstructions => legs.any((leg) => leg.steps.isNotEmpty);

  /// Indicates provider-derived maneuver text, not certified live guidance.
  bool get hasRealInstructions => !simulated && hasInstructions;
}
