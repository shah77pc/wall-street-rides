import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wall_street_design/wall_street_design.dart';

import '../../helpers/ws_test_app.dart';

void main() {
  for (final withHeader in [true, false]) {
    testWidgets('phone sheet handle is one labeled, adjustable 48px target (${withHeader ? 'WsSheetHeader' : 'default header'})', (t) async {
      wsSetViewSize(t, const Size(390, 844));
      final handle = t.ensureSemantics();
      await t.pumpWidget(wsTestApp(
        WsBottomSheet(
          header: withHeader ? const WsSheetHeader(title: 'Order #WS-10482', description: 'Arriving Thursday') : null,
          builder: (context, scroll) => ListView(controller: scroll, children: [for (var i = 0; i < 20; i++) Text('Checkpoint $i')]),
        ),
        padding: EdgeInsets.zero,
      ));
      await t.pumpAndSettle();
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(t, meetsGuideline(iOSTapTargetGuideline));
      await expectLater(t, meetsGuideline(androidTapTargetGuideline));
      final node = t.getSemantics(find.bySemanticsLabel('Sheet handle'));
      final data = node.getSemanticsData();
      expect(data.hasAction(SemanticsAction.tap), isTrue);
      expect(data.hasAction(SemanticsAction.increase), isTrue);
      expect(data.hasAction(SemanticsAction.decrease), isTrue);
      expect(data.hasAction(SemanticsAction.scrollUp) || data.hasAction(SemanticsAction.scrollDown), isFalse, reason: 'scrolling stays on the content node');
      expect(data.value, 'Half height');
      expect(node.rect.height, greaterThanOrEqualTo(48));
      handle.dispose();
    });

    testWidgets('a button at the very top of the content gets the tap, not the handle (${withHeader ? 'WsSheetHeader' : 'default header'})', (t) async {
      wsSetViewSize(t, const Size(390, 844));
      final ctrl = DraggableScrollableController();
      addTearDown(ctrl.dispose);
      var tapped = 0;
      await t.pumpWidget(wsTestApp(
        WsBottomSheet(
          controller: ctrl,
          header: withHeader ? const WsSheetHeader(title: 'Order #WS-10482') : null,
          builder: (context, scroll) => ListView(controller: scroll, padding: EdgeInsets.zero, children: [
            Center(child: WsButton(label: 'Deliver to Home', size: WsButtonSize.small, onPressed: () => tapped++)),
            for (var i = 0; i < 20; i++) Text('Checkpoint $i'),
          ]),
        ),
        padding: EdgeInsets.zero,
      ));
      await t.pumpAndSettle();
      final size = ctrl.size;
      final button = t.getRect(find.byType(WsButton));
      final grabber = t.getRect(find.bySemanticsLabel('Sheet handle'));
      expect(grabber.bottom, lessThanOrEqualTo(button.top), reason: 'the handle target ends above the content');
      await t.tapAt(Offset(button.center.dx, button.top + 2));
      await t.pumpAndSettle();
      expect(tapped, 1);
      expect(ctrl.size, size, reason: 'the sheet did not cycle');
    });
  }
}
