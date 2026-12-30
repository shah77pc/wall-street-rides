import 'package:flutter_test/flutter_test.dart';
import 'package:ride_maps/ride_maps.dart';

void main() {
  const center = GeoPoint(32.7157, -117.1611);
  const far = GeoPoint(33, -118);
  test('circle checks local range and edge inclusively', () {
    const boundary = GeoPoint(32.7210, -117.1611);
    final circle = CircleServiceArea(
      id: 'sd',
      name: 'San Diego downtown',
      center: center,
      radiusMeters: distanceMeters(center, boundary),
    );
    expect(circle.contains(center), isTrue);
    expect(circle.contains(boundary), isTrue);
    expect(circle.contains(far), isFalse);
    expect(ServiceArea.fromJson(circle.toJson()).contains(boundary), isTrue);
    expect(
      () => CircleServiceArea(
        id: 'x',
        name: 'Invalid',
        center: center,
        radiusMeters: 0,
      ),
      throwsArgumentError,
    );
  });

  test('polygon accepts concave ring, vertex and edge, but not notch', () {
    final area = PolygonServiceArea(
      id: 'city',
      name: 'City',
      vertices: const [
        GeoPoint(0, 0),
        GeoPoint(0, 2),
        GeoPoint(1, 2),
        GeoPoint(1, 1),
        GeoPoint(2, 1),
        GeoPoint(2, 0),
        GeoPoint(0, 0),
      ],
    );
    expect(area.vertices, hasLength(6));
    expect(area.contains(const GeoPoint(0, 1)), isTrue);
    expect(area.contains(const GeoPoint(2, 1)), isTrue);
    expect(area.contains(const GeoPoint(0.5, 1.5)), isTrue);
    expect(area.contains(const GeoPoint(1.5, .5)), isTrue);
    expect(area.contains(const GeoPoint(1.5, 1.5)), isFalse);
    expect(
      ServiceArea.fromJson(area.toJson()).contains(const GeoPoint(.5, 1.5)),
      isTrue,
    );
  });

  test(
    'antimeridian polygon handles both sides without allowing opposite globe',
    () {
      final area = PolygonServiceArea(
        id: 'dateline',
        name: 'Dateline',
        vertices: const [
          GeoPoint(10, 179),
          GeoPoint(10, -179),
          GeoPoint(12, -179),
          GeoPoint(12, 179),
        ],
      );
      expect(area.contains(const GeoPoint(11, 179.5)), isTrue);
      expect(area.contains(const GeoPoint(11, -179.5)), isTrue);
      expect(area.contains(const GeoPoint(11, 180)), isTrue);
      expect(area.contains(const GeoPoint(11, 0)), isFalse);
    },
  );

  test('invalid shapes and malformed configs are rejected', () {
    expect(
      () => PolygonServiceArea(
        id: 'bad',
        name: 'Crossed',
        vertices: const [
          GeoPoint(0, 0),
          GeoPoint(1, 1),
          GeoPoint(0, 2),
          GeoPoint(2, 0),
          GeoPoint(2, 2),
        ],
      ),
      throwsArgumentError,
    );
    expect(
      () => ServiceArea.fromJson({
        'type': 'circle',
        'id': 'bad',
        'name': 'bad',
        'center': {'lat': 900, 'lon': 1},
        'radiusMeters': 10,
      }),
      throwsFormatException,
    );
    expect(
      () => ServiceAreaPolicy.fromJson({
        'enabled': true,
        'areas': [null],
      }),
      throwsFormatException,
    );
  });

  test('policy is explicit and classifies out-of-area endpoints', () {
    final area = CircleServiceArea(
      id: 'sd',
      name: 'City',
      center: center,
      radiusMeters: 1000,
    );
    final disabled = ServiceAreaPolicy();
    expect(disabled.checkTrip(center, far), ServiceAreaCoverage.allowed);
    final empty = ServiceAreaPolicy(enabled: true);
    expect(empty.checkTrip(center, far), ServiceAreaCoverage.bothOutside);
    final city = ServiceAreaPolicy(enabled: true, areas: [area]);
    expect(city.checkTrip(center, far), ServiceAreaCoverage.dropoffOutside);
    expect(city.checkTrip(far, center), ServiceAreaCoverage.pickupOutside);
    expect(city.checkTrip(center, center), ServiceAreaCoverage.allowed);
    expect(city.checkTrip(far, far), ServiceAreaCoverage.bothOutside);
    final read = ServiceAreaPolicy.fromJson(city.toJson());
    expect(read.checkTrip(center, far), ServiceAreaCoverage.dropoffOutside);
    expect(
      () => ServiceAreaPolicy(enabled: true, areas: [area, area]),
      throwsArgumentError,
    );
  });
}
