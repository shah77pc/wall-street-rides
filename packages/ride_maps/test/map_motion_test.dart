import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ride_maps/ride_maps.dart';
import 'package:wall_street_design/wall_street_design.dart';

const pickup = GeoPoint(32.7157, -117.1611);
const driver1 = GeoPoint(32.7200, -117.1611);
const driver2 = GeoPoint(32.7240, -117.1570);
const dropoff = GeoPoint(32.7313, -117.1466);
const startRoute = [pickup, GeoPoint(32.7313, -117.1611), dropoff];
const previewKey = ValueKey('motion-preview');

Widget mapApp({
  List<GeoPoint> route = const [],
  GeoPoint driver = driver1,
  bool reduced = false,
  bool animate = true,
}) {
  final map = RideMap(
    center: const GeoPoint(32.7235, -117.1548),
    initialZoom: 13,
    markers: [
      const RideMarker(
        id: 'pickup',
        point: pickup,
        label: 'Pickup',
        kind: RideMarkerKind.pickup,
      ),
      RideMarker(
        id: 'driver',
        point: driver,
        label: 'Driver',
        kind: RideMarkerKind.driver,
      ),
      const RideMarker(
        id: 'dropoff',
        point: dropoff,
        label: 'Destination',
        kind: RideMarkerKind.dropoff,
      ),
    ],
    route: route,
    simulatedRoute: true,
    animateTransitions: animate,
  );
  return MaterialApp(
    theme: rideThemeData(Brightness.dark),
    debugShowCheckedModeBanner: false,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
      child: child!,
    ),
    home: Scaffold(
      body: Center(
        child: RepaintBoundary(
          key: previewKey,
          child: SizedBox(width: 390, height: 350, child: map),
        ),
      ),
    ),
  );
}

double reveal(WidgetTester tester) {
  final paint = tester.widget<CustomPaint>(
    find.byKey(const ValueKey('ride-route-overlay')),
  );
  return (paint.painter as dynamic).reveal as double;
}

Offset driverCenter(WidgetTester tester) =>
    tester.getCenter(find.byKey(const ValueKey('ride-marker-driver')));

Future<void> capture(WidgetTester tester, String name) async {
  if (!const bool.fromEnvironment('RIDE_MAP_MOTION_CAPTURE')) return;
  await tester.runAsync(() async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(previewKey),
    );
    final image = await boundary.toImage(pixelRatio: 1.5);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    await File(
      '.dart_tool/map_motion_$name.png',
    ).writeAsBytes(data!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
    final inter = FontLoader('packages/wall_street_design/Inter')
      ..addFont(
        rootBundle.load('packages/wall_street_design/fonts/Inter-Variable.ttf'),
      );
    await inter.load();
  });

  testWidgets(
    'route draws over time only for new geometry, then stays stable',
    (tester) async {
      await tester.pumpWidget(mapApp(route: startRoute));
      expect(reveal(tester), lessThan(.1));
      await capture(tester, '00_start');
      await tester.pump(const Duration(milliseconds: 250));
      expect(reveal(tester), greaterThan(.05));
      expect(reveal(tester), lessThan(1));
      await capture(tester, '01_draw');
      await tester.pumpAndSettle();
      expect(reveal(tester), 1);
      await capture(tester, '02_settled');
      // Parent polling commonly returns a new list with the same coordinates.
      await tester.pumpWidget(mapApp(route: List.of(startRoute)));
      expect(reveal(tester), 1);
      await tester.pumpWidget(
        mapApp(route: const [pickup, GeoPoint(32.724, -117.154), dropoff]),
      );
      expect(reveal(tester), lessThan(.1));
      await tester.pumpAndSettle();
      expect(reveal(tester), 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'driver glides between distinct reported fixes and never replays identical polls',
    (tester) async {
      await tester.pumpWidget(mapApp(route: startRoute));
      await tester.pumpAndSettle();
      final before = driverCenter(tester);
      await tester.pumpWidget(mapApp(route: startRoute, driver: driver2));
      expect((driverCenter(tester) - before).distance, lessThan(1));
      await capture(tester, '03_driver_before');
      await tester.pump(const Duration(milliseconds: 250));
      final mid = driverCenter(tester);
      expect((mid - before).distance, greaterThan(3));
      await capture(tester, '04_driver_glide');
      await tester.pumpAndSettle();
      final after = driverCenter(tester);
      expect((after - mid).distance, greaterThan(3));
      expect((after - before).distance, greaterThan((mid - before).distance));
      await capture(tester, '05_driver_arrived');
      await tester.pumpWidget(
        mapApp(route: List.of(startRoute), driver: driver2),
      );
      await tester.pump(const Duration(milliseconds: 150));
      expect(driverCenter(tester), after);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'reduced motion and caller opt-out snap route, marker and camera',
    (tester) async {
      await tester.pumpWidget(mapApp(reduced: true, route: startRoute));
      expect(reveal(tester), 1);
      final before = driverCenter(tester);
      await tester.pumpWidget(
        mapApp(reduced: true, route: startRoute, driver: driver2),
      );
      final after = driverCenter(tester);
      expect((after - before).distance, greaterThan(10));
      expect(reveal(tester), 1);
      await tester.tap(find.byTooltip('Zoom in'));
      await tester.pump();
      final zoomed = driverCenter(tester);
      expect((zoomed - after).distance, greaterThan(3));
      await tester.pump(const Duration(milliseconds: 250));
      expect(driverCenter(tester), zoomed);
      await tester.pumpWidget(
        mapApp(animate: false, route: const [pickup, dropoff], driver: driver1),
      );
      expect(reveal(tester), 1);
      expect(tester.takeException(), isNull);
    },
  );
  if (const bool.fromEnvironment('RIDE_MAP_MOTION_RECORD')) {
    testWidgets('record actual premium map motion frames at playback cadence', (
      tester,
    ) async {
      await tester.pumpWidget(mapApp(route: startRoute));
      await capture(tester, 'record_000');
      // 25 * 66 ms covers route draw (900 ms) and endpoint pulse (1600 ms).
      for (var i = 1; i <= 25; i++) {
        await tester.pump(const Duration(milliseconds: 66));
        await capture(tester, 'record_${i.toString().padLeft(3, '0')}');
      }
      await tester.pumpAndSettle();
      await tester.pumpWidget(mapApp(route: startRoute, driver: driver2));
      await capture(tester, 'record_026');
      // 10 * 50 ms records the actual 500 ms position glide.
      for (var i = 1; i <= 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        await capture(tester, 'record_${(26 + i).toString().padLeft(3, '0')}');
      }
      await tester.pumpAndSettle();
      expect(reveal(tester), 1);
      expect(tester.takeException(), isNull);
    });
  }
}
