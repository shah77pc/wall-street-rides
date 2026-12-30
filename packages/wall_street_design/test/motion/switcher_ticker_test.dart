import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wall_street_design/wall_street_design.dart';

import '../helpers/ws_golden.dart';
import '../helpers/ws_test_app.dart';

Widget _host(Widget child, {bool reduce = false}) => wsTestApp(child, alignment: Alignment.topLeft, reduceMotion: reduce);

const _ms = Duration(milliseconds: 1);

// The ticker's own rolling glyphs (route transitions above it use FractionalTranslation too).
final Finder _rolls = find.descendant(of: find.byType(WsNumberTicker), matching: find.byType(FractionalTranslation));

void main() {
  group('WsSwitcher', () {
    Widget sw(Object key, String text, {WsSwitchKind kind = WsSwitchKind.fadeThrough, bool reverse = false, bool reduce = false}) =>
        _host(SizedBox(width: 240, height: 40, child: WsSwitcher(switchKey: key, kind: kind, reverse: reverse, child: Text(text))), reduce: reduce);

    testWidgets('the same key updates in place; a new key transitions', (t) async {
      await t.pumpWidget(sw('address', 'Step 1'));
      await t.pumpWidget(sw('address', 'Step 1, edited'));
      expect(find.text('Step 1'), findsNothing);
      expect(find.text('Step 1, edited'), findsOneWidget);
      expect(t.hasRunningAnimations, isFalse, reason: 'no transition without a new key');
      await t.pumpWidget(sw('delivery', 'Step 2'));
      await t.pump(const Duration(milliseconds: 150));
      expect(find.text('Step 1, edited'), findsOneWidget, reason: 'outgoing stays for the whole hand-off');
      expect(find.text('Step 2'), findsOneWidget);
      await t.pump(const Duration(milliseconds: 150) + _ms);
      expect(find.text('Step 1, edited'), findsNothing);
      expect(t.hasRunningAnimations, isFalse);
    });

    testWidgets('fade-through hands off at 35%: the old content is gone before the new one appears', (t) async {
      await t.pumpWidget(sw(0, 'Orders'));
      await t.pumpWidget(sw(1, 'Account'));
      await t.pump(const Duration(milliseconds: 50));
      expect(wsFadeOf(t, find.text('Orders')), greaterThan(0));
      expect(wsFadeOf(t, find.text('Account')), 0);
      await t.pump(const Duration(milliseconds: 55));
      expect(wsFadeOf(t, find.text('Orders')), closeTo(0, 1e-9));
      expect(wsFadeOf(t, find.text('Account')), closeTo(0, 1e-9));
      await t.pump(const Duration(milliseconds: 95));
      expect(wsFadeOf(t, find.text('Account')), inExclusiveRange(0, 1));
      expect(wsScaleOf(t, find.text('Account')), inExclusiveRange(WsMotion.fadeThroughScale, 1));
    });

    testWidgets('shared axis X travels with the reading direction, and back when reversed', (t) async {
      for (final reverse in [false, true]) {
        await t.pumpWidget(sw('a$reverse', 'Address', kind: WsSwitchKind.axisX, reverse: reverse));
        await t.pump(const Duration(seconds: 1));
        await t.pumpWidget(sw('b$reverse', 'Delivery', kind: WsSwitchKind.axisX, reverse: reverse));
        await t.pump(const Duration(milliseconds: 150));
        final incoming = wsShiftOf(t, find.text('Delivery')).dx;
        final outgoing = wsShiftOf(t, find.text('Address')).dx;
        final e = WsEasing.standard.transform(0.5);
        expect(incoming, closeTo((reverse ? -1 : 1) * WsMotion.axisDistance * (1 - e), 0.01), reason: 'reverse: $reverse');
        expect(outgoing, closeTo((reverse ? 1 : -1) * WsMotion.axisDistance * e, 0.01), reason: 'reverse: $reverse');
        await t.pump(const Duration(milliseconds: 151));
      }
    });

    testWidgets('shared axis Y and Z', (t) async {
      await t.pumpWidget(sw(0, 'Orders', kind: WsSwitchKind.axisY));
      await t.pumpWidget(sw(1, 'Order #WS-10482', kind: WsSwitchKind.axisY));
      await t.pump(const Duration(milliseconds: 150));
      expect(wsShiftOf(t, find.text('Order #WS-10482')).dy, greaterThan(0), reason: 'rises from below');
      expect(wsShiftOf(t, find.text('Orders')).dy, lessThan(0), reason: 'leaves upward');
      await t.pump(const Duration(milliseconds: 151));
      await t.pumpWidget(sw(2, 'Sizes', kind: WsSwitchKind.axisZ));
      await t.pump(const Duration(milliseconds: 150));
      expect(wsScaleOf(t, find.text('Sizes')), lessThan(1), reason: 'grows in');
      expect(wsScaleOf(t, find.text('Order #WS-10482')), greaterThan(1), reason: 'grows past');
    });

    testWidgets('rapid changes settle on the newest content', (t) async {
      await t.pumpWidget(sw(0, 'Active'));
      await t.pumpWidget(sw(1, 'Past'));
      await t.pump(const Duration(milliseconds: 60));
      await t.pumpWidget(sw(2, 'Returns'));
      await t.pump(const Duration(milliseconds: 60));
      await t.pumpWidget(sw(0, 'Active'));
      await t.pump(const Duration(milliseconds: 301));
      expect(find.text('Active'), findsOneWidget);
      expect(find.text('Past'), findsNothing);
      expect(find.text('Returns'), findsNothing);
      expect(t.hasRunningAnimations, isFalse);
    });

    testWidgets('leaving content gives up keyboard focus at once', (t) async {
      final old = FocusNode(debugLabel: 'old');
      addTearDown(old.dispose);
      Widget build(int key) => _host(SizedBox(
            width: 240,
            height: 48,
            child: WsSwitcher(switchKey: key, child: key == 0 ? TextButton(focusNode: old, onPressed: () {}, child: const Text('Address')) : const Text('Delivery')),
          ));
      await t.pumpWidget(build(0));
      old.requestFocus();
      await t.pump();
      expect(old.hasFocus, isTrue);
      await t.pumpWidget(build(1));
      await t.pump(const Duration(milliseconds: 50));
      expect(find.text('Address'), findsOneWidget, reason: 'still fading out');
      expect(old.hasFocus, isFalse);
      expect(old.canRequestFocus, isFalse);
      await t.pump(const Duration(milliseconds: 251));
    });

    testWidgets('reduced motion: a duration-instant crossfade that never moves', (t) async {
      await t.pumpWidget(sw(0, 'Address', kind: WsSwitchKind.axisX, reduce: true));
      await t.pumpWidget(sw(1, 'Delivery', kind: WsSwitchKind.axisX, reduce: true));
      await t.pump(const Duration(milliseconds: 50));
      expect(wsShiftOf(t, find.text('Delivery')), Offset.zero);
      expect(wsShiftOf(t, find.text('Address')), Offset.zero);
      expect(wsFadeOf(t, find.text('Delivery')), inExclusiveRange(0, 1));
      await t.pump(const Duration(milliseconds: 50) + _ms);
      expect(find.text('Address'), findsNothing);
      expect(t.hasRunningAnimations, isFalse);
    });
  });

  group('WsNumberTicker', () {
    test('aligns numbers on their last digit and keeps words whole', () {
      expect(wsTickerSlots(r'$9.99', r'$10.49'), [(r'$', r'$'), ('', '1'), ('9', '0'), ('.', '.'), ('9', '4'), ('9', '9')]);
      expect(wsTickerSlots('12 min', '9 min'), [('1', ''), ('2', '9'), (' min', ' min')]);
      expect(wsTickerSlots('2 d 4 h', '2 d 3 h'), [('2', '2'), (' d ', ' d '), ('4', '3'), (' h', ' h')]);
      expect(wsTickerSlots(r'$1,299.00', r'$999.00'), [(r'$', r'$'), ('1', ''), (',', ''), ('2', '9'), ('9', '9'), ('9', '9'), ('.', '.'), ('0', '0'), ('0', '0')]);
      expect(wsTickerSlots('12 min', 'Thu 8 pm'), [('12 min', 'Thu 8 pm')], reason: 'different words crossfade whole');
      expect(wsTickerSlots('3 items', '4 items'), [('3', '4'), (' items', ' items')]);
    });

    Widget ticker(String text, {WsTickerMode mode = WsTickerMode.roll, bool reduce = false, Key? key}) =>
        _host(WsNumberTicker(text, key: key, mode: mode, style: WsType.etaLarge), reduce: reduce);
    double width(WidgetTester t) => t.getSize(find.byType(WsNumberTicker)).width;

    testWidgets('keeps its width while digits roll (tabular figures)', (t) async {
      await loadWsFonts();
      await t.pumpWidget(ticker('12 min'));
      final w = width(t);
      await t.pumpWidget(ticker('11 min'));
      for (var i = 0; i <= 8; i++) {
        expect(width(t), closeTo(w, 0.01), reason: 'frame $i');
        await t.pump(const Duration(milliseconds: 50));
      }
      expect(t.hasRunningAnimations, isFalse);
      expect(width(t), closeTo(w, 0.01));
      for (final pair in [('18 min', '27 min'), (r'$84.99', r'$94.50'), ('2 d 4 h', '2 d 3 h')]) {
        await t.pumpWidget(ticker(pair.$1, key: ValueKey(pair)));
        final before = width(t);
        await t.pumpWidget(ticker(pair.$2, key: ValueKey(pair)));
        await t.pump(const Duration(milliseconds: 200));
        expect(width(t), closeTo(before, 0.01), reason: '${pair.$1} to ${pair.$2}');
        await t.pump(const Duration(milliseconds: 201));
      }
    });

    testWidgets('grows smoothly when the value gains a digit, and ends at its natural width', (t) async {
      await loadWsFonts();
      await t.pumpWidget(ticker(r'$10.49', key: const ValueKey('fresh')));
      final target = width(t);
      await t.pumpWidget(ticker(r'$9.99'));
      final start = width(t);
      expect(start, lessThan(target));
      await t.pumpWidget(ticker(r'$10.49'));
      var last = start;
      for (var i = 0; i < 8; i++) {
        await t.pump(const Duration(milliseconds: 50));
        expect(width(t), greaterThanOrEqualTo(last - 0.01), reason: 'no jump back at frame $i');
        expect(width(t), lessThanOrEqualTo(target + 0.01));
        last = width(t);
      }
      await t.pump(const Duration(milliseconds: 1));
      expect(width(t), closeTo(target, 0.01), reason: 'no jump when the roll settles');
    });

    testWidgets('a countdown rolls down; a rising price rolls up', (t) async {
      await t.pumpWidget(ticker('12 min'));
      await t.pumpWidget(ticker('11 min'));
      await t.pump(const Duration(milliseconds: 200));
      FractionalTranslation roll(String glyph) => t.widget<FractionalTranslation>(find.ancestor(of: find.text(glyph), matching: _rolls));
      expect(roll('2').translation.dy, greaterThan(0), reason: 'the old digit drops away');
      final incoming = t.widgetList<FractionalTranslation>(find.ancestor(of: find.text('1'), matching: _rolls)).single;
      expect(incoming.translation.dy, lessThan(0), reason: 'the new digit comes from above');
      await t.pump(const Duration(milliseconds: 201));
      await t.pumpWidget(ticker(r'$9.99', key: const ValueKey('price')));
      await t.pumpWidget(ticker(r'$10.49', key: const ValueKey('price')));
      await t.pump(const Duration(milliseconds: 200));
      expect(roll('4').translation.dy, greaterThan(0), reason: 'the new digit comes from below');
    });

    testWidgets('different words crossfade whole; fade mode never moves', (t) async {
      await t.pumpWidget(ticker('12 min'));
      await t.pumpWidget(ticker('Thu 8 pm'));
      await t.pump(const Duration(milliseconds: 200));
      expect(find.text('12 min'), findsOneWidget);
      expect(find.text('Thu 8 pm'), findsOneWidget);
      for (final f in t.widgetList<FractionalTranslation>(_rolls)) {
        expect(f.translation, Offset.zero);
      }
      await t.pump(const Duration(milliseconds: 201));
      await t.pumpWidget(ticker('3 items', mode: WsTickerMode.fade, key: const ValueKey('bag')));
      await t.pumpWidget(ticker('4 items', mode: WsTickerMode.fade, key: const ValueKey('bag')));
      await t.pump(const Duration(milliseconds: 200));
      expect(find.text('3'), findsOneWidget);
      for (final f in t.widgetList<FractionalTranslation>(_rolls)) {
        expect(f.translation, Offset.zero);
      }
    });

    testWidgets('speaks the new value at once; a change mid-roll ends on the newest value', (t) async {
      await t.pumpWidget(ticker('12 min'));
      await t.pumpWidget(ticker('11 min'));
      expect(find.bySemanticsLabel('11 min'), findsOneWidget);
      await t.pump(const Duration(milliseconds: 100));
      await t.pumpWidget(ticker('10 min'));
      await t.pump(const Duration(milliseconds: 401));
      expect(t.hasRunningAnimations, isFalse);
      expect(find.bySemanticsLabel('10 min'), findsOneWidget);
      expect(find.text('0'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
    });

    testWidgets('a decimal comma reads by value: 12,5 to 9,75 rolls down', (t) async {
      await t.pumpWidget(ticker('12,5 km'));
      await t.pumpWidget(ticker('9,75 km'));
      await t.pump(const Duration(milliseconds: 200));
      final outgoing = t.widget<FractionalTranslation>(find.ancestor(of: find.text('1'), matching: _rolls));
      expect(outgoing.translation.dy, greaterThan(0), reason: 'a smaller value drops away');
      await t.pump(const Duration(milliseconds: 201));
      await t.pumpWidget(ticker('1.299,00 €', key: const ValueKey('eu')));
      await t.pumpWidget(ticker('999,00 €', key: const ValueKey('eu')));
      await t.pump(const Duration(milliseconds: 200));
      expect(t.widget<FractionalTranslation>(find.ancestor(of: find.text('1'), matching: _rolls)).translation.dy, greaterThan(0), reason: '1299 to 999 is smaller');
    });

    testWidgets('right-to-left text keeps its own direction, at rest and mid-change', (t) async {
      Widget rtl(String text) => wsTestApp(WsNumberTicker(text, style: WsType.etaLarge), alignment: Alignment.topLeft, textDirection: TextDirection.rtl);
      final texts = find.descendant(of: find.byType(WsNumberTicker), matching: find.byType(Text));
      await t.pumpWidget(rtl('12 דקות'));
      expect(t.widget<Text>(texts).textDirection, TextDirection.rtl);
      await t.pumpWidget(rtl('11 דקות'));
      await t.pump(const Duration(milliseconds: 200));
      expect(texts, findsNWidgets(2), reason: 'right-to-left text crossfades whole');
      for (final text in t.widgetList<Text>(texts)) {
        expect(text.textDirection, TextDirection.rtl);
      }
      await t.pump(const Duration(milliseconds: 201));
      expect(t.widget<Text>(texts).data, '11 דקות');
    });

    testWidgets('reduced motion swaps at once', (t) async {
      await t.pumpWidget(ticker('12 min', reduce: true));
      await t.pumpWidget(ticker('11 min', reduce: true));
      expect(t.hasRunningAnimations, isFalse);
      expect(_rolls, findsNothing);
      expect(find.text('2'), findsNothing);
    });
  });
}
