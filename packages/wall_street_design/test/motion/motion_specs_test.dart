import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wall_street_design/src/motion/motion_docs.dart';
import 'package:wall_street_design/wall_street_design.dart';

void main() {
  group('WsMotion specs', () {
    test('tie to the duration and easing tokens', () {
      expect(WsMotion.press.duration, WsDuration.instant);
      expect(WsMotion.press.exitDuration, WsDuration.fast);
      expect(WsMotion.hover.duration, WsDuration.fast);
      expect(WsMotion.fade.duration, WsDuration.fast);
      expect(WsMotion.enter.duration, WsDuration.moderate);
      expect(WsMotion.enter.curve, same(WsEasing.enter));
      expect(WsMotion.enter.exitDuration, WsDuration.fast);
      expect(WsMotion.enter.exitCurve, same(WsEasing.exit));
      expect(WsMotion.exit.curve, same(WsEasing.exit));
      expect(WsMotion.sheet.duration, WsDuration.sheet);
      expect(WsMotion.sheet.curve, same(WsEasing.sheet));
      expect(WsMotion.sheetRise.exitDuration, WsDuration.fast);
      expect(WsMotion.number.duration, WsDuration.number);
      expect(WsMotion.camera.duration, WsDuration.camera);
      expect(WsMotion.camera.curve, same(WsEasing.morph));
      expect(WsMotion.themeMorph.duration, WsDuration.slow);
      expect(WsMotion.grow.curve, same(WsEasing.morph));
      expect(WsMotion.pulse.duration, WsDuration.pulse);
      expect(WsMotion.staggerStep, WsDuration.stagger);
      expect(WsMotion.glide(const Duration(minutes: 4)).curve, same(WsEasing.linear));
    });

    test('every spec in the catalog uses token durations and curves', () {
      final durations = {WsDuration.instant, WsDuration.fast, WsDuration.moderate, WsDuration.sheet, WsDuration.number, WsDuration.slow, WsDuration.camera, WsDuration.pulse};
      for (final (name, s) in WsMotionSpecTable.specs) {
        expect(durations, contains(s.duration), reason: name);
        expect(durations, contains(s.exitDuration), reason: name);
        expect(wsEasingName(s.curve), isNot('custom'), reason: name);
        expect(wsEasingName(s.exitCurve), isNot('custom'), reason: name);
        // Exits run about two thirds of their enter, never longer.
        if (s.exitDuration != s.duration && name != 'press') {
          final ratio = s.exitDuration.inMicroseconds / s.duration.inMicroseconds;
          expect(ratio, inInclusiveRange(0.6, 0.75), reason: name);
        }
      }
    });

    test('reduced forms: cut becomes zero, fade becomes a duration-instant fade without movement', () {
      final cut = WsMotion.sheet.resolveFor(reduceMotion: true);
      expect(cut.duration, Duration.zero);
      expect(cut.exitDuration, Duration.zero);
      expect(cut.isReduced, isTrue);
      expect(cut.moves, isFalse);
      final fade = WsMotion.enter.resolveFor(reduceMotion: true);
      expect(fade.duration, WsDuration.instant);
      expect(fade.exitDuration, WsDuration.instant);
      expect(fade.moves, isFalse);
      expect(WsMotion.enter.resolveFor(reduceMotion: false), same(WsMotion.enter));
      expect(fade.reducedForm, same(fade), reason: 'reducing twice is stable');
      for (final s in [WsMotion.number, WsMotion.camera, WsMotion.themeMorph, WsMotion.expand, WsMotion.pulse]) {
        expect(s.reduced, WsReducedMotion.cut);
      }
      for (final s in [WsMotion.press, WsMotion.enter, WsMotion.exit, WsMotion.page, WsMotion.fadeThrough, WsMotion.sharedAxis, WsMotion.grow, WsMotion.sheetRise]) {
        expect(s.reduced, WsReducedMotion.fade);
      }
    });

    testWidgets('resolve reads MediaQuery.disableAnimations', (t) async {
      late WsMotionSpec normal;
      late WsMotionSpec reduced;
      await t.pumpWidget(Column(children: [
        Builder(builder: (c) {
          normal = WsMotion.enter.resolve(c);
          return const SizedBox();
        }),
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Builder(builder: (c) {
            reduced = WsMotion.enter.resolve(c);
            return const SizedBox();
          }),
        ),
      ]));
      expect(normal, WsMotion.enter);
      expect(reduced.isReduced, isTrue);
      expect(reduced.duration, WsDuration.instant);
    });

    test('reverseCurve keeps an exit accelerating away when it plays backwards', () {
      // Played backwards, the value runs 1 to 0 as time runs 0 to 1: at 10% of the time the
      // controller reads 0.9. An exit that accelerates away has barely moved by then.
      final spec = WsMotion.enter;
      final early = 1 - spec.reverseCurve.transform(0.9);
      final late = 1 - spec.reverseCurve.transform(0.1);
      expect(early, lessThan(0.05), reason: 'slow start');
      expect(late, greaterThan(0.8), reason: 'fast finish');
      expect(early, closeTo(spec.exitCurve.transform(0.1), 1e-9));
      // The unflipped curve would do the opposite: a fast start.
      expect(1 - spec.exitCurve.transform(0.9), greaterThan(0.1));
    });

    test('copyWith and equality', () {
      final s = WsMotion.enter.copyWith(duration: WsDuration.slow);
      expect(s.duration, WsDuration.slow);
      expect(s.exitDuration, WsDuration.fast);
      expect(s.curve, same(WsEasing.enter));
      expect(WsMotion.enter.copyWith(), WsMotion.enter);
      expect(WsMotion.enter == WsMotion.fade, isFalse);
    });
  });

  group('stagger timing', () {
    test('steps 30ms per item, capped at six items', () {
      expect(WsMotion.staggerDelay(0), Duration.zero);
      expect(WsMotion.staggerDelay(3), const Duration(milliseconds: 90));
      expect(WsMotion.staggerDelay(5), const Duration(milliseconds: 150));
      expect(WsMotion.staggerDelay(6), const Duration(milliseconds: 150));
      expect(WsMotion.staggerDelay(400), const Duration(milliseconds: 150));
      expect(WsMotion.staggerDelay(4, maxItems: 1), Duration.zero);
      expect(WsMotion.staggerDelay(-2), Duration.zero, reason: 'a negative index starts at once');
      expect(WsMotion.staggerTotal(0), Duration.zero);
      expect(WsMotion.staggerTotal(-1), Duration.zero);
      expect(WsMotion.staggerTotal(1), WsDuration.moderate);
      expect(WsMotion.staggerTotal(6), const Duration(milliseconds: 450));
      expect(WsMotion.staggerTotal(500), const Duration(milliseconds: 450));
    });
  });

  group('settle springs', () {
    List<double> sample(Simulation s, {double until = 1.2}) => [for (var t = 0.0; t <= until; t += 0.004) s.x(t)];

    test('critically damped: no bounce from rest, even after a fast fling toward the target', () {
      for (final spring in [WsMotion.settleSpring, WsMotion.flingSpring]) {
        expect(spring.damping, closeTo(2 * math.sqrt(spring.mass * spring.stiffness), 1e-9), reason: 'damping ratio 1');
        for (final v in [0.0, 2.0, 40.0, 4000.0]) {
          final xs = sample(WsMotion.settle(from: 0, to: 1, velocity: v, spring: spring));
          expect(xs.reduce((a, b) => a > b ? a : b), lessThanOrEqualTo(1 + 1e-9), reason: 'velocity $v never passes the snap');
          for (var i = 1; i < xs.length; i++) {
            expect(xs[i], greaterThanOrEqualTo(xs[i - 1] - 1e-9), reason: 'moves one way only (v $v)');
          }
        }
      }
    });

    test('a release away from the target turns around without passing it', () {
      final xs = sample(WsMotion.settle(from: 0.5, to: 1, velocity: -3));
      expect(xs.reduce((a, b) => a > b ? a : b), lessThanOrEqualTo(1 + 1e-9));
      expect(xs.last, closeTo(1, 1e-3));
    });

    test('lands in about a sheet snap', () {
      final settle = WsMotion.settle(from: 0, to: 1);
      expect(settle.x(0.28), greaterThan(0.95), reason: 'most of the way by duration-sheet');
      expect(settle.isDone(1), isTrue);
      expect(WsMotion.settle(from: 0, to: 1, spring: WsMotion.flingSpring).x(0.28), greaterThan(settle.x(0.28)), reason: 'fling spring is firmer');
    });

    test('reduced motion jumps', () {
      final s = WsMotion.settle(from: 0.2, to: 0.9, velocity: 5, reduceMotion: true);
      expect(s.isDone(0), isTrue);
      expect(s.x(0), 0.9);
      expect(s.dx(0), 0);
    });
  });

  testWidgets('wsAnimateTo uses the enter timing up and the exit timing down', (t) async {
    final c = AnimationController(vsync: const TestVSync());
    addTearDown(c.dispose);
    c.wsAnimateTo(1, WsMotion.enter);
    await t.pump();
    await t.pump(const Duration(milliseconds: 299));
    expect(c.value, lessThan(1));
    await t.pump(const Duration(milliseconds: 2));
    expect(c.value, 1);
    expect(c.status, AnimationStatus.completed);
    c.wsAnimateTo(0, WsMotion.enter);
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(c.value, closeTo(1 - WsEasing.exit.transform(0.5), 0.02), reason: 'exit curve in time order');
    await t.pump(const Duration(milliseconds: 101));
    expect(c.value, 0);
    expect(c.status, AnimationStatus.dismissed);
    c.wsAnimateTo(1, WsMotion.enter.resolveFor(reduceMotion: true));
    await t.pump();
    await t.pump(const Duration(milliseconds: 101));
    expect(c.value, 1);
    expect(SchedulerBinding.instance.transientCallbackCount, 0);
  });
}
