import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wall_street_design/src/components/surfaces_nav/surfaces_nav_gallery.dart';
import 'package:wall_street_design/wall_street_design.dart';

import '../../helpers/ws_golden.dart';
import '../../helpers/ws_test_app.dart';

Widget _host(Widget child, {Size size = const Size(400, 800), TextDirection textDirection = TextDirection.ltr}) =>
    wsTestApp(child, padding: EdgeInsets.zero, mediaSize: size, textDirection: textDirection);

void _noop() {}

void main() {
  group('goldens', () {
    for (final entry in surfacesNavGallery) {
      testWidgets(entry.name, (t) => wsGalleryGolden(t, entry));
    }
  });

  testWidgets('showWsDialog opens, closes on Escape, and returns from actions', (t) async {
    await t.pumpWidget(_host(Builder(builder: (c) => Center(
          child: WsButton(label: 'Open', onPressed: () => showWsDialog<void>(c, builder: (_) => WsDialog(title: 'Cancel this order?', primaryLabel: 'Cancel order', onPrimary: () => Navigator.of(c).pop(), secondaryLabel: 'Keep order'))),
        ))));
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
    expect(find.text('Cancel this order?'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.text('Cancel this order?'), findsNothing);
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
    await t.tap(find.text('Keep order'));
    await t.pumpAndSettle();
    expect(find.text('Cancel this order?'), findsNothing);
  });

  testWidgets('WsBottomSheet snaps up with the keyboard and docks left on desktop', (t) async {
    // Not disposed here: rebuilding the sheet without a controller makes WsBottomSheet dispose it (it checks ownership against the current widget; reported).
    final ctrl = DraggableScrollableController();
    await t.pumpWidget(_host(WsBottomSheet(
      controller: ctrl,
      initialSnap: 0,
      header: const WsSheetHeader(title: 'Orders'),
      builder: (c, scroll) => ListView(controller: scroll, children: const [Text('row')]),
    )));
    await t.pumpAndSettle();
    final peek = ctrl.size;
    await t.tap(find.bySemanticsLabel('Sheet handle'));
    await t.pumpAndSettle();
    expect(ctrl.size, greaterThan(peek));

    wsSetViewSize(t, const Size(1280, 800));
    await t.pumpWidget(_host(WsBottomSheet(header: const WsSheetHeader(title: 'Orders'), builder: (c, scroll) => ListView(controller: scroll, children: const [Text('row')])), size: const Size(1280, 800)));
    await t.pumpAndSettle();
    expect(find.byType(DraggableScrollableSheet), findsNothing);
    // The docked panel is 420 wide plus scale-400 (16) margin on each side.
    expect(t.getSize(find.ancestor(of: find.text('Orders'), matching: find.byType(Container)).first).width, 420 + 2 * WsSpace.s400);
  });

  testWidgets('WsBottomNavigation selects tabs and announces badges', (t) async {
    var i = 0;
    await t.pumpWidget(_host(StatefulBuilder(builder: (c, set) => Align(
          alignment: Alignment.bottomCenter,
          child: WsBottomNavigation(index: i, onChanged: (n) => set(() => i = n), items: const [
            WsNavItem(icon: Icons.home_rounded, label: 'Home'),
            WsNavItem(icon: Icons.search_rounded, label: 'Search'),
            WsNavItem(icon: Icons.person_rounded, label: 'Account', badgeCount: 2),
          ]),
        ))));
    await t.tap(find.text('Account'));
    await t.pump();
    expect(i, 2);
    expect(find.bySemanticsLabel('Account, 2 new'), findsOneWidget);
  });

  testWidgets('WsBottomSheet keeps header buttons reachable and offers resize actions on its handle', (t) async {
    final handle = t.ensureSemantics();
    var closed = 0;
    await t.pumpWidget(_host(WsBottomSheet(
      header: WsSheetHeader(title: 'Choose delivery', onBack: () {}, onClose: () => closed++),
      builder: (c, scroll) => ListView(controller: scroll, children: const [Text('row')]),
    )));
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel('Close'));
    expect(closed, 1);
    expect(find.bySemanticsLabel('Back'), findsOneWidget);
    expect(
      t.getSemantics(find.bySemanticsLabel('Sheet handle')),
      isSemantics(value: 'Half height', increasedValue: 'Full height', decreasedValue: 'Collapsed', hasIncreaseAction: true, hasDecreaseAction: true, isFocusable: true),
    );
    handle.dispose();
  });

  testWidgets('WsBottomSheet adjusts from assistive tech and drags by its header', (t) async {
    final handle = t.ensureSemantics();
    final ctrl = DraggableScrollableController();
    addTearDown(ctrl.dispose);
    await t.pumpWidget(_host(WsBottomSheet(
      controller: ctrl,
      header: const WsSheetHeader(title: 'Choose delivery'),
      builder: (c, scroll) => ListView(controller: scroll, children: const [Text('row')]),
    )));
    await t.pumpAndSettle();
    t.semantics.increase(find.semantics.byAction(SemanticsAction.increase));
    await t.pumpAndSettle();
    expect(ctrl.size, closeTo(0.92, 0.01));
    // A slow drag down on the header settles on the nearest snap.
    await t.drag(find.text('Choose delivery'), const Offset(0, 300));
    await t.pumpAndSettle();
    expect(ctrl.size, closeTo(0.5, 0.01));
    // A fling down moves one snap.
    await t.fling(find.text('Choose delivery'), const Offset(0, 60), 1500);
    await t.pumpAndSettle();
    expect(ctrl.size, closeTo(0.22, 0.01));
    handle.dispose();
  });

  testWidgets('WsBottomSheet at peek clips its dock instead of overflowing', (t) async {
    await t.pumpWidget(_host(WsBottomSheet(
      initialSnap: 0,
      header: const WsSheetHeader(title: 'Arriving Thursday', description: 'Order #WS-10482'),
      builder: (c, scroll) => ListView(controller: scroll, children: const [Text('row')]),
      dock: const WsButtonDock(primary: WsButton(label: 'Track order', onPressed: _noop, fullWidth: true, size: WsButtonSize.large)),
    ), size: const Size(400, 400)));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });

  testWidgets('a destructive WsDialog starts focus on the safe action', (t) async {
    await t.pumpWidget(_host(Builder(builder: (c) => Center(
          child: WsButton(label: 'Open', onPressed: () => showWsDialog<void>(c, builder: (_) => const WsDialog(title: 'Cancel this order?', primaryLabel: 'Cancel order', onPrimary: _noop, secondaryLabel: 'Keep order', destructive: true))),
        ))));
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
    final focused = FocusManager.instance.primaryFocus!.context!;
    expect(find.ancestor(of: find.byWidget(focused.widget), matching: find.widgetWithText(WsButton, 'Keep order')), findsOneWidget);
  });

  testWidgets('showWsDialog names the route and carries a product morph into it', (t) async {
    final handle = t.ensureSemantics();
    const product = Color(0xFF2F5D50);
    await t.pumpWidget(_host(WsMorphScope(
      color: product,
      child: Builder(builder: (c) => Center(child: WsButton(label: 'Open', onPressed: () => showWsDialog<void>(c, builder: (_) => const WsDialog(title: 'Add to bag?', primaryLabel: 'Add', onPrimary: _noop))))),
    )));
    await t.pumpAndSettle();
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
    expect(t.getSemantics(find.bySemanticsLabel('Add to bag?').first), isSemantics(scopesRoute: true, namesRoute: true));
    expect(Theme.of(t.element(find.text('Add to bag?'))).extension<WsThemeExt>()!.colors.accent, product);
    handle.dispose();
  });

  testWidgets('showWsDrawer opens from the side and closes on Escape and on the scrim', (t) async {
    await t.pumpWidget(_host(Builder(builder: (c) => Center(
          child: WsButton(label: 'Filters', onPressed: () => showWsDrawer<void>(c, builder: (_) => const WsDrawer(title: 'Filter results', child: Text('Women')))),
        ))));
    await t.tap(find.text('Filters'));
    await t.pumpAndSettle();
    expect(find.text('Filter results'), findsOneWidget);
    expect(t.getTopLeft(find.byType(WsDrawer)).dx, greaterThan(0));
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.text('Filter results'), findsNothing);
    await t.tap(find.text('Filters'));
    await t.pumpAndSettle();
    await t.tapAt(const Offset(10, 400));
    await t.pumpAndSettle();
    expect(find.text('Filter results'), findsNothing);
  });

  testWidgets('WsFullScreenModal closes its route and shows a hairline once scrolled', (t) async {
    await t.pumpWidget(_host(Builder(builder: (c) => Center(
          child: WsButton(
            label: 'Size guide',
            onPressed: () => Navigator.of(c).push(wsFullScreenRoute<void>((_) => WsFullScreenModal(title: 'Size guide', body: Column(children: List.generate(40, (i) => Text('Row $i')))))),
          ),
        ))));
    await t.tap(find.text('Size guide'));
    await t.pumpAndSettle();
    Color hairline() {
      final line = t.widgetList<AnimatedContainer>(find.descendant(of: find.byType(WsFullScreenModal), matching: find.byType(AnimatedContainer))).firstWhere((w) => w.constraints?.maxHeight == 1);
      return (line.decoration! as BoxDecoration).color!;
    }

    expect(hairline().a, 0);
    await t.drag(find.text('Row 3'), const Offset(0, -200));
    await t.pumpAndSettle();
    expect(hairline().a, 1);
    await t.tap(find.bySemanticsLabel('Close'));
    await t.pumpAndSettle();
    expect(find.byType(WsFullScreenModal), findsNothing);
  });

  testWidgets('WsTopNavigation exposes categories as links with the active one selected', (t) async {
    final handle = t.ensureSemantics();
    String? opened;
    wsSetViewSize(t, const Size(1280, 200));
    await t.pumpWidget(_host(WsTopNavigation(links: const ['Women', 'Men'], activeLink: 'Women', onLink: (l) => opened = l, bagCount: 2, onBag: _noop), size: const Size(1280, 200)));
    expect(t.getSemantics(find.bySemanticsLabel('Women')), isSemantics(isLink: true, isSelected: true));
    expect(find.bySemanticsLabel('Bag, 2 items'), findsOneWidget);
    await t.tap(find.text('Men'));
    expect(opened, 'Men');
    handle.dispose();
  });

  testWidgets('WsTopNavigation places extra actions before account and bag', (t) async {
    final handle = t.ensureSemantics();
    var orders = 0;
    wsSetViewSize(t, const Size(1280, 200));
    await t.pumpWidget(_host(
      WsTopNavigation(
        links: const ['Women', 'Men'],
        onLink: (_) {},
        onAccount: _noop,
        onBag: _noop,
        actions: [WsIconButton(icon: Icons.receipt_long_outlined, semanticLabel: 'Orders, live update', onPressed: () => orders++, kind: WsIconButtonKind.tertiary, badge: const WsBadge(dot: true))],
      ),
      size: const Size(1280, 200),
    ));
    final x = [for (final l in ['Orders, live update', 'Account', 'Bag, empty']) t.getCenter(find.bySemanticsLabel(l)).dx];
    expect(x, orderedEquals([...x]..sort()));
    expect(find.descendant(of: find.byType(WsTopNavigation), matching: find.byType(WsBadge)), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Orders, live update'));
    expect(orders, 1);
    handle.dispose();
  });

  testWidgets('collapsed WsSideNavigation keeps one label per destination', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(_host(Row(children: [
      WsSideNavigation(expanded: false, selected: 'Orders', onSelected: (_) {}, sections: const [
        WsNavSection(items: [WsNavItem(icon: Icons.receipt_long_rounded, label: 'Orders', badgeCount: 2)]),
      ]),
    ])));
    final node = t.getSemantics(find.bySemanticsLabel('Orders, 2 new'));
    expect(node.tooltip, isEmpty);
    expect(node.hint, isEmpty);
    handle.dispose();
  });

  testWidgets('WsMapPreview labels the map without swallowing its overlay', (t) async {
    final handle = t.ensureSemantics();
    var shared = 0;
    await t.pumpWidget(_host(WsMapPreview(child: Center(child: WsIconButton(icon: Icons.ios_share_rounded, semanticLabel: 'Share tracking link', onPressed: () => shared++)))));
    expect(find.bySemanticsLabel('Map'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Share tracking link'));
    expect(shared, 1);
    handle.dispose();
  });

  testWidgets('WsNavigationHeader centers the title however many actions it has', (t) async {
    await t.pumpWidget(_host(const Align(
      alignment: Alignment.topCenter,
      child: WsNavigationHeader(title: 'Order #WS-10482', onBack: _noop, actions: [
        WsIconButton(icon: Icons.ios_share_rounded, semanticLabel: 'Share', onPressed: _noop),
        WsIconButton(icon: Icons.more_horiz_rounded, semanticLabel: 'More', onPressed: _noop),
      ]),
    )));
    expect(t.getCenter(find.text('Order #WS-10482')).dx, closeTo(t.getCenter(find.byType(WsNavigationHeader)).dx, 0.5));
  });

  testWidgets('WsTabs moves focus with the selection and supports Home and End', (t) async {
    final handle = t.ensureSemantics();
    var i = 0;
    await t.pumpWidget(_host(StatefulBuilder(builder: (c, set) => WsTabs(index: i, onChanged: (n) => set(() => i = n), tabs: const [WsTab('Active', count: 2), WsTab('Past'), WsTab('Returns')]))));
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.end);
    await t.pumpAndSettle();
    expect(i, 2);
    expect(t.getSemantics(find.bySemanticsLabel('Returns')), isSemantics(isFocused: true, isSelected: true));
    await t.sendKeyEvent(LogicalKeyboardKey.home);
    await t.pumpAndSettle();
    expect(i, 0);
    expect(find.bySemanticsLabel('Active, 2'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('WsSideNavigation selects destinations and marks the current one', (t) async {
    final handle = t.ensureSemantics();
    String? picked;
    await t.pumpWidget(_host(Row(children: [
      WsSideNavigation(selected: 'Orders', onSelected: (s) => picked = s, sections: const [
        WsNavSection(items: [WsNavItem(icon: Icons.home_rounded, label: 'Home'), WsNavItem(icon: Icons.receipt_long_rounded, label: 'Orders')]),
      ]),
    ])));
    expect(t.getSemantics(find.bySemanticsLabel('Orders')), isSemantics(isSelected: true, isButton: true));
    await t.tap(find.text('Home'));
    expect(picked, 'Home');
    handle.dispose();
  });

  testWidgets('WsCard is one labeled tap target when pressable', (t) async {
    final handle = t.ensureSemantics();
    var n = 0;
    await t.pumpWidget(_host(Center(child: WsCard(title: 'Order #WS-10482', body: 'Arriving Thursday', onPressed: () => n++))));
    expect(t.getSemantics(find.bySemanticsLabel('Order #WS-10482, Arriving Thursday')), isSemantics(isButton: true, hasTapAction: true));
    await t.tap(find.text('Arriving Thursday'));
    expect(n, 1);
    handle.dispose();
  });

  testWidgets('WsTabs moves with taps and arrow keys', (t) async {
    var i = 0;
    await t.pumpWidget(_host(StatefulBuilder(builder: (c, set) => WsTabs(index: i, onChanged: (n) => set(() => i = n), tabs: const [WsTab('Active'), WsTab('Past'), WsTab('Returns')]))));
    await t.tap(find.text('Past'));
    await t.pumpAndSettle();
    expect(i, 1);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.pumpAndSettle();
    expect(i, 2);
  });

  group('conventions', () {
    const desktop = Size(1280, 200);
    Finder pressableOf(Finder child) => find.ancestor(of: child, matching: find.byType(WsPressable)).first;

    testWidgets('WsTopNavigation grows the wordmark, account and bag hit areas to a custom tapTargetSize', (t) async {
      wsSetViewSize(t, desktop);
      await t.pumpWidget(_host(WsTopNavigation(links: const ['Women'], onLink: (_) {}, onHome: _noop, onAccount: _noop, onBag: _noop, tapTargetSize: 56), size: desktop));
      expect(t.getSize(pressableOf(find.byType(WsWordmark))).height, 56);
      for (final icon in [Icons.person_outline_rounded, Icons.shopping_bag_outlined]) {
        final size = t.getSize(pressableOf(find.byIcon(icon)));
        expect(size.width, greaterThanOrEqualTo(56), reason: '$icon width');
        expect(size.height, greaterThanOrEqualTo(56), reason: '$icon height');
      }
    });

    testWidgets('WsTopNavigation keeps the default wsMinTapTarget hit areas', (t) async {
      wsSetViewSize(t, desktop);
      await t.pumpWidget(_host(WsTopNavigation(links: const ['Women'], onLink: (_) {}, onHome: _noop, onAccount: _noop, onBag: _noop), size: desktop));
      expect(t.getSize(pressableOf(find.byType(WsWordmark))).height, wsMinTapTarget);
      expectWsTapTarget(t, pressableOf(find.byType(WsWordmark)));
      expectWsTapTarget(t, pressableOf(find.byIcon(Icons.person_outline_rounded)));
      expectWsTapTarget(t, pressableOf(find.byIcon(Icons.shopping_bag_outlined)));
    });

    testWidgets('WsTopNavigation without onAccount and onBag reports both disabled and out of focus', (t) async {
      final handle = t.ensureSemantics();
      wsSetViewSize(t, desktop);
      await t.pumpWidget(_host(WsTopNavigation(links: const ['Women'], onLink: (_) {}), size: desktop));
      for (final label in ['Account', 'Bag, empty']) {
        expect(t.getSemantics(find.bySemanticsLabel(label)), isSemantics(isButton: true, hasEnabledState: true, isEnabled: false, hasFocusAction: false), reason: label);
      }
      for (var i = 0; i < 3; i++) {
        await t.sendKeyEvent(LogicalKeyboardKey.tab);
        await t.pump();
        expect(FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<WsIconButton>(), isNull, reason: 'Tab skips disabled buttons');
      }
      handle.dispose();
    });

    testWidgets('WsTabs arrow keys follow on-screen order in RTL', (t) async {
      var i = 0;
      await t.pumpWidget(_host(
        StatefulBuilder(builder: (c, set) => WsTabs(index: i, onChanged: (n) => set(() => i = n), tabs: const [WsTab('Active'), WsTab('Past'), WsTab('Returns')])),
        textDirection: TextDirection.rtl,
      ));
      expect(t.getCenter(find.text('Past')).dx, lessThan(t.getCenter(find.text('Active')).dx));
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await t.pumpAndSettle();
      expect(i, 1, reason: 'ArrowLeft goes to the next tab in RTL');
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await t.pumpAndSettle();
      expect(i, 0);
    });

    testWidgets('WsSideNavigation mirrors in RTL: rail on the right, icon before the label', (t) async {
      await t.pumpWidget(_host(
        Row(children: [
          WsSideNavigation(selected: 'Orders', onSelected: (_) {}, sections: const [
            WsNavSection(items: [WsNavItem(icon: Icons.receipt_long_rounded, label: 'Orders')]),
          ]),
        ]),
        textDirection: TextDirection.rtl,
      ));
      expect(t.getRect(find.byType(WsSideNavigation)).right, t.getRect(find.byType(Scaffold)).right);
      expect(t.getCenter(find.byIcon(Icons.receipt_long_rounded)).dx, greaterThan(t.getCenter(find.text('Orders')).dx));
    });

    testWidgets('WsTabs with an out-of-range index keeps the nearest tab in the Tab order and steps from it', (t) async {
      final handle = t.ensureSemantics();
      for (final (index, stop, key, expected) in [(5, 'Returns', LogicalKeyboardKey.arrowLeft, 1), (-2, 'Active', LogicalKeyboardKey.arrowRight, 1)]) {
        final changes = <int>[];
        await t.pumpWidget(_host(WsTabs(key: UniqueKey(), index: index, onChanged: changes.add, tabs: const [WsTab('Active'), WsTab('Past'), WsTab('Returns')])));
        expect(t.takeException(), isNull);
        for (final label in ['Active', 'Past', 'Returns']) {
          expect(t.getSemantics(find.bySemanticsLabel(label)), isSemantics(isSelected: false), reason: '$label not selected at index $index');
        }
        await t.sendKeyEvent(LogicalKeyboardKey.tab);
        await t.pump();
        expect(t.getSemantics(find.bySemanticsLabel(stop)), isSemantics(isFocused: true), reason: 'index $index');
        await t.sendKeyEvent(key);
        await t.pump();
        expect(t.takeException(), isNull);
        expect(changes, [expected], reason: 'index $index');
        FocusManager.instance.primaryFocus?.unfocus();
      }
      handle.dispose();
    });

    testWidgets('WsTabs hides the indicator when its index moves out of range', (t) async {
      final indicator = find.descendant(of: find.byType(WsTabs), matching: find.byType(AnimatedPositioned));
      Widget tabs(int index) => _host(WsTabs(index: index, onChanged: (_) {}, tabs: const [WsTab('Active'), WsTab('Past'), WsTab('Returns')]));
      await t.pumpWidget(tabs(1));
      await t.pumpAndSettle();
      expect(indicator, findsOneWidget);
      await t.pumpWidget(tabs(5));
      await t.pumpAndSettle();
      expect(indicator, findsNothing);
      await t.pumpWidget(tabs(2));
      await t.pumpAndSettle();
      expect(indicator, findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('WsTabs with no tabs ignores the keyboard', (t) async {
      await t.pumpWidget(_host(WsTabs(index: 0, onChanged: (_) {}, tabs: const [])));
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await t.sendKeyEvent(LogicalKeyboardKey.end);
      await t.pump();
      expect(t.takeException(), isNull);
    });

    testWidgets('WsTopNavigation reads a negative bagCount as an empty bag with no badge', (t) async {
      final handle = t.ensureSemantics();
      wsSetViewSize(t, desktop);
      await t.pumpWidget(_host(WsTopNavigation(links: const ['Women'], onLink: (_) {}, bagCount: -3, onBag: _noop), size: desktop));
      expect(find.bySemanticsLabel('Bag, empty'), findsOneWidget);
      expect(find.descendant(of: find.byType(WsTopNavigation), matching: find.byType(WsBadge)), findsNothing);
      await t.pumpWidget(_host(WsTopNavigation(links: const ['Women'], onLink: (_) {}, bagCount: 1, onBag: _noop), size: desktop));
      expect(find.bySemanticsLabel('Bag, 1 item'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('WsSideNavigation never overflows while it expands', (t) async {
      Widget rail(bool expanded) => _host(Row(children: [
            WsSideNavigation(expanded: expanded, selected: 'Orders', onSelected: (_) {}, sections: const [
              WsNavSection(title: 'Shop', items: [WsNavItem(icon: Icons.receipt_long_rounded, label: 'Orders'), WsNavItem(icon: Icons.favorite_rounded, label: 'Saved items')]),
            ]),
          ]));
      await t.pumpWidget(rail(false));
      await t.pumpWidget(rail(true));
      for (var ms = 0; ms <= 320; ms += 16) {
        await t.pump(const Duration(milliseconds: 16));
        expect(t.takeException(), isNull, reason: 'at ${ms}ms');
      }
      expect(find.text('Saved items'), findsOneWidget);
    });

    testWidgets('WsTabs, WsSideNavigation and WsNavigationHeader grow with large text instead of overflowing', (t) async {
      Widget scaled(Widget child) => _host(Builder(builder: (c) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(3)), child: child)));
      await t.pumpWidget(scaled(WsTabs(tabs: const [WsTab('Active', count: 2), WsTab('Past')], index: 0, onChanged: (_) {})));
      await t.pump();
      expect(t.takeException(), isNull);
      await t.pumpWidget(scaled(Row(children: [
        WsSideNavigation(selected: 'Orders', onSelected: (_) {}, sections: const [WsNavSection(items: [WsNavItem(icon: Icons.receipt_long_rounded, label: 'Orders')])]),
      ])));
      expect(t.takeException(), isNull);
      await t.pumpWidget(scaled(const Align(alignment: Alignment.topCenter, child: WsNavigationHeader(title: 'Order #WS-10482', subtitle: 'Arriving Thursday', onBack: _noop))));
      expect(t.takeException(), isNull);
    });

    testWidgets('WsBottomSheet leaves a caller controller alive when it stops being passed', (t) async {
      final ctrl = DraggableScrollableController();
      addTearDown(ctrl.dispose);
      Widget sheet(DraggableScrollableController? c) => _host(WsBottomSheet(controller: c, builder: (_, scroll) => ListView(controller: scroll, children: const [Text('row')])));
      await t.pumpWidget(sheet(ctrl));
      await t.pumpWidget(sheet(null));
      await t.pumpWidget(const SizedBox());
      // A disposed ChangeNotifier throws on addListener.
      expect(() => ctrl.addListener(_noop), returnsNormally);
    });

    testWidgets('WsFullScreenModal drops its hairline when the body shrinks back under the header', (t) async {
      var rows = 40;
      late StateSetter set;
      await t.pumpWidget(_host(StatefulBuilder(builder: (c, s) {
        set = s;
        return WsFullScreenModal(title: 'Size guide', body: Column(children: List.generate(rows, (i) => Text('Row $i'))));
      })));
      Color hairline() {
        final line = t.widgetList<AnimatedContainer>(find.descendant(of: find.byType(WsFullScreenModal), matching: find.byType(AnimatedContainer))).firstWhere((w) => w.constraints?.maxHeight == 1);
        return (line.decoration! as BoxDecoration).color!;
      }

      await t.drag(find.text('Row 3'), const Offset(0, -200));
      await t.pumpAndSettle();
      expect(hairline().a, 1);
      set(() => rows = 2);
      await t.pumpAndSettle();
      expect(hairline().a, 0);
    });

    testWidgets('wsFullScreenRoute opens and closes in one frame under reduced motion', (t) async {
      await t.pumpWidget(wsTestApp(Builder(builder: (c) => Center(
            child: WsButton(label: 'Size guide', onPressed: () => Navigator.of(c).push(wsFullScreenRoute<void>((_) => const WsFullScreenModal(title: 'Size guide', body: Text('Chart'))))),
          )), reduceMotion: true));
      await t.tap(find.text('Size guide'));
      await t.pump();
      await t.pump();
      expect(t.binding.hasScheduledFrame, isFalse);
      expect(find.text('Chart'), findsOneWidget);
      await t.tap(find.bySemanticsLabel('Close'));
      await t.pump();
      await t.pump();
      expect(find.text('Chart'), findsNothing);
    });
  });
}
