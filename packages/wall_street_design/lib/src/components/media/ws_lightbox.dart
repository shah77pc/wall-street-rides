import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../foundation/gallery.dart';
import '../../foundation/theme.dart';
import '../../foundation/tokens.g.dart';
import '../action/buttons.dart';
import '../surfaces_nav/surfaces.dart';

// The stage's palette under a light app theme. Built once: a new ThemeData on every build would
// make the Theme below it notify every dependent for nothing.
final ThemeData _stageTheme = wsThemeData(Brightness.dark);

/// An immersive full-screen viewer for one photo or attachment: the media centered on a black
/// stage, pinch or scroll to zoom and drag to pan, a close button at the reading-start corner, an
/// optional download button at the other, and an optional caption along the bottom. Escape closes
/// it. Show it with [showWsLightbox]; build it directly only to embed the viewer yourself.
///
/// The stage is black in both themes (the light theme's `background-inverse`, the dark theme's
/// `background-primary`), and everything on it draws from the dark palette. Photos are judged
/// against black, and a white stage in the dark theme would flash the whole screen and leave the
/// white close icon and caption with nothing to stand off.
class WsLightbox extends StatelessWidget {
  /// Creates the viewer's content; usually shown with [showWsLightbox].
  const WsLightbox({super.key, required this.child, this.caption, this.onDownload, this.onClose, this.minScale = 1, this.maxScale = 4})
      : assert(minScale > 0, 'minScale must be positive'),
        assert(maxScale >= minScale, 'maxScale must be at least minScale');

  /// The media, laid out at its own size and centered, e.g. a `WsImage` with a `decodeScale` of
  /// [maxScale] so it stays sharp when zoomed. It needs its own semantic label.
  final Widget child;

  /// Up to three lines under the media, ellipsized past that: "Order #4821, damaged box". Set in
  /// `paragraph-small` on a `background-overlay` scrim so it stays legible over any photo.
  final String? caption;

  /// Shows a download button at the trailing corner.
  final VoidCallback? onDownload;

  /// Close button and Escape action; defaults to popping the route.
  final VoidCallback? onClose;

  /// Smallest zoom, 1 by default: the media can't shrink below its laid-out size.
  final double minScale;

  /// Largest zoom, 4 by default.
  final double maxScale;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).extension<WsThemeExt>()?.brightness ?? Brightness.dark;
    if (brightness == Brightness.dark) return _stage(context);
    return Theme(data: _stageTheme, child: Builder(builder: _stage));
  }

  Widget _stage(BuildContext context) {
    final c = context.ws;
    // An empty caption would leave a bare scrim strip over the photo.
    final text = caption == null || caption!.trim().isEmpty ? null : caption;
    void close() => (onClose ?? () => Navigator.of(context).maybePop())();
    // Its own route for assistive tech, like the other full-screen surfaces; the controls and the
    // media stay separate nodes.
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: 'Media viewer',
      child: CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): close},
        // Takes focus on open so Escape works before anything inside has been focused. Skipped by
        // Tab, so the first Tab lands on the close button rather than on an invisible node.
        child: Focus(
          autofocus: true,
          skipTraversal: true,
          child: Material(
            color: c.backgroundPrimary,
            child: Stack(children: [
              Positioned.fill(
                child: InteractiveViewer(
                  minScale: minScale,
                  maxScale: maxScale,
                  // A zoomed photo's edges can be dragged clear of the controls and caption that
                  // overlap them, but never so far that the photo leaves the screen.
                  boundaryMargin: const EdgeInsets.all(WsSpace.s800),
                  child: Center(child: child),
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.all(WsSpace.s200),
                    // A Row follows the text direction, so close sits at the reading start. Both
                    // buttons are filled: a zoomed or pale photo fills the corner, and a bare white
                    // icon would vanish into it.
                    child: Row(children: [
                      WsIconButton(icon: Icons.close_rounded, semanticLabel: 'Close', onPressed: close),
                      const Spacer(),
                      if (onDownload != null) WsIconButton(icon: Icons.download_rounded, semanticLabel: 'Download', onPressed: onDownload),
                    ]),
                  ),
                ),
              ),
              if (text != null)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: ColoredBox(
                    color: c.backgroundOverlay,
                    child: SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: WsSpace.s400, vertical: WsSpace.s300),
                        // maxLines truncates the visible text; semanticsLabel keeps the full caption available to screen readers.
                        child: Text(text, semanticsLabel: text, textAlign: TextAlign.center, maxLines: 3, overflow: TextOverflow.ellipsis, style: WsType.paragraphSmall.copyWith(color: c.contentPrimary)),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Opens [builder]'s media in a [WsLightbox] on the root navigator, so it covers tab bars and
/// side navigation too. It slides up like a [WsFullScreenModal] (in place under reduced motion)
/// and completes when the viewer closes.
Future<T?> showWsLightbox<T>(BuildContext context, {required WidgetBuilder builder, String? caption, VoidCallback? onDownload}) =>
    Navigator.of(context, rootNavigator: true).push(wsFullScreenRoute<T>((ctx) => WsLightbox(caption: caption, onDownload: onDownload, child: builder(ctx))));

// Stands in for a photo: a fixed-size color block, so the examples never touch the network.
Widget _photo(Color color) => SizedBox(width: 240, height: 160, child: ColoredBox(color: color));

/// Gallery entries for [WsLightbox].
final List<WsGalleryEntry> lightboxGallery = [
  WsGalleryEntry(
    name: 'WsLightbox',
    group: 'Surfaces',
    summary: 'A full-screen viewer for a photo or attachment, with zoom, pan, close, download and a caption.',
    examples: [
      WsGalleryExample('Caption + download', (context) => WsLightbox(caption: 'Order #4821, damaged box', onDownload: () {}, onClose: () {}, child: _photo(WsPrimitives.blue500)), height: 320, width: 440),
      WsGalleryExample('Media only', (context) => WsLightbox(onClose: () {}, child: _photo(WsPrimitives.green700)), height: 320, width: 440),
    ],
  ),
];
