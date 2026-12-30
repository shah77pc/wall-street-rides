import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wall_street_design/wall_street_design.dart';

import '../../helpers/ws_golden.dart';
import '../../helpers/ws_test_app.dart';

// flutter_test answers every HTTP request with a 400, so every load here fails.
const _url = 'https://example.invalid/products/missing.jpg';

Widget _host(Widget image, {Brightness brightness = Brightness.light}) =>
    wsTestApp(SizedBox(width: 200, height: 150, child: image), brightness: brightness, alignment: Alignment.topLeft);

// The failed request resolves over a few frames; the skeleton shimmers forever, so never settle.
Future<void> _load(WidgetTester t) async {
  for (var i = 0; i < 5; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  group('goldens', () {
    for (final entry in imageGallery) {
      testWidgets(entry.name, (t) => wsGalleryGolden(t, entry));
    }
  });

  testWidgets('a failed load shows the error fallback without throwing', (t) async {
    await t.pumpWidget(_host(const WsImage(_url, error: ColoredBox(key: Key('error'), color: Color(0xFF808080)))));
    await _load(t);
    expect(t.takeException(), isNull);
    expect(find.byKey(const Key('error')), findsOneWidget);
    // The error replaces the placeholder rather than sitting over a still-shimmering skeleton.
    expect(find.byType(WsSkeleton), findsNothing);
    expect(t.getSize(find.byKey(const Key('error'))), const Size(200, 150));
  });

  testWidgets('a failed load shows nothing by default, in both themes', (t) async {
    for (final b in Brightness.values) {
      await t.pumpWidget(_host(const WsImage(_url), brightness: b));
      await _load(t);
      expect(t.takeException(), isNull);
      expect(find.byType(WsSkeleton), findsNothing);
    }
  });

  testWidgets('the default placeholder fills the box while loading, clipped to borderRadius', (t) async {
    await t.pumpWidget(_host(WsImage(_url, borderRadius: BorderRadius.circular(WsRadius.r300))));
    expect(find.byType(WsSkeleton), findsOneWidget);
    expect(t.getSize(find.byType(WsSkeleton)), const Size(200, 150));
    expect(t.widget<ClipRRect>(find.descendant(of: find.byType(WsImage), matching: find.byType(ClipRRect))).borderRadius, BorderRadius.circular(WsRadius.r300));
    await _load(t);
  });

  testWidgets('a custom placeholder replaces the skeleton', (t) async {
    await t.pumpWidget(_host(WsImage(_url, placeholder: ColoredBox(key: const Key('placeholder'), color: wsTestColors().backgroundSecondary))));
    expect(find.byKey(const Key('placeholder')), findsOneWidget);
    expect(find.byType(WsSkeleton), findsNothing);
    await _load(t);
    expect(find.byKey(const Key('placeholder')), findsNothing);
  });

  testWidgets('decodes at the box size times decodeScale, in 160px steps', (t) async {
    wsSetViewSize(t, const Size(800, 600));
    await t.pumpWidget(_host(const WsImage(_url)));
    expect((t.widget<Image>(find.byType(Image)).image as ResizeImage).width, 320);
    await t.pumpWidget(_host(const WsImage(_url, decodeScale: 2)));
    expect((t.widget<Image>(find.byType(Image)).image as ResizeImage).width, 480);
    await _load(t);
  });

  testWidgets('a semanticLabel makes it one labeled image node', (t) async {
    final semantics = t.ensureSemantics();
    await t.pumpWidget(_host(const WsImage(_url, semanticLabel: 'Linen shirt in sand, front')));
    expect(t.getSemantics(find.byType(WsImage)), isSemantics(isImage: true, label: 'Linen shirt in sand, front'));
    // The loading placeholder is not announced on top of the label.
    expect(find.bySemanticsLabel('Loading'), findsNothing);
    await _load(t);
    expect(find.bySemanticsLabel('Linen shirt in sand, front'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('without a semanticLabel it is left out of the semantics tree', (t) async {
    final semantics = t.ensureSemantics();
    await t.pumpWidget(_host(const WsImage(_url)));
    expect(find.bySemanticsLabel('Loading'), findsNothing);
    expect(find.descendant(of: find.byType(WsImage), matching: find.byType(ExcludeSemantics)), findsOneWidget);
    expect(t.widget<Image>(find.byType(Image)).excludeFromSemantics, isTrue);
    await _load(t);
    semantics.dispose();
  });

  test('decodeWidth rounds up to the 160px step', () {
    expect(WsImage.decodeWidth(100, 1), 160);
    expect(WsImage.decodeWidth(160, 1), 160);
    expect(WsImage.decodeWidth(161, 1), 320);
    expect(WsImage.decodeWidth(100, 3), 320);
    expect(WsImage.decodeWidth(48, 2.5), 160);
  });

  test('decodeWidth is null for a box with no usable size', () {
    expect(WsImage.decodeWidth(0, 2), isNull);
    expect(WsImage.decodeWidth(-10, 2), isNull);
    expect(WsImage.decodeWidth(double.infinity, 2), isNull);
    expect(WsImage.decodeWidth(double.nan, 2), isNull);
  });
}
