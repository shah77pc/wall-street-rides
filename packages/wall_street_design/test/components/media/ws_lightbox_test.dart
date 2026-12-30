import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wall_street_design/wall_street_design.dart';

import '../../helpers/ws_golden.dart';
import '../../helpers/ws_test_app.dart';

const _photoKey = Key('photo');

Widget _photo() => const SizedBox(key: _photoKey, width: 200, height: 120, child: ColoredBox(color: Color(0xFF3366FF)));

// Hosts the viewer content inline at a fixed size, as the gallery does.
Widget _inline(WsLightbox lightbox, {Brightness brightness = Brightness.light, TextDirection textDirection = TextDirection.ltr}) =>
    wsTestApp(SizedBox(width: 400, height: 300, child: lightbox), brightness: brightness, textDirection: textDirection);

// A page with a button that opens the viewer through [showWsLightbox].
Widget _opener({String? caption, VoidCallback? onDownload}) => wsTestApp(Builder(
      builder: (c) => Center(
        child: WsButton(label: 'View photo', onPressed: () => showWsLightbox<void>(c, builder: (_) => _photo(), caption: caption, onDownload: onDownload)),
      ),
    ));

Finder _close() => find.widgetWithIcon(WsIconButton, Icons.close_rounded);
Finder _download() => find.widgetWithIcon(WsIconButton, Icons.download_rounded);

void main() {
  group('goldens', () {
    for (final entry in lightboxGallery) {
      testWidgets(entry.name, (t) => wsGalleryGolden(t, entry));
    }
  });

  testWidgets('showWsLightbox opens the media and Escape closes it', (t) async {
    await t.pumpWidget(_opener());
    await t.tap(find.text('View photo'));
    await t.pumpAndSettle();
    expect(find.byKey(_photoKey), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.byKey(_photoKey), findsNothing);
    expect(find.byType(WsLightbox), findsNothing);
  });

  testWidgets('the close button pops the route and keeps a 44px tap target', (t) async {
    await t.pumpWidget(_opener());
    await t.tap(find.text('View photo'));
    await t.pumpAndSettle();
    expectWsTapTarget(t, _close());
    await t.tap(_close());
    await t.pumpAndSettle();
    expect(find.byType(WsLightbox), findsNothing);
  });

  testWidgets('caption and download pass through showWsLightbox; download fires its callback', (t) async {
    var downloads = 0;
    await t.pumpWidget(_opener(caption: 'Damaged box', onDownload: () => downloads++));
    await t.tap(find.text('View photo'));
    await t.pumpAndSettle();
    expect(find.text('Damaged box'), findsOneWidget);
    expectWsTapTarget(t, _download());
    await t.tap(_download());
    await t.pump();
    expect(downloads, 1);
    expect(find.byType(WsLightbox), findsOneWidget);
  });

  testWidgets('caption exposes the full text to screen readers even when visually truncated', (t) async {
    const long = 'A very long caption that will certainly exceed three lines once it is laid out inside the narrow lightbox footer so the visible Text ellipsizes.';
    await t.pumpWidget(_opener(caption: long));
    await t.tap(find.text('View photo'));
    await t.pumpAndSettle();
    final text = t.widget<Text>(find.byType(Text));
    expect(text.semanticsLabel, long);
    expect(text.maxLines, 3);
    expect(text.overflow, TextOverflow.ellipsis);
  });

  testWidgets('without onDownload or caption only the close control shows', (t) async {
    await t.pumpWidget(_inline(WsLightbox(onClose: () {}, child: _photo())));
    expect(_close(), findsOneWidget);
    expect(_download(), findsNothing);
    expect(find.byType(Text), findsNothing);
  });

  testWidgets('onClose replaces the pop for both the button and Escape', (t) async {
    var closes = 0;
    await t.pumpWidget(_inline(WsLightbox(onClose: () => closes++, child: _photo())));
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(closes, 1);
    await t.tap(_close());
    await t.pump();
    expect(closes, 2);
  });

  testWidgets('an empty or blank caption shows no scrim strip', (t) async {
    await t.pumpWidget(_inline(WsLightbox(caption: '  ', onClose: () {}, child: _photo())));
    expect(find.byType(Text), findsNothing);
    expect(find.descendant(of: find.byType(WsLightbox), matching: find.byType(ColoredBox)), findsOneWidget);
  });

  testWidgets('the close button is filled, so it stays visible over a pale photo', (t) async {
    await t.pumpWidget(_inline(WsLightbox(onClose: () {}, child: _photo())));
    expect(t.widget<WsIconButton>(_close()).kind, WsIconButtonKind.secondary);
  });

  testWidgets('zoom limits reach the InteractiveViewer', (t) async {
    await t.pumpWidget(_inline(WsLightbox(onClose: () {}, minScale: 0.5, maxScale: 6, child: _photo())));
    final viewer = t.widget<InteractiveViewer>(find.byType(InteractiveViewer));
    expect(viewer.minScale, 0.5);
    expect(viewer.maxScale, 6);
    expect(find.descendant(of: find.byType(InteractiveViewer), matching: find.byKey(_photoKey)), findsOneWidget);
  });

  testWidgets('the stage is black in both themes', (t) async {
    Color stage() => t.widget<Material>(find.descendant(of: find.byType(WsLightbox), matching: find.byType(Material)).first).color!;
    await t.pumpWidget(_inline(WsLightbox(onClose: () {}, child: _photo())));
    expect(stage(), wsTestColors().backgroundInverse);
    await t.pumpWidget(_inline(WsLightbox(onClose: () {}, child: _photo()), brightness: Brightness.dark));
    await t.pumpAndSettle();
    expect(stage(), wsTestColors(Brightness.dark).backgroundPrimary);
  });

  testWidgets('close sits at the reading start and download at the end, in RTL too', (t) async {
    await t.pumpWidget(_inline(WsLightbox(onClose: () {}, onDownload: () {}, child: _photo())));
    expect(t.getCenter(_close()).dx, lessThan(t.getCenter(_download()).dx));
    await t.pumpWidget(_inline(WsLightbox(onClose: () {}, onDownload: () {}, child: _photo()), textDirection: TextDirection.rtl));
    expect(t.getCenter(_close()).dx, greaterThan(t.getCenter(_download()).dx));
  });

  testWidgets('is announced as its own route named "Media viewer" with labeled controls', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(_inline(WsLightbox(onClose: () {}, onDownload: () {}, child: _photo())));
    expect(t.getSemantics(find.bySemanticsLabel('Media viewer')), isSemantics(label: 'Media viewer', scopesRoute: true, namesRoute: true));
    expect(t.getSemantics(find.bySemanticsLabel('Close')), isSemantics(isButton: true, hasTapAction: true));
    expect(t.getSemantics(find.bySemanticsLabel('Download')), isSemantics(isButton: true, hasTapAction: true));
    handle.dispose();
  });
}
