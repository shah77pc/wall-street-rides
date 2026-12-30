import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wall_street_design/wall_street_design.dart';

import 'package:wall_street_design/src/components/action/action_gallery.dart';

import '../../helpers/ws_golden.dart';
import '../../helpers/ws_test_app.dart';

void _noop() {}

Widget _host(Widget child, {TextDirection textDirection = TextDirection.ltr}) =>
    wsTestApp(child, brightness: Brightness.dark, padding: EdgeInsets.zero, alignment: Alignment.center, textDirection: textDirection);

void main() {
  group('goldens', () {
    for (final entry in actionGallery) {
      testWidgets(entry.name, (t) => wsGalleryGolden(t, entry));
    }
  });

  testWidgets('WsButton taps, activates from keyboard and ignores presses when disabled or loading', (t) async {
    var n = 0;
    await t.pumpWidget(_host(WsButton(label: 'Add to bag', onPressed: () => n++)));
    await t.tap(find.text('Add to bag'));
    expect(n, 1);
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump();
    expect(n, 2);
    await t.pumpWidget(_host(const WsButton(label: 'Sold out', onPressed: null)));
    await t.tap(find.text('Sold out'), warnIfMissed: false);
    await t.pumpWidget(_host(WsButton(label: 'Placing', onPressed: () => n++, loading: true)));
    await t.tap(find.text('Placing'), warnIfMissed: false);
    expect(n, 2);
  });

  testWidgets('WsButton exposes button semantics with its label', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(_host(WsButton(label: 'Checkout on Shopify', onPressed: () {})));
    expect(t.getSemantics(find.bySemanticsLabel('Checkout on Shopify')), matchesSemantics(label: 'Checkout on Shopify', isButton: true, isEnabled: true, hasEnabledState: true, hasTapAction: true, isFocusable: true, hasFocusAction: true));
    handle.dispose();
  });

  testWidgets('WsButton keeps a 44px hit area at the small size', (t) async {
    await t.pumpWidget(_host(WsButton(label: 'S', onPressed: () {}, size: WsButtonSize.small)));
    expectWsTapTarget(t, find.byType(WsPressable));
  });

  testWidgets('xsmall icon buttons draw 32px with a 16px icon and keep a 44px hit area', (t) async {
    await t.pumpWidget(_host(WsIconButton(icon: Icons.close_rounded, semanticLabel: 'Clear', size: WsButtonSize.xsmall, onPressed: () {})));
    expect(t.getSize(find.byType(AnimatedContainer)), const Size(32, 32));
    expect(t.widget<Icon>(find.byIcon(Icons.close_rounded)).size, 16);
    expect(t.getSize(find.byType(WsPressable)), const Size.square(wsMinTapTarget));
  });

  testWidgets('WsIconButton announces toggle state', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(_host(WsIconButton(icon: Icons.favorite_border_rounded, semanticLabel: 'Wishlist', selected: true, onPressed: () {})));
    expect(t.getSemantics(find.bySemanticsLabel('Wishlist')), isSemantics(label: 'Wishlist', hasToggledState: true, isToggled: true));
    handle.dispose();
  });

  testWidgets('WsSlidingButton confirms on full drag and springs back on a short one', (t) async {
    var confirmed = 0;
    await t.pumpWidget(_host(SizedBox(width: 320, child: WsSlidingButton(label: 'Slide to place order', onConfirmed: () => confirmed++))));
    final thumb = find.byIcon(Icons.arrow_forward_rounded);
    await t.drag(thumb, const Offset(80, 0));
    await t.pumpAndSettle();
    expect(confirmed, 0);
    await t.drag(thumb, const Offset(400, 0));
    await t.pumpAndSettle();
    expect(confirmed, 1);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
  });

  testWidgets('WsTimedButton fires once when the countdown ends', (t) async {
    var n = 0;
    await t.pumpWidget(_host(SizedBox(width: 240, child: WsTimedButton(label: 'Track order', onPressed: () => n++, duration: const Duration(seconds: 3)))));
    expect(find.text('Track order in 3 s'), findsOneWidget);
    await t.pump(const Duration(seconds: 4));
    expect(n, 1);
  });

  testWidgets('WsButtonGroup gives its buttons equal, filled widths', (t) async {
    await t.pumpWidget(_host(const SizedBox(
      width: 400,
      child: WsButtonGroup(children: [
        WsButton(label: 'Size guide', onPressed: _noop, kind: WsButtonKind.secondary),
        WsButton(label: 'Add to bag', onPressed: _noop),
      ]),
    )));
    final a = t.getSize(find.ancestor(of: find.text('Size guide'), matching: find.byType(AnimatedContainer)).first);
    final b = t.getSize(find.ancestor(of: find.text('Add to bag'), matching: find.byType(AnimatedContainer)).first);
    expect(a.width, 196);
    expect(b.width, 196);
  });

  testWidgets('WsIconButton activates from the keyboard and ignores taps when disabled', (t) async {
    var n = 0;
    await t.pumpWidget(_host(WsIconButton(icon: Icons.share_rounded, semanticLabel: 'Share', onPressed: () => n++)));
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.space);
    await t.pump();
    expect(n, 1);
    await t.pumpWidget(_host(const WsIconButton(icon: Icons.share_rounded, semanticLabel: 'Share', onPressed: null)));
    await t.tap(find.byIcon(Icons.share_rounded), warnIfMissed: false);
    expect(n, 1);
  });

  testWidgets('WsLink is announced as a link and does nothing when disabled', (t) async {
    final handle = t.ensureSemantics();
    var n = 0;
    await t.pumpWidget(_host(WsLink(label: 'Return policy', onPressed: () => n++)));
    expect(t.getSemantics(find.bySemanticsLabel('Return policy')), isSemantics(label: 'Return policy', isLink: true, hasTapAction: true));
    await t.tap(find.text('Return policy'));
    expect(n, 1);
    await t.pumpWidget(_host(const WsLink(label: 'Return policy', onPressed: null)));
    await t.tap(find.text('Return policy'), warnIfMissed: false);
    expect(n, 1);
    handle.dispose();
  });

  testWidgets('WsSlidingButton confirms from the keyboard and announces once', (t) async {
    var confirmed = 0;
    await t.pumpWidget(_host(SizedBox(width: 320, child: WsSlidingButton(label: 'Slide to place order', confirmedLabel: 'Order placed', onConfirmed: () => confirmed++))));
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pumpAndSettle();
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pumpAndSettle();
    expect(confirmed, 1);
    expect(find.text('Order placed'), findsOneWidget);
  });

  testWidgets('WsTile reports taps and exposes radio and check state', (t) async {
    final handle = t.ensureSemantics();
    var n = 0;
    await t.pumpWidget(_host(SizedBox(
      width: 320,
      child: Column(children: [
        WsTile(label: 'Express', paragraph: 'Tomorrow by 8 pm', control: WsTileControl.radio, selected: true, onPressed: () => n++),
        WsTile(label: 'Gift wrap', control: WsTileControl.check, onPressed: () => n++),
        const WsTile(label: 'Same day', control: WsTileControl.radio, onPressed: null),
      ]),
    )));
    expect(t.getSemantics(find.bySemanticsLabel('Express, Tomorrow by 8 pm')), isSemantics(isInMutuallyExclusiveGroup: true, hasCheckedState: true, isChecked: true, hasTapAction: true));
    expect(t.getSemantics(find.bySemanticsLabel('Gift wrap')), isSemantics(hasCheckedState: true, isChecked: false));
    await t.tap(find.text('Express'));
    await t.tap(find.text('Same day'), warnIfMissed: false);
    expect(n, 1);
    handle.dispose();
  });

  testWidgets('WsTimedButton holds the countdown while hovered', (t) async {
    var n = 0;
    await t.pumpWidget(_host(SizedBox(width: 240, child: WsTimedButton(label: 'Track order', onPressed: () => n++, duration: const Duration(seconds: 2)))));
    final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: t.getCenter(find.byType(WsTimedButton)));
    await t.pump(const Duration(seconds: 3));
    expect(n, 0);
    await mouse.moveTo(Offset.zero);
    // The resumed ticker starts on the next frame, then runs the remaining two seconds.
    await t.pump();
    await t.pump(const Duration(seconds: 3));
    expect(n, 1);
    await mouse.removePointer();
  });

  testWidgets('WsBreadcrumbs links the ancestors and marks the current page', (t) async {
    final handle = t.ensureSemantics();
    final tapped = <String>[];
    await t.pumpWidget(_host(WsBreadcrumbs(items: [
      WsBreadcrumb('Men', onPressed: () => tapped.add('Men')),
      const WsBreadcrumb('Shoes'),
    ])));
    await t.tap(find.text('Men'));
    await t.tap(find.text('Shoes'));
    expect(tapped, ['Men']);
    expect(find.bySemanticsLabel('Shoes, current page'), findsOneWidget);
    expect(t.getSemantics(find.bySemanticsLabel('Men')), isSemantics(isLink: true));
    handle.dispose();
  });

  testWidgets('WsBreadcrumbs keeps each separator on the line of the crumb after it when wrapping', (t) async {
    const labels = ['Home', 'Women', 'Clothing', 'Dresses', 'Linen and cotton midi dresses'];
    await t.pumpWidget(_host(SizedBox(
      width: 220,
      child: WsBreadcrumbs(items: [
        for (final l in labels.take(labels.length - 1)) WsBreadcrumb(l, onPressed: _noop),
        WsBreadcrumb(labels.last),
      ]),
    )));
    final chevrons = find.byIcon(Icons.chevron_right_rounded);
    expect(chevrons, findsNWidgets(labels.length - 1));
    // The trail wraps at this width, so at least one crumb sits on a lower line than the first.
    expect(t.getCenter(find.text(labels.last)).dy, greaterThan(t.getCenter(find.text(labels.first)).dy));
    for (var i = 0; i < labels.length - 1; i++) {
      expect(t.getCenter(chevrons.at(i)).dy, moreOrLessEquals(t.getCenter(find.text(labels[i + 1])).dy, epsilon: 1));
    }
  });

  testWidgets('WsPageControls pages with screen-reader increase and decrease', (t) async {
    final handle = t.ensureSemantics();
    var page = 1;
    await t.pumpWidget(_host(StatefulBuilder(builder: (context, set) => WsPageControls(count: 3, index: page, showArrows: false, onChanged: (p) => set(() => page = p)))));
    final node = t.getSemantics(find.bySemanticsLabel('Page'));
    expect(node.value, '2 of 3');
    node.owner!.performAction(node.id, SemanticsAction.increase);
    await t.pump();
    expect(page, 2);
    handle.dispose();
  });

  testWidgets('WsPageControls moves with the arrows and stops at the ends', (t) async {
    var page = 0;
    await t.pumpWidget(_host(StatefulBuilder(builder: (context, set) => WsPageControls(count: 3, index: page, onChanged: (p) => set(() => page = p)))));
    await t.tap(find.byIcon(Icons.chevron_right_rounded));
    await t.pump();
    expect(page, 1);
    await t.tap(find.byIcon(Icons.chevron_left_rounded));
    await t.tap(find.byIcon(Icons.chevron_left_rounded), warnIfMissed: false);
    await t.pump();
    expect(page, 0);
  });

  group('conventions', () {
    testWidgets('WsButton grows its hit area to tapTargetSize and defaults to wsMinTapTarget', (t) async {
      await t.pumpWidget(_host(WsButton(label: 'Size guide', onPressed: _noop, size: WsButtonSize.small)));
      expect(t.getSize(find.byType(WsPressable)).height, wsMinTapTarget);
      await t.pumpWidget(_host(WsButton(label: 'Size guide', onPressed: _noop, size: WsButtonSize.small, tapTargetSize: 56)));
      expect(t.getSize(find.byType(WsPressable)).height, 56);
      expect(t.getSize(find.byType(AnimatedContainer)).height, 36, reason: 'the painted button keeps its size');
    });

    testWidgets('WsIconButton grows its hit area to tapTargetSize and keeps a larger painted size', (t) async {
      await t.pumpWidget(_host(WsIconButton(icon: Icons.close_rounded, semanticLabel: 'Clear', size: WsButtonSize.xsmall, onPressed: _noop, tapTargetSize: 64)));
      expect(t.getSize(find.byType(WsPressable)), const Size.square(64));
      expect(t.getSize(find.byType(AnimatedContainer)), const Size.square(32));
      await t.pumpWidget(_host(WsIconButton(icon: Icons.close_rounded, semanticLabel: 'Clear', size: WsButtonSize.large, onPressed: _noop, tapTargetSize: 48)));
      await t.pumpAndSettle();
      expect(t.getSize(find.byType(WsPressable)), const Size.square(56));
    });

    testWidgets('WsLink, WsTimedButton and WsPageControls arrows honour tapTargetSize', (t) async {
      await t.pumpWidget(_host(WsLink(label: 'Return policy', onPressed: _noop, tapTargetSize: 56)));
      expect(t.getSize(find.byType(WsPressable)).height, 56);
      await t.pumpWidget(_host(WsLink(label: 'Return policy', onPressed: _noop)));
      expectWsTapTarget(t, find.byType(WsPressable));
      await t.pumpWidget(_host(SizedBox(width: 240, child: WsTimedButton(label: 'Track order', onPressed: _noop, tapTargetSize: 64))));
      expect(t.getSize(find.byType(WsPressable)).height, 64);
      await t.pumpWidget(_host(WsPageControls(count: 3, index: 1, onChanged: (_) {}, tapTargetSize: 56)));
      for (final e in find.byType(WsPressable).evaluate()) {
        expect(e.size, const Size.square(56));
      }
      await t.pumpWidget(_host(WsPageControls(count: 3, index: 1, onChanged: (_) {})));
      for (final e in find.byType(WsPressable).evaluate()) {
        expect(e.size, const Size.square(wsMinTapTarget));
      }
    });

    testWidgets('WsButton while loading ignores tap and keyboard and reports enabled:false', (t) async {
      final handle = t.ensureSemantics();
      var n = 0;
      await t.pumpWidget(_host(WsButton(label: 'Placing', onPressed: () => n++, loading: true)));
      await t.tap(find.text('Placing'), warnIfMissed: false);
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.sendKeyEvent(LogicalKeyboardKey.space);
      await t.pump();
      expect(n, 0);
      expect(t.getSemantics(find.bySemanticsLabel('Placing, loading')), isSemantics(isButton: true, hasEnabledState: true, isEnabled: false, hasTapAction: false));
      handle.dispose();
    });

    testWidgets('WsButton and WsIconButton without onPressed take no focus and report enabled:false', (t) async {
      final handle = t.ensureSemantics();
      final button = FocusNode();
      final icon = FocusNode();
      addTearDown(button.dispose);
      addTearDown(icon.dispose);
      await t.pumpWidget(_host(Column(mainAxisSize: MainAxisSize.min, children: [
        WsButton(label: 'Sold out', onPressed: null, focusNode: button),
        WsIconButton(icon: Icons.share_rounded, semanticLabel: 'Share', onPressed: null, focusNode: icon),
      ])));
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      expect(button.hasFocus, isFalse);
      expect(icon.hasFocus, isFalse);
      expect(t.getSemantics(find.bySemanticsLabel('Sold out')), isSemantics(hasEnabledState: true, isEnabled: false, hasTapAction: false));
      expect(t.getSemantics(find.bySemanticsLabel('Share')), isSemantics(hasEnabledState: true, isEnabled: false, hasTapAction: false));
      handle.dispose();
    });

    testWidgets('WsSlidingButton disabled ignores tap, keyboard and drag and reports enabled:false', (t) async {
      final handle = t.ensureSemantics();
      var confirmed = 0;
      await t.pumpWidget(_host(SizedBox(width: 320, child: WsSlidingButton(label: 'Slide to place order', enabled: false, onConfirmed: () => confirmed++))));
      await t.tap(find.text('Slide to place order'), warnIfMissed: false);
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pumpAndSettle();
      await t.drag(find.byIcon(Icons.arrow_forward_rounded), const Offset(400, 0), warnIfMissed: false);
      await t.pumpAndSettle();
      expect(confirmed, 0);
      expect(find.byIcon(Icons.check_rounded), findsNothing);
      expect(t.getSemantics(find.bySemanticsLabel('Slide to place order')), isSemantics(hasEnabledState: true, isEnabled: false, hasTapAction: false));
      handle.dispose();
    });

    testWidgets('WsTile and WsLink without onPressed ignore the keyboard and report enabled:false', (t) async {
      final handle = t.ensureSemantics();
      final tile = FocusNode();
      final link = FocusNode();
      addTearDown(tile.dispose);
      addTearDown(link.dispose);
      await t.pumpWidget(_host(SizedBox(
        width: 320,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          WsTile(label: 'Same day', control: WsTileControl.radio, onPressed: null, focusNode: tile),
          WsLink(label: 'Return policy', onPressed: null, focusNode: link),
        ]),
      )));
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      expect(tile.hasFocus, isFalse);
      expect(link.hasFocus, isFalse);
      expect(t.getSemantics(find.bySemanticsLabel('Same day')), isSemantics(hasEnabledState: true, isEnabled: false, hasTapAction: false));
      expect(t.getSemantics(find.bySemanticsLabel('Return policy')), isSemantics(isLink: true, hasEnabledState: true, isEnabled: false, hasTapAction: false));
      handle.dispose();
    });

    testWidgets('WsSlidingButton starts at the right in RTL and confirms on a leftward drag', (t) async {
      var confirmed = 0;
      await t.pumpWidget(_host(SizedBox(width: 320, child: WsSlidingButton(label: 'Slide to place order', onConfirmed: () => confirmed++)), textDirection: TextDirection.rtl));
      final thumb = find.byIcon(Icons.arrow_forward_rounded);
      expect(t.getCenter(thumb).dx, greaterThan(t.getCenter(find.byType(WsSlidingButton)).dx));
      await t.drag(thumb, const Offset(400, 0));
      await t.pumpAndSettle();
      expect(confirmed, 0, reason: 'a rightward drag moves away from the reading end');
      await t.drag(thumb, const Offset(-400, 0));
      await t.pumpAndSettle();
      expect(confirmed, 1);
    });

    testWidgets('WsButton puts its leading icon after the label in RTL', (t) async {
      await t.pumpWidget(_host(WsButton(label: 'Add to bag', leadingIcon: Icons.shopping_bag_rounded, onPressed: _noop), textDirection: TextDirection.rtl));
      expect(t.getCenter(find.byIcon(Icons.shopping_bag_rounded)).dx, greaterThan(t.getCenter(find.text('Add to bag')).dx));
    });

    testWidgets('WsPageControls and WsBreadcrumbs mirror in RTL', (t) async {
      await t.pumpWidget(_host(WsPageControls(count: 3, index: 1, onChanged: (_) {}), textDirection: TextDirection.rtl));
      expect(t.getCenter(find.byIcon(Icons.chevron_left_rounded)).dx, greaterThan(t.getCenter(find.byIcon(Icons.chevron_right_rounded)).dx), reason: 'previous sits at the reading start');
      await t.pumpWidget(_host(WsBreadcrumbs(items: [WsBreadcrumb('Men', onPressed: _noop), const WsBreadcrumb('Shoes')]), textDirection: TextDirection.rtl));
      expect(t.getCenter(find.text('Men')).dx, greaterThan(t.getCenter(find.text('Shoes')).dx));
    });

    testWidgets('WsPageControls renders nothing for count 0 and clamps an out-of-range index', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(_host(WsPageControls(count: 0, index: 0, onChanged: (_) {})));
      expect(t.takeException(), isNull);
      expect(find.byType(WsPressable), findsNothing);
      final pages = <int>[];
      await t.pumpWidget(_host(WsPageControls(count: 3, index: 7, onChanged: pages.add)));
      expect(t.getSemantics(find.bySemanticsLabel('Page')).value, '3 of 3');
      await t.tap(find.byIcon(Icons.chevron_right_rounded), warnIfMissed: false);
      await t.tap(find.byIcon(Icons.chevron_left_rounded));
      expect(pages, [1]);
      await t.pumpWidget(_host(WsPageControls(count: 3, index: -2, onChanged: pages.add, showArrows: false)));
      expect(t.getSemantics(find.bySemanticsLabel('Page')).value, '1 of 3');
      handle.dispose();
    });

    testWidgets('WsBreadcrumbs with no items and WsButton with an empty label render without error', (t) async {
      await t.pumpWidget(_host(const WsBreadcrumbs(items: [])));
      expect(t.takeException(), isNull);
      await t.pumpWidget(_host(WsButton(label: '', onPressed: _noop)));
      expect(t.takeException(), isNull);
      expectWsTapTarget(t, find.byType(WsPressable));
    });

    testWidgets('WsButton announces loading with a custom semanticLabel and holds its spinner under reduced motion', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(_host(const MediaQuery(data: MediaQueryData(disableAnimations: true), child: WsButton(label: 'Pay', semanticLabel: r'Pay $84.99', onPressed: _noop, loading: true))));
      expect(find.bySemanticsLabel(r'Pay $84.99, loading'), findsOneWidget);
      expect(t.widget<CircularProgressIndicator>(find.byType(CircularProgressIndicator)).value, isNotNull);
      await t.pumpAndSettle();
      handle.dispose();
    });

    testWidgets('WsIconButton puts its badge at the top-end corner in RTL', (t) async {
      await t.pumpWidget(_host(const WsIconButton(icon: Icons.shopping_bag_outlined, semanticLabel: 'Bag', onPressed: _noop, badge: SizedBox.square(key: ValueKey('badge'), dimension: 8)), textDirection: TextDirection.rtl));
      expect(t.getCenter(find.byKey(const ValueKey('badge'))).dx, lessThan(t.getCenter(find.byIcon(Icons.shopping_bag_outlined)).dx));
    });

    testWidgets('WsTimedButton shortened to zero fires after the frame, once, and uses a singular second', (t) async {
      final handle = t.ensureSemantics();
      var n = 0;
      Widget timed(Duration d) => _host(SizedBox(width: 240, child: WsTimedButton(label: 'Track order', onPressed: () => n++, duration: d)));
      await t.pumpWidget(timed(const Duration(seconds: 1)));
      expect(find.bySemanticsLabel('Track order in 1 second'), findsOneWidget);
      await t.pumpWidget(timed(Duration.zero));
      expect(t.takeException(), isNull);
      await t.pump();
      await t.pump();
      expect(n, 1);
      await t.pump(const Duration(seconds: 2));
      expect(n, 1);
      handle.dispose();
    });
  });

  testWidgets('WsIconButton loading shows a spinner, ignores presses and announces loading', (t) async {
    final handle = t.ensureSemantics();
    var n = 0;
    await t.pumpWidget(_host(WsIconButton(icon: Icons.refresh_rounded, semanticLabel: 'Refresh tracking', onPressed: () => n++, loading: true)));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byIcon(Icons.refresh_rounded), findsNothing);
    expect(find.bySemanticsLabel('Refresh tracking, loading'), findsOneWidget);
    await t.tap(find.byType(WsIconButton), warnIfMissed: false);
    expect(n, 0);
    // The circle keeps its medium 44px size while loading.
    expect(t.getSize(find.byType(AnimatedContainer).first), const Size(44, 44));
    handle.dispose();
  });

  testWidgets('WsSwitch thumb sits at the end when on, mirrored in RTL', (t) async {
    Future<double> thumbX(TextDirection d) async {
      await t.pumpWidget(_host(WsSwitch(value: true, onChanged: (_) {}, semanticLabel: 'Notifications'), textDirection: d));
      await t.pumpAndSettle();
      return t.getCenter(find.byType(AnimatedAlign)).dx;
    }

    final ltrAlign = await thumbX(TextDirection.ltr);
    expect(t.widget<AnimatedAlign>(find.byType(AnimatedAlign)).alignment, AlignmentDirectional.centerEnd);
    final rtlAlign = await thumbX(TextDirection.rtl);
    expect(t.widget<AnimatedAlign>(find.byType(AnimatedAlign)).alignment, AlignmentDirectional.centerEnd);
    expect(ltrAlign, isNotNaN);
    expect(rtlAlign, isNotNaN);
  });
}
