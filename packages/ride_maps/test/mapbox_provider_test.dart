import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ride_maps/ride_maps.dart';

void main() {
  const token = 'pk.mock.token';
  const from = GeoPoint(32.7157, -117.1611);
  const to = GeoPoint(32.7300, -117.1500);
  Map<String, dynamic> feature() => {
    'type': 'Feature',
    'geometry': {
      'type': 'Point',
      'coordinates': [-117.1611, 32.7157],
    },
    'properties': {
      'mapbox_id': 'example-id',
      'name': 'Mock Place',
      'name_preferred': 'Mock preferred place',
      'full_address': 'Mock Street, San Diego',
    },
  };
  test('Mapbox public token validated; secret tokens never accepted', () {
    expect(
      () => RideGeoService.mapbox(publicToken: 'sk.mock.token'),
      throwsArgumentError,
    );
    expect(
      () => TileConfig.mapbox(publicToken: 'sk.mock.token'),
      throwsArgumentError,
    );
    expect(
      () => RideGeoService.mapbox(
        publicToken: token,
        useSearchBox: true,
        permanentGeocoding: true,
      ),
      throwsArgumentError,
    );
    final tile = TileConfig.mapbox(publicToken: token);
    expect(tile.isMapbox, isTrue);
    final url = Uri.parse(tile.tileUrl(12, 5, 9));
    expect(url.host, 'api.mapbox.com');
    expect(url.path, '/styles/v1/mapbox/dark-v11/tiles/256/12/5/9');
    expect(url.queryParameters['access_token'], token);
    expect(
      () => TileConfig.mapbox(publicToken: token, styleId: '../fake'),
      throwsArgumentError,
    );
  });

  test('temporary geocoding v6 parsing and no-storage metadata', () async {
    final client = MockClient((request) async {
      expect(request.url.path, '/search/geocode/v6/forward');
      expect(request.url.queryParameters['access_token'], token);
      expect(request.url.queryParameters['q'], '123 A & B');
      expect(request.url.queryParameters['permanent'], 'false');
      expect(request.url.queryParameters['autocomplete'], 'false');
      expect(request.url.queryParameters['country'], 'US');
      expect(request.url.queryParameters['limit'], '10');
      return http.Response(
        jsonEncode({
          'type': 'FeatureCollection',
          'features': [feature()],
        }),
        200,
      );
    });
    final service = RideGeoService.mapbox(
      publicToken: token,
      country: 'US',
      client: client,
    );
    final result = (await service.search('123 A & B', limit: 30)).single;
    expect(result.name, 'Mock preferred place');
    expect(result.point, from);
    expect(result.simulated, isFalse);
    expect(result.storageAllowed, isFalse);
    expect(result.source, 'Mapbox');
    service.close();
    client.close();
  });

  test(
    'permanent geocoding is explicit and Search Box remains temporary',
    () async {
      final permanent = MockClient((request) async {
        expect(request.url.queryParameters['permanent'], 'true');
        return http.Response(
          jsonEncode({
            'type': 'FeatureCollection',
            'features': [feature()],
          }),
          200,
        );
      });
      final service = RideGeoService.mapbox(
        publicToken: token,
        permanentGeocoding: true,
        client: permanent,
      );
      expect((await service.search('Address')).single.storageAllowed, isTrue);
      service.close();
      permanent.close();
      final searchbox = MockClient((request) async {
        expect(request.url.path, '/search/searchbox/v1/forward');
        expect(request.url.queryParameters.containsKey('permanent'), isFalse);
        return http.Response(
          jsonEncode({
            'type': 'FeatureCollection',
            'features': [feature()],
          }),
          200,
        );
      });
      final places = RideGeoService.mapbox(
        publicToken: token,
        useSearchBox: true,
        client: searchbox,
      );
      expect((await places.search('Airport')).single.storageAllowed, isFalse);
      places.close();
      searchbox.close();
    },
  );

  test(
    'Mapbox directions v5 uses provider instruction, coordinates and source attribution',
    () async {
      final client = MockClient((request) async {
        expect(
          request.url.path,
          '/directions/v5/mapbox/driving-traffic/-117.1611,32.7157;-117.15,32.73',
        );
        expect(request.url.queryParameters['access_token'], token);
        expect(request.url.queryParameters['steps'], 'true');
        expect(request.url.queryParameters['geometries'], 'geojson');
        expect(request.url.queryParameters['language'], 'es');
        return http.Response(
          jsonEncode({
            'code': 'Ok',
            'routes': [
              {
                'distance': 1800,
                'duration': 208.5,
                'geometry': {
                  'type': 'LineString',
                  'coordinates': [
                    [-117.1611, 32.7157],
                    [-117.1500, 32.7300],
                  ],
                },
                'legs': [
                  {
                    'distance': 1800,
                    'duration': 208.5,
                    'summary': 'Mock Road',
                    'steps': [
                      {
                        'distance': 1800,
                        'duration': 208.5,
                        'name': 'Mock Road',
                        'maneuver': {
                          'type': 'depart',
                          'modifier': 'straight',
                          'location': [-117.1611, 32.7157],
                          'instruction': 'Sigue por Mock Road',
                        },
                      },
                    ],
                  },
                ],
              },
            ],
          }),
          200,
        );
      });
      final service = RideGeoService.mapbox(
        publicToken: token,
        profile: 'driving-traffic',
        language: 'es',
        client: client,
      );
      final route = await service.route(from, to);
      expect(route.source, 'Mapbox Directions v5');
      expect(route.steps.single.instruction, 'Sigue por Mock Road');
      expect(route.hasRealInstructions, isTrue);
      expect(route.points.last, to);
      service.close();
      client.close();
    },
  );

  test(
    'Mapbox auth and throttle failures surface without printing token',
    () async {
      for (final status in [401, 403, 429]) {
        final client = MockClient(
          (_) async => http.Response('failure', status),
        );
        final service = RideGeoService.mapbox(
          publicToken: token,
          client: client,
        );
        await expectLater(
          service.search('test'),
          throwsA(
            predicate<Object>(
              (error) =>
                  error is RideGeoException &&
                  !error.toString().contains(token),
            ),
          ),
        );
        service.close();
        client.close();
      }
    },
  );

  testWidgets('Mapbox logo and required links render from local assets', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(child: SizedBox(width: 380, child: MapboxAttribution())),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsOneWidget);
    expect(find.text('© Mapbox'), findsOneWidget);
    expect(find.text('© OpenStreetMap'), findsOneWidget);
    expect(find.text('Improve this map'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
