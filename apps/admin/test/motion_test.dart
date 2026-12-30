import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ride_admin/ui.dart';
import 'package:wall_street_design/wall_street_design.dart';

Widget fixture(Widget child, {bool reduce = false}) => MaterialApp(
  theme: rideThemeData(Brightness.dark),
  builder: (context, body) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
    child: body!,
  ),
  home: Scaffold(body: Center(child: child)),
);

void main() {
  testWidgets('actual KPI begins at zero and rolls to live value', (
    tester,
  ) async {
    await tester.pumpWidget(
      fixture(
        const WsAdminAnimatedValue(
          'USD 124.50',
          style: TextStyle(fontSize: 30),
        ),
      ),
    );
    final ticker = find.byType(WsNumberTicker);
    expect(tester.widget<WsNumberTicker>(ticker).text, 'USD 0.00');
    expect(tester.widget<WsNumberTicker>(ticker).semanticsLabel, 'USD 124.50');
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.widget<WsNumberTicker>(ticker).text, 'USD 124.50');
    expect(tester.binding.hasScheduledFrame, true);
    await tester.pumpAndSettle();
    await tester.pumpWidget(
      fixture(
        const WsAdminAnimatedValue(
          'USD 129.50',
          style: TextStyle(fontSize: 30),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.widget<WsNumberTicker>(ticker).text, 'USD 129.50');
    expect(tester.binding.hasScheduledFrame, true);
    await tester.pumpAndSettle();
  });
  testWidgets(
    'reduced motion shows the final KPI immediately and remains accessible',
    (tester) async {
      await tester.pumpWidget(
        fixture(const WsAdminAnimatedValue('42'), reduce: true),
      );
      final ticker = tester.widget<WsNumberTicker>(find.byType(WsNumberTicker));
      expect(ticker.text, '42');
      expect(ticker.semanticsLabel, '42');
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        fixture(const WsAdminAnimatedValue('43'), reduce: true),
      );
      expect(
        tester.widget<WsNumberTicker>(find.byType(WsNumberTicker)).text,
        '43',
      );
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, false);
    },
  );
  testWidgets(
    'phone record cards expose actions and bounded pagination without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(() => tester.view.resetPhysicalSize());
      addTearDown(() => tester.view.resetDevicePixelRatio());
      bool tapped = false;
      final rows = List.generate(
        23,
        (i) => <String, dynamic>{
          'id': 'id$i',
          'name': 'Store $i',
          'status': 'placed',
        },
      );
      await tester.pumpWidget(
        fixture(
          SizedBox(
            width: 340,
            child: SingleChildScrollView(
              child: RecordTable(
                rows: rows,
                columns: [
                  TableColumn('Store', (r) => cellText(r['name'])),
                  TableColumn(
                    'Status',
                    (r) => StatusBadge(r['status'] as String),
                  ),
                ],
                actions: (r) => WsButton(
                  label: 'Accept ${r['name']}',
                  size: WsButtonSize.small,
                  onPressed: () => tapped = true,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('20 of 23 loaded records'), findsOneWidget);
      await tester.ensureVisible(find.text('Accept Store 0'));
      await tester.tap(find.text('Accept Store 0'));
      await tester.pumpAndSettle();
      expect(tapped, true);
      await tester.ensureVisible(find.text('Show more records'));
      await tester.tap(find.text('Show more records'));
      await tester.pumpAndSettle();
      expect(find.text('23 of 23 loaded records'), findsOneWidget);
      expect(find.text('Store 22'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'KPI card is a genuine keyboard/tap accessible navigation action',
    (tester) async {
      bool opened = false;
      await tester.pumpWidget(
        fixture(
          SizedBox(
            width: 300,
            child: MetricTile(
              label: 'Fleet vehicles',
              data: '4',
              icon: Icons.directions_car_outlined,
              onPressed: () => opened = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Open details'), findsOneWidget);
      await tester.tap(find.text('Open details'));
      await tester.pumpAndSettle();
      expect(opened, true);
    },
  );
}
