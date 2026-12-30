import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ride_maps/ride_maps.dart';

void main() {
  const pickup = GeoPoint(32.7157, -117.1611);
  const dropoff = GeoPoint(32.7313, -117.1466);

  test('tile URL is opt-in XYZ with attribution and HTTPS', () {
    const tiles = TileConfig(
      urlTemplate: 'https://tiles.example/{z}/{x}/{y}.png',
      attribution: 'Example map data',
    );
    expect(tiles.tileUrl(12, 5, 9), 'https://tiles.example/12/5/9.png');
    expect(
      () => const TileConfig(
        urlTemplate: 'http://tiles.example/{z}/{x}/{y}',
        attribution: 'Example',
      ).tileUrl(1, 1, 1),
      throwsArgumentError,
    );
    expect(
      () => const TileConfig(
        urlTemplate: 'https://tiles.example/{z}/{x}',
        attribution: 'Example',
      ).tileUrl(1, 1, 1),
      throwsArgumentError,
    );
  });

  test('simulation traverses track and stays on final point', () async {
    final source = SimulatedLocationSource([
      pickup,
      dropoff,
    ], interval: const Duration(milliseconds: 2));
    expect(source.simulated, isTrue);
    expect(await source.current(), pickup);
    expect(await source.checkAccess(), LocationAccess.granted);
    expect(await source.watch().take(3).toList(), [pickup, dropoff, dropoff]);
    expect(await source.current(), dropoff);
  });

  test(
    'polling surfaces failures, retries and never overlaps fetches',
    () async {
      int active = 0;
      int maximumActive = 0;
      int totalCalls = 0;
      final received = <int>[];
      final errors = <Object>[];
      final completed = Completer<void>();
      final updates = pollUpdates<int>(() async {
        active++;
        maximumActive = active > maximumActive ? active : maximumActive;
        final number = ++totalCalls;
        await Future<void>.delayed(const Duration(milliseconds: 12));
        active--;
        if (number == 2) throw StateError('temporary failed poll');
        return number;
      }, interval: const Duration(milliseconds: 2));
      late StreamSubscription<int> subscription;
      subscription = updates.listen((value) {
        received.add(value);
        if (received.length == 3 && !completed.isCompleted) {
          completed.complete();
        }
      }, onError: (Object error) => errors.add(error));
      await completed.future.timeout(const Duration(seconds: 3));
      await subscription.cancel();
      final callsAtCancel = totalCalls;
      await Future<void>.delayed(const Duration(milliseconds: 25));
      expect(totalCalls, callsAtCancel);
      expect(maximumActive, 1);
      expect(errors, hasLength(1));
      expect(received, [1, 3, 4]);
    },
  );

  testWidgets('map uses a schematic notice and has interactive pan/zoom', (
    tester,
  ) async {
    GeoPoint? tapped;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 390,
              height: 320,
              child: RideMap(
                onTap: (value) => tapped = value,
                markers: const [
                  RideMarker(
                    id: 'p',
                    point: pickup,
                    label: 'Pickup',
                    kind: RideMarkerKind.pickup,
                  ),
                  RideMarker(
                    id: 'd',
                    point: dropoff,
                    label: 'Destination',
                    kind: RideMarkerKind.dropoff,
                  ),
                ],
                route: const [pickup, dropoff],
                simulatedRoute: true,
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('SCHEMATIC MAP · NOT FOR NAVIGATION'), findsOneWidget);
    expect(find.byTooltip('Pickup'), findsOneWidget);
    expect(find.byTooltip('Destination'), findsOneWidget);
    final center = tester.getCenter(find.byType(RideMap));
    await tester.tapAt(center);
    expect(tapped, isNotNull);
    await tester.tap(find.byTooltip('Zoom in'));
    await tester.pump();
    await tester.dragFrom(center, const Offset(30, 40));
    await tester.pump();
    await tester.tapAt(center);
    expect(tapped, isNotNull);
    expect(tester.takeException(), isNull);
  });
}
