import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wall_street_design/src/components/feedback/feedback_gallery.dart';
import 'package:wall_street_design/wall_street_design.dart';

import '../../helpers/ws_golden.dart';
import '../../helpers/ws_test_app.dart';

Widget _host(Widget child, {TextDirection textDirection = TextDirection.ltr}) => wsTestApp(child, textDirection: textDirection);

void main() {
  group('goldens', () {
    for (final entry in feedbackGallery) {
      testWidgets(entry.name, (t) => wsGalleryGolden(t, entry));
    }
  });

  testWidgets('solid tones keep 4.5:1 in both themes', (t) async {
    for (final b in Brightness.values) {
      late BuildContext ctx;
      await t.pumpWidget(MaterialApp(theme: wsThemeData(b), home: Builder(builder: (c) {
        ctx = c;
        return const SizedBox();
      })));
      for (final tone in WsTone.values) {
        final s = wsSolidTone(ctx, tone);
        expect(contrastRatio(s.fg, s.fill), greaterThanOrEqualTo(4.5), reason: '$tone $b');
      }
    }
  });

  testWidgets('connected system banner renders nothing', (t) async {
    await t.pumpWidget(_host(WsSystemBanner.connection(state: WsConnectionState.connected)));
    expect(find.byType(Text), findsNothing);
  });

  testWidgets('reconnecting banner shows the countdown and a retry action', (t) async {
    var retried = false;
    await t.pumpWidget(_host(WsSystemBanner.connection(state: WsConnectionState.reconnecting, retryInSeconds: 3, onRetry: () => retried = true)));
    expect(find.text('Connection lost. Reconnecting in 3 s'), findsOneWidget);
    await t.tap(find.text('Retry now'));
    expect(retried, isTrue);
  });

  testWidgets('showWsSnackbar shows, runs its action and leaves', (t) async {
    var undone = false;
    await t.pumpWidget(_host(Builder(builder: (c) => WsButton(label: 'Remove', onPressed: () => showWsSnackbar(c, message: 'Removed', actionLabel: 'Undo', onAction: () => undone = true, duration: const Duration(seconds: 2))))));
    await t.tap(find.text('Remove'));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Removed'), findsOneWidget);
    await t.tap(find.text('Undo'));
    expect(undone, isTrue);
    await t.pump(const Duration(seconds: 3));
    expect(find.text('Removed'), findsNothing);
  });

  testWidgets('WsPopoverAnchor opens from the trigger and closes on Escape', (t) async {
    await t.pumpWidget(_host(WsPopoverAnchor(
      trigger: (c, toggle) => WsButton(label: 'Why?', onPressed: toggle),
      popover: (c, close) => WsPopover(title: 'Estimate', content: const Text('Body'), onClose: close),
    )));
    await t.tap(find.text('Why?'));
    await t.pumpAndSettle();
    expect(find.text('Estimate'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.text('Estimate'), findsNothing);
  });

  testWidgets('WsProgressSteps announces the stage and delay', (t) async {
    await t.pumpWidget(_host(const WsProgressSteps(current: 3, overdue: true)));
    expect(find.bySemanticsLabel('In transit, step 4 of 6, delayed'), findsOneWidget);
  });

  testWidgets('WsBanner dismisses and runs its action with 44px targets', (t) async {
    var dismissed = 0;
    var acted = 0;
    await t.pumpWidget(_host(WsBanner(message: 'UPS is rerouting your parcel.', title: 'Carrier exception', tone: WsTone.warning, actionLabel: 'View tracking', onAction: () => acted++, onDismiss: () => dismissed++)));
    final close = find.bySemanticsLabel('Dismiss');
    expectWsTapTarget(t, find.ancestor(of: find.byIcon(Icons.close_rounded), matching: find.byType(WsPressable)));
    await t.tap(close);
    await t.tap(find.text('View tracking'));
    expect((dismissed, acted), (1, 1));
  });

  testWidgets('WsToast closes and runs its pill action', (t) async {
    var closed = 0;
    var tracked = 0;
    await t.pumpWidget(_host(WsToast(title: 'Out for delivery', body: 'Arrives by 8 pm.', actionLabel: 'Track order', onAction: () => tracked++, onClose: () => closed++)));
    await t.tap(find.text('Track order'));
    await t.tap(find.bySemanticsLabel('Close notification'));
    expect((tracked, closed), (1, 1));
  });

  testWidgets('showWsSnackbar queues a second message until the first leaves', (t) async {
    await t.pumpWidget(_host(Builder(builder: (c) => WsButton(label: 'Save', onPressed: () {
          showWsSnackbar(c, message: 'Address saved', duration: const Duration(seconds: 1));
          showWsSnackbar(c, message: 'Card saved', duration: const Duration(seconds: 1));
        }))));
    await t.tap(find.text('Save'));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Address saved'), findsOneWidget);
    expect(find.text('Card saved'), findsNothing);
    // The second waits out the first's full second on screen (counted from when it appeared) and
    // its exit.
    await t.pump(const Duration(milliseconds: 1100));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Address saved'), findsNothing);
    expect(find.text('Card saved'), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
  });

  testWidgets('WsProgressBar reports its value to assistive tech', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(_host(const WsProgressBar(value: 0.66, label: 'Uploading photos', valueLabel: '2 of 3')));
    expect(t.getSemantics(find.bySemanticsLabel('Uploading photos, 2 of 3')), isSemantics(label: 'Uploading photos, 2 of 3', value: '66%'));
    handle.dispose();
  });

  testWidgets('WsPagination keeps the current page selected and enabled', (t) async {
    final handle = t.ensureSemantics();
    var calls = 0;
    await t.pumpWidget(_host(WsPagination(page: 2, pageCount: 4, onChanged: (_) => calls++)));
    expect(t.getSemantics(find.bySemanticsLabel('Page 2, current')), isSemantics(isSelected: true, isEnabled: true, hasEnabledState: true));
    await t.tap(find.text('2'));
    expect(calls, 0);
    await t.tap(find.bySemanticsLabel('Next page'));
    expect(calls, 1);
    handle.dispose();
  });

  testWidgets('WsPagination collapses long ranges and moves pages', (t) async {
    var page = 5;
    await t.pumpWidget(_host(StatefulBuilder(builder: (c, set) => WsPagination(page: page, pageCount: 12, onChanged: (p) => set(() => page = p)))));
    expect(find.text('…'), findsNWidgets(2));
    await t.tap(find.text('6'));
    await t.pump();
    expect(page, 6);
  });

  testWidgets('WsPopoverAnchor closes on a second trigger tap and returns focus to the trigger', (t) async {
    final trigger = FocusNode();
    addTearDown(trigger.dispose);
    await t.pumpWidget(_host(WsPopoverAnchor(
      trigger: (c, toggle) => WsButton(label: 'Why?', onPressed: toggle, focusNode: trigger),
      popover: (c, close) => WsPopover(title: 'Estimate', content: const Text('Body'), actions: [WsButton(label: 'Got it', onPressed: close, size: WsButtonSize.small)]),
    )));
    await t.tap(find.text('Why?'));
    await t.pumpAndSettle();
    expect(find.text('Estimate'), findsOneWidget);
    expect(trigger.hasFocus, isFalse, reason: 'focus moves into the panel');
    await t.tap(find.text('Why?'));
    await t.pumpAndSettle();
    expect(find.text('Estimate'), findsNothing);
    expect(trigger.hasFocus, isTrue);
  });

  testWidgets('WsPopoverAnchor closes on a tap outside', (t) async {
    await t.pumpWidget(_host(Column(children: [
      WsPopoverAnchor(
        trigger: (c, toggle) => WsButton(label: 'Why?', onPressed: toggle),
        popover: (c, close) => WsPopover(title: 'Estimate', content: const Text('Body'), onClose: close),
      ),
      const SizedBox(height: 400),
      const Text('Elsewhere'),
    ])));
    await t.tap(find.text('Why?'));
    await t.pumpAndSettle();
    await t.tapAt(t.getCenter(find.text('Elsewhere')));
    await t.pumpAndSettle();
    expect(find.text('Estimate'), findsNothing);
  });

  testWidgets('WsTooltip shows on keyboard focus and stays out of semantics when asked', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(_host(Column(children: [
      WsTooltip(message: 'Recenter map', child: WsIconButton(icon: Icons.my_location_rounded, semanticLabel: 'Recenter', onPressed: () {})),
      WsTooltip(message: 'Orders', excludeFromSemantics: true, child: WsIconButton(icon: Icons.receipt_long_rounded, semanticLabel: 'Orders', onPressed: () {})),
    ])));
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Recenter map'), findsOneWidget);
    expect(t.getSemantics(find.bySemanticsLabel('Orders')).tooltip, isEmpty);
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pumpAndSettle();
    expect(find.text('Recenter map'), findsNothing);
    handle.dispose();
  });

  testWidgets('showWsSnackbar waits while hovered', (t) async {
    await t.pumpWidget(_host(Builder(builder: (c) => WsButton(label: 'Copy', onPressed: () => showWsSnackbar(c, message: 'Tracking number copied', duration: const Duration(seconds: 1))))));
    await t.tap(find.text('Copy'));
    await t.pump(const Duration(milliseconds: 400));
    final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: t.getCenter(find.text('Tracking number copied')));
    await t.pump(const Duration(seconds: 2));
    expect(find.text('Tracking number copied'), findsOneWidget);
    await mouse.moveTo(Offset.zero);
    await t.pump(const Duration(milliseconds: 1100));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Tracking number copied'), findsNothing);
  });

  testWidgets('vertical WsProgressSteps reads each stage with its state and time', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(_host(const SingleChildScrollView(child: WsProgressSteps(axis: Axis.vertical, current: 2, captions: {1: 'Mon, 4:10 pm'}))));
    expect(find.bySemanticsLabel('Packed, done, Mon, 4:10 pm'), findsOneWidget);
    expect(find.bySemanticsLabel('Shipped, current'), findsOneWidget);
    expect(find.bySemanticsLabel('Delivered, upcoming'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a tappable WsSystemBanner is one button with the message as its label', (t) async {
    final handle = t.ensureSemantics();
    var opened = 0;
    await t.pumpWidget(_host(WsSystemBanner(message: 'Holiday orders: order by Dec 18', tone: WsTone.info, onPressed: () => opened++)));
    expect(t.getSemantics(find.bySemanticsLabel('Holiday orders: order by Dec 18')), isSemantics(isButton: true, hasTapAction: true));
    await t.tap(find.text('Holiday orders: order by Dec 18'));
    expect(opened, 1);
    handle.dispose();
  });

  testWidgets('WsLoadMore hides its button once everything is shown', (t) async {
    await t.pumpWidget(_host(WsLoadMore(shown: 24, total: 24, onPressed: () {}, noun: 'orders')));
    expect(find.text("You've seen all 24 orders"), findsOneWidget);
    expect(find.byType(WsButton), findsNothing);
  });

  group('conventions', () {
    testWidgets('WsBanner grows its link and close hit areas to tapTargetSize and defaults to wsMinTapTarget', (t) async {
      final close = find.ancestor(of: find.byIcon(Icons.close_rounded), matching: find.byType(WsPressable));
      final link = find.ancestor(of: find.text('View tracking'), matching: find.byType(WsPressable));
      Widget banner({double? tapTargetSize}) => WsBanner(message: 'UPS is rerouting your parcel.', actionLabel: 'View tracking', onAction: () {}, onDismiss: () {}, tapTargetSize: tapTargetSize);
      await t.pumpWidget(_host(banner()));
      expect(t.getSize(close), const Size.square(wsMinTapTarget));
      expect(t.getSize(link).height, wsMinTapTarget);
      await t.pumpWidget(_host(banner(tapTargetSize: 56)));
      expect(t.getSize(close), const Size.square(56));
      expect(t.getSize(link).height, 56);
    });

    testWidgets('WsToast and WsSnackbar grow their action and close hit areas to tapTargetSize', (t) async {
      await t.pumpWidget(_host(WsToast(title: 'Out for delivery', actionLabel: 'Track order', onAction: () {}, onClose: () {}, tapTargetSize: 56)));
      expect(t.getSize(find.ancestor(of: find.byIcon(Icons.close_rounded), matching: find.byType(WsPressable))), const Size.square(56));
      expect(t.getSize(find.ancestor(of: find.text('Track order'), matching: find.byType(WsPressable))).height, 56);
      await t.pumpWidget(_host(WsSnackbar(message: 'Removed', actionLabel: 'Undo', onAction: () {}, tapTargetSize: 56)));
      expect(t.getSize(find.byType(WsPressable)).height, 56);
      await t.pumpWidget(_host(WsSnackbar(message: 'Removed', actionLabel: 'Undo', onAction: () {})));
      expect(t.getSize(find.byType(WsPressable)).height, wsMinTapTarget);
    });

    testWidgets('WsPagination and WsLoadMore grow their hit areas to tapTargetSize and default to wsMinTapTarget', (t) async {
      await t.pumpWidget(_host(WsPagination(page: 2, pageCount: 4, onChanged: (_) {})));
      for (final e in find.byType(WsPressable).evaluate()) {
        expect(e.size, const Size.square(wsMinTapTarget));
      }
      await t.pumpWidget(_host(WsPagination(page: 2, pageCount: 4, onChanged: (_) {}, tapTargetSize: 56)));
      expect(find.byType(WsPressable), findsNWidgets(6));
      for (final e in find.byType(WsPressable).evaluate()) {
        expect(e.size, const Size.square(56));
      }
      await t.pumpWidget(_host(WsLoadMore(shown: 12, total: 24, onPressed: () {}, tapTargetSize: 56)));
      expect(t.getSize(find.byType(WsPressable)).height, 56);
    });

    testWidgets('WsPagination disables Previous on the first page for tap, keyboard and semantics', (t) async {
      final handle = t.ensureSemantics();
      final pages = <int>[];
      final previous = find.ancestor(of: find.byIcon(Icons.chevron_left_rounded), matching: find.byType(WsPressable));
      await t.pumpWidget(_host(WsPagination(page: 1, pageCount: 3, onChanged: pages.add)));
      await t.tap(find.byIcon(Icons.chevron_left_rounded), warnIfMissed: false);
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      expect(FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<WsPressable>(), isNot(t.widget(previous)), reason: 'Tab skips Previous');
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pump();
      expect(pages, isEmpty, reason: 'Tab lands on the current page, which does nothing');
      expect(t.getSemantics(find.bySemanticsLabel('Previous page')), isSemantics(hasEnabledState: true, isEnabled: false, hasTapAction: false, hasFocusAction: false));
      expect(t.getSemantics(find.bySemanticsLabel('Next page')), isSemantics(hasEnabledState: true, isEnabled: true, hasTapAction: true));
      handle.dispose();
    });

    testWidgets('WsLoadMore while loading ignores tap and keyboard and reports enabled:false', (t) async {
      final handle = t.ensureSemantics();
      var n = 0;
      await t.pumpWidget(_host(WsLoadMore(shown: 12, total: 24, onPressed: () => n++, loading: true, noun: 'orders')));
      await t.tap(find.text('Show more'), warnIfMissed: false);
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pump();
      expect(n, 0);
      expect(t.getSemantics(find.bySemanticsLabel('Show more orders, loading')), isSemantics(hasEnabledState: true, isEnabled: false, hasTapAction: false));
      handle.dispose();
    });

    testWidgets('WsToast and WsSnackbar actions without onAction report enabled:false', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(_host(const Column(mainAxisSize: MainAxisSize.min, children: [
        WsToast(title: 'Out for delivery', actionLabel: 'Track order'),
        WsSnackbar(message: 'Removed', actionLabel: 'Undo'),
      ])));
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      expect(FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<WsPressable>(), isNull);
      expect(t.getSemantics(find.bySemanticsLabel('Track order')), isSemantics(hasEnabledState: true, isEnabled: false, hasTapAction: false));
      expect(t.getSemantics(find.bySemanticsLabel('Undo')), isSemantics(hasEnabledState: true, isEnabled: false, hasTapAction: false));
      handle.dispose();
    });

    testWidgets('WsProgressBar fills from the right in RTL', (t) async {
      await t.pumpWidget(_host(const SizedBox(width: 200, child: WsProgressBar(value: 0.5)), textDirection: TextDirection.rtl));
      final track = find.descendant(of: find.byType(WsProgressBar), matching: find.byType(ClipRRect));
      final fill = find.descendant(of: find.byType(WsProgressBar), matching: find.byType(AnimatedContainer));
      expect(t.getSize(fill).width, 100);
      expect(t.getTopRight(fill).dx, t.getTopRight(track).dx);
    });

    testWidgets('WsPagination and WsBanner mirror in RTL', (t) async {
      await t.pumpWidget(_host(WsPagination(page: 2, pageCount: 4, onChanged: (_) {}), textDirection: TextDirection.rtl));
      expect(t.getCenter(find.byIcon(Icons.chevron_left_rounded)).dx, greaterThan(t.getCenter(find.text('1')).dx), reason: 'previous sits at the reading start');
      expect(t.getCenter(find.text('1')).dx, greaterThan(t.getCenter(find.text('4')).dx));
      await t.pumpWidget(_host(WsBanner(message: 'UPS is rerouting your parcel.', tone: WsTone.warning, onDismiss: () {}), textDirection: TextDirection.rtl));
      final message = t.getCenter(find.text('UPS is rerouting your parcel.')).dx;
      expect(t.getCenter(find.byIcon(wsToneIcon(WsTone.warning))).dx, greaterThan(message));
      expect(t.getCenter(find.byIcon(Icons.close_rounded)).dx, lessThan(message));
    });

    testWidgets('WsProgressBar and WsProgressCircle read NaN and negative as 0% and over 1 as 100%', (t) async {
      final handle = t.ensureSemantics();
      for (final (value, read) in [(double.nan, '0%'), (-0.5, '0%'), (2.0, '100%')]) {
        await t.pumpWidget(_host(Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(width: 200, child: WsProgressBar(value: value, label: 'Uploading photos')),
          WsProgressCircle(value: value, semanticLabel: 'Packing'),
        ])));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: '$value');
        expect(t.getSemantics(find.bySemanticsLabel('Uploading photos')).value, read, reason: '$value');
        expect(t.getSemantics(find.bySemanticsLabel('Packing')).value, read, reason: '$value');
        final fill = find.descendant(of: find.byType(WsProgressBar), matching: find.byType(AnimatedContainer));
        expect(t.getSize(fill).width, read == '0%' ? 0 : 200, reason: '$value');
      }
      handle.dispose();
    });

    testWidgets('WsPagination steps to the nearest real page when page is out of range', (t) async {
      final pages = <int>[];
      await t.pumpWidget(_host(WsPagination(page: 9, pageCount: 4, onChanged: pages.add)));
      await t.tap(find.byIcon(Icons.chevron_right_rounded), warnIfMissed: false);
      await t.tap(find.byIcon(Icons.chevron_left_rounded));
      await t.pumpWidget(_host(WsPagination(page: 0, pageCount: 4, onChanged: pages.add)));
      await t.tap(find.byIcon(Icons.chevron_left_rounded), warnIfMissed: false);
      await t.tap(find.byIcon(Icons.chevron_right_rounded));
      expect(pages, [4, 1]);
      await t.pumpWidget(_host(WsPagination(page: 20, pageCount: 12, onChanged: pages.add)));
      expect(t.takeException(), isNull);
      expect(find.text('12'), findsOneWidget);
    });

    testWidgets('WsPagination with pageCount 0 shows no pages and disables both arrows', (t) async {
      final pages = <int>[];
      await t.pumpWidget(_host(WsPagination(page: 1, pageCount: 0, onChanged: pages.add)));
      expect(t.takeException(), isNull);
      expect(find.byType(WsPressable), findsNWidgets(2));
      await t.tap(find.byIcon(Icons.chevron_left_rounded), warnIfMissed: false);
      await t.tap(find.byIcon(Icons.chevron_right_rounded), warnIfMissed: false);
      expect(pages, isEmpty);
    });

    testWidgets('WsProgressSteps clamps an out-of-range stage and renders nothing without steps', (t) async {
      await t.pumpWidget(_host(const WsProgressSteps(current: -3)));
      expect(find.bySemanticsLabel('Ordered, step 1 of 6'), findsOneWidget);
      await t.pumpWidget(_host(const WsProgressSteps(current: 99)));
      expect(find.bySemanticsLabel('Delivered'), findsOneWidget);
      expect(find.text('6 of 6'), findsOneWidget);
      await t.pumpWidget(_host(const WsProgressSteps(steps: [], current: 0)));
      expect(t.takeException(), isNull);
      expect(find.byType(Text), findsNothing);
    });

    testWidgets('WsLoadMore with nothing to load shows the done line and no button', (t) async {
      await t.pumpWidget(_host(WsLoadMore(shown: 0, total: 0, onPressed: () {}, noun: 'orders')));
      expect(t.takeException(), isNull);
      expect(find.text("You've seen all 0 orders"), findsOneWidget);
      expect(find.byType(WsButton), findsNothing);
    });

    testWidgets('showWsSnackbar keeps its countdown through unrelated MediaQuery changes', (t) async {
      addTearDown(t.view.resetViewInsets);
      await t.pumpWidget(_host(Builder(builder: (c) => WsButton(label: 'Copy', onPressed: () => showWsSnackbar(c, message: 'Tracking number copied', duration: const Duration(seconds: 1))))));
      await t.tap(find.text('Copy'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 600));
      // The keyboard opening must not restart the timer.
      t.view.viewInsets = const FakeViewPadding(bottom: 300);
      await t.pump(const Duration(milliseconds: 500));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('Tracking number copied'), findsNothing);
    });

    testWidgets('WsToast falls back to the tone icon for status tones only', (t) async {
      await t.pumpWidget(_host(WsToast(title: "Couldn't load your orders", tone: WsTone.negative, onClose: () {})));
      expect(find.byIcon(Icons.error_rounded), findsOneWidget, reason: 'state must not rely on color alone');
      await t.pumpWidget(_host(WsToast(title: 'Delivered', tone: WsTone.positive, icon: Icons.local_shipping_rounded, onClose: () {})));
      expect(find.byIcon(Icons.local_shipping_rounded), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_rounded), findsNothing, reason: 'an explicit icon wins');
      await t.pumpWidget(_host(WsToast(title: 'Out for delivery', onClose: () {})));
      for (final i in [Icons.info_rounded, Icons.error_rounded, Icons.check_circle_rounded, Icons.schedule_rounded]) {
        expect(find.byIcon(i), findsNothing, reason: 'neutral toasts keep no default icon');
      }
    });

    testWidgets('WsToast, WsSnackbar and WsSystemBanner mirror in RTL', (t) async {
      await t.pumpWidget(_host(WsToast(title: 'Out for delivery', icon: Icons.local_shipping_rounded, onClose: () {}), textDirection: TextDirection.rtl));
      final title = t.getCenter(find.text('Out for delivery')).dx;
      expect(t.getCenter(find.byIcon(Icons.local_shipping_rounded)).dx, greaterThan(title));
      expect(t.getCenter(find.byIcon(Icons.close_rounded)).dx, lessThan(title));
      // The tight edge next to the close target sits at the reading end (left in RTL).
      final toast = find.descendant(of: find.byType(WsToast), matching: find.byType(Container)).first;
      final close = find.ancestor(of: find.byIcon(Icons.close_rounded), matching: find.byType(WsPressable)).first;
      expect(t.getTopLeft(close).dx - t.getTopLeft(toast).dx, WsSpace.s100);
      expect(t.getTopRight(toast).dx - t.getTopRight(find.byIcon(Icons.local_shipping_rounded)).dx, WsSpace.s400);
      await t.pumpWidget(_host(const WsSnackbar(message: 'Address saved', icon: Icons.check_rounded), textDirection: TextDirection.rtl));
      final snack = find.descendant(of: find.byType(WsSnackbar), matching: find.byType(Container)).first;
      expect(t.getTopRight(snack).dx - t.getTopRight(find.byIcon(Icons.check_rounded)).dx, WsSpace.s400, reason: 'start padding on the right');
      await t.pumpWidget(_host(const WsSystemBanner(message: 'Connection lost', icon: Icons.wifi_off_rounded), textDirection: TextDirection.rtl));
      expect(t.getTopRight(find.byType(WsSystemBanner)).dx - t.getTopRight(find.byIcon(Icons.wifi_off_rounded)).dx, WsSpace.s400);
    });

    testWidgets('WsPopoverAnchor lines the panel up with the trigger start edge in RTL', (t) async {
      await t.pumpWidget(wsTestApp(
        WsPopoverAnchor(
          trigger: (c, toggle) => WsButton(label: 'Why?', onPressed: toggle),
          popover: (c, close) => WsPopover(title: 'Estimate', content: const Text('Body'), onClose: close),
        ),
        alignment: Alignment.topCenter,
        textDirection: TextDirection.rtl,
      ));
      await t.tap(find.text('Why?'));
      await t.pumpAndSettle();
      final panel = find.byType(WsPopover);
      expect(t.getTopRight(panel).dx, moreOrLessEquals(t.getTopRight(find.byType(WsButton)).dx));
      expect(t.getTopLeft(find.byIcon(Icons.close_rounded)).dx, lessThan(t.getTopLeft(find.text('Estimate')).dx), reason: 'close at the reading end');
    });

    testWidgets('WsPagination grows a page pill for long numbers and large text instead of wrapping', (t) async {
      await t.pumpWidget(MaterialApp(
        theme: wsTestTheme(),
        home: MediaQuery(
          data: const MediaQueryData(size: Size(800, 600), textScaler: TextScaler.linear(2)),
          child: Scaffold(body: Center(child: WsPagination(page: 10240, pageCount: 20480, onChanged: (_) {}))),
        ),
      ));
      expect(t.takeException(), isNull);
      for (final label in ['10240', '20480']) {
        final text = find.text(label);
        final pill = find.ancestor(of: text, matching: find.byType(AnimatedContainer)).first;
        expect(t.getSize(pill).width, greaterThanOrEqualTo(t.getSize(text).width), reason: label);
        expect(t.getSize(text).height, lessThan(t.getSize(text).width), reason: '$label stays on one line');
      }
      await t.pumpWidget(_host(WsPagination(page: 2, pageCount: 4, onChanged: (_) {})));
      final pill = find.ancestor(of: find.text('2'), matching: find.byType(AnimatedContainer)).first;
      expect(t.getSize(pill), const Size(36, 36), reason: 'short numbers keep the 36px circle');
    });

    testWidgets('compact WsPagination names the nearest real page when out of range', (t) async {
      await t.pumpWidget(_host(WsPagination(page: 9, pageCount: 4, compact: true, onChanged: (_) {})));
      expect(find.text('Page 4 of 4'), findsOneWidget);
      await t.pumpWidget(_host(WsPagination(page: 0, pageCount: 4, compact: true, onChanged: (_) {})));
      expect(find.text('Page 1 of 4'), findsOneWidget);
      await t.pumpWidget(_host(WsPagination(page: 1, pageCount: 0, compact: true, onChanged: (_) {})));
      expect(find.text('Page 0 of 0'), findsOneWidget);
    });
  });
}
