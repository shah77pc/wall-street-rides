import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wall_street_design/src/components/data_display/data_display_gallery.dart';
import 'package:wall_street_design/wall_street_design.dart';

import '../../helpers/ws_golden.dart';
import '../../helpers/ws_test_app.dart';

Widget _host(Widget child, {TextDirection textDirection = TextDirection.ltr}) => wsTestApp(child, brightness: Brightness.dark, textDirection: textDirection);

void main() {
  group('goldens', () {
    for (final entry in dataDisplayGallery) {
      testWidgets(entry.name, (t) => wsGalleryGolden(t, entry));
    }
  });

  testWidgets('WsAccordion keeps one section open unless multiple', (t) async {
    await t.pumpWidget(_host(const WsAccordion(items: [
      WsAccordionItem(title: 'Shipping', body: Text('ship body')),
      WsAccordionItem(title: 'Returns', body: Text('return body')),
    ])));
    await t.tap(find.text('Shipping'));
    await t.pumpAndSettle();
    expect(find.text('ship body'), findsOneWidget);
    await t.tap(find.text('Returns'));
    await t.pumpAndSettle();
    expect(find.text('ship body'), findsNothing);
    expect(find.text('return body'), findsOneWidget);
  });

  testWidgets('WsAvatar falls back to initials', (t) async {
    await t.pumpWidget(_host(const WsAvatar(name: 'maya chen')));
    expect(find.text('MC'), findsOneWidget);
  });

  testWidgets('WsBadge caps large counts', (t) async {
    await t.pumpWidget(_host(const WsBadge(count: 140)));
    expect(find.text('99+'), findsOneWidget);
  });

  testWidgets('WsTag toggles and removes', (t) async {
    var selected = false;
    var removed = false;
    await t.pumpWidget(_host(StatefulBuilder(builder: (c, set) => WsTag(label: 'Men', selected: selected, onSelected: (v) => set(() => selected = v), onRemove: () => removed = true))));
    await t.tap(find.text('Men'));
    await t.pump();
    expect(selected, isTrue);
    await t.tap(find.byIcon(Icons.close_rounded));
    expect(removed, isTrue);
  });

  testWidgets('WsAccordion headers report expanded state and open from the keyboard', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(_host(const WsAccordion(items: [
      WsAccordionItem(title: 'Shipping', subtitle: 'Free over \$50', body: Text('ship body')),
      WsAccordionItem(title: 'Gift options', enabled: false, body: Text('gift body')),
    ])));
    expect(t.getSemantics(find.bySemanticsLabel('Shipping, Free over \$50')), isSemantics(hasExpandedState: true, isExpanded: false, isButton: true));
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pumpAndSettle();
    expect(find.text('ship body'), findsOneWidget);
    expect(t.getSemantics(find.bySemanticsLabel('Shipping, Free over \$50')), isSemantics(hasExpandedState: true, isExpanded: true));
    await t.tap(find.text('Gift options'), warnIfMissed: false);
    await t.pumpAndSettle();
    expect(find.text('gift body'), findsNothing);
    handle.dispose();
  });

  testWidgets('WsTag without onSelected removes on a tap anywhere', (t) async {
    final handle = t.ensureSemantics();
    var removed = 0;
    await t.pumpWidget(_host(WsTag(label: 'Size M', onRemove: () => removed++)));
    await t.tap(find.text('Size M'));
    expect(removed, 1);
    expect(t.getSemantics(find.bySemanticsLabel('Remove Size M')), isSemantics(isButton: true, hasTapAction: true));
    handle.dispose();
  });

  testWidgets('WsTag filter announces selection and its count', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(_host(WsTag(label: 'Under \$50', count: 214, selected: true, onSelected: (_) {})));
    expect(t.getSemantics(find.bySemanticsLabel('Under \$50, 214 results')), isSemantics(isSelected: true, isButton: true));
    handle.dispose();
  });

  testWidgets('WsSectionHeading links its action with the title for context', (t) async {
    final handle = t.ensureSemantics();
    var n = 0;
    await t.pumpWidget(_host(WsSectionHeading(title: 'Trending near you', actionLabel: 'See all', onAction: () => n++)));
    expect(t.getSemantics(find.bySemanticsLabel('See all, Trending near you')), isSemantics(isLink: true));
    await t.tap(find.text('See all'));
    expect(n, 1);
    handle.dispose();
  });

  testWidgets('WsDraggableList moves the focused row with Alt+arrows', (t) async {
    final items = ['Bag', 'Earbuds', 'Shirt'];
    final moves = <(int, int)>[];
    await t.pumpWidget(_host(WsDraggableList<String>(
      items: items,
      labelOf: (s) => s,
      onReorder: (from, to) => moves.add((from, to)),
      itemBuilder: (context, s) => WsListItem(title: s),
    )));
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    await t.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await t.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await t.pump();
    expect(moves, [(0, 1)]);
  });

  testWidgets('WsListItem reports taps and ignores them when disabled', (t) async {
    var n = 0;
    await t.pumpWidget(_host(Column(children: [
      WsListItem(title: 'Order', onPressed: () => n++),
      WsListItem(title: 'Off', onPressed: () => n++, enabled: false),
    ])));
    await t.tap(find.text('Order'));
    await t.tap(find.text('Off'), warnIfMissed: false);
    expect(n, 1);
  });

  testWidgets('WsAccordion keeps several sections open when multiple', (t) async {
    await t.pumpWidget(_host(const WsAccordion(multiple: true, initiallyExpanded: {0}, items: [
      WsAccordionItem(title: 'Shipping', body: Text('ship body')),
      WsAccordionItem(title: 'Returns', body: Text('return body')),
    ])));
    expect(find.text('ship body'), findsOneWidget);
    await t.tap(find.text('Returns'));
    await t.pumpAndSettle();
    expect(find.text('ship body'), findsOneWidget);
    expect(find.text('return body'), findsOneWidget);
    await t.tap(find.text('Shipping'));
    await t.pump(const Duration(milliseconds: 100));
    // Still on screen while it closes, then gone.
    expect(find.text('ship body'), findsOneWidget);
    await t.pumpAndSettle();
    expect(find.text('ship body'), findsNothing);
  });

  testWidgets('WsAvatarStack names the people it shows and counts the rest', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(_host(const WsAvatarStack(max: 2, names: ['Maya Chen', 'Jordan Ellis', 'Sam Rivera', 'Priya Nair'])));
    expect(find.text('+2'), findsOneWidget);
    expect(find.bySemanticsLabel('Maya Chen, Jordan Ellis and 2 others'), findsOneWidget);
    await t.pumpWidget(_host(const WsAvatarStack(names: ['Maya Chen', 'Jordan Ellis'])));
    expect(find.bySemanticsLabel('Maya Chen and Jordan Ellis'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('WsAvatar reads its name and status, and an anonymous avatar is silent', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(_host(const Column(children: [
      WsAvatar(name: 'Jordan Ellis', status: WsAvatarStatus.online),
      WsAvatar(),
    ])));
    expect(t.getSemantics(find.bySemanticsLabel('Jordan Ellis, Online')), isSemantics(isImage: true));
    expect(find.descendant(of: find.byType(WsAvatar).last, matching: find.byType(ExcludeSemantics)), findsWidgets);
    handle.dispose();
  });

  testWidgets('WsBadge counts read their label and dots default to "New"', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(_host(const Row(children: [WsBadge(count: 3, label: '3 items in your bag'), WsBadge(dot: true)])));
    expect(find.bySemanticsLabel('3 items in your bag'), findsOneWidget);
    expect(find.bySemanticsLabel('New'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('WsListItem is one node that speaks its text once and marks selection', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(_host(WsListItem(title: 'Express', subtitle: 'Tomorrow by 8 pm', trailingText: r'$9.99', selected: true, onPressed: () {})));
    expect(t.getSemantics(find.bySemanticsLabel(r'Express, Tomorrow by 8 pm, $9.99')), isSemantics(isSelected: true, isButton: true, hasTapAction: true));
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    handle.dispose();
  });

  testWidgets('WsListItem with a trailing control keeps the control its own node', (t) async {
    final handle = t.ensureSemantics();
    var toggled = 0;
    await t.pumpWidget(_host(WsListItem(
      title: 'Delivery updates',
      onPressed: () {},
      trailing: WsIconButton(icon: Icons.notifications_rounded, semanticLabel: 'Mute', onPressed: () => toggled++),
    )));
    expect(find.bySemanticsLabel('Delivery updates'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Mute'));
    expect(toggled, 1);
    handle.dispose();
  });

  testWidgets('WsSkeleton groups announce once and hold still under reduced motion', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(wsTestApp(WsSkeleton.text(lines: 4), padding: EdgeInsets.zero, reduceMotion: true));
    expect(find.bySemanticsLabel('Loading'), findsOneWidget);
    final box = t.widget<Container>(find.descendant(of: find.byType(WsSkeleton).first, matching: find.byType(Container)));
    final decoration = box.decoration! as BoxDecoration;
    expect(decoration.gradient, isNull);
    expect(decoration.color, wsTestColors().backgroundTertiary);
    handle.dispose();
  });

  testWidgets('WsDraggableList offers move actions to screen readers', (t) async {
    final handle = t.ensureSemantics();
    final items = ['Leather weekender bag', 'Wireless earbuds'];
    final moves = <(int, int)>[];
    await t.pumpWidget(_host(StatefulBuilder(
      builder: (c, set) => WsDraggableList<String>(
        items: items,
        labelOf: (s) => s,
        onReorder: (from, to) => set(() {
          moves.add((from, to));
          items.insert(to, items.removeAt(from));
        }),
        itemBuilder: (context, s) => WsListItem(title: s),
      ),
    )));
    expect(t.semantics.find(find.text('Leather weekender bag')).getSemanticsData().customSemanticsActionIds, hasLength(1));
    t.semantics.customAction(find.semantics.byAction(SemanticsAction.customAction).first, const CustomSemanticsAction(label: 'Move down'));
    await t.pump();
    expect(moves, [(0, 1)]);
    expect(items, ['Wireless earbuds', 'Leather weekender bag']);
    handle.dispose();
  });

  testWidgets('WsTag toggle and remove are separate 44px targets', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(_host(Center(child: WsTag(label: 'Size M', selected: true, onSelected: (_) {}, onRemove: () {}))));
    expect(t.getSize(find.byType(WsTag)).height, wsMinTapTarget);
    expect(t.getSemantics(find.bySemanticsLabel('Size M')), isSemantics(isSelected: true, isButton: true));
    final remove = find.ancestor(of: find.byIcon(Icons.close_rounded), matching: find.byType(WsPressable));
    expect(t.getSize(remove), const Size.square(wsMinTapTarget));
    expect(find.bySemanticsLabel('Remove Size M'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('WsEmptyState runs its primary and secondary actions', (t) async {
    final calls = <String>[];
    await t.pumpWidget(_host(SingleChildScrollView(
      child: WsEmptyState(
        icon: Icons.search_off_rounded,
        title: 'No results',
        primaryLabel: 'Clear filters',
        onPrimary: () => calls.add('primary'),
        secondaryLabel: 'Browse new arrivals',
        onSecondary: () => calls.add('secondary'),
      ),
    )));
    await t.tap(find.text('Clear filters'));
    await t.tap(find.text('Browse new arrivals'));
    expect(calls, ['primary', 'secondary']);
  });

  testWidgets('WsEmptyState.retry announces its heading and runs retry', (t) async {
    final semantics = t.ensureSemantics();

    var attempts = 0;
    await t.pumpWidget(_host(WsEmptyState.retry(
      title: 'Orders unavailable',
      retryLabel: 'Try again',
      onRetry: () => attempts++,
    )));
    expect(t.getSemantics(find.text('Orders unavailable')).getSemanticsData().flagsCollection.isLiveRegion, isTrue);
    await t.tap(find.text('Try again'));
    expect(attempts, 1);
    semantics.dispose();
  });

  group('conventions', () {
    Finder pressableOf(Finder child) => find.ancestor(of: child, matching: find.byType(WsPressable)).first;

    testWidgets('WsTag grows each hit area to a custom tapTargetSize and keeps the 32px chip', (t) async {
      await t.pumpWidget(_host(Center(child: WsTag(label: 'Size M', selected: true, onSelected: (_) {}, onRemove: () {}, tapTargetSize: 56))));
      expect(t.getSize(find.byType(WsTag)).height, 56);
      expect(t.getSize(pressableOf(find.text('Size M'))).height, 56);
      expect(t.getSize(pressableOf(find.byIcon(Icons.close_rounded))), const Size.square(56));
      final chip = find.descendant(of: find.byType(WsTag), matching: find.byType(AnimatedContainer)).first;
      expect(t.getSize(chip).height, 32);
    });

    testWidgets('WsTag filter and removable tags keep the default wsMinTapTarget hit area', (t) async {
      await t.pumpWidget(_host(Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        WsTag(label: 'Under \$50', onSelected: (_) {}),
        WsTag(label: 'Organic', onRemove: () {}),
      ]))));
      expect(t.getSize(pressableOf(find.text('Under \$50'))).height, wsMinTapTarget);
      expectWsTapTarget(t, pressableOf(find.text('Under \$50')));
      expect(t.getSize(pressableOf(find.text('Organic'))).height, wsMinTapTarget);
      expectWsTapTarget(t, pressableOf(find.text('Organic')));
    });

    testWidgets('WsTag removable with a custom tapTargetSize grows its one hit area', (t) async {
      await t.pumpWidget(_host(Center(child: WsTag(label: 'Organic', onRemove: () {}, tapTargetSize: 64))));
      expect(t.getSize(pressableOf(find.text('Organic'))).height, 64);
    });

    testWidgets('WsListItem disabled ignores tap and keyboard and reports enabled false', (t) async {
      final handle = t.ensureSemantics();
      var n = 0;
      await t.pumpWidget(_host(WsListItem(title: 'Off', onPressed: () => n++, enabled: false)));
      await t.tap(find.text('Off'), warnIfMissed: false);
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      expect(FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<WsListItem>(), isNull, reason: 'Tab skips the disabled row');
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.sendKeyEvent(LogicalKeyboardKey.space);
      await t.pump();
      expect(n, 0);
      expect(t.getSemantics(find.bySemanticsLabel('Off')), isSemantics(isButton: true, hasEnabledState: true, isEnabled: false, hasFocusAction: false));
      handle.dispose();
    });

    testWidgets('WsAccordion disabled item is skipped by Tab and stays closed from the keyboard', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(_host(const WsAccordion(items: [
        WsAccordionItem(title: 'Gift options', enabled: false, body: Text('gift body')),
        WsAccordionItem(title: 'Shipping', body: Text('ship body')),
      ])));
      expect(t.getSemantics(find.bySemanticsLabel('Gift options')), isSemantics(isButton: true, hasEnabledState: true, isEnabled: false, hasFocusAction: false, hasExpandedState: true, isExpanded: false));
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pumpAndSettle();
      expect(find.text('gift body'), findsNothing);
      expect(find.text('ship body'), findsOneWidget, reason: 'Tab landed on the first enabled header');
      handle.dispose();
    });

    testWidgets('WsDivider insets from the start edge in RTL', (t) async {
      for (final dir in TextDirection.values) {
        await t.pumpWidget(_host(const Center(child: SizedBox(width: 300, child: WsDivider(inset: 56))), textDirection: dir));
        final divider = t.getRect(find.byType(WsDivider));
        final line = t.getRect(find.descendant(of: find.byType(WsDivider), matching: find.byType(Container)));
        if (dir == TextDirection.rtl) {
          expect(line.left, divider.left);
          expect(line.right, divider.right - 56);
        } else {
          expect(line.left, divider.left + 56);
          expect(line.right, divider.right);
        }
      }
    });

    testWidgets('WsBadgeAnchor puts the badge on the top end corner, top-left in RTL', (t) async {
      for (final dir in TextDirection.values) {
        await t.pumpWidget(_host(const Center(child: WsBadgeAnchor(badge: WsBadge(count: 3), child: Icon(Icons.shopping_bag_outlined, size: 24))), textDirection: dir));
        final icon = t.getRect(find.byIcon(Icons.shopping_bag_outlined));
        final badge = t.getRect(find.byType(WsBadge));
        expect(badge.top, icon.top - WsSpace.s100);
        // The badge's start edge sits a fixed inset inside the icon's end edge and grows outward.
        if (dir == TextDirection.rtl) {
          expect(badge.right, icon.left + WsSpace.s200);
        } else {
          expect(badge.left, icon.right - WsSpace.s200);
        }
      }
    });

    testWidgets('WsBadgeAnchor: a wide count covers no more of the icon than a single digit', (t) async {
      for (final dir in TextDirection.values) {
        await t.pumpWidget(_host(const Center(child: WsBadgeAnchor(badge: WsBadge(count: 120), child: Icon(Icons.notifications_none_rounded, size: 24))), textDirection: dir));
        final icon = t.getRect(find.byIcon(Icons.notifications_none_rounded));
        final badge = t.getRect(find.byType(WsBadge));
        final overlap = icon.intersect(badge).width;
        expect(overlap, lessThanOrEqualTo(WsSpace.s200));
      }
    });

    testWidgets('WsAvatar status dot sits on the bottom end corner, bottom-left in RTL', (t) async {
      await t.pumpWidget(_host(const Center(child: WsAvatar(name: 'Jordan Ellis', status: WsAvatarStatus.online)), textDirection: TextDirection.rtl));
      final avatar = t.getRect(find.byType(WsAvatar));
      final dot = t.getRect(find.descendant(of: find.byType(WsAvatar), matching: find.byType(Positioned)));
      expect(dot.left, avatar.left);
      expect(dot.bottom, avatar.bottom);
    });

    testWidgets('WsTag removable mirrors in RTL: label padding on the right, remove glyph on the left', (t) async {
      await t.pumpWidget(_host(Center(child: WsTag(label: 'Organic', onRemove: () {})), textDirection: TextDirection.rtl));
      final chip = t.getRect(find.descendant(of: find.byType(WsTag), matching: find.byType(AnimatedContainer)).first);
      final label = t.getRect(find.text('Organic'));
      expect(chip.right - label.right, WsSpace.s300);
      expect(t.getCenter(find.byIcon(Icons.close_rounded)).dx, lessThan(label.left));
    });

    testWidgets('WsAccordion body indents past the icon from the start edge in RTL', (t) async {
      await t.pumpWidget(_host(
        const WsAccordion(initiallyExpanded: {0}, items: [WsAccordionItem(title: 'Shipping', icon: Icons.local_shipping_rounded, body: Text('ship body'))]),
        textDirection: TextDirection.rtl,
      ));
      final accordion = t.getRect(find.byType(WsAccordion));
      expect(t.getRect(find.text('ship body')).right, accordion.right - (24 + WsSpace.s300));
      expect(t.getCenter(find.byIcon(Icons.local_shipping_rounded)).dx, greaterThan(t.getCenter(find.byIcon(Icons.expand_more_rounded)).dx));
    });

    testWidgets('WsBadge shows a negative count as 0', (t) async {
      await t.pumpWidget(_host(const WsBadge(count: -3)));
      expect(find.text('0'), findsOneWidget);
      expect(find.text('-3'), findsNothing);
    });

    testWidgets('WsAvatarStack says "and 1 other" for one hidden name and treats a negative max as zero', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(_host(const WsAvatarStack(max: 2, names: ['Maya Chen', 'Jordan Ellis', 'Sam Rivera'])));
      expect(find.text('+1'), findsOneWidget);
      expect(find.bySemanticsLabel('Maya Chen, Jordan Ellis and 1 other'), findsOneWidget);
      await t.pumpWidget(_host(const WsAvatarStack(max: -1, names: ['Maya Chen', 'Jordan Ellis'])));
      expect(find.text('+2'), findsOneWidget);
      expect(find.bySemanticsLabel('2 others'), findsOneWidget);
      expect(find.byType(WsAvatar), findsNothing);
      handle.dispose();
    });

    testWidgets('WsAvatarStack with no names renders nothing and does not throw', (t) async {
      await t.pumpWidget(_host(const Center(child: WsAvatarStack(names: []))));
      expect(t.takeException(), isNull);
      expect(t.getSize(find.byType(WsAvatarStack)).width, 0);
    });

    testWidgets('WsAvatar with a blank name falls back to the icon and stays silent', (t) async {
      await t.pumpWidget(_host(const WsAvatar(name: '   ')));
      expect(find.byIcon(Icons.person_rounded), findsOneWidget);
      expect(find.descendant(of: find.byType(WsAvatar), matching: find.byType(ExcludeSemantics)), findsWidgets);
    });

    testWidgets('WsAccordion ignores out-of-range initiallyExpanded indexes', (t) async {
      await t.pumpWidget(_host(const WsAccordion(initiallyExpanded: {-1, 5}, items: [WsAccordionItem(title: 'Shipping', body: Text('ship body'))])));
      expect(t.takeException(), isNull);
      expect(find.text('ship body'), findsNothing);
    });

    testWidgets('WsAccordion skips a disabled initiallyExpanded section and forgets it was open once disabled', (t) async {
      Widget build({bool returnsEnabled = true}) => _host(WsAccordion(initiallyExpanded: const {0, 1}, items: [
            const WsAccordionItem(title: 'Gift options', enabled: false, body: Text('gift body')),
            WsAccordionItem(title: 'Returns', enabled: returnsEnabled, body: const Text('return body')),
          ]));
      await t.pumpWidget(build());
      expect(find.text('return body'), findsOneWidget, reason: 'the first enabled index opens');
      await t.pumpWidget(build(returnsEnabled: false));
      await t.pumpAndSettle();
      expect(find.text('return body'), findsNothing);
      await t.pumpWidget(build());
      await t.pumpAndSettle();
      expect(find.text('return body'), findsNothing, reason: 're-enabling does not spring it back open');
    });

    testWidgets('WsAvatar shows its initials when the photo fails to load', (t) async {
      await t.pumpWidget(_host(WsAvatar(name: 'Maya Chen', image: MemoryImage(Uint8List.fromList(const [0, 1, 2, 3])))));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump();
      expect(t.takeException(), isNull);
      expect(find.text('MC'), findsOneWidget);
    });

    testWidgets('WsAvatar initials and the stack counter stay inside the circle at 200% text', (t) async {
      await t.pumpWidget(MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(2)),
        child: _host(const Row(children: [WsAvatar(name: 'Wanda Wells', size: WsAvatarSize.xsmall), WsAvatarStack(max: 1, names: ['Ana', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L'])])),
      ));
      expect(t.takeException(), isNull);
      final avatar = t.getRect(find.byType(WsAvatar).first);
      final initials = t.getRect(find.text('WW'));
      expect(initials.width, lessThanOrEqualTo(avatar.width));
      final counter = find.ancestor(of: find.text('+11'), matching: find.byType(FittedBox));
      expect(t.getSize(counter).width, lessThanOrEqualTo(WsAvatar.dimension(WsAvatarSize.small)));
    });

    testWidgets('WsAvatarStack speaks blank names as others', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(_host(const WsAvatarStack(max: 2, names: ['Maya Chen', ' ', 'Sam Rivera'])));
      expect(find.bySemanticsLabel('Maya Chen and 2 others'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('WsBadge ignores blank labels and treats a negative max as zero', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(_host(const Row(children: [WsBadge(dot: true, label: '  '), WsBadge(count: 3, max: -5)])));
      expect(find.bySemanticsLabel('New'), findsOneWidget);
      expect(find.text('0+'), findsOneWidget);
      await t.pumpWidget(_host(const Center(child: WsBadge(label: ''))));
      expect(t.getSize(find.byType(WsBadge)), Size.zero);
      handle.dispose();
    });

    testWidgets('WsDivider wraps a long label instead of overflowing', (t) async {
      await t.pumpWidget(_host(const Center(child: SizedBox(width: 200, child: WsDivider(label: 'or continue with one of the saved payment methods below')))));
      expect(t.takeException(), isNull);
      expect(t.getSize(find.byType(Text)).width, lessThanOrEqualTo(200 - 2 * (WsSpace.s300 + WsSpace.s400)));
    });

    testWidgets('WsListItem and WsSectionHeading skip blank optional lines', (t) async {
      await t.pumpWidget(_host(const Column(children: [
        WsListItem(title: 'Home', subtitle: '', meta: '  '),
        WsSectionHeading(title: 'Order summary', subtitle: ' ', actionLabel: ''),
      ])));
      expect(find.byType(Text), findsNWidgets(2));
      expect(find.byType(WsLink), findsNothing);
    });

    testWidgets('WsSkeleton shimmer follows the reading direction', (t) async {
      await t.pumpWidget(wsTestApp(const WsSkeleton(width: 100), textDirection: TextDirection.rtl));
      final box = t.widget<Container>(find.descendant(of: find.byType(WsSkeleton), matching: find.byType(Container)));
      final gradient = (box.decoration! as BoxDecoration).gradient! as LinearGradient;
      expect(gradient.begin, isA<AlignmentDirectional>());
    });

    testWidgets('WsTag clears a stuck hover when its remove button goes away', (t) async {
      final gesture = await t.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);
      Widget build({required bool removable}) => _host(Center(child: WsTag(label: 'Navy', onSelected: (_) {}, onRemove: removable ? () {} : null)));
      await t.pumpWidget(build(removable: true));
      await gesture.moveTo(t.getCenter(find.byIcon(Icons.close_rounded)));
      await t.pumpAndSettle();
      await t.pumpWidget(build(removable: false));
      await gesture.moveTo(Offset.zero);
      await t.pumpAndSettle();
      await t.pumpWidget(build(removable: true));
      await t.pumpAndSettle();
      final chip = t.widget<AnimatedContainer>(find.descendant(of: find.byType(WsTag), matching: find.byType(AnimatedContainer)).first);
      final colors = wsButtonColors(t.element(find.byType(WsTag)), WsButtonKind.secondary);
      expect((chip.decoration! as BoxDecoration).color, colors.fill);
    });
  });
}

