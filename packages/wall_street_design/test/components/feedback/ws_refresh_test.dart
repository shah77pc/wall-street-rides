import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wall_street_design/src/components/feedback/ws_refresh.dart';
import 'package:wall_street_design/wall_street_design.dart';

import '../../helpers/ws_golden.dart';
import '../../helpers/ws_test_app.dart';

Widget _rows() => ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [for (var i = 0; i < 3; i++) SizedBox(height: 48, child: Text('Row $i'))],
    );

Widget _host(Widget child, {Brightness brightness = Brightness.light}) => wsTestApp(SizedBox(width: 320, height: 300, child: child), brightness: brightness);

void main() {
  group('goldens', () {
    for (final entry in refreshGallery) {
      testWidgets(entry.name, (t) => wsGalleryGolden(t, entry));
    }
  });

  testWidgets('pulling down awaits onRefresh until its future completes', (t) async {
    final load = Completer<void>();
    var started = false;
    var finished = false;
    await t.pumpWidget(_host(WsRefresh(
      onRefresh: () async {
        started = true;
        await load.future;
        finished = true;
      },
      child: _rows(),
    )));
    await t.fling(find.text('Row 0'), const Offset(0, 300), 1000);
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(started, isTrue);
    expect(finished, isFalse);
    expect(find.byType(RefreshProgressIndicator), findsOneWidget, reason: 'the spinner stays while loading');
    load.complete();
    await t.pumpAndSettle();
    expect(finished, isTrue);
    expect(find.byType(RefreshProgressIndicator), findsNothing);
  });

  testWidgets('uses the accent spinner on background-secondary in both themes', (t) async {
    for (final b in Brightness.values) {
      await t.pumpWidget(_host(WsRefresh(onRefresh: () async {}, child: _rows()), brightness: b));
      // Switching brightness swaps the theme instance, so let MaterialApp's theme tween settle
      // before reading the resolved colors.
      await t.pumpAndSettle();
      final indicator = t.widget<RefreshIndicator>(find.byType(RefreshIndicator));
      expect(indicator.color, wsTestColors(b).accent, reason: '$b');
      expect(indicator.backgroundColor, wsTestColors(b).backgroundSecondary, reason: '$b');
    }
  });

  testWidgets('passes displacement, edgeOffset and semanticLabel through', (t) async {
    await t.pumpWidget(_host(WsRefresh(onRefresh: () async {}, displacement: 64, edgeOffset: 56, semanticLabel: 'Refreshing orders', child: _rows())));
    final indicator = t.widget<RefreshIndicator>(find.byType(RefreshIndicator));
    expect((indicator.displacement, indicator.edgeOffset, indicator.semanticsLabel), (64.0, 56.0, 'Refreshing orders'));
  });
}
