import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ride_maps/ride_maps.dart';

void main() {
  const airport = GeoPoint(32.7338, -117.1933);
  const downtown = GeoPoint(32.7157, -117.1611);

  test('coordinates support backend JSON and reject invalid ranges', () {
    expect(airport.toJson(), {'latitude': 32.7338, 'longitude': -117.1933});
    expect(GeoPoint.fromJson({'lat': '32.7338', 'lng': '-117.1933'}), airport);
    expect(
      () => GeoPoint.fromJson({'lat': 91, 'lng': 0}),
      throwsFormatException,
    );
    expect(
      () => GeoPoint.fromJson({'lat': 'NaN', 'lng': 0}),
      throwsFormatException,
    );
    expect(() => GeoPoint.fromJson({'lat': 0}), throwsFormatException);
  });

  test('great circle distance gives sensible symmetric values', () {
    expect(distanceMeters(airport, airport), 0);
    expect(distanceMeters(airport, downtown), closeTo(3622, 70));
    expect(
      distanceMeters(airport, downtown),
      closeTo(distanceMeters(downtown, airport), .01),
    );
    expect(
      distanceMeters(const GeoPoint(0, 0), const GeoPoint(0, 1)),
      closeTo(111195, 10),
    );
    expect(
      distanceMeters(const GeoPoint(0, 179.9), const GeoPoint(0, -179.9)),
      closeTo(22239, 10),
    );
    expect(estimateTravelTime(1000, speedKmh: 36).inSeconds, 100);
    expect(() => estimateTravelTime(10, speedKmh: 0), throwsArgumentError);
  });

  test('demo provider fixture and route are explicitly simulated', () async {
    final service = RideGeoService.demo();
    final results = await service.search('San Diego airport');
    expect(results.single.point, airport);
    expect(results.single.simulated, isTrue);
    expect(await service.search('unmatched fake address'), isEmpty);
    final route = await service.route(airport, downtown);
    expect(route.simulated, isTrue);
    expect(route.points.first, airport);
    expect(route.points.last, downtown);
    expect(route.durationSeconds, greaterThan(0));
    expect(
      route.distanceMeters,
      greaterThanOrEqualTo(distanceMeters(airport, downtown)),
    );
    service.close();
  });

  test(
    'configured search and routing preserve coordinate order and provider metrics',
    () async {
      final client = MockClient((request) async {
        expect(request.headers['accept'], 'application/json');
        if (request.url.path == '/search') {
          expect(request.url.queryParameters['q'], 'A & B');
          expect(request.url.queryParameters['limit'], '8');
          return http.Response(
            jsonEncode([
              {
                'lat': '32.7338',
                'lon': '-117.1933',
                'name': 'Airport',
                'place_id': 100,
                'display_name': 'Airport, San Diego',
              },
              {'lat': 'NaN', 'lon': 'bad', 'display_name': 'Invalid fixture'},
            ]),
            200,
          );
        }
        expect(
          request.url.path,
          '/route/v1/driving/-117.1933,32.7338;-117.1611,32.7157',
        );
        expect(request.url.queryParameters['geometries'], 'geojson');
        return http.Response(
          jsonEncode({
            'code': 'Ok',
            'routes': [
              {
                'distance': 4200,
                'duration': 501.7,
                'geometry': {
                  'type': 'LineString',
                  'coordinates': [
                    [-117.1933, 32.7338],
                    [-117.1800, 32.7220],
                    [-117.1611, 32.7157],
                  ],
                },
              },
            ],
          }),
          200,
        );
      });
      final provider = RideGeoService.network(
        geocodingEndpoint: Uri.parse('https://geocode.example/search'),
        routingEndpoint: Uri.parse('https://route.example/route/v1/driving'),
        client: client,
      );
      expect(await provider.search(''), isEmpty);
      final places = await provider.search('A & B');
      expect(places, hasLength(1));
      expect(places.single.point, airport);
      expect(places.single.simulated, isFalse);
      final route = await provider.route(airport, downtown);
      expect(route.distanceMeters, 4200);
      expect(route.durationSeconds, 502);
      expect(route.simulated, isFalse);
      expect(route.points.first, airport);
      expect(route.points.last, downtown);
      expect(() => route.points.add(airport), throwsUnsupportedError);
      provider.close();
      client.close();
    },
  );

  test(
    'provider errors surface unless explicitly enabled demo fallback',
    () async {
      final client = MockClient(
        (_) async => http.Response('Rate limited', 429),
      );
      final service = RideGeoService.network(
        geocodingEndpoint: Uri.parse('https://geo.example/search'),
        routingEndpoint: Uri.parse('https://geo.example/route'),
        client: client,
      );
      await expectLater(
        service.search('airport'),
        throwsA(isA<RideGeoException>()),
      );
      await expectLater(
        service.route(airport, downtown),
        throwsA(isA<RideGeoException>()),
      );
      final fallback = RideGeoService.network(
        geocodingEndpoint: Uri.parse('https://geo.example/search'),
        routingEndpoint: Uri.parse('https://geo.example/route'),
        client: client,
        fallbackToDemo: true,
      );
      expect((await fallback.search('airport')).single.simulated, isTrue);
      expect((await fallback.route(airport, downtown)).simulated, isTrue);
      service.close();
      fallback.close();
      client.close();
    },
  );

  test('network providers refuse remote plaintext endpoints', () {
    expect(
      () => RideGeoService.network(
        geocodingEndpoint: Uri.parse('http://geo.example/search'),
        routingEndpoint: Uri.parse('https://geo.example/route'),
      ),
      throwsArgumentError,
    );
    final local = RideGeoService.network(
      geocodingEndpoint: Uri.parse('http://localhost:8000/search'),
      routingEndpoint: Uri.parse('http://10.0.2.2:8000/route'),
    );
    local.close();
  });
}
