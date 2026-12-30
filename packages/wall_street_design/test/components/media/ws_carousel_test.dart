import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wall_street_design/wall_street_design.dart';

import '../../helpers/ws_golden.dart';
import '../../helpers/ws_test_app.dart';

Widget _page(BuildContext context, int i) => ColoredBox(color: Colors.primaries[i], child: Center(child: Text('Page $i')));

Widget _host(
  WsCarousel carousel, {
  Brightness brightness = Brightness.light,
  bool reduceMotion = false,
  TextDirection textDirection = TextDirection.ltr,
}) =>
    wsTestApp(SizedBox(width: 400, height: 300, child: carousel), brightness: brightness, reduceMotion: reduceMotion, textDirection: textDirection);

// With arrows off, the only gesture detectors inside the controls are the dots.
Finder _dot(int i) => find.descendant(of: find.byType(WsPageControls), matching: find.byType(GestureDetector)).at(i);

void main() {
  group('goldens', () {
    for (final entry in carouselGallery) {
      testWidgets(entry.name, (t) => wsGalleryGolden(t, entry));
    }
  });

  testWidgets('the next arrow advances one page and reports it', (t) async {
    final changes = <int>[];
    await t.pumpWidget(_host(WsCarousel(itemCount: 3, itemBuilder: _page, onPageChanged: changes.add)));
    expect(find.text('Page 0'), findsOneWidget);
    await t.tap(find.byIcon(Icons.chevron_right_rounded));
    await t.pumpAndSettle();
    expect(find.text('Page 0'), findsNothing);
    expect(find.text('Page 1'), findsOneWidget);
    expect(changes, [1]);
  });

  testWidgets('a later dot jumps there without reporting the pages in between', (t) async {
    final changes = <int>[];
    await t.pumpWidget(_host(WsCarousel(itemCount: 4, itemBuilder: _page, arrows: false, onPageChanged: changes.add)));
    await t.tap(_dot(3));
    await t.pumpAndSettle();
    expect(find.text('Page 3'), findsOneWidget);
    expect(changes, [3]);
  });

  testWidgets('swiping pages in reading order', (t) async {
    await t.pumpWidget(_host(const WsCarousel(itemCount: 3, itemBuilder: _page, counter: true)));
    await t.drag(find.byType(PageView), const Offset(-300, 0));
    await t.pumpAndSettle();
    expect(find.text('Page 1'), findsOneWidget);
    expect(find.text('2 / 3'), findsOneWidget);
  });

  testWidgets('RTL swipes toward the right for the next page', (t) async {
    await t.pumpWidget(_host(const WsCarousel(itemCount: 3, itemBuilder: _page), textDirection: TextDirection.rtl));
    await t.drag(find.byType(PageView), const Offset(300, 0));
    await t.pumpAndSettle();
    expect(find.text('Page 1'), findsOneWidget);
  });

  testWidgets('the counter follows the page', (t) async {
    await t.pumpWidget(_host(const WsCarousel(itemCount: 3, itemBuilder: _page, counter: true)));
    expect(find.text('1 / 3'), findsOneWidget);
    await t.tap(find.byIcon(Icons.chevron_right_rounded));
    await t.pumpAndSettle();
    expect(find.text('2 / 3'), findsOneWidget);
    await t.tap(find.byIcon(Icons.chevron_left_rounded));
    await t.pumpAndSettle();
    expect(find.text('1 / 3'), findsOneWidget);
  });

  testWidgets('the counter sits on the overlay scrim in dark', (t) async {
    await t.pumpWidget(_host(const WsCarousel(itemCount: 3, itemBuilder: _page, counter: true), brightness: Brightness.dark));
    final c = wsTestColors(Brightness.dark);
    final pill = t.widget<DecoratedBox>(find.ancestor(of: find.text('1 / 3'), matching: find.byType(DecoratedBox)).first);
    expect((pill.decoration as BoxDecoration).color, c.backgroundOverlay);
    // The scrim is always black, so the label stays the dark theme's light content color.
    expect(t.widget<Text>(find.text('1 / 3')).style?.color, WsColors.dark.contentPrimary);
  });

  testWidgets('reduced motion changes the page at once', (t) async {
    await t.pumpWidget(_host(const WsCarousel(itemCount: 3, itemBuilder: _page, counter: true), reduceMotion: true));
    await t.tap(find.byIcon(Icons.chevron_right_rounded));
    await t.pump();
    expect(find.text('Page 0'), findsNothing);
    expect(find.text('Page 1'), findsOneWidget);
    expect(find.text('2 / 3'), findsOneWidget);
  });

  testWidgets('initialPage is shown first and clamped', (t) async {
    await t.pumpWidget(_host(const WsCarousel(itemCount: 3, itemBuilder: _page, initialPage: 9, counter: true)));
    expect(find.text('Page 2'), findsOneWidget);
    expect(find.text('3 / 3'), findsOneWidget);
  });

  testWidgets('aspectRatio sizes the pager from the width', (t) async {
    await t.pumpWidget(wsTestApp(const SizedBox(width: 400, child: WsCarousel(itemCount: 3, itemBuilder: _page, controls: false, aspectRatio: 2))));
    expect(t.getSize(find.byType(PageView)), const Size(400, 200));
  });

  testWidgets('a single page shows no controls or counter', (t) async {
    await t.pumpWidget(_host(const WsCarousel(itemCount: 1, itemBuilder: _page, counter: true)));
    expect(find.text('Page 0'), findsOneWidget);
    expect(find.byType(WsPageControls), findsNothing);
    expect(find.text('1 / 1'), findsNothing);
  });

  testWidgets('no pages renders nothing', (t) async {
    await t.pumpWidget(_host(const WsCarousel(itemCount: 0, itemBuilder: _page)));
    expect(find.byType(PageView), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('the arrows keep a 44px tap target', (t) async {
    await t.pumpWidget(_host(const WsCarousel(itemCount: 3, itemBuilder: _page)));
    expectWsTapTarget(t, find.ancestor(of: find.byIcon(Icons.chevron_right_rounded), matching: find.byType(WsIconButton)));
  });

  testWidgets('arrow keys page in reading order when focused, and respect RTL', (t) async {
    final changes = <int>[];
    await t.pumpWidget(_host(WsCarousel(itemCount: 3, itemBuilder: _page, onPageChanged: changes.add)));
    // Focus the carousel's key handler so the arrows route to it.
    Focus.of(t.element(find.byType(PageView))).requestFocus();
    await t.pump();

    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.pumpAndSettle();
    expect(find.text('Page 1'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await t.pumpAndSettle();
    expect(find.text('Page 0'), findsOneWidget);
    expect(changes, [1, 0]);

    await t.pumpWidget(_host(const WsCarousel(itemCount: 3, itemBuilder: _page), textDirection: TextDirection.rtl));
    Focus.of(t.element(find.byType(PageView))).requestFocus();
    await t.pump();
    // In RTL the next page is toward the left, so the Left arrow advances.
    await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await t.pumpAndSettle();
    expect(find.text('Page 1'), findsOneWidget);
  });

  testWidgets('semantics: the label names the carousel; the counter speaks only without dots', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(_host(const WsCarousel(itemCount: 3, itemBuilder: _page, counter: true, semanticLabel: 'Product photos')));
    expect(find.bySemanticsLabel('Product photos'), findsOneWidget);
    expect(find.bySemanticsLabel('Page 1 of 3'), findsNothing);
    await t.pumpWidget(_host(const WsCarousel(itemCount: 3, itemBuilder: _page, counter: true, controls: false)));
    expect(find.bySemanticsLabel('Page 1 of 3'), findsOneWidget);
    handle.dispose();
  });
}
