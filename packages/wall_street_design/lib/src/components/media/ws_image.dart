import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../foundation/gallery.dart';
import '../../foundation/theme.dart';
import '../../foundation/tokens.g.dart';
import '../data_display/data_display_widgets.dart';

/// Decoded widths step by this many physical pixels, so nearby sizes share one image-cache entry.
const int _kDecodeStep = 160;

/// A network photo that fills its box (`BoxFit.cover` by default) and is decoded at the size it
/// is shown, not at the original's: a 48px search thumbnail needs a 160px decode, not the 960px
/// file the store serves. Give it a bounded box; it takes the box's size, not the photo's.
///
/// While the photo loads, [placeholder] (a shimmering [WsSkeleton] by default) fills the box and
/// the photo fades in over it once decoded; a photo already in the image cache paints at once with
/// no fade. A failed load shows [error], which is nothing by default, so a color block the caller
/// paints behind stays visible instead of a broken-image glyph.
///
/// Without a [semanticLabel] the photo is decorative and left out of the semantics tree, loading
/// placeholder included: a card, row or gallery page that names the product around it should not
/// also read "image" or "Loading" once per photo.
class WsImage extends StatelessWidget {
  /// Creates a photo loaded from [url].
  const WsImage(this.url, {super.key, this.fit = BoxFit.cover, this.decodeScale = 1, this.semanticLabel, this.placeholder, this.error, this.borderRadius})
      : assert(decodeScale > 0, 'decodeScale must be positive');

  /// The photo's network address.
  final String url;

  /// How the photo fills its box.
  final BoxFit fit;

  /// Decodes this many times larger than the box, for photos that zoom (a `WsLightbox` page) and
  /// would otherwise turn soft the moment they are scaled up.
  final double decodeScale;

  /// What the photo shows, read as an image: "Linen shirt in sand, front". Null marks it
  /// decorative.
  final String? semanticLabel;

  /// Shown while the photo loads; defaults to a [WsSkeleton] filling the box.
  final Widget? placeholder;

  /// Shown when the photo fails to load; defaults to nothing.
  final Widget? error;

  /// Rounds the photo and its placeholder alike; null leaves square corners.
  final BorderRadius? borderRadius;

  /// The width to decode an image at for a box [logical] pixels wide on a [devicePixelRatio]
  /// screen, rounded up to a 160px step; null when the box has no usable size (decode at full size).
  static int? decodeWidth(double logical, double devicePixelRatio) {
    final physical = logical * devicePixelRatio;
    if (!physical.isFinite || physical <= 0) return null;
    return (physical / _kDecodeStep).ceil() * _kDecodeStep;
  }

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    Widget image = LayoutBuilder(builder: (context, box) {
      // Cover fills the box's longer side, so decode for that one; an unbounded side doesn't count.
      final side = math.max(box.hasBoundedWidth ? box.maxWidth : 0.0, box.hasBoundedHeight ? box.maxHeight : 0.0);
      return Image.network(
        url,
        fit: fit,
        width: box.hasBoundedWidth ? box.maxWidth : null,
        height: box.hasBoundedHeight ? box.maxHeight : null,
        cacheWidth: decodeWidth(side * decodeScale, dpr),
        // Semantics are decided once for the whole widget below, placeholder included.
        excludeFromSemantics: true,
        // A resize crosses a decode step and swaps the provider; keep the old frame until then.
        gaplessPlayback: true,
        frameBuilder: (context, child, frame, sync) {
          // Cached photos paint at once; only network loads fade in.
          if (sync) return child;
          final loaded = frame != null;
          final duration = context.wsDuration(WsDuration.moderate);
          return Stack(fit: StackFit.passthrough, children: [
            Positioned.fill(
              // Once the photo is in, the placeholder fades out under it and its shimmer stops
              // ticking; it stays mounted so the cross-fade has something to fade from.
              child: TickerMode(
                enabled: !loaded,
                child: AnimatedOpacity(
                  opacity: loaded ? 0 : 1,
                  duration: duration,
                  curve: WsEasing.standard,
                  child: placeholder ?? const _WsImagePlaceholder(),
                ),
              ),
            ),
            AnimatedOpacity(opacity: loaded ? 1 : 0, duration: duration, curve: WsEasing.standard, child: child),
          ]);
        },
        // The error replaces the frame builder's output, so the placeholder goes with it.
        errorBuilder: (_, _, _) => error ?? const SizedBox.shrink(),
      );
    });
    if (borderRadius != null) image = ClipRRect(borderRadius: borderRadius!, child: image);
    final label = semanticLabel;
    if (label == null) return ExcludeSemantics(child: image);
    return Semantics(image: true, label: label, excludeSemantics: true, child: image);
  }
}

// The default loading look: a skeleton block filling the box. Square, because WsImage clips it to
// borderRadius together with the photo.
class _WsImagePlaceholder extends StatelessWidget {
  const _WsImagePlaceholder();

  @override
  Widget build(BuildContext context) => const WsSkeleton(width: double.infinity, height: double.infinity, radius: 0);
}

// Never resolves to a photo: flutter_test answers every request with a 400 and the gallery app
// cannot reach a reserved .invalid host, so both show the failure path the same way.
const String _kMissingPhoto = 'https://example.invalid/products/missing.jpg';

/// Gallery entry for [WsImage].
final List<WsGalleryEntry> imageGallery = <WsGalleryEntry>[
  WsGalleryEntry(
    name: 'WsImage',
    group: 'Data display',
    summary: 'A network photo that fills its box, decodes at display size, fades in once loaded and falls back cleanly.',
    examples: [
      // A pending load cannot be held still in a golden, so this shows the default placeholder
      // WsImage stacks under a loading photo, clipped the way WsImage clips it.
      WsGalleryExample('Loading (placeholder)', (_) => const Wrap(spacing: WsSpace.s400, children: [
            SizedBox(width: 160, height: 120, child: _WsImagePlaceholder()),
            SizedBox(
              width: 120,
              height: 120,
              child: ClipRRect(borderRadius: BorderRadius.all(Radius.circular(WsRadius.r300)), child: _WsImagePlaceholder()),
            ),
          ]), height: 120),
      WsGalleryExample('Failed load', (context) => Wrap(spacing: WsSpace.s400, children: [
            // Default fallback: nothing, so whatever sits behind the image (here a product tile with
            // its name) shows through instead of an empty frame.
            Container(
              width: 160,
              height: 120,
              color: context.ws.accentSubtle,
              child: Stack(fit: StackFit.expand, children: [
                Center(child: Text('Linen shirt', style: WsType.labelSmall.copyWith(color: context.ws.contentAccent))),
                const WsImage(_kMissingPhoto),
              ]),
            ),
            SizedBox(
              width: 160,
              height: 120,
              child: WsImage(
                _kMissingPhoto,
                error: ColoredBox(
                  color: context.ws.backgroundTertiary,
                  child: Center(child: Icon(Icons.image_not_supported_rounded, color: context.ws.contentTertiary)),
                ),
              ),
            ),
          ]), height: 120),
      // Aligned, so the gallery's tight width doesn't stretch the 120px tile across the frame.
      WsGalleryExample('Rounded + custom fallback', (context) => Align(
          alignment: AlignmentDirectional.topStart,
          child: SizedBox(
            width: 120,
            height: 120,
            child: WsImage(
              _kMissingPhoto,
              semanticLabel: 'Linen shirt in sand, front',
              borderRadius: BorderRadius.circular(WsRadius.r300),
              placeholder: ColoredBox(color: context.ws.backgroundSecondary),
              error: ColoredBox(
                color: context.ws.accentSubtle,
                child: Center(child: Text('Photo unavailable', textAlign: TextAlign.center, style: WsType.labelSmall.copyWith(color: context.ws.contentAccent))),
              ),
            ),
          )), height: 120),
    ],
  ),
];
