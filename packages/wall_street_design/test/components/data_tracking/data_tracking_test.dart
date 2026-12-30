import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wall_street_design/src/components/data_tracking/data_tracking_gallery.dart';
import 'package:wall_street_design/wall_street_design.dart';

import '../../helpers/ws_golden.dart';
import '../../helpers/ws_test_app.dart';

Widget _host(Widget child, {TextDirection textDirection = TextDirection.ltr}) => wsTestApp(child, textDirection: textDirection);

void main() {
  group('goldens', () {
    for (final entry in dataTrackingGallery) {
      testWidgets(entry.name, (t) => wsGalleryGolden(t, entry));
    }
  });

  testWidgets('WsDataTable sorts from sortable headers and selects rows', (t) async {
    int? sorted;
    final picked = <int>{};
    await t.pumpWidget(_host(StatefulBuilder(builder: (c, set) => WsDataTable(
          onSort: (i) => sorted = i,
          selected: picked,
          onSelect: (r, v) => set(() => v ? picked.add(r) : picked.remove(r)),
          columns: const [WsColumn('Order', sortable: true), WsColumn('Total', numeric: true)],
          rows: const [['#1', r'$10'], ['#2', r'$20']],
        ))));
    await t.tap(find.text('Order'));
    expect(sorted, 0);
    await t.tap(find.text('Total'));
    expect(sorted, 0, reason: 'Total is not sortable');
    await t.tap(find.byType(WsCheck).at(1));
    await t.pump();
    expect(picked, {0});
    await t.tap(find.byType(WsCheck).first);
    await t.pump();
    expect(picked, {0, 1}, reason: 'header check selects all');
  });

  testWidgets('WsChart gives screen readers a one-line summary', (t) async {
    await t.pumpWidget(_host(const SizedBox(width: 400, child: WsChart(points: [WsChartPoint('Mon', 2), WsChartPoint('Tue', 5)], semanticSummary: 'Orders rising from 2 to 5'))));
    expect(find.bySemanticsLabel('Orders rising from 2 to 5'), findsOneWidget);
  });

  testWidgets('WsEtaPill announces delay states', (t) async {
    await t.pumpWidget(_host(const WsEtaPill(eta: 'Thu 8 pm', tone: WsEtaTone.overdue)));
    expect(find.bySemanticsLabel('Late, was due Thu 8 pm'), findsOneWidget);
    expect(find.text('Late'), findsOneWidget);
  });

  testWidgets('WsEtaPill reads an overdue word as one label, "Late scan"', (t) async {
    await t.pumpWidget(_host(const WsEtaPill(eta: 'scan', tone: WsEtaTone.overdue)));
    expect(find.bySemanticsLabel('Late scan'), findsOneWidget);
    expect(find.text('Late scan'), findsOneWidget);
    expect(find.text('Late'), findsNothing, reason: 'not split into a caption and a value');
    final colors = Theme.of(t.element(find.text('Late scan'))).extension<WsThemeExt>()!.colors;
    expect(t.widget<Text>(find.text('Late scan')).style!.color, colors.negative);
  });

  testWidgets('WsTrackingCard drops the overdue chip when the status already says it', (t) async {
    await t.pumpWidget(_host(Align(
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: 358,
        child: WsTrackingCard(
          status: 'Waiting for carrier update',
          headline: 'Arriving tomorrow',
          eta: 'scan',
          tone: WsEtaTone.overdue,
          stage: 3,
          carrier: 'UPS Ground',
          trackingNumber: '1Z999AA10123456784',
          onMessageSupport: () {},
        ),
      ),
    )));
    expect(t.takeException(), isNull);
    expect(find.byType(WsEstimatedChip), findsNothing);
    expect(find.text('Waiting for carrier update'), findsOneWidget, reason: 'said once, by the status line');
  });

  testWidgets('WsTrackingCard groups the tracking number and copies it', (t) async {
    var copied = false;
    String? clipboard;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') clipboard = (call.arguments as Map)['text'] as String?;
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await t.pumpWidget(_host(WsTrackingCard(status: 's', headline: 'Arriving Thursday', eta: 'Thu', stage: 2, carrier: 'USPS', trackingNumber: '9400 1112 0202 6834', onCopy: () => copied = true)));
    expect(find.text('9400 1112 0202 6834'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Copy tracking number'));
    await t.pump();
    expect(clipboard, '9400111202026834', reason: 'copies the bare number');
    expect(copied, isTrue, reason: 'confirms once the clipboard holds it');
  });

  testWidgets('WsVehicleMarker pulses only when on time', (t) async {
    await t.pumpWidget(_host(const WsVehicleMarker()));
    expect(t.hasRunningAnimations, isTrue);
    await t.pumpWidget(_host(const WsVehicleMarker(state: WsVehicleState.overdue)));
    // Settling would time out if the pulse kept running.
    await t.pumpAndSettle();
    expect(find.bySemanticsLabel('Your parcel, waiting for carrier update'), findsOneWidget);
  });

  testWidgets('WsVehicleMarker faces its heading and never draws the truck upside down', (t) async {
    Matrix4 truck(double heading) => t.renderObject<RenderBox>(find.byIcon(Icons.local_shipping_rounded)).getTransformTo(t.renderObject(find.byType(WsVehicleMarker)));
    await t.pumpWidget(_host(const WsVehicleMarker(state: WsVehicleState.overdue, heading: 0)));
    final east = truck(0);
    expect(east.entry(0, 0), greaterThan(0.99), reason: 'east: glyph as drawn');
    expect(east.entry(1, 1), greaterThan(0.99));
    await t.pumpWidget(_host(const WsVehicleMarker(state: WsVehicleState.overdue, heading: math.pi)));
    final west = truck(math.pi);
    expect(west.entry(0, 0), lessThan(-0.99), reason: 'west: mirrored so the cab leads');
    expect(west.entry(1, 1), greaterThan(0.99), reason: 'west: wheels stay down');
    await t.pumpWidget(_host(const WsVehicleMarker(state: WsVehicleState.overdue, heading: math.pi * 3 / 4)));
    expect(truck(math.pi * 3 / 4).entry(1, 1), greaterThan(0), reason: 'south-west: still upright');
  });

  testWidgets('WsTrackingCard fits 358px: overdue actions wrap to an end-aligned line', (t) async {
    await loadWsFonts();
    for (final share in [false, true]) {
      await t.pumpWidget(_host(Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 358,
          child: WsTrackingCard(
            status: 'No scan since Phoenix, AZ yesterday 6:55 pm',
            headline: 'Running late',
            eta: 'Thu 8 pm',
            tone: WsEtaTone.overdue,
            stage: 3,
            carrier: 'UPS Ground',
            trackingNumber: '1Z999AA10123456784',
            onMessageSupport: () {},
            onShare: share ? () {} : null,
          ),
        ),
      )));
      expect(t.takeException(), isNull, reason: 'no overflow, share: $share');
      final card = t.getRect(find.byType(WsTrackingCard));
      final chip = t.getRect(find.byType(WsEstimatedChip));
      final support = t.getRect(find.text('Message support'));
      expect(chip.left, card.left, reason: 'chip stays at the start');
      expect(support.top, greaterThan(chip.bottom), reason: 'actions moved to their own line');
      expect(card.right - support.right, lessThan(WsSpace.s400 + 1), reason: 'actions end-aligned');
    }
  });

  testWidgets('WsMessageBubble offers retry when sending failed', (t) async {
    var retried = false;
    await t.pumpWidget(_host(WsMessageBubble(from: WsSender.customer, text: 'Hi', receipt: WsReceipt.failed, onRetry: () => retried = true)));
    await t.tap(find.text('Retry'));
    expect(retried, isTrue);
  });

  testWidgets('WsDataTable names its checks and announces sort state', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(_host(WsDataTable(
      sortColumn: 0,
      ascending: false,
      onSort: (_) {},
      onSelect: (_, _) {},
      columns: const [WsColumn('Order', sortable: true), WsColumn('Total', numeric: true)],
      rows: const [['#WS-10482', r'$184.97']],
    )));
    expect(find.bySemanticsLabel('Select all rows'), findsOneWidget);
    expect(t.getSemantics(find.bySemanticsLabel('Select row 1')), isSemantics(hasCheckedState: true, isChecked: false));
    expect(t.getSemantics(find.bySemanticsLabel('Order, sorted descending')), isSemantics(isButton: true, hasTapAction: true));
    handle.dispose();
  });

  testWidgets('WsTable and WsDataTable mark column headers as headers for screen readers', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(_host(const WsTable(columns: [WsColumn('Order'), WsColumn('Total', numeric: true)], rows: [['#1', r'$10']])));
    expect(t.getSemantics(find.text('Order')), isSemantics(isHeader: true), reason: 'plain table header');
    // Static (non-sortable) data-table header.
    await t.pumpWidget(_host(const WsDataTable(columns: [WsColumn('Order'), WsColumn('Total', numeric: true)], rows: [['#1', r'$10']])));
    expect(t.getSemantics(find.text('Order')), isSemantics(isHeader: true), reason: 'static data-table header');
    // Sortable data-table header: the header node wraps the pressable button.
    await t.pumpWidget(_host(WsDataTable(onSort: (_) {}, columns: const [WsColumn('Order', sortable: true)], rows: const [['#1']])));
    expect(t.getSemantics(find.bySemanticsLabel('Order, sortable')), isSemantics(isHeader: true, isButton: true), reason: 'sortable data-table header');
    handle.dispose();
  });

  testWidgets('WsChart takes keyboard focus with a visible ring', (t) async {
    await t.pumpWidget(_host(const SizedBox(width: 400, child: WsChart(points: [WsChartPoint('Mon', 2), WsChartPoint('Tue', 5)], semanticSummary: 'Orders rising from 2 to 5'))));
    Iterable<BoxDecoration> rings() => t
        .widgetList<DecoratedBox>(find.descendant(of: find.byType(WsChart), matching: find.byType(DecoratedBox)))
        .map((d) => d.decoration)
        .whereType<BoxDecoration>()
        .where((d) => d.border != null);
    expect(rings(), isEmpty);
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.pump();
    expect(rings(), hasLength(1));
  });

  testWidgets('WsEtaPill is one slim monochrome line; only overdue takes color', (t) async {
    final colors = wsTestColors();
    await t.pumpWidget(_host(const Align(
      alignment: Alignment.topLeft,
      child: WsMorphScope(color: Color(0xFFE2557A), child: WsEtaPill(eta: 'Thu 8 pm')),
    )));
    // The time is a WsNumberTicker (digits roll one by one), so read its style, not a Text.
    Color? timeColor() => t.widget<WsNumberTicker>(find.byType(WsNumberTicker)).style!.color;
    expect(t.getSize(find.byType(WsEtaPill)).height, 28);
    expect(timeColor(), colors.contentPrimary, reason: 'no product color in a scope');
    expect(t.widget<Text>(find.text('Arrives')).style!.color, colors.contentSecondary);
    expect(find.bySemanticsLabel('Arrives Thu 8 pm'), findsOneWidget);
    await t.pumpWidget(_host(const Align(alignment: Alignment.topLeft, child: WsEtaPill(eta: 'Thu 8 pm', tone: WsEtaTone.overdue, compact: true))));
    expect(t.getSize(find.byType(WsEtaPill)).height, 24);
    expect(t.widget<Text>(find.text('Late')).style!.color, colors.negative);
    expect(timeColor(), colors.contentPrimary);
    await t.pumpWidget(_host(const Align(alignment: Alignment.topLeft, child: WsEtaPill(eta: '12 min', label: 'Arriving in', inverse: true))));
    expect(timeColor(), colors.contentInverse);
  });

  testWidgets('WsCheckpointTimeline reads each scan as one line', (t) async {
    await t.pumpWidget(_host(const WsCheckpointTimeline(checkpoints: [
      WsCheckpoint(title: 'Arrived at UPS hub', place: 'Phoenix, AZ', time: 'Yesterday 6:55 pm', state: WsCheckpointState.overdue),
      WsCheckpoint(title: 'Shipped', place: 'Commerce, CA', time: 'Mon 8:02 am'),
    ])));
    expect(find.bySemanticsLabel('Arrived at UPS hub, Phoenix, AZ, Yesterday 6:55 pm, waiting for carrier update'), findsOneWidget);
    expect(find.bySemanticsLabel('Shipped, Commerce, CA, Mon 8:02 am'), findsOneWidget);
    expect(find.text('Waiting for carrier update'), findsOneWidget);
  });

  testWidgets('WsOrderAttachment opens the order and WsTypingIndicator speaks', (t) async {
    var opened = 0;
    await t.pumpWidget(_host(Column(children: [
      WsOrderAttachment(orderNumber: '#WS-10482', title: 'Trail runner 2', status: 'In transit', designColor: const Color(0xFF2F5D50), onPressed: () => opened++),
      const WsTypingIndicator(name: 'Maya'),
    ])));
    await t.tap(find.bySemanticsLabel('Order #WS-10482, Trail runner 2, In transit'));
    expect(opened, 1);
    expect(find.bySemanticsLabel('Maya is typing'), findsOneWidget);
  });

  group('conventions', () {
    testWidgets('WsTrackingCard without a tracking number disables copy for tap and keyboard', (t) async {
      final handle = t.ensureSemantics();
      var copied = 0;
      await t.pumpWidget(_host(SingleChildScrollView(
        child: WsTrackingCard(status: 's', headline: 'Arriving Thursday', eta: 'Thu', stage: 2, carrier: 'USPS', trackingNumber: '  ', onCopy: () => copied++),
      )));
      expect(t.getSemantics(find.bySemanticsLabel('Copy tracking number')), isSemantics(isButton: true, hasEnabledState: true, isEnabled: false, hasFocusAction: false));
      await t.tap(find.byIcon(Icons.content_copy_rounded), warnIfMissed: false);
      final copy = find.byType(WsIconButton);
      for (var i = 0; i < 4; i++) {
        await t.sendKeyEvent(LogicalKeyboardKey.tab);
        await t.pump();
        final focused = FocusManager.instance.primaryFocus?.context;
        if (focused != null) expect(find.descendant(of: copy, matching: find.byWidget(focused.widget)), findsNothing, reason: 'Tab never reaches copy');
      }
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pump();
      expect(copied, 0);
      handle.dispose();
    });

    testWidgets('WsTable aligns numeric cells to the end edge and mirrors columns in RTL', (t) async {
      await t.pumpWidget(_host(const WsTable(columns: [WsColumn('Order'), WsColumn('Total', numeric: true)], rows: [['#1', r'$10']]), textDirection: TextDirection.rtl));
      final table = t.getRect(find.byType(WsTable));
      expect(t.getCenter(find.text(r'$10')).dx, lessThan(t.getCenter(find.text('#1')).dx));
      expect(t.getRect(find.text(r'$10')).left, table.left + WsSpace.s200 * 2);
      expect(t.getRect(find.text('#1')).right, table.right - WsSpace.s200 * 2);
    });

    testWidgets('WsDataTable aligns numeric cells to the end edge in RTL', (t) async {
      await t.pumpWidget(_host(const WsDataTable(columns: [WsColumn('Order'), WsColumn('Total', numeric: true)], rows: [['#1', r'$10']]), textDirection: TextDirection.rtl));
      final table = t.getRect(find.byType(WsDataTable));
      expect(t.getRect(find.text(r'$10')).left, table.left + WsSpace.s200 * 2);
    });

    testWidgets('WsTrackingCard keeps the chip at the start and actions at the end in RTL', (t) async {
      await t.pumpWidget(_host(
        Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 600,
            child: WsTrackingCard(status: 's', headline: 'Arriving Thursday', eta: 'Thu 8 pm', stage: 2, carrier: 'USPS', trackingNumber: '9400111202026834', onMessageSupport: () {}),
          ),
        ),
        textDirection: TextDirection.rtl,
      ));
      expect(t.takeException(), isNull);
      final card = t.getRect(find.byType(WsTrackingCard));
      expect(t.getRect(find.byType(WsEstimatedChip)).right, card.right, reason: 'chip at the start (right)');
      expect(t.getRect(find.text('Message support')).left - card.left, lessThan(WsSpace.s400 + 1), reason: 'actions at the end (left)');
    });

    testWidgets('WsTable and WsDataTable render rows shorter than the columns with empty cells', (t) async {
      final handle = t.ensureSemantics();
      const columns = [WsColumn('Order'), WsColumn('Status'), WsColumn('Total', numeric: true)];
      await t.pumpWidget(_host(const WsTable(columns: columns, rows: [['#1']])));
      expect(t.takeException(), isNull);
      expect(find.text('#1'), findsOneWidget);
      // The table's own label comes first; its cell text follows in the same node.
      expect(find.bySemanticsLabel(RegExp(r'^Table, 1 row\b')), findsOneWidget);
      await t.pumpWidget(_host(const WsDataTable(columns: columns, rows: [['#1'], []])));
      expect(t.takeException(), isNull);
      expect(find.text('#1'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'^Data table, 2 rows\b')), findsOneWidget);
      handle.dispose();
    });

    testWidgets('WsDataTable ignores out-of-range selected indexes for the header check', (t) async {
      bool? header() => t.widget<WsCheck>(find.byType(WsCheck).first).value;

      for (final (selected, expected) in [({5}, false), ({0, 7}, null), ({0, 1, -1, 9}, true)]) {
        await t.pumpWidget(_host(WsDataTable(
          selected: selected,
          onSelect: (_, _) {},
          columns: const [WsColumn('Order')],
          rows: const [['#1'], ['#2']],
        )));
        expect(header(), expected, reason: 'selected: $selected');
      }
    });

    testWidgets('WsDataTable says one row in the singular and announces loading', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(_host(const WsDataTable(columns: [WsColumn('Order')], rows: [['#1']])));
      expect(find.bySemanticsLabel(RegExp(r'^Data table, 1 row\b')), findsOneWidget);
      await t.pumpWidget(_host(const WsDataTable(loading: true, columns: [WsColumn('Order')], rows: [['#1']])));
      expect(find.bySemanticsLabel(RegExp(r'^Data table, loading\b')), findsOneWidget);
      handle.dispose();
    });

    testWidgets('WsChart plots NaN and negative values as zero and never formats a non-finite value', (t) async {
      final formatted = <double>[];
      await t.pumpWidget(_host(SizedBox(
        width: 400,
        child: WsChart(
          points: const [WsChartPoint('Mon', double.nan), WsChartPoint('Tue', -3), WsChartPoint('Wed', double.infinity), WsChartPoint('Thu', 5)],
          semanticSummary: 'Orders',
          format: (v) {
            formatted.add(v);
            return '$v';
          },
        ),
      )));
      expect(t.takeException(), isNull);
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      for (var i = 0; i < 4; i++) {
        await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await t.pump();
        expect(t.takeException(), isNull, reason: 'hover on point $i');
      }
      expect(formatted, isNotEmpty);
      expect(formatted.every((v) => v.isFinite), isTrue, reason: 'axis and tooltip only format finite values');
    });

    testWidgets('WsChart with no points ignores arrow keys', (t) async {
      await t.pumpWidget(_host(const SizedBox(width: 400, child: WsChart(points: [], semanticSummary: 'No orders yet'))));
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await t.pump();
      expect(t.takeException(), isNull);
    });

    testWidgets('WsVehicleMarker faces east for a NaN or infinite heading', (t) async {
      for (final heading in [double.nan, double.infinity]) {
        await t.pumpWidget(_host(WsVehicleMarker(state: WsVehicleState.overdue, heading: heading)));
        final m = t.renderObject<RenderBox>(find.byIcon(Icons.local_shipping_rounded)).getTransformTo(t.renderObject(find.byType(WsVehicleMarker)));
        expect(m.entry(0, 0), greaterThan(0.99), reason: 'heading $heading');
        expect(m.entry(1, 1), greaterThan(0.99), reason: 'heading $heading');
      }
    });

    testWidgets('blank pin, typing and checkpoint labels read as absent', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(_host(const Column(children: [
        WsDestinationPin(label: '  '),
        WsWarehousePin(label: ''),
        WsTypingIndicator(name: ' '),
        WsCheckpointTimeline(checkpoints: [WsCheckpoint(title: 'Shipped', place: '', time: '  ')]),
      ])));
      expect(find.bySemanticsLabel('Delivery address'), findsOneWidget);
      expect(find.descendant(of: find.byType(WsDestinationPin), matching: find.byType(Text)), findsNothing, reason: 'no callout');
      expect(find.bySemanticsLabel('Warehouse'), findsOneWidget);
      expect(find.bySemanticsLabel('Support is typing'), findsOneWidget);
      expect(find.bySemanticsLabel('Shipped'), findsOneWidget);
      expect(find.textContaining('·'), findsNothing);
      handle.dispose();
    });

    testWidgets('WsEtaPill and WsEstimatedChip grow with large text instead of clipping', (t) async {
      await t.pumpWidget(_host(Builder(
        builder: (c) => MediaQuery(
          data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(2)),
          child: const Align(alignment: Alignment.topLeft, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [WsEtaPill(eta: 'Thu 8 pm'), WsEstimatedChip()])),
        ),
      )));
      expect(t.getSize(find.byType(WsEtaPill)).height, greaterThan(28));
      expect(t.getSize(find.byType(WsEstimatedChip)).height, greaterThan(24));
    });

    testWidgets('WsDataTable disables the header check while loading or empty', (t) async {
      for (final (loading, rows) in [(true, const [['#1']]), (false, const <List<Object>>[])]) {
        var calls = 0;
        await t.pumpWidget(_host(WsDataTable(loading: loading, onSelect: (_, _) => calls++, columns: const [WsColumn('Order')], rows: rows)));
        expect(t.widget<WsCheck>(find.byType(WsCheck).first).onChanged, isNull, reason: 'loading: $loading, rows: ${rows.length}');
        expect(calls, 0);
      }
    });

    testWidgets('WsMessageBubble reads its time once even with an unused onRetry', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(_host(WsMessageBubble(from: WsSender.customer, text: 'Hi', time: '2:12 pm', receipt: WsReceipt.sent, onRetry: () {})));
      expect(find.bySemanticsLabel('You, Hi, 2:12 pm, sent'), findsOneWidget);
      expect(find.bySemanticsLabel('2:12 pm'), findsNothing, reason: 'the meta row stays out of the tree');
      handle.dispose();
    });

    testWidgets('WsOrderAttachment drops blank fields from its label', (t) async {
      await t.pumpWidget(_host(WsOrderAttachment(orderNumber: '#WS-1', title: ' ', status: 'In transit', designColor: const Color(0xFF2F5D50), onPressed: () {})));
      expect(find.bySemanticsLabel('Order #WS-1, In transit'), findsOneWidget);
    });

    testWidgets('WsChart forgets its keyboard point when it turns into a sparkline', (t) async {
      final handle = t.ensureSemantics();
      Widget chart(WsChartKind kind) => _host(SizedBox(width: 400, child: WsChart(kind: kind, points: const [WsChartPoint('Mon', 2), WsChartPoint('Tue', 5)], semanticSummary: 'Orders')));
      await t.pumpWidget(chart(WsChartKind.line));
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await t.pump();
      expect(t.getSemantics(find.bySemanticsLabel('Orders')).value, 'Mon, 2');
      await t.pumpWidget(chart(WsChartKind.sparkline));
      expect(t.getSemantics(find.bySemanticsLabel('Orders')).value, isEmpty);
      handle.dispose();
    });

    testWidgets('WsTrackingCard does not confirm a copy the clipboard refused', (t) async {
      var copied = false;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') throw PlatformException(code: 'denied');
        return null;
      });
      addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await t.pumpWidget(_host(WsTrackingCard(status: 's', headline: 'h', eta: 'Thu', stage: 2, carrier: 'USPS', trackingNumber: '9400', onCopy: () => copied = true)));
      await t.tap(find.bySemanticsLabel('Copy tracking number'));
      await t.pump();
      expect(t.takeException(), isNull);
      expect(copied, isFalse);
    });
  });
}
