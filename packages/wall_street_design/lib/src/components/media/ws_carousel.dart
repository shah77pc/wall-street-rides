import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../foundation/gallery.dart';
import '../../foundation/theme.dart';
import '../../foundation/tokens.g.dart';
import '../../motion/motion_specs.dart';
import '../action/action_extras.dart';

/// A swipeable horizontal pager, such as product photos or hero promos, with [WsPageControls]
/// below it and an optional "2 / 6" counter over its top end corner.
///
/// It pages any widgets: [itemBuilder] builds each page and [itemCount] says how many. Give it a
/// bounded height (the pager takes what the controls leave) or an [aspectRatio] (the pager takes
/// its height from the width). Pages run in reading order, so swiping toward the reading start
/// (left in LTR, right in RTL) moves to the next one.
class WsCarousel extends StatefulWidget {
  /// Creates a carousel of [itemCount] pages built by [itemBuilder], showing [initialPage] first.
  const WsCarousel({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.initialPage = 0,
    this.onPageChanged,
    this.controls = true,
    this.arrows = true,
    this.counter = false,
    this.aspectRatio,
    this.viewportFraction = 1.0,
    this.semanticLabel,
  })  : assert(aspectRatio == null || aspectRatio > 0, 'aspectRatio must be positive'),
        assert(viewportFraction > 0 && viewportFraction <= 1, 'viewportFraction must be in (0, 1]');

  /// Number of pages. Zero or fewer renders nothing.
  final int itemCount;

  /// Builds the page at an index, zero-based.
  final IndexedWidgetBuilder itemBuilder;

  /// The page shown first, clamped to the pages there are. Read once; later changes are ignored.
  final int initialPage;

  /// Called with the new page once it is the current one, whether swiped to or picked with the
  /// controls. Pages passed over on the way to a picked one are not reported.
  final ValueChanged<int>? onPageChanged;

  /// Shows dots (and [arrows]) below the pager. Hidden with a single page, which has nowhere to go.
  final bool controls;

  /// Shows previous and next buttons around the dots. Only applies with [controls].
  final bool arrows;

  /// Shows an "n / N" pill over the pager's top end corner. Hidden with a single page.
  final bool counter;

  /// Width over height of each page; the pager takes its height from it. Null fills the height
  /// left over by the controls.
  final double? aspectRatio;

  /// Fraction of the pager's width each page takes; below 1 the neighbours peek in at the sides,
  /// hinting that there is more to swipe to.
  final double viewportFraction;

  /// Names the carousel for screen readers, e.g. "Product photos". Null adds no container.
  final String? semanticLabel;

  @override
  State<WsCarousel> createState() => _WsCarouselState();
}

class _WsCarouselState extends State<WsCarousel> {
  // Used when the carousel has neither a bounded height nor an [WsCarousel.aspectRatio].
  static const _fallbackAspectRatio = 4 / 3;

  // Focus-ring stroke, per the brief's 2px focus outline (no stroke-width token exists).
  static const double _focusRingWidth = 2;

  late int _index = _clamp(widget.initialPage);
  late PageController _pages = PageController(initialPage: _index, viewportFraction: widget.viewportFraction);

  // The page a control-driven animation is heading for. While set, the pages the PageView passes
  // on the way are not reported, so the dots go straight to the picked page instead of stepping
  // through every page between.
  int? _target;

  // True while the carousel itself holds keyboard focus, so the pager draws a focus ring.
  bool _focused = false;

  int _clamp(int i) => widget.itemCount <= 0 ? 0 : i.clamp(0, widget.itemCount - 1);

  @override
  void didUpdateWidget(WsCarousel old) {
    super.didUpdateWidget(old);
    final clamped = _clamp(_index);
    // A single page drops the focus detector, so its highlight never reports going away.
    if (widget.itemCount <= 1) _focused = false;
    // A controller's viewport fraction is fixed when it is made, so a new one needs a new controller.
    if (old.viewportFraction != widget.viewportFraction) {
      // The PageView still holds the old controller until it rebuilds, so free it after the frame.
      final stale = _pages;
      WidgetsBinding.instance.addPostFrameCallback((_) => stale.dispose());
      _target = null;
      _pages = PageController(initialPage: clamped, viewportFraction: widget.viewportFraction);
      _settle(clamped, jump: false);
    } else if (widget.itemCount > 0 && clamped != _index) {
      // Fewer pages than before (say a refreshed gallery): land on the new last one.
      _target = null;
      _settle(clamped, jump: true);
    }
  }

  // Moves the current page to [i] and reports it, without a setState during build. A jump waits
  // for the frame: jumping inside didUpdateWidget would report pages back into setState mid-build.
  void _settle(int i, {required bool jump}) {
    if (i == _index) return;
    _index = i;
    widget.onPageChanged?.call(i);
    if (!jump) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _pages.hasClients && _pages.page?.round() != _index) _pages.jumpToPage(_index);
    });
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _select(int i) {
    if (i == _index) return;
    setState(() => _index = i);
    widget.onPageChanged?.call(i);
  }

  // Arrow keys move one page in the pressed direction: Right is the next page in LTR and the
  // previous one in RTL, matching how the pages are laid out (reading order).
  void _arrow(bool forward) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    _go(_index + ((forward ^ rtl) ? 1 : -1));
  }

  Future<void> _go(int to) async {
    final i = _clamp(to);
    if (i == _index || !_pages.hasClients) return;
    _select(i);
    final spec = WsMotion.page.resolve(context);
    final duration = context.wsDuration(spec.duration);
    // A page controller cannot animate over zero time; under reduced motion the page cuts.
    if (duration == Duration.zero) {
      _pages.jumpToPage(i);
      return;
    }
    _target = i;
    await _pages.animateToPage(i, duration: duration, curve: spec.curve);
    if (!mounted || _target != i) return;
    _target = null;
    // A swipe can interrupt the animation and settle elsewhere while reports were held back.
    final settled = _pages.hasClients ? _pages.page?.round() : null;
    if (settled != null) _select(_clamp(settled));
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.itemCount;
    if (count <= 0) return const SizedBox.shrink();
    final c = context.ws;
    final index = _clamp(_index);
    final paged = count > 1;
    final ratio = widget.aspectRatio;

    Widget page(BuildContext context, int i) {
      Widget child = widget.itemBuilder(context, i);
      if (ratio != null) child = Center(child: AspectRatio(aspectRatio: ratio, child: child));
      // Peeking neighbours get a gap, so two pages never read as one wide picture.
      if (widget.viewportFraction < 1) child = Padding(padding: const EdgeInsets.symmetric(horizontal: WsSpace.s100), child: child);
      return child;
    }

    final pager = Stack(
      fit: StackFit.expand,
      children: [
        PageView.builder(
          controller: _pages,
          itemCount: count,
          onPageChanged: (i) {
            if (_target == null) _select(i);
          },
          itemBuilder: page,
        ),
        if (widget.counter && paged)
          PositionedDirectional(
            top: WsSpace.s300,
            end: WsSpace.s300,
            // With the dots showing, they already announce the page; the pill would say it twice.
            child: _counterSemantics(
              label: widget.controls ? null : 'Page ${index + 1} of $count',
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: WsSpace.s200, vertical: WsSpace.s100),
                decoration: BoxDecoration(color: c.backgroundOverlay, borderRadius: BorderRadius.circular(WsRadius.pill)),
                // background-overlay is a black scrim in both themes, so the label stays the dark
                // theme's light content color (not content-inverse, which turns dark here).
                child: Text(
                  '${index + 1} / $count',
                  style: WsType.labelSmall.copyWith(color: WsColors.dark.contentPrimary, fontFeatures: const [FontFeature.tabularFigures()]),
                ),
              ),
            ),
          ),
        // Keyboard focus on the carousel itself: a ring over the pages, whichever is in view. Only
        // while paged: dropping to one page removes the focus detector, which never reports the loss.
        if (_focused && paged)
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(border: Border.all(color: c.focusRing, width: _focusRingWidth), borderRadius: BorderRadius.circular(WsRadius.r300)),
            ),
          ),
      ],
    );

    final controls = widget.controls && paged
        ? Padding(
            padding: const EdgeInsets.only(top: WsSpace.s200),
            child: Center(
              heightFactor: 1,
              child: WsPageControls(count: count, index: index, showArrows: widget.arrows, onChanged: _go),
            ),
          )
        : null;

    Widget result = LayoutBuilder(builder: (context, box) {
      final width = box.maxWidth.isFinite ? box.maxWidth : MediaQuery.sizeOf(context).width;
      // A bounded height with no ratio: the pager fills what the controls leave. Otherwise the
      // pager's height follows one page's width, so the whole carousel sizes to its content.
      final fill = ratio == null && box.maxHeight.isFinite;
      return Column(
        mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (fill)
            Expanded(child: pager)
          else
            SizedBox(height: width * widget.viewportFraction / (ratio ?? _fallbackAspectRatio), child: pager),
          ?controls,
        ],
      );
    });
    // Arrow keys page when the carousel (or anything in it) holds focus, so it works without the
    // pointer. Only wired when there is somewhere to go.
    if (paged) {
      result = FocusableActionDetector(
        onShowFocusHighlight: (v) {
          if (v != _focused) setState(() => _focused = v);
        },
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.arrowRight): _PageIntent(forward: true),
          SingleActivator(LogicalKeyboardKey.arrowLeft): _PageIntent(forward: false),
        },
        actions: {
          _PageIntent: CallbackAction<_PageIntent>(onInvoke: (i) {
            _arrow(i.forward);
            return null;
          }),
        },
        child: result,
      );
    }
    if (widget.semanticLabel != null) result = Semantics(container: true, label: widget.semanticLabel, child: result);
    return result;
  }
}

// The counter pill's semantics: its own live node when [label] is set, otherwise hidden, so it
// adds no empty node beside the dots.
Widget _counterSemantics({required String? label, required Widget child}) =>
    label == null ? ExcludeSemantics(child: child) : Semantics(container: true, liveRegion: true, label: label, excludeSemantics: true, child: child);

// Pages the carousel one step in reading order; [forward] is toward the next page.
class _PageIntent extends Intent {
  const _PageIntent({required this.forward});

  final bool forward;
}

Widget _swatch(BuildContext context, int i) {
  final c = context.ws;
  final fills = [c.accentSubtle, c.backgroundTertiary, c.negativeSubtle, c.backgroundSecondary];
  return DecoratedBox(
    decoration: BoxDecoration(color: fills[i % fills.length], borderRadius: BorderRadius.circular(WsRadius.r300)),
    child: Center(child: Text('Photo ${i + 1}', style: WsType.labelMedium.copyWith(color: c.contentPrimary))),
  );
}

/// Gallery entries for the media carousel.
final List<WsGalleryEntry> carouselGallery = [
  WsGalleryEntry(
    name: 'WsCarousel',
    group: 'Data display',
    summary: 'A swipeable pager for product photos or promos, with dots, arrows and an optional page counter.',
    examples: [
      WsGalleryExample('Dots + arrows', (_) => const WsCarousel(itemCount: 4, itemBuilder: _swatch, semanticLabel: 'Product photos'), height: 220),
      WsGalleryExample('With counter', (_) => const WsCarousel(itemCount: 4, itemBuilder: _swatch, initialPage: 1, arrows: false, counter: true), height: 220),
      WsGalleryExample('Swipe only (controls:false)', (_) => const WsCarousel(itemCount: 3, itemBuilder: _swatch, controls: false, counter: true), height: 200),
      WsGalleryExample('Peeking neighbours', (_) => const WsCarousel(itemCount: 4, itemBuilder: _swatch, viewportFraction: 0.85, arrows: false), height: 220),
    ],
  ),
];
