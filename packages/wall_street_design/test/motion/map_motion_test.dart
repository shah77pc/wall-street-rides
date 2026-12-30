import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:wall_street_design/wall_street_design.dart';

const _deg = math.pi / 180;

// A point [meters] from [from] along screen heading [heading] (radians clockwise from east),
// using the mean earth radius so it agrees with wsDistanceMeters.
WsGeoPoint _toward(WsGeoPoint from, double heading, double meters) {
  final w = wsMercator(from);
  final perWorld = 2 * math.pi * 6371008.8 * math.cos(from.latitude * _deg);
  final d = meters / perWorld;
  return wsFromMercator(w.x + math.cos(heading) * d, w.y + math.sin(heading) * d);
}

void main() {
  const phoenix = WsGeoPoint(33.4484, -112.0740);

  group('angles', () {
    test('wsWrapAngle wraps into (-pi, pi]', () {
      expect(wsWrapAngle(0), 0);
      expect(wsWrapAngle(math.pi), closeTo(math.pi, 1e-12));
      expect(wsWrapAngle(-math.pi), closeTo(math.pi, 1e-12), reason: '-pi is the same direction as pi');
      expect(wsWrapAngle(3 * math.pi / 2), closeTo(-math.pi / 2, 1e-12));
      expect(wsWrapAngle(-3 * math.pi / 2), closeTo(math.pi / 2, 1e-12));
      expect(wsWrapAngle(7 * math.pi), closeTo(math.pi, 1e-9));
    });

    test('wsLerpAngle turns the short way across +-pi', () {
      final from = 170 * _deg;
      final to = -170 * _deg;
      expect(wsLerpAngle(from, to, 0).abs(), closeTo(170 * _deg, 1e-9));
      expect(wsLerpAngle(from, to, 0.5).abs(), closeTo(math.pi, 1e-9));
      expect(wsLerpAngle(from, to, 0.25), closeTo(175 * _deg, 1e-9));
      expect(wsLerpAngle(from, to, 1), closeTo(to, 1e-9));
      for (var t = 0.0; t <= 1; t += 0.05) {
        expect(wsLerpAngle(from, to, t).abs(), greaterThanOrEqualTo(170 * _deg - 1e-9), reason: 'never swings through 0 (t $t)');
      }
      // And the other way round.
      expect(wsLerpAngle(-170 * _deg, 170 * _deg, 0.5).abs(), closeTo(math.pi, 1e-9));
      expect(wsLerpAngle(10 * _deg, -10 * _deg, 0.5), closeTo(0, 1e-9));
    });

    test('wsHeading follows the marker convention: clockwise from east', () {
      expect(wsHeading(phoenix, _toward(phoenix, 0, 500)), closeTo(0, 1e-6));
      expect(wsHeading(phoenix, const WsGeoPoint(33.4400, -112.0740)), closeTo(math.pi / 2, 1e-6), reason: 'south');
      expect(wsHeading(phoenix, const WsGeoPoint(33.4484, -112.0800)).abs(), closeTo(math.pi, 1e-6), reason: 'west');
      expect(wsHeading(phoenix, const WsGeoPoint(33.4600, -112.0740)), closeTo(-math.pi / 2, 1e-6), reason: 'north');
      expect(wsHeading(phoenix, phoenix), 0);
      expect(wsHeading(const WsGeoPoint(0, 179.9), const WsGeoPoint(0, -179.9)), closeTo(0, 1e-6), reason: 'east across the antimeridian');
    });
  });

  group('geometry', () {
    test('distances and scale', () {
      expect(wsDistanceMeters(const WsGeoPoint(0, 0), const WsGeoPoint(1, 0)), closeTo(111195, 120));
      expect(wsDistanceMeters(phoenix, phoenix), 0);
      expect(wsDistanceMeters(phoenix, _toward(phoenix, 1.1, 350)), closeTo(350, 1));
      expect(wsMetersPerPixel(0, 0), closeTo(156543.03, 0.01));
      expect(wsMetersPerPixel(0, 1), closeTo(wsMetersPerPixel(0, 0) / 2, 1e-6));
      expect(wsMetersPerPixel(60, 0), closeTo(wsMetersPerPixel(0, 0) / 2, 1e-3));
      expect(wsMetersPerPixel(0, 0, tileSize: 512), closeTo(wsMetersPerPixel(0, 0) / 2, 1e-6));
    });

    test('Mercator round trip', () {
      for (final p in [phoenix, const WsGeoPoint(-33.86, 151.21), const WsGeoPoint(64.1, -21.9), const WsGeoPoint(0, -179.99)]) {
        final w = wsMercator(p);
        final back = wsFromMercator(w.x, w.y);
        expect(back.latitude, closeTo(p.latitude, 1e-9));
        expect(back.longitude, closeTo(p.longitude, 1e-9));
      }
      expect(wsFromMercator(1.25, 0.5).longitude, closeTo(-90, 1e-9), reason: 'x wraps');
    });
  });

  group('camera', () {
    test('wsCameraDuration scales with distance and clamps', () {
      expect(wsCameraDuration(screens: 0), Duration.zero, reason: 'no move');
      expect(wsCameraDuration(screens: 5, zoomDelta: 2, reduceMotion: true), Duration.zero);
      final nudge = wsCameraDuration(screens: 0.001);
      expect(nudge, greaterThanOrEqualTo(WsDuration.moderate));
      expect(nudge, lessThan(const Duration(milliseconds: 305)));
      expect(wsCameraDuration(screens: 1), const Duration(milliseconds: 500));
      expect(wsCameraDuration(screens: 7), WsDuration.camera);
      expect(wsCameraDuration(screens: 1e6), WsDuration.camera, reason: 'never longer than duration-camera');
      expect(wsCameraDuration(screens: 0, zoomDelta: -6), WsDuration.camera, reason: 'zoom out counts as much as zoom in');
      expect(wsCameraDuration(screens: 1, zoomDelta: 2), const Duration(milliseconds: 700));
      var last = Duration.zero;
      for (var s = 0.01; s < 100; s *= 1.5) {
        final d = wsCameraDuration(screens: s);
        expect(d, greaterThanOrEqualTo(last));
        last = d;
      }
    });

    test('WsCameraMove starts and ends exactly, eases between, and pulls back on long flights', () {
      final move = WsCameraMove(from: phoenix, to: const WsGeoPoint(34.0522, -118.2437), fromZoom: 13, toZoom: 14, viewportWidth: 400);
      expect(move.centerAt(0), phoenix);
      expect(move.centerAt(1), const WsGeoPoint(34.0522, -118.2437));
      expect(move.zoomAt(0), 13);
      expect(move.zoomAt(1), 14);
      expect(move.duration, WsDuration.camera);
      expect(move.curve, same(WsEasing.morph));
      expect(move.screens, greaterThan(50));
      expect(move.pullBack, greaterThan(5));
      expect(move.zoomAt(0.5), lessThan(13), reason: 'both cities fit at the midpoint');
      // At the midpoint the whole flight spans 80% of the viewport.
      final perPx = wsMetersPerPixel(move.centerAt(0.5).latitude, move.zoomAt(0.5));
      final km = wsDistanceMeters(phoenix, const WsGeoPoint(34.0522, -118.2437));
      expect(km / perPx, closeTo(320, 32));

      final nudge = WsCameraMove(from: phoenix, to: _toward(phoenix, 0, 300), fromZoom: 15, toZoom: 15, viewportWidth: 400);
      expect(nudge.pullBack, 0);
      expect(nudge.zoomAt(0.5), 15);
      expect(nudge.duration, lessThan(const Duration(milliseconds: 500)));
      final mid = nudge.centerAt(0.5);
      expect(wsDistanceMeters(phoenix, mid), closeTo(150, 2), reason: 'morph is symmetric: halfway at half time');
    });

    test('WsCameraMove crosses the antimeridian the short way', () {
      final move = WsCameraMove(from: const WsGeoPoint(-17.7, 177.4), to: const WsGeoPoint(-14.3, -170.7), fromZoom: 6, toZoom: 6, viewportWidth: 400);
      for (var t = 0.0; t <= 1; t += 0.1) {
        expect(move.centerAt(t).longitude.abs(), greaterThan(170), reason: 'never over the prime meridian (t $t)');
      }
      expect(move.screens, lessThan(40));
    });

    test('wsCameraDuration treats an unmeasurable distance as no move', () {
      expect(wsCameraDuration(screens: double.nan), Duration.zero);
      expect(wsCameraDuration(screens: -1), const Duration(milliseconds: 500), reason: 'distance counts by size');
    });

    test('WsCameraFit skips points without real coordinates and centres on (0, 0) without any', () {
      const nowhere = WsGeoPoint(double.nan, double.infinity);
      final empty = WsCameraFit(points: const [], viewportWidth: 400, viewportHeight: 800, minZoom: 2);
      expect(empty.center, const WsGeoPoint(0, 0));
      expect(empty.zoom, 2);
      expect(WsCameraFit(points: const [nowhere], viewportWidth: 400, viewportHeight: 800).center, const WsGeoPoint(0, 0));
      final one = WsCameraFit(points: const [phoenix, nowhere], viewportWidth: 400, viewportHeight: 800);
      expect(one.center.latitude, closeTo(phoenix.latitude, 1e-9));
      expect(one.center.longitude, closeTo(phoenix.longitude, 1e-9));
      expect(one.zoom, 18, reason: 'a single point fits at maxZoom');
      final unmeasured = WsCameraFit(points: [phoenix, _toward(phoenix, 0, 1000)], viewportWidth: double.nan, viewportHeight: 800, minZoom: 3);
      expect(unmeasured.zoom.isFinite, isTrue);
    });
  });

  group('marker glide', () {
    test('ends exactly on the estimates and moves at constant speed', () {
      final to = _toward(phoenix, 0.4, 1000);
      final glide = WsMarkerGlide.toEstimate(from: phoenix, to: to, untilNextEstimate: const Duration(minutes: 3));
      expect(glide.positionAt(0), phoenix);
      expect(glide.positionAt(1), to);
      expect(glide.positionAt(1.5), to, reason: 'waits at the estimate');
      expect(glide.positionAt(-1), phoenix);
      expect(glide.curve, same(WsEasing.linear));
      expect(glide.duration, const Duration(minutes: 3));
      expect(glide.lengthMeters, closeTo(1000, 1));
      for (final t in [0.25, 0.5, 0.75]) {
        expect(wsDistanceMeters(phoenix, glide.positionAt(t)), closeTo(1000 * t, 2), reason: 't $t');
      }
      expect(glide.headingAt(0.5), closeTo(0.4, 1e-6));
    });

    test('follows the route through its points and turns the short way at each corner', () {
      final corner = _toward(phoenix, 0, 600);
      final end = _toward(corner, math.pi / 2, 600);
      final glide = WsMarkerGlide.toEstimate(from: phoenix, to: end, via: [corner], untilNextEstimate: const Duration(seconds: 12));
      expect(wsDistanceMeters(glide.positionAt(0.5), corner), lessThan(1));
      expect(glide.headingAt(0.25), closeTo(0, 1e-6), reason: 'east on the first leg');
      // The turn takes duration-moderate (300ms of 12s) after the corner.
      final turn = WsDuration.moderate.inMicroseconds / const Duration(seconds: 12).inMicroseconds;
      final mid = glide.headingAt(0.5 + turn / 2);
      expect(mid, greaterThan(0.1));
      expect(mid, lessThan(math.pi / 2 - 0.1));
      expect(glide.headingAt(0.5 + turn + 0.001), closeTo(math.pi / 2, 1e-6), reason: 'south once the turn is done');
      expect(glide.endHeading, closeTo(math.pi / 2, 1e-6));
    });

    test('turns from its previous heading across +-pi without spinning', () {
      final heading = -170 * _deg;
      final to = _toward(phoenix, heading, 800);
      final glide = WsMarkerGlide.toEstimate(from: phoenix, to: to, untilNextEstimate: const Duration(seconds: 3), fromHeading: 170 * _deg);
      expect(glide.headingAt(0), closeTo(170 * _deg, 1e-9));
      for (var t = 0.0; t <= 1; t += 0.01) {
        expect(glide.headingAt(t).abs(), greaterThanOrEqualTo(170 * _deg - 1e-6), reason: 'short way round (t $t)');
      }
      expect(glide.endHeading, closeTo(heading, 1e-6));
      final next = WsMarkerGlide.toEstimate(from: to, to: _toward(to, 0, 100), untilNextEstimate: const Duration(seconds: 3), fromHeading: glide.endHeading);
      expect(next.headingAt(0), closeTo(glide.endHeading, 1e-9), reason: 'the next leg picks up the shown heading');
    });

    test('a turn still under way carries into a short next leg', () {
      final a = _toward(phoenix, 0, 400);
      final b = _toward(a, math.pi / 2, 5);
      final c = _toward(b, math.pi, 400);
      final glide = WsMarkerGlide(path: [phoenix, a, b, c], duration: const Duration(seconds: 2));
      var last = glide.headingAt(0);
      for (var t = 0.0; t <= 1; t += 0.002) {
        final h = glide.headingAt(t);
        expect((wsWrapAngle(h - last)).abs(), lessThan(0.35), reason: 'no snap at t $t');
        last = h;
      }
    });

    test('corrections: under 200m jump, farther glide over duration-slow, heading kept', () {
      final near = WsMarkerGlide.correction(from: phoenix, to: _toward(phoenix, 2, 150), heading: 0.3);
      expect(near.isJump, isTrue);
      expect(near.positionAt(0), near.end);
      expect(near.headingAt(0), closeTo(0.3, 1e-12));
      final far = WsMarkerGlide.correction(from: phoenix, to: _toward(phoenix, 2, 500), heading: 0.3);
      expect(far.isJump, isFalse);
      expect(far.duration, WsDuration.slow);
      expect(far.curve, same(WsEasing.standard));
      for (final t in [0.0, 0.3, 0.7, 1.0]) {
        expect(far.headingAt(t), closeTo(0.3, 1e-12), reason: 'slides, never turns around');
      }
      expect(wsSnapThresholdMeters, 200);
      final reduced = WsMarkerGlide.correction(from: phoenix, to: _toward(phoenix, 2, 500), heading: 0.3, reduceMotion: true);
      expect(reduced.isJump, isTrue);
    });

    test('reduced motion and stale estimates jump to the latest estimate', () {
      final to = _toward(phoenix, 1, 900);
      final reduced = WsMarkerGlide.toEstimate(from: phoenix, to: to, untilNextEstimate: const Duration(minutes: 2), reduceMotion: true);
      expect(reduced.isJump, isTrue);
      expect(reduced.positionAt(0), to);
      expect(reduced.headingAt(0), closeTo(1, 1e-6));
      final stale = WsMarkerGlide.toEstimate(from: phoenix, to: to, untilNextEstimate: const Duration(seconds: -5));
      expect(stale.isJump, isTrue);
    });

    test('an empty or unplaceable path holds at (0, 0); unplaceable points are skipped', () {
      const nowhere = WsGeoPoint(double.nan, double.nan);
      for (final path in [const <WsGeoPoint>[], const [nowhere, nowhere]]) {
        final glide = WsMarkerGlide(path: path, duration: const Duration(seconds: 2));
        expect(glide.positionAt(0), const WsGeoPoint(0, 0), reason: '$path');
        expect(glide.positionAt(0.5), const WsGeoPoint(0, 0));
        expect(glide.headingAt(0.5).isFinite, isTrue);
        expect(glide.lengthMeters, 0);
      }
      final to = _toward(phoenix, 0, 500);
      final skipped = WsMarkerGlide(path: [phoenix, nowhere, to], duration: const Duration(seconds: 2));
      expect(skipped.path, [phoenix, to]);
      expect(skipped.lengthMeters, closeTo(500, 1));
      expect(skipped.headingAt(0.5), closeTo(0, 1e-6));
    });

    test('a single point holds the marker there and a negative duration jumps', () {
      final held = WsMarkerGlide(path: const [phoenix], duration: const Duration(seconds: 2), fromHeading: 0.5);
      expect(held.positionAt(0), phoenix);
      expect(wsDistanceMeters(held.positionAt(0.5), phoenix), lessThan(1e-6), reason: 'stays put mid-glide');
      expect(held.headingAt(0.5), closeTo(0.5, 1e-12));
      final to = _toward(phoenix, 1, 500);
      final back = WsMarkerGlide(path: [phoenix, to], duration: const Duration(seconds: -1));
      expect(back.isJump, isTrue);
      expect(back.duration, Duration.zero);
      expect(back.positionAt(0), to);
    });
  });
}
