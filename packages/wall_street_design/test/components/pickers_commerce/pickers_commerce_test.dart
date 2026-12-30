import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wall_street_design/src/components/pickers_commerce/pickers_commerce_gallery.dart';
import 'package:wall_street_design/wall_street_design.dart';

import '../../helpers/ws_golden.dart';
import '../../helpers/ws_test_app.dart';

Widget _host(Widget child, {TextDirection textDirection = TextDirection.ltr}) => wsTestApp(child, textDirection: textDirection);

void main() {
  group('goldens', () {
    for (final entry in pickersCommerceGallery) {
      testWidgets(entry.name, (t) => wsGalleryGolden(t, entry));
    }
  });

  testWidgets('WsDatePicker picks a range, skips blocked days and moves with arrow keys', (t) async {
    DateTime? start, end;
    await t.pumpWidget(_host(StatefulBuilder(builder: (c, set) => WsDatePicker(
          today: DateTime(2026, 11, 10),
          range: true,
          start: start,
          end: end,
          firstDate: DateTime(2026, 11, 10),
          onChanged: (s, e) => set(() {
            start = s;
            end = e;
          }),
        ))));
    await t.tap(find.text('12'));
    await t.pump();
    await t.tap(find.text('15'));
    await t.pump();
    expect(start, DateTime(2026, 11, 12));
    expect(end, DateTime(2026, 11, 15));
    await t.tap(find.text('9'));
    await t.pump();
    expect(start, DateTime(2026, 11, 12), reason: 'days before firstDate are blocked');
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump();
    expect(start, DateTime(2026, 11, 16), reason: 'focus starts on the last tapped day and moves right; a new pick starts a new range');
  });

  testWidgets('WsStepper respects its limits', (t) async {
    var v = 1;
    await t.pumpWidget(_host(StatefulBuilder(builder: (c, set) => WsStepper(value: v, min: 1, max: 2, onChanged: (n) => set(() => v = n)))));
    await t.tap(find.bySemanticsLabel('Decrease'), warnIfMissed: false);
    expect(v, 1);
    await t.tap(find.bySemanticsLabel('Increase'));
    await t.pump();
    await t.tap(find.bySemanticsLabel('Increase'), warnIfMissed: false);
    expect(v, 2);
  });

  testWidgets('WsStarRating input responds to taps and arrows', (t) async {
    var v = 3;
    await t.pumpWidget(_host(StatefulBuilder(builder: (c, set) => WsStarRating(value: v.toDouble(), onChanged: (n) => set(() => v = n)))));
    await t.tap(find.byIcon(Icons.star_outline_rounded).last);
    await t.pump();
    expect(v, 5);
  });

  testWidgets('WsSizeSelector ignores sold-out sizes and flags low stock', (t) async {
    String? v;
    await t.pumpWidget(_host(StatefulBuilder(builder: (c, set) => WsSizeSelector(
          value: v,
          onChanged: (s) => set(() => v = s),
          groups: const {'Clothing': [WsSize('S'), WsSize('M', left: 1), WsSize('L', available: false)]},
        ))));
    await t.tap(find.text('L'), warnIfMissed: false);
    expect(v, isNull);
    await t.tap(find.text('M'));
    await t.pump();
    expect(v, 'M');
    expect(find.text('Only 1 left in M'), findsOneWidget);
  });

  testWidgets('WsPrice announces the sale', (t) async {
    await t.pumpWidget(_host(const WsPrice(price: 59.99, compareAt: 79.99)));
    expect(find.bySemanticsLabel(r'Now $59.99, was $79.99, 25% off'), findsOneWidget);
  });

  testWidgets('WsProductCard reports hover color and quick add', (t) async {
    Color? hovered;
    var added = false;
    await t.pumpWidget(_host(SizedBox(
      width: 200,
      child: WsProductCard(name: 'Tee', price: 20, designColor: const Color(0xFF2F5D50), onPressed: () {}, onAddToBag: () => added = true, onHoverColor: (c) => hovered = c),
    )));
    final gesture = await t.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    await gesture.moveTo(t.getCenter(find.text('Tee')));
    await t.pump();
    expect(hovered, const Color(0xFF2F5D50));
    await t.tap(find.bySemanticsLabel('Add Tee to bag'));
    expect(added, isTrue);
    await gesture.removePointer();
  });

  testWidgets('WsDatePicker gives every day its own labeled node', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(_host(WsDatePicker(today: DateTime(2026, 11, 10), start: DateTime(2026, 11, 12), onChanged: (_, _) {})));
    expect(t.getSemantics(find.bySemanticsLabel('Thursday, November 12, 2026, selected')), isSemantics(isSelected: true, isButton: true, hasTapAction: true));
    expect(find.bySemanticsLabel('Tuesday, November 10, 2026, today'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('WsTimePicker is one Tab stop and arrows skip full windows', (t) async {
    final handle = t.ensureSemantics();
    var v = 'a';
    await t.pumpWidget(_host(StatefulBuilder(builder: (c, set) => WsTimePicker(value: v, onChanged: (s) => set(() => v = s), slots: const [
          WsTimeSlot(id: 'a', label: '8–10 am'),
          WsTimeSlot(id: 'b', label: '10 am–12 pm', enabled: false),
          WsTimeSlot(id: 'c', label: '12–2 pm'),
        ]))));
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    expect(t.getSemantics(find.bySemanticsLabel('8–10 am')), isSemantics(isFocused: true, isChecked: true, hasCheckedState: true, isInMutuallyExclusiveGroup: true));
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.pump();
    expect(v, 'c');
    expect(t.getSemantics(find.bySemanticsLabel('12–2 pm')), isSemantics(isFocused: true));
    handle.dispose();
  });

  testWidgets('WsSizeSelector moves with arrow keys past sold-out sizes', (t) async {
    String? v = 'S';
    await t.pumpWidget(_host(StatefulBuilder(builder: (c, set) => WsSizeSelector(
          value: v,
          onChanged: (s) => set(() => v = s),
          groups: const {'Clothing': [WsSize('S'), WsSize('M', available: false), WsSize('L')]},
        ))));
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.pump();
    expect(v, 'L');
  });

  testWidgets('WsStarRating input steps with arrow keys and shows a focus ring', (t) async {
    var v = 3;
    await t.pumpWidget(_host(StatefulBuilder(builder: (c, set) => WsStarRating(value: v.toDouble(), onChanged: (n) => set(() => v = n)))));
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.pump();
    expect(v, 4);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await t.pump();
    expect(v, 2);
    final ring = t.widgetList<DecoratedBox>(find.descendant(of: find.byType(WsStarRating), matching: find.byType(DecoratedBox))).first;
    expect((ring.decoration as BoxDecoration).border!.top.color, wsTestColors().focusRing);
  });

  testWidgets('WsProductCard reads once and keeps its heart and quick add reachable', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(_host(SizedBox(
      width: 200,
      child: WsProductCard(name: 'Linen wrap dress', category: 'Women', price: 64, designColor: const Color(0xFFD8B4A0), onWishChanged: (_) {}, onPressed: () {}, onAddToBag: () {}),
    )));
    expect(find.bySemanticsLabel(r'Linen wrap dress, Women, $64'), findsOneWidget);
    expect(find.bySemanticsLabel('Add Linen wrap dress to wishlist'), findsOneWidget);
    expect(find.bySemanticsLabel('Add Linen wrap dress to bag'), findsOneWidget);
    expect(find.bySemanticsLabel(r'$64'), findsNothing);
    handle.dispose();
  });

  testWidgets('A rail card fits a four-digit review count at 156px', (t) async {
    await t.pumpWidget(_host(const Align(
      alignment: Alignment.topLeft,
      child: WsProductCard(variant: WsProductCardVariant.rail, name: 'Vitamin C serum', price: 28, designColor: Color(0xFFF2A541), rating: 4.6, reviewCount: 1284),
    )));
    expect(t.takeException(), isNull, reason: 'no RenderFlex overflow');
    expect(t.getSize(find.byType(WsProductCard)).width, 156);
    expect(find.text('(1.3k)'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'4\.6 stars')), findsOneWidget);
    await t.pumpWidget(_host(const WsStarRating(value: 4.6, count: 1284)));
    expect(find.text('(1,284)'), findsOneWidget, reason: 'full count at the standard 16px size');
  });

  test('wsMoney formats each currency rule', () {
    expect(wsMoney(84.99), r'$84.99', reason: 'null currency is USD');
    expect(wsMoney(120), r'$120', reason: 'whole amounts drop the cents');
    expect(wsMoney(58, currency: 'USD'), r'$58');
    expect(wsMoney(3684.67, currency: 'usd'), r'$3,684.67');
    expect(wsMoney(3684.67, withCode: true), r'$3,684.67 USD');
    expect(wsMoney(3684.67, currency: 'MXN'), r'MX$3,684.67');
    expect(wsMoney(3684.67, currency: 'MXN', withCode: true), r'MX$3,684.67 MXN');
    expect(wsMoney(40, currency: 'CAD'), r'CA$40');
    expect(wsMoney(40, currency: 'AUD'), r'A$40');
    expect(wsMoney(12.5, currency: 'EUR'), '€12.50');
    expect(wsMoney(9, currency: 'GBP'), '£9');
    expect(wsMoney(120, currency: 'SEK'), 'SEK 120');
    expect(wsMoney(120, currency: 'SEK', withCode: true), 'SEK 120', reason: 'the code is already the prefix');
    expect(wsMoney(1234567), r'$1,234,567');
    expect(wsMoney(-42.5), r'-$42.50', reason: 'refunds lead with the sign');
    expect(wsMoney(1200, currency: 'JPY'), '¥1,200', reason: 'zero-decimal currency has no cents');
    expect(wsMoney(1200.5, currency: 'jpy'), '¥1,201', reason: 'fractional JPY rounds to a whole unit');
    expect(wsMoney(1200, currency: 'JPY', withCode: true), '¥1,200 JPY');
    expect(wsMoney(1200000, currency: 'KRW'), '₩1,200,000');
    expect(wsMoney(-500, currency: 'JPY'), '-¥500', reason: 'refunds lead with the sign');
    expect(wsMoney(-0.4, currency: 'JPY'), '¥0', reason: 'rounds to zero and loses its sign');
  });

  testWidgets('WsPrice carries the currency to the price, compare-at and semantics', (t) async {
    await t.pumpWidget(_host(const WsPrice(price: 3684.67, compareAt: 4199, showCode: true)));
    expect(find.text(r'$3,684.67 USD'), findsOneWidget);
    expect(find.text(r'$4,199'), findsOneWidget);
    expect(find.bySemanticsLabel(r'Now $3,684.67 USD, was $4,199 USD, 12% off'), findsOneWidget);
    await t.pumpWidget(_host(const WsPrice(price: 1299, compareAt: 1599, currency: 'MXN')));
    expect(find.text(r'MX$1,299'), findsOneWidget);
    expect(find.text(r'MX$1,599'), findsOneWidget);
  });

  testWidgets('WsProductCard forwards its currency to the price and the spoken label', (t) async {
    await t.pumpWidget(_host(const SizedBox(
      width: 200,
      child: WsProductCard(name: 'Leather weekender bag', price: 189.5, compareAt: 229, currency: 'EUR', designColor: Color(0xFF6B4F3A)),
    )));
    expect(find.text('€189.50'), findsOneWidget);
    expect(find.text('€229'), findsOneWidget);
    expect(find.bySemanticsLabel('Leather weekender bag, now €189.50, was €229'), findsOneWidget);
  });

  testWidgets('WsPrice keeps the sale price neutral and badges the saving', (t) async {
    await t.pumpWidget(_host(const WsPrice(price: 59.99, compareAt: 79.99)));
    final sale = t.widget<Text>(find.text(r'$59.99'));
    expect(sale.style!.color, wsTestColors().contentPrimary);
    expect(find.text('25% off'), findsOneWidget);
  });

  testWidgets('WsTreeView reports expanded state and expands with the right arrow', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(_host(WsTreeView(selectedId: null, onSelected: (_) {}, nodes: const [
      WsTreeNode(id: 'men', label: 'Men', count: 3, children: [WsTreeNode(id: 'hoodies', label: 'Hoodies')]),
    ])));
    expect(t.getSemantics(find.bySemanticsLabel('Men, 3 items, level 1')), isSemantics(hasExpandedState: true, isExpanded: false));
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.pumpAndSettle();
    expect(find.text('Hoodies'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('WsTreeView expands with the chevron and selects rows', (t) async {
    String? sel;
    await t.pumpWidget(_host(WsTreeView(selectedId: sel, onSelected: (id) => sel = id, nodes: const [
      WsTreeNode(id: 'men', label: 'Men', children: [WsTreeNode(id: 'hoodies', label: 'Hoodies')]),
    ])));
    expect(find.text('Hoodies'), findsNothing);
    await t.tap(find.byIcon(Icons.chevron_right_rounded));
    await t.pumpAndSettle();
    await t.tap(find.text('Hoodies'));
    expect(sel, 'hoodies');
  });

  group('conventions', () {
    testWidgets('WsStepper grows minus and plus to tapTargetSize and defaults to wsMinTapTarget', (t) async {
      await t.pumpWidget(_host(WsStepper(value: 2, onChanged: (_) {})));
      for (final e in find.byType(WsPressable).evaluate()) {
        expect(e.size, const Size.square(wsMinTapTarget));
      }
      await t.pumpWidget(_host(WsStepper(value: 2, onChanged: (_) {}, tapTargetSize: 56)));
      expect(find.byType(WsPressable), findsNWidgets(2));
      for (final e in find.byType(WsPressable).evaluate()) {
        expect(e.size, const Size.square(56));
      }
      expect(t.getSize(find.byType(AnimatedContainer).first), const Size.square(36), reason: 'the buttons keep their painted size');
    });

    testWidgets('WsProductCard keeps its heart and quick add at wsMinTapTarget', (t) async {
      await t.pumpWidget(_host(SizedBox(width: 200, child: WsProductCard(name: 'Tee', price: 20, designColor: const Color(0xFF2F5D50), onWishChanged: (_) {}, onAddToBag: () {}))));
      expect(t.getSize(find.ancestor(of: find.byIcon(Icons.favorite_border_rounded), matching: find.byType(WsPressable)).first), const Size.square(wsMinTapTarget));
      expect(t.getSize(find.ancestor(of: find.byIcon(Icons.add_rounded), matching: find.byType(WsPressable)).first), const Size.square(wsMinTapTarget));
    });

    testWidgets('WsStepper without onChanged ignores taps and keyboard and reports enabled:false', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(_host(const WsStepper(value: 2, onChanged: null)));
      await t.tap(find.bySemanticsLabel('Increase'), warnIfMissed: false);
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      expect(FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<WsPressable>(), isNull);
      expect(t.getSemantics(find.bySemanticsLabel('Increase')), isSemantics(isButton: true, hasEnabledState: true, isEnabled: false, hasTapAction: false));
      expect(t.getSemantics(find.bySemanticsLabel('Decrease')), isSemantics(isButton: true, hasEnabledState: true, isEnabled: false, hasTapAction: false));
      expect(t.getSemantics(find.bySemanticsLabel(RegExp('^Quantity'))), isSemantics(value: '2', hasIncreaseAction: false, hasDecreaseAction: false));
      handle.dispose();
    });

    testWidgets('WsDatePicker ignores taps and Enter on blocked days and reports them enabled:false', (t) async {
      final handle = t.ensureSemantics();
      final picked = <DateTime>[];
      await t.pumpWidget(_host(WsDatePicker(today: DateTime(2026, 11, 10), firstDate: DateTime(2026, 11, 10), isDisabled: (d) => d.day == 11, onChanged: (s, _) => picked.add(s))));
      await t.tap(find.text('9'), warnIfMissed: false);
      expect(picked, isEmpty);
      await t.tap(find.text('10'));
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pump();
      expect(picked, [DateTime(2026, 11, 10)], reason: 'Enter on the blocked 11th picks nothing');
      expect(t.getSemantics(find.bySemanticsLabel('Monday, November 9, 2026, unavailable')), isSemantics(isButton: true, hasEnabledState: true, isEnabled: false, hasTapAction: false));
      handle.dispose();
    });

    testWidgets('WsTimePicker and WsSizeSelector report unavailable choices enabled:false and ignore taps', (t) async {
      final handle = t.ensureSemantics();
      final picked = <String>[];
      await t.pumpWidget(_host(Column(mainAxisSize: MainAxisSize.min, children: [
        WsTimePicker(value: 'a', onChanged: picked.add, slots: const [WsTimeSlot(id: 'a', label: '8–10 am'), WsTimeSlot(id: 'b', label: '10 am–12 pm', enabled: false)]),
        WsSizeSelector(value: null, onChanged: picked.add, groups: const {'Clothing': [WsSize('S'), WsSize('L', available: false)]}),
      ])));
      await t.tap(find.text('10 am–12 pm'), warnIfMissed: false);
      await t.tap(find.text('L'), warnIfMissed: false);
      expect(picked, isEmpty);
      expect(t.getSemantics(find.bySemanticsLabel('10 am–12 pm, unavailable')), isSemantics(hasEnabledState: true, isEnabled: false, hasTapAction: false));
      expect(t.getSemantics(find.bySemanticsLabel('L, sold out')), isSemantics(hasEnabledState: true, isEnabled: false, hasTapAction: false));
      handle.dispose();
    });

    testWidgets('WsDatePicker lays days out right to left and ArrowLeft moves to the next day in RTL', (t) async {
      DateTime? start;
      await t.pumpWidget(_host(
        StatefulBuilder(builder: (c, set) => WsDatePicker(today: DateTime(2026, 11, 10), start: start, onChanged: (s, _) => set(() => start = s))),
        textDirection: TextDirection.rtl,
      ));
      expect(t.getCenter(find.text('11')).dx, greaterThan(t.getCenter(find.text('12')).dx));
      await t.tap(find.text('12'));
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pump();
      expect(start, DateTime(2026, 11, 13));
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pump();
      expect(start, DateTime(2026, 11, 11));
    });

    testWidgets('WsStarRating input adds a star with ArrowLeft in RTL', (t) async {
      var v = 3;
      await t.pumpWidget(_host(StatefulBuilder(builder: (c, set) => WsStarRating(value: v.toDouble(), onChanged: (n) => set(() => v = n))), textDirection: TextDirection.rtl));
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await t.pump();
      expect(v, 4);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await t.pump();
      expect(v, 2);
    });

    testWidgets('WsTreeView expands with ArrowLeft and collapses with ArrowRight in RTL', (t) async {
      await t.pumpWidget(_host(
        WsTreeView(selectedId: null, onSelected: (_) {}, nodes: const [
          WsTreeNode(id: 'men', label: 'Men', children: [WsTreeNode(id: 'hoodies', label: 'Hoodies')]),
        ]),
        textDirection: TextDirection.rtl,
      ));
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await t.pumpAndSettle();
      expect(find.text('Hoodies'), findsNothing);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await t.pumpAndSettle();
      expect(find.text('Hoodies'), findsOneWidget);
      expect(t.getTopRight(find.text('Hoodies')).dx, lessThan(t.getTopRight(find.text('Men')).dx), reason: 'children indent from the right');
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await t.pumpAndSettle();
      expect(find.text('Hoodies'), findsNothing);
    });

    testWidgets('WsProductCard mirrors its badge, heart and quick add in RTL', (t) async {
      await t.pumpWidget(_host(
        SizedBox(width: 200, child: WsProductCard(name: 'Tee', price: 20, badge: 'New', designColor: const Color(0xFF2F5D50), onWishChanged: (_) {}, onAddToBag: () {})),
        textDirection: TextDirection.rtl,
      ));
      final mid = t.getCenter(find.byType(WsProductCard)).dx;
      expect(t.getCenter(find.text('New')).dx, greaterThan(mid));
      expect(t.getCenter(find.byIcon(Icons.favorite_border_rounded)).dx, lessThan(mid));
      expect(t.getCenter(find.byIcon(Icons.add_rounded)).dx, lessThan(mid));
    });

    testWidgets('WsStepper with a value outside min and max disables the way further out', (t) async {
      final values = <int>[];
      await t.pumpWidget(_host(WsStepper(value: 15, max: 10, onChanged: values.add)));
      expect(find.text('15'), findsOneWidget);
      await t.tap(find.bySemanticsLabel('Increase'), warnIfMissed: false);
      await t.tap(find.bySemanticsLabel('Decrease'));
      expect(values, hasLength(1));
      expect(values.single, lessThan(15));
      values.clear();
      await t.pumpWidget(_host(WsStepper(value: -3, onChanged: values.add)));
      await t.tap(find.bySemanticsLabel('Decrease'), warnIfMissed: false);
      await t.tap(find.bySemanticsLabel('Increase'));
      expect(values, hasLength(1));
      expect(values.single, greaterThan(-3));
    });

    testWidgets('WsStarRating display draws empty stars for NaN and negative and full stars over 5', (t) async {
      for (final (value, full) in [(double.nan, 0), (-2.0, 0), (7.0, 5)]) {
        await t.pumpWidget(_host(WsStarRating(value: value)));
        expect(t.takeException(), isNull, reason: '$value');
        expect(find.byIcon(Icons.star_rounded), findsNWidgets(full), reason: '$value');
        expect(find.byIcon(Icons.star_outline_rounded), findsNWidgets(5 - full), reason: '$value');
      }
    });

    testWidgets('WsStarRating input keeps out-of-range values and steps within 1 to 5', (t) async {
      final values = <int>[];
      await t.pumpWidget(_host(WsStarRating(value: 7, onChanged: values.add)));
      expect(find.byIcon(Icons.star_rounded), findsNWidgets(5));
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await t.pumpWidget(_host(WsStarRating(value: -2, onChanged: values.add)));
      expect(find.byIcon(Icons.star_outline_rounded), findsNWidgets(5));
      await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      expect(values, [5, 1]);
    });

    testWidgets('WsStarRating input with a NaN value renders empty stars', (t) async {
      await t.pumpWidget(_host(WsStarRating(value: double.nan, onChanged: (_) {})));
      expect(t.takeException(), isNull);
      expect(find.byIcon(Icons.star_outline_rounded), findsNWidgets(5));
      await t.pumpWidget(_host(WsStarRating(value: double.infinity, onChanged: (_) {})));
      expect(t.takeException(), isNull);
      expect(find.byIcon(Icons.star_rounded), findsNWidgets(5));
      await t.pumpWidget(_host(WsStarRating(value: double.negativeInfinity, onChanged: (_) {})));
      expect(t.takeException(), isNull);
      expect(find.byIcon(Icons.star_outline_rounded), findsNWidgets(5));
    });

    testWidgets('WsPrice shows a dash for NaN, leads negatives with the sign and ignores a NaN compare-at', (t) async {
      await t.pumpWidget(_host(const WsPrice(price: double.nan, compareAt: 79.99)));
      expect(find.text('—'), findsOneWidget);
      expect(find.textContaining('off'), findsNothing, reason: 'a price that is not a number is never a sale');
      await t.pumpWidget(_host(const WsPrice(price: -5)));
      expect(find.text(r'-$5'), findsOneWidget);
      await t.pumpWidget(_host(const WsPrice(price: 59.99, compareAt: double.nan)));
      expect(find.bySemanticsLabel(r'$59.99'), findsOneWidget);
      expect(find.textContaining('off'), findsNothing);
    });

    test('wsMoney shows a dash for NaN and infinity and drops the sign of a rounded-away negative', () {
      expect(wsMoney(double.nan), '—');
      expect(wsMoney(double.infinity), '—');
      expect(wsMoney(double.negativeInfinity, currency: 'EUR'), '—');
      expect(wsMoney(-0.001), r'$0');
      expect(wsMoney(2.999), r'$3');
    });

    testWidgets('WsDatePicker stops paging and arrowing at firstDate and lastDate', (t) async {
      final picked = <DateTime>[];
      await t.pumpWidget(_host(WsDatePicker(today: DateTime(2026, 11, 10), firstDate: DateTime(2026, 11, 10), lastDate: DateTime(2026, 12, 3), onChanged: (s, _) => picked.add(s))));
      await t.tap(find.bySemanticsLabel('Previous month'), warnIfMissed: false);
      await t.pump();
      expect(find.text('November 2026'), findsOneWidget, reason: 'nothing to pick before November');
      await t.tap(find.bySemanticsLabel('Next month'));
      await t.pump();
      expect(find.text('December 2026'), findsOneWidget);
      await t.tap(find.bySemanticsLabel('Next month'), warnIfMissed: false);
      await t.pump();
      expect(find.text('December 2026'), findsOneWidget, reason: 'nothing to pick after December');
      await t.tap(find.text('2'));
      for (var i = 0; i < 3; i++) {
        await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      }
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pump();
      expect(picked.last, DateTime(2026, 12, 3), reason: 'arrows stop on lastDate');
    });

    testWidgets('WsDatePicker shows the month of a start set from outside', (t) async {
      DateTime? start;
      late StateSetter set;
      await t.pumpWidget(_host(StatefulBuilder(builder: (c, s) {
        set = s;
        return WsDatePicker(today: DateTime(2026, 11, 10), start: start, onChanged: (_, _) {});
      })));
      expect(find.text('November 2026'), findsOneWidget);
      set(() => start = DateTime(2027, 2, 14));
      await t.pump();
      expect(find.text('February 2027'), findsOneWidget);
    });

    testWidgets('WsTimePicker and WsSizeSelector tab to the first open choice when the selected one is unavailable', (t) async {
      await t.pumpWidget(_host(WsTimePicker(value: 'a', onChanged: (_) {}, slots: const [WsTimeSlot(id: 'a', label: '8–10 am', enabled: false), WsTimeSlot(id: 'b', label: '10 am–12 pm')])));
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'option 1');
      await t.pumpWidget(_host(WsSizeSelector(value: 'S', onChanged: (_) {}, groups: const {'Clothing': [WsSize('S', available: false), WsSize('M')]})));
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'option 1');
    });

    testWidgets('WsTimePicker cells are whole pixels wide and three fit a row', (t) async {
      await t.pumpWidget(_host(Align(alignment: Alignment.topLeft, child: SizedBox(width: 301, child: WsTimePicker(value: null, onChanged: (_) {}, slots: const [WsTimeSlot(id: 'a', label: 'A'), WsTimeSlot(id: 'b', label: 'B'), WsTimeSlot(id: 'c', label: 'C')])))));
      final widths = [for (final l in ['A', 'B', 'C']) t.getSize(find.ancestor(of: find.text(l), matching: find.byType(AnimatedContainer)).first).width];
      expect(widths, everyElement(95));
      expect(t.getCenter(find.text('C')).dy, t.getCenter(find.text('A')).dy);
    });

    testWidgets('WsSlider and WsRangeSlider treat zero divisions as continuous', (t) async {
      await t.pumpWidget(_host(Column(mainAxisSize: MainAxisSize.min, children: [
        WsSlider(value: 5, divisions: 0, onChanged: (_) {}),
        WsRangeSlider(values: const RangeValues(1, 9), divisions: 0, onChanged: (_) {}),
      ])));
      expect(t.takeException(), isNull);
    });

    testWidgets('WsFileUpload without onBrowse ignores taps and centers its prompt', (t) async {
      await t.pumpWidget(_host(WsFileUpload(files: const [], onBrowse: null, onRemove: (_) {})));
      await t.tap(find.text('PNG or JPG, up to 10 MB each'), warnIfMissed: false);
      expect(t.takeException(), isNull);
      expect(t.widget<Text>(find.text('PNG or JPG, up to 10 MB each')).textAlign, TextAlign.center);
    });

    testWidgets('WsPrice never calls a negative price a sale', (t) async {
      await t.pumpWidget(_host(const WsPrice(price: -5, compareAt: 10)));
      expect(find.textContaining('off'), findsNothing);
      expect(find.bySemanticsLabel(r'-$5'), findsOneWidget);
    });

    testWidgets('WsTreeView and WsSizeSelector with nothing to show render without error', (t) async {
      await t.pumpWidget(_host(Column(mainAxisSize: MainAxisSize.min, children: [
        WsTreeView(selectedId: 'gone', onSelected: (_) {}, nodes: const []),
        WsSizeSelector(value: 'M', onChanged: (_) {}, groups: const {}),
      ])));
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await t.pump();
      expect(t.takeException(), isNull);
    });
  });
}
