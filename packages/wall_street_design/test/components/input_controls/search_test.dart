import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wall_street_design/wall_street_design.dart';

import '../../helpers/ws_golden.dart';
import '../../helpers/ws_test_app.dart';

// A 16px linen-toned stand-in for a product photo, decoded from memory so tests never hit the network.
final _photo = MemoryImage(base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAABAAAAAQCAIAAACQkWg2AAABHklEQVR4nIXQXU+CcBjG4eebtmq1arVatRohhAn5VooioYAQki9pZoNhmSWrVq1atfxEHfy3Z04Fz6+D331Dx0pdm4m2ER/69t/A+n0wf/rGd0//ulM/u8UPT3l35TdHer3JvXTE53YGiL4qCy2dn6mfWieAuqnGLkvRcO030zD0bdSNIldX2BA9aCSBdKOuyUy1EAnSj/U4YDdqWzqo5Kmpul8VYHQlakvcP8/uTer7Cx7GVqI2M7vG6c6Y7lWOYPIT1OX0tp7aGtW3FgdTP0GtJTfVxAbqrslC0IOoS8frirBGtGcwEPIg6jN+VY6teAbj6jQEadKNuhBdlrglR6MgRJNu1PnDxRy7AOGadKMWI/MwU7s67WgU0Vl67h9Cc+KUBntSbQAAAABJRU5ErkJggg==',
));

const _linenDress = Color(0xFFC8B79E);
const _campShirt = Color(0xFF2F5D50);

List<WsSearchSuggestion> _mixed() => [
      const WsSearchSuggestion(label: 'linen shirt', category: 'Men'),
      const WsSearchSuggestion(label: 'linen pants', category: 'Women'),
      WsSearchSuggestion(label: 'Linen wrap dress', detail: r'Women · $58', swatch: _linenDress, thumbnail: Image(image: _photo, fit: BoxFit.cover)),
      const WsSearchSuggestion(label: 'Linen camp shirt', detail: r'Men · $64', swatch: _campShirt),
    ];

Widget _host(Widget child) => wsTestApp(child);

// Decodes the test photo once so goldens show it on the first frame.
Future<void> _precachePhoto(WidgetTester t) async {
  await t.pumpWidget(_host(const SizedBox()));
  await t.runAsync(() => precacheImage(_photo, t.element(find.byType(SizedBox).last)));
}

void main() {
  group('goldens', () {
    testWidgets('pill field: empty, typing with clear, loading', (t) async {
      await wsGolden(
        t,
        'search_restyle_field',
        (context) => SizedBox(
          width: 360,
          child: Column(children: [
            const WsSearchField(),
            const SizedBox(height: 16),
            WsSearchField(controller: TextEditingController(text: 'linen')),
            const SizedBox(height: 16),
            WsSearchField(controller: TextEditingController(text: 'linen'), loading: true),
          ]),
        ),
        size: const Size(410, 260),
      );
    });

    testWidgets('search header with back, field, close and divider', (t) async {
      await wsGolden(
        t,
        'search_restyle_header',
        (context) => SizedBox(
          width: 390,
          child: Column(children: [
            WsSearchHeader(onBack: () {}, autofocus: false, controller: TextEditingController(text: 'linen'), divider: true),
            const SizedBox(height: 16),
            WsSearchHeader(onClose: () {}, autofocus: false, controller: TextEditingController(text: 'linen')),
          ]),
        ),
        size: const Size(440, 230),
      );
    });

    testWidgets('mixed suggestions: queries and products', (t) async {
      await _precachePhoto(t);
      await wsGolden(
        t,
        'search_restyle_suggestions',
        (context) => SizedBox(width: 390, child: WsSearchSuggestions(query: 'linen', highlighted: 2, items: _mixed(), onSelected: (_) {})),
        size: const Size(440, 400),
      );
    });

    testWidgets('recent searches with clear, and loading', (t) async {
      await wsGolden(
        t,
        'search_restyle_recent',
        (context) => SizedBox(
          width: 390,
          child: WsSearchSuggestions(
            loading: true,
            onClearRecent: () {},
            onSelected: (_) {},
            items: const [WsSearchSuggestion(label: 'linen shirt', recent: true), WsSearchSuggestion(label: 'noise cancelling headphones', recent: true)],
          ),
        ),
        size: const Size(440, 300),
      );
    });
  });

  testWidgets('product rows read name, category and price as one node', (t) async {
    final handle = t.ensureSemantics();
    var picked = '';
    await t.pumpWidget(_host(WsSearchSuggestions(query: 'linen', items: _mixed(), onSelected: (s) => picked = s.label)));
    expect(t.getSemantics(find.bySemanticsLabel(r'Linen wrap dress, Women, $58')), isSemantics(isButton: true, hasTapAction: true));
    expect(find.bySemanticsLabel(r'Linen camp shirt, Men, $64'), findsOneWidget);
    expect(find.bySemanticsLabel('linen shirt, Men'), findsOneWidget);
    await t.tap(find.bySemanticsLabel(r'Linen camp shirt, Men, $64'));
    expect(picked, 'Linen camp shirt');
    handle.dispose();
  });

  testWidgets('a product without a picture shows its swatch; rows share one leading column', (t) async {
    await t.pumpWidget(_host(WsSearchSuggestions(items: _mixed(), onSelected: (_) {})));
    final swatch = t.widgetList<ColoredBox>(find.byType(ColoredBox)).where((b) => b.color == _campShirt);
    expect(swatch, hasLength(1));
    final productText = t.getTopLeft(find.text('Linen camp shirt')).dx;
    final queryText = t.getTopLeft(find.text('linen pants')).dx;
    expect(productText, queryText);
  });

  testWidgets('the clear button empties the field and reports it', (t) async {
    final handle = t.ensureSemantics();
    final ctrl = TextEditingController(text: 'linen');
    addTearDown(ctrl.dispose);
    String? changed;
    await t.pumpWidget(_host(WsSearchField(controller: ctrl, onChanged: (v) => changed = v)));
    expect(t.getSize(find.byType(WsSearchField)).height, 48);
    await t.tap(find.bySemanticsLabel('Clear search'));
    await t.pump();
    expect(ctrl.text, isEmpty);
    expect(changed, '');
    expect(find.bySemanticsLabel('Clear search'), findsNothing);
    handle.dispose();
  });

  testWidgets('the search header offers back or close, never both, and focuses the field', (t) async {
    final handle = t.ensureSemantics();
    var closed = 0;
    var back = 0;
    final query = TextEditingController(text: 'linen');
    addTearDown(query.dispose);
    await t.pumpWidget(_host(WsSearchHeader(onBack: () => back++, onClose: () => closed++, controller: query)));
    await t.pump();
    expect(t.testTextInput.isVisible, isTrue, reason: 'the field takes focus when search opens');
    expect(find.bySemanticsLabel('Back'), findsOneWidget);
    expect(find.bySemanticsLabel('Close search'), findsNothing);
    expect(find.bySemanticsLabel('Clear search'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Back'));
    expect(back, 1);

    await t.pumpWidget(_host(WsSearchHeader(onClose: () => closed++)));
    await t.pump();
    expect(find.bySemanticsLabel('Back'), findsNothing);
    await t.tap(find.bySemanticsLabel('Close search'));
    expect(closed, 1);
    handle.dispose();
  });

  testWidgets('typing shows products and arrow keys pick one', (t) async {
    WsSearchSuggestion? picked;
    await t.pumpWidget(_host(WsSearchField(suggestions: _mixed(), onSuggestionSelected: (s) => picked = s)));
    await t.tap(find.byType(TextField));
    await t.enterText(find.byType(TextField), 'linen');
    await t.pumpAndSettle();
    expect(find.text(r'Women · $58'), findsOneWidget);
    // Nothing is highlighted until the first Down, so Enter on its own searches the text.
    for (var i = 0; i < 3; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    }
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pumpAndSettle();
    expect(picked?.label, 'Linen wrap dress');
  });

  testWidgets('suggestions that arrive after the debounce show without another keystroke', (t) async {
    var suggestions = <WsSearchSuggestion>[];
    var loading = false;
    late StateSetter rebuild;
    await t.pumpWidget(_host(StatefulBuilder(builder: (c, set) {
      rebuild = set;
      return WsSearchField(
        suggestions: suggestions,
        loading: loading,
        onChanged: (q) {
          set(() => loading = true);
          // The caller's debounced fetch: results land 300 ms after the last keystroke.
          Future<void>.delayed(const Duration(milliseconds: 300), () => rebuild(() {
                loading = false;
                suggestions = _mixed();
              }));
        },
      );
    })));
    await t.tap(find.byType(TextField));
    await t.enterText(find.byType(TextField), 'linen');
    await t.pump();
    expect(find.text('Searching'), findsOneWidget);
    expect(find.text('Linen camp shirt'), findsNothing);
    await t.pump(const Duration(milliseconds: 300));
    await t.pump();
    expect(find.text('Searching'), findsNothing);
    expect(find.text('Linen camp shirt'), findsOneWidget);
    expect(find.text(r'Women · $58'), findsOneWidget);
  });

  testWidgets('Escape and a tap outside close the panel; Enter without a highlight searches', (t) async {
    String? searched;
    await t.pumpWidget(_host(Column(children: [
      WsSearchField(suggestions: _mixed(), onSubmitted: (q) => searched = q),
      const SizedBox(height: 400),
      const Text('Elsewhere'),
    ])));
    await t.tap(find.byType(TextField));
    await t.enterText(find.byType(TextField), 'linen');
    await t.pump();
    expect(find.text('Linen camp shirt'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pump();
    expect(find.text('Linen camp shirt'), findsNothing);
    // Typing again reopens it.
    await t.enterText(find.byType(TextField), 'linen ');
    await t.pump();
    expect(find.text('Linen camp shirt'), findsOneWidget);
    await t.tapAt(t.getCenter(find.text('Elsewhere')));
    await t.pump();
    expect(find.text('Linen camp shirt'), findsNothing);
    await t.tap(find.byType(TextField));
    await t.pump();
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pump();
    expect(searched, 'linen ');
  });

  testWidgets('the panel follows the field width and keeps the highlighted row in view', (t) async {
    final many = [for (var i = 0; i < 20; i++) WsSearchSuggestion(label: 'linen item $i', category: i.isEven ? 'Women' : 'Men')];
    await t.pumpWidget(_host(Align(alignment: Alignment.topLeft, child: SizedBox(width: 320, child: WsSearchField(suggestions: many)))));
    await t.tap(find.byType(TextField));
    await t.enterText(find.byType(TextField), 'linen');
    await t.pump();
    expect(t.getSize(find.byType(WsSearchSuggestions)).width, 320);
    for (var i = 0; i < 15; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await t.pump();
    }
    await t.pumpAndSettle();
    final panel = t.getRect(find.byType(WsSearchSuggestions));
    final row = t.getRect(find.text('linen item 14'));
    expect(panel.top <= row.top && row.bottom <= panel.bottom, isTrue, reason: 'highlighted row scrolled into the panel');
  });

  testWidgets('the panel stops above the on-screen keyboard', (t) async {
    final many = [for (var i = 0; i < 20; i++) WsSearchSuggestion(label: 'linen item $i')];
    await t.pumpWidget(_host(Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(viewInsets: const EdgeInsets.only(bottom: 300)),
        child: Align(alignment: Alignment.topLeft, child: SizedBox(width: 320, child: WsSearchField(suggestions: many))),
      ),
    )));
    await t.tap(find.byType(TextField));
    await t.enterText(find.byType(TextField), 'linen');
    await t.pump();
    final keyboardTop = t.view.physicalSize.height / t.view.devicePixelRatio - 300;
    expect(t.getRect(find.byType(WsSearchSuggestions)).bottom, lessThanOrEqualTo(keyboardTop));
  });
}
