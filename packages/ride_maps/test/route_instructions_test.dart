import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ride_maps/ride_maps.dart';

void main() {
  const pickup = GeoPoint(32.7157, -117.1611);
  const dropoff = GeoPoint(32.7300, -117.1500);

  test(
    'provider route requests ordered maneuver steps and parses leg metrics',
    () async {
      Map<String, dynamic> step(
        String type,
        String? modifier,
        String name,
        double distance,
        double seconds,
        List<double> coords, {
        int? exit,
      }) => {
        'name': name,
        'distance': distance,
        'duration': seconds,
        'maneuver': {
          'type': type,
          'location': coords,
          'modifier': ?modifier,
          'exit': ?exit,
        },
        'geometry': {
          'type': 'LineString',
          'coordinates': [coords, coords],
        },
      };
      final client = MockClient((request) async {
        expect(request.url.queryParameters['steps'], 'true');
        return http.Response(
          jsonEncode({
            'code': 'Ok',
            'routes': [
              {
                'distance': 1800,
                'duration': 205.9,
                'geometry': {
                  'type': 'LineString',
                  'coordinates': [
                    [-117.1611, 32.7157],
                    [-117.1500, 32.7300],
                  ],
                },
                'legs': [
                  {
                    'summary': 'Market Street, Park Boulevard',
                    'distance': 1800,
                    'duration': 205.9,
                    'steps': [
                      step('depart', 'straight', 'Market Street', 400, 40, [
                        -117.1611,
                        32.7157,
                      ]),
                      step('turn', 'right', 'Park Boulevard', 600, 62, [
                        -117.1580,
                        32.7170,
                      ]),
                      step('roundabout', null, 'Cedar Road', 800, 103.9, [
                        -117.1520,
                        32.725,
                      ], exit: 2),
                      step('arrive', null, '', 0, 0, [-117.1500, 32.7300]),
                    ],
                  },
                ],
              },
            ],
          }),
          200,
        );
      });
      final service = RideGeoService.network(
        geocodingEndpoint: Uri.parse('https://route.example/search'),
        routingEndpoint: Uri.parse('https://route.example/route/v1/driving'),
        client: client,
      );
      final route = await service.route(pickup, dropoff);
      expect(route.hasInstructions, isTrue);
      expect(route.hasRealInstructions, isTrue);
      expect(route.legs.single.summary, 'Market Street, Park Boulevard');
      expect(route.legs.single.distanceMeters, 1800);
      expect(route.steps.map((step) => step.instruction), [
        'Start on Market Street.',
        'Turn right onto Park Boulevard.',
        'Enter the roundabout and take exit 2 onto Cedar Road.',
        'Arrive at your destination.',
      ]);
      expect(route.steps[1].roadName, 'Park Boulevard');
      expect(route.steps[1].modifier, 'right');
      expect(route.steps[1].location, const GeoPoint(32.7170, -117.1580));
      expect(route.steps[2].exitNumber, 2);
      expect(route.steps.every((step) => !step.simulated), isTrue);
      expect(() => route.steps.clear(), throwsUnsupportedError);
      service.close();
      client.close();
    },
  );

  test(
    'geometry-only provider route never invents real instructions',
    () async {
      final client = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'code': 'Ok',
            'routes': [
              {
                'distance': 1800,
                'duration': 200,
                'geometry': {
                  'coordinates': [
                    [-117.1611, 32.7157],
                    [-117.1500, 32.7300],
                  ],
                },
              },
            ],
          }),
          200,
        ),
      );
      final service = RideGeoService.network(
        geocodingEndpoint: Uri.parse('https://route.example/search'),
        routingEndpoint: Uri.parse('https://route.example/route'),
        client: client,
      );
      final route = await service.route(pickup, dropoff);
      expect(route.steps, isEmpty);
      expect(route.hasRealInstructions, isFalse);
      service.close();
      client.close();
    },
  );

  test(
    'malformed provider steps fail closed, never claim usable guidance',
    () async {
      final client = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'code': 'Ok',
            'routes': [
              {
                'distance': 1800,
                'duration': 200,
                'geometry': {
                  'coordinates': [
                    [-117.1611, 32.7157],
                    [-117.1500, 32.7300],
                  ],
                },
                'legs': [
                  {
                    'distance': 1800,
                    'duration': 200,
                    'steps': [
                      {'maneuver': {}},
                    ],
                  },
                ],
              },
            ],
          }),
          200,
        ),
      );
      final service = RideGeoService.network(
        geocodingEndpoint: Uri.parse('https://route.example/search'),
        routingEndpoint: Uri.parse('https://route.example/route'),
        client: client,
      );
      await expectLater(
        service.route(pickup, dropoff),
        throwsA(isA<RideGeoException>()),
      );
      service.close();
      client.close();
    },
  );

  test(
    'demo maneuver segments have simulation labels and sum metrics',
    () async {
      final route = await RideGeoService.demo().route(pickup, dropoff);
      expect(route.hasInstructions, isTrue);
      expect(route.hasRealInstructions, isFalse);
      expect(route.steps, hasLength(3));
      expect(
        route.steps.every(
          (step) => step.simulated && step.instruction.startsWith('Demo only:'),
        ),
        isTrue,
      );
      expect(
        route.steps.map((s) => s.distanceMeters).reduce((a, b) => a + b),
        closeTo(route.distanceMeters, .001),
      );
      expect(
        route.steps.map((s) => s.durationSeconds).reduce((a, b) => a + b),
        route.durationSeconds,
      );
      expect(
        () => RouteStep(
          instruction: 'Turn left.',
          maneuverType: 'turn',
          location: pickup,
          distanceMeters: 1,
          durationSeconds: 1,
          simulated: true,
        ),
        throwsArgumentError,
      );
    },
  );

  test(
    'simulator cancellation is immediate even with large interval',
    () async {
      final source = SimulatedLocationSource([
        pickup,
        dropoff,
      ], interval: const Duration(seconds: 30));
      final first = Completer<GeoPoint>();
      final subscription = source.watch().listen((point) {
        if (!first.isCompleted) first.complete(point);
      });
      expect(await first.future.timeout(const Duration(seconds: 1)), pickup);
      await subscription.cancel().timeout(const Duration(milliseconds: 500));
      expect(await source.current(), pickup);
    },
  );
}
