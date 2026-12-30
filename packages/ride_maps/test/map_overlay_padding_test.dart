import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ride_maps/ride_maps.dart';
import 'package:wall_street_design/wall_street_design.dart';

const origin = GeoPoint(32.7157, -117.1611);
const destination = GeoPoint(32.7489, -117.1458);
const route = [origin, destination];

void main() {
  testWidgets(
    'full bleed map fits route and credits around floating overlays',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      Widget app(double sheetHeight) => MaterialApp(
        theme: rideThemeData(Brightness.dark),
        home: Scaffold(
          body: RideMap(
            animateTransitions: false,
            contentPadding: EdgeInsets.fromLTRB(16, 112, 16, sheetHeight),
            controlsPadding: EdgeInsets.fromLTRB(8, 112, 8, sheetHeight),
            markers: const [
              RideMarker(id: 'p', point: origin, label: 'Origin'),
              RideMarker(id: 'd', point: destination, label: 'Destination'),
            ],
            route: route,
          ),
        ),
      );
      void check(double sheetHeight) {
        expect(tester.getSize(find.byType(RideMap)), const Size(430, 932));
        final p = tester.getRect(find.byKey(const ValueKey('ride-marker-p')));
        final d = tester.getRect(find.byKey(const ValueKey('ride-marker-d')));
        for (final marker in [p, d]) {
          expect(marker.top, greaterThanOrEqualTo(112));
          expect(marker.bottom, lessThanOrEqualTo(932 - sheetHeight));
          expect(marker.left, greaterThanOrEqualTo(16));
          expect(marker.right, lessThanOrEqualTo(414));
        }
        final credit = tester.getRect(find.textContaining('SCHEMATIC MAP'));
        expect(credit.bottom, lessThanOrEqualTo(932 - sheetHeight));
        expect(credit.top, greaterThanOrEqualTo(112));
        expect(
          tester.getRect(find.byTooltip('Fit route and markers')).top,
          greaterThanOrEqualTo(112),
        );
      }

      await tester.pumpWidget(app(180));
      check(180);
      await tester.pumpWidget(app(520));
      check(520);
      await tester.pumpWidget(app(660));
      check(660);
      expect(find.byTooltip('Zoom in'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'layout resizing does not reset a manual camera; fit restores it',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      Widget app(double sheetHeight) => MaterialApp(
        theme: rideThemeData(Brightness.dark),
        home: Scaffold(
          body: RideMap(
            animateTransitions: false,
            contentPadding: EdgeInsets.only(top: 112, bottom: sheetHeight),
            controlsPadding: EdgeInsets.only(top: 112, bottom: sheetHeight),
            markers: const [
              RideMarker(id: 'p', point: origin, label: 'Origin'),
              RideMarker(id: 'd', point: destination, label: 'Destination'),
            ],
            route: route,
          ),
        ),
      );
      final marker = find.byKey(const ValueKey('ride-marker-p'));
      await tester.pumpWidget(app(250));
      final original = tester.getCenter(marker);
      await tester.dragFrom(const Offset(180, 450), const Offset(80, -50));
      await tester.pump();
      final panned = tester.getCenter(marker);
      expect(panned, isNot(original));
      await tester.pumpWidget(app(440));
      expect(tester.getCenter(marker), panned);
      await tester.tap(find.byTooltip('Fit route and markers'));
      await tester.pump();
      expect(tester.getCenter(marker), isNot(panned));
      final fit = tester.getRect(marker);
      expect(fit.top, greaterThanOrEqualTo(112));
      expect(fit.bottom, lessThanOrEqualTo(492));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'explicit focus is shifted into the exposed map without cropping',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      Widget app(double sheetHeight) => MaterialApp(
        theme: rideThemeData(Brightness.dark),
        home: Scaffold(
          body: RideMap(
            animateTransitions: false,
            center: origin,
            contentPadding: EdgeInsets.only(top: 100, bottom: sheetHeight),
            markers: const [
              RideMarker(id: 'p', point: origin, label: 'Origin'),
            ],
          ),
        ),
      );
      final marker = find.byKey(const ValueKey('ride-marker-p'));
      await tester.pumpWidget(app(200));
      expect(tester.getCenter(marker).dy, closeTo(416, .001));
      await tester.pumpWidget(app(500));
      expect(tester.getCenter(marker).dy, closeTo(266, .001));
      expect(tester.getSize(find.byType(RideMap)), const Size(430, 932));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('constrained legacy route viewport refits on size change', (
    tester,
  ) async {
    Widget app(double height) => MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 430,
            height: height,
            child: RideMap(
              animateTransitions: false,
              markers: const [
                RideMarker(id: 'p', point: origin, label: 'Origin'),
                RideMarker(id: 'd', point: destination, label: 'Destination'),
              ],
              route: route,
            ),
          ),
        ),
      ),
    );
    await tester.pumpWidget(app(450));
    await tester.pumpWidget(app(200));
    for (final id in ['p', 'd']) {
      final rect = tester.getRect(find.byKey(ValueKey('ride-marker-$id')));
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.bottom, lessThanOrEqualTo(200));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('new stable pickup event animates once, including a moving sheet', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 932));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    Widget app(
      String? id,
      double sheet, {
      bool reduced = false,
      GeoPoint center = origin,
    }) => MaterialApp(
      theme: rideThemeData(Brightness.dark),
      home: Scaffold(
        body: RideMap(
          animateTransitions: !reduced,
          center: center,
          initialZoom: 13,
          contentPadding: EdgeInsets.only(top: 100, bottom: sheet),
          controlsPadding: EdgeInsets.only(top: 100, bottom: sheet),
          focusPoint: id == null ? null : destination,
          focusId: id,
          focusZoom: 15,
          markers: const [
            RideMarker(id: 'pickup', point: destination, label: 'Pickup'),
          ],
        ),
      ),
    );
    final pickup = find.byKey(const ValueKey('ride-marker-pickup'));
    await tester.pumpWidget(app(null, 200));
    await tester.pumpAndSettle();
    final before = tester.getCenter(pickup);
    await tester.pumpWidget(app('ride-1', 200));
    await tester.pump(const Duration(milliseconds: 100));
    final mid = tester.getCenter(pickup);
    expect(mid, isNot(before));
    expect(mid.dy, isNot(closeTo(416, .001)));
    // Sheet expands during the camera flight: update target without restarting.
    await tester.pumpWidget(app('ride-1', 500));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.getCenter(pickup).dy, isNot(closeTo(266, .001)));
    await tester.pumpAndSettle();
    final focused = tester.getCenter(pickup);
    expect(focused.dx, closeTo(215, .01));
    expect(focused.dy, closeTo(266, .01));
    await tester.dragFrom(const Offset(110, 220), const Offset(65, 0));
    await tester.pumpAndSettle();
    final panned = tester.getCenter(pickup);
    expect(panned, isNot(focused));
    // Same stable event and a new GPS center must not recenter.
    await tester.pumpWidget(
      app('ride-1', 500, center: const GeoPoint(32.72, -117.16)),
    );
    await tester.pumpAndSettle();
    expect(tester.getCenter(pickup), panned);
    // A genuinely new offer triggers a new focus even at same pickup.
    await tester.pumpWidget(app('ride-2', 500));
    await tester.pumpAndSettle();
    expect(tester.getCenter(pickup).dy, closeTo(266, .01));
    // Reduced motion snaps new focus to padded point without extra frames.
    await tester.pumpWidget(app('ride-3', 300, reduced: true));
    expect(tester.getCenter(pickup).dy, closeTo(366, .01));
    expect(tester.takeException(), isNull);
  });
}
