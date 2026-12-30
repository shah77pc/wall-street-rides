import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wall_street_design/wall_street_design.dart';

import '../helpers/ws_test_app.dart';

Widget _host(Widget child, {bool reduce = false}) => wsTestApp(child, alignment: Alignment.topLeft, reduceMotion: reduce);

const _ms = Duration(milliseconds: 1);

double _opacityOf(WidgetTester t, Finder child) => t.widget<Opacity>(find.ancestor(of: child, matching: find.byType(Opacity)).first).opacity;

// WsAppear's own transforms, outermost first: the translate, then the scale.
List<Transform> _transforms(WidgetTester t) => t.widgetList<Transform>(find.descendant(of: find.byType(WsAppear), matching: find.byType(Transform))).toList();

Offset _shiftOf(WidgetTester t) {
  final m = _transforms(t)[0].transform;
  return Offset(m.getTranslation().x, m.getTranslation().y);
}

double _scaleOf(WidgetTester t) => _transforms(t)[1].transform.entry(0, 0);

void main() {
  group('WsAppear', () {
    testWidgets('fades up 8px over duration-moderate on easing-enter, then rests', (t) async {
      await t.pumpWidget(_host(const WsAppear(child: Text('Added to bag'))));
      final text = find.text('Added to bag');
      expect(_opacityOf(t, text), 0);
      expect(_shiftOf(t).dy, WsMotion.riseDistance);
      await t.pump(const Duration(milliseconds: 150));
      final e = WsEasing.enter.transform(0.5);
      expect(_opacityOf(t, text), closeTo(e, 0.01));
      expect(_shiftOf(t).dy, closeTo(WsMotion.riseDistance * (1 - e), 0.05));
      // A controller stops on the first frame past its end.
      await t.pump(const Duration(milliseconds: 150) + _ms);
      expect(_opacityOf(t, text), 1);
      expect(_shiftOf(t), Offset.zero);
      expect(t.hasRunningAnimations, isFalse);
    });

    testWidgets('leaves in duration-fast, ignores taps and leaves semantics at once', (t) async {
      var taps = 0;
      Widget build(bool visible) => _host(WsAppear(visible: visible, child: TextButton(onPressed: () => taps++, child: const Text('Undo'))));
      await t.pumpWidget(build(true));
      await t.pump(WsDuration.moderate);
      await t.pumpWidget(build(false));
      await t.pump(const Duration(milliseconds: 100));
      expect(_opacityOf(t, find.text('Undo')), inExclusiveRange(0, 1));
      await t.tap(find.text('Undo'), warnIfMissed: false);
      expect(taps, 0, reason: 'a tap during the exit acts on the destination state');
      expect(t.widget<ExcludeSemantics>(find.descendant(of: find.byType(WsAppear), matching: find.byType(ExcludeSemantics)).first).excluding, isTrue);
      expect(find.semantics.byLabel('Undo'), findsNothing);
      await t.pump(const Duration(milliseconds: 100) + _ms);
      expect(_opacityOf(t, find.text('Undo')), 0);
      expect(t.hasRunningAnimations, isFalse);
    });

    testWidgets('hidden content gives up keyboard focus and leaves traversal; shown again it takes part', (t) async {
      final inside = FocusNode(debugLabel: 'inside');
      addTearDown(inside.dispose);
      Widget build(bool visible) => _host(Column(children: [
            WsAppear(visible: visible, child: TextButton(focusNode: inside, onPressed: () {}, child: const Text('Undo'))),
            TextButton(onPressed: () {}, child: const Text('After')),
          ]));
      await t.pumpWidget(build(true));
      await t.pump(WsDuration.moderate);
      inside.requestFocus();
      await t.pump();
      expect(inside.hasFocus, isTrue);
      await t.pumpWidget(build(false));
      await t.pump();
      expect(inside.hasFocus, isFalse, reason: 'focus never stays on something leaving');
      expect(inside.canRequestFocus, isFalse, reason: 'Tab skips it');
      expect(inside.nearestScope!.traversalDescendants, isNot(contains(inside)));
      await t.pump(WsDuration.fast + _ms);
      await t.pumpWidget(build(true));
      inside.requestFocus();
      await t.pump();
      expect(inside.hasFocus, isTrue);
    });

    testWidgets('scale variant grows from 96%; delay holds the start', (t) async {
      await t.pumpWidget(_host(const WsAppear.scale(delay: Duration(milliseconds: 90), child: Text('Order placed'))));
      final text = find.text('Order placed');
      expect(_scaleOf(t), closeTo(WsMotion.scaleFrom, 1e-6));
      await t.pump(const Duration(milliseconds: 90));
      expect(_opacityOf(t, text), 0, reason: 'still waiting');
      await t.pump(const Duration(milliseconds: 300));
      expect(_opacityOf(t, text), 1);
      expect(_scaleOf(t), 1);
    });

    testWidgets('a negative delay counts as none', (t) async {
      await t.pumpWidget(_host(const WsAppear(delay: Duration(milliseconds: -200), child: Text('Added to bag'))));
      await t.pump(const Duration(milliseconds: 150));
      expect(_opacityOf(t, find.text('Added to bag')), closeTo(WsEasing.enter.transform(0.5), 0.01));
      await t.pump(const Duration(milliseconds: 150) + _ms);
      expect(_opacityOf(t, find.text('Added to bag')), 1);
      expect(t.hasRunningAnimations, isFalse);
    });

    testWidgets('animateOnMount false starts at rest', (t) async {
      await t.pumpWidget(_host(const WsAppear(animateOnMount: false, child: Text('Saved'))));
      expect(_opacityOf(t, find.text('Saved')), 1);
      expect(t.hasRunningAnimations, isFalse);
    });

    testWidgets('reduced motion: fade only, duration-instant, no delay', (t) async {
      await t.pumpWidget(_host(const WsAppear.scale(delay: Duration(milliseconds: 200), child: Text('Order placed')), reduce: true));
      final text = find.text('Order placed');
      expect(_shiftOf(t), Offset.zero);
      expect(_scaleOf(t), 1);
      await t.pump(const Duration(milliseconds: 50));
      expect(_opacityOf(t, text), inExclusiveRange(0, 1));
      await t.pump(const Duration(milliseconds: 50) + _ms);
      expect(_opacityOf(t, text), 1);
      expect(t.hasRunningAnimations, isFalse);
    });
  });

  group('WsStagger', () {
    Widget list(int n, {bool reduce = false, int extra = 0, Key? key}) => _host(
          WsStagger(
            key: key,
            child: Column(children: WsStagger.items([for (var i = 0; i < n + extra; i++) SizedBox(key: ValueKey('row$i'), height: 10, child: Text('Row $i'))])),
          ),
          reduce: reduce,
        );
    double op(WidgetTester t, int i) => _opacityOf(t, find.byKey(ValueKey('row$i')));

    testWidgets('steps 30ms per row and caps the stagger at six rows', (t) async {
      await t.pumpWidget(list(12));
      for (var i = 0; i < 12; i++) {
        expect(op(t, i), 0);
      }
      await t.pump(const Duration(milliseconds: 160));
      for (var i = 0; i < 5; i++) {
        expect(op(t, i), greaterThan(op(t, i + 1)), reason: 'row $i started before row ${i + 1}');
      }
      for (var i = 6; i < 12; i++) {
        expect(op(t, i), op(t, 5), reason: 'row $i starts with row 6');
      }
      expect(op(t, 5), greaterThan(0));
      await t.pump(const Duration(milliseconds: 289));
      expect(op(t, 11), lessThan(1));
      await t.pump(const Duration(milliseconds: 2));
      for (var i = 0; i < 12; i++) {
        expect(op(t, i), 1);
      }
      expect(t.hasRunningAnimations, isFalse, reason: 'the whole entrance takes ${WsMotion.staggerTotal(12).inMilliseconds} ms');
    });

    testWidgets('only first appearances animate', (t) async {
      final key = GlobalKey();
      await t.pumpWidget(list(3, key: key));
      await t.pump(const Duration(seconds: 1));
      // A row added later appears at once.
      await t.pumpWidget(list(3, key: key, extra: 1));
      expect(op(t, 3), 1);
      expect(t.hasRunningAnimations, isFalse);
      // A row that leaves and comes back (scrolled away in a lazy list) does not replay.
      await t.pumpWidget(list(1, key: key));
      await t.pumpWidget(list(3, key: key));
      expect(op(t, 2), 1);
      expect(t.hasRunningAnimations, isFalse);
      // A new stagger key replays the entrance.
      await t.pumpWidget(list(3, key: GlobalKey()));
      expect(op(t, 0), 0);
      expect(t.hasRunningAnimations, isTrue);
    });

    testWidgets('WsStaggerItem without a WsStagger shows its child as is', (t) async {
      await t.pumpWidget(_host(const WsStaggerItem(index: 4, child: Text('Alone'))));
      expect(find.descendant(of: find.byType(WsStaggerItem), matching: find.byType(Opacity)), findsNothing);
      expect(t.hasRunningAnimations, isFalse);
    });

    testWidgets('reduced motion: every row fades in together in duration-instant', (t) async {
      await t.pumpWidget(list(8, reduce: true));
      await t.pump(const Duration(milliseconds: 50));
      for (var i = 1; i < 8; i++) {
        expect(op(t, i), op(t, 0));
      }
      await t.pump(const Duration(milliseconds: 50) + _ms);
      expect(op(t, 7), 1);
      expect(t.hasRunningAnimations, isFalse);
    });
  });

  group('WsPulse', () {
    testWidgets('repeats while active, stops when inactive', (t) async {
      await t.pumpWidget(_host(const WsPulse(child: SizedBox.square(dimension: 40))));
      expect(t.hasRunningAnimations, isTrue);
      await t.pump(const Duration(seconds: 5));
      expect(t.hasRunningAnimations, isTrue, reason: 'one ring every 2.4s');
      await t.pumpWidget(_host(const WsPulse(active: false, child: SizedBox.square(dimension: 40))));
      expect(t.hasRunningAnimations, isFalse);
    });

    testWidgets('repeat false plays one ring per trigger', (t) async {
      Widget build(int n) => _host(WsPulse(repeat: false, trigger: n, child: const SizedBox.square(dimension: 40)));
      await t.pumpWidget(build(0));
      expect(t.hasRunningAnimations, isTrue);
      await t.pump(WsMotion.pulsePeriod + _ms);
      expect(t.hasRunningAnimations, isFalse);
      await t.pumpWidget(build(0));
      expect(t.hasRunningAnimations, isFalse, reason: 'same trigger, no ring');
      await t.pumpWidget(build(1));
      expect(t.hasRunningAnimations, isTrue);
    });

    testWidgets('reduced motion: no animation, a resting ring instead', (t) async {
      await t.pumpWidget(_host(const WsPulse(child: SizedBox.square(dimension: 40)), reduce: true));
      expect(t.hasRunningAnimations, isFalse);
      final paint = find.descendant(of: find.byType(WsPulse), matching: find.byType(CustomPaint));
      expect(paint, findsOneWidget);
      expect(t.renderObject<RenderCustomPaint>(paint).painter, isNotNull);
    });
  });

  group('WsPressScale', () {
    testWidgets('scales to 98% in duration-instant and back in duration-fast', (t) async {
      await t.pumpWidget(_host(const WsPressScale(pressed: false, child: SizedBox.square(dimension: 40))));
      await t.pumpWidget(_host(const WsPressScale(pressed: true, child: SizedBox.square(dimension: 40))));
      var scale = t.widget<AnimatedScale>(find.byType(AnimatedScale));
      expect(scale.scale, WsMotion.pressScale);
      expect(scale.duration, WsDuration.instant);
      await t.pump(WsDuration.instant + _ms);
      expect(t.hasRunningAnimations, isFalse);
      await t.pumpWidget(_host(const WsPressScale(pressed: false, child: SizedBox.square(dimension: 40))));
      scale = t.widget<AnimatedScale>(find.byType(AnimatedScale));
      expect(scale.scale, 1);
      expect(scale.duration, WsDuration.fast);
    });

    testWidgets('wsPressScale follows a WsPressable press; reduced motion keeps the size', (t) async {
      for (final reduce in [false, true]) {
        await t.pumpWidget(_host(
          WsPressable(onPressed: () {}, builder: (context, state) => wsPressScale(state, const SizedBox(width: 120, height: 48, child: Text('Add to bag')))),
          reduce: reduce,
        ));
        final gesture = await t.startGesture(t.getCenter(find.text('Add to bag')));
        await t.pump(const Duration(milliseconds: 150));
        expect(t.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, reduce ? 1 : WsMotion.pressScale, reason: 'reduce: $reduce');
        await gesture.up();
        await t.pump(const Duration(milliseconds: 250));
        expect(t.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1);
      }
    });
  });

  testWidgets('reduced motion leaves nothing running across every primitive', (t) async {
    Widget build(int v) => _host(
          Column(children: [
            WsAppear(key: ValueKey('a$v'), child: const Text('Appear')),
            WsStagger(key: ValueKey('s$v'), child: Column(children: WsStagger.items([for (var i = 0; i < 8; i++) Text('Row $i')]))),
            SizedBox(height: 20, child: WsSwitcher(switchKey: v, kind: WsSwitchKind.axisX, child: Text('Step $v'))),
            WsNumberTicker('$v min'),
            const WsPulse(child: SizedBox.square(dimension: 20)),
            WsPressScale(pressed: v.isOdd, child: const SizedBox.square(dimension: 20)),
          ]),
          reduce: true,
        );
    await t.pumpWidget(build(12));
    await t.pump(WsDuration.instant + _ms);
    expect(t.hasRunningAnimations, isFalse);
    await t.pumpWidget(build(11));
    expect(find.bySemanticsLabel('11 min'), findsOneWidget, reason: 'the ticker swaps at once');
    await t.pump(WsDuration.instant + _ms);
    expect(t.hasRunningAnimations, isFalse, reason: 'every reduced fade is done within duration-instant');
    final scale = t.widget<AnimatedScale>(find.byType(AnimatedScale));
    expect(scale.scale, 1);
  });
}
