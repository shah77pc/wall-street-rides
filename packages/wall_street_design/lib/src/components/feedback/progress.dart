import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../foundation/interaction.dart';
import '../../foundation/theme.dart';
import '../../foundation/tokens.g.dart';
import '../action/buttons.dart';

Color _progressColor(BuildContext context, WsTone? tone) {
  final c = context.ws;
  return switch (tone) {
    null || WsTone.neutral => c.contentPrimary,
    WsTone.accent => c.accent,
    _ => wsToneColors(context, tone).solid,
  };
}

/// [value] clamped to 0–1, null kept (indeterminate). NaN (a 0 / 0 ratio) reads as 0, so a bad
/// value draws an empty track instead of crashing on layout or on the announced percentage.
double? _clampProgress(double? value) => value == null ? null : (value.isNaN ? 0.0 : value.clamp(0.0, 1.0));

// Thickness of a progress track (bar and step segments). No size token covers a 4px stroke.
const double _trackHeight = 4;

// Width of the short summary bar under a "Load more" sentence: about one phone column's text width.
const double _loadMoreBarWidth = 200;

/// A horizontal bar showing progress toward a goal, or an indeterminate sweep while waiting.
/// Black by default; use a tone only when the state itself matters (e.g. negative for a failed
/// upload).
class WsProgressBar extends StatefulWidget {
  /// Creates a progress bar.
  const WsProgressBar({super.key, this.value, this.label, this.valueLabel, this.tone});

  /// 0–1, or null for indeterminate.
  final double? value;

  /// Above the bar, left: "Uploading photos".
  final String? label;

  /// Above the bar, right: "2 of 3".
  final String? valueLabel;

  /// Fill color; null is `content-primary`. Accent is for goals such as free shipping.
  final WsTone? tone;

  @override
  State<WsProgressBar> createState() => _WsProgressBarState();
}

class _WsProgressBarState extends State<WsProgressBar> with SingleTickerProviderStateMixin {
  late final AnimationController _sweep = AnimationController(vsync: this, duration: WsDuration.pulse);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(WsProgressBar old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (widget.value == null && !context.wsReduceMotion) {
      if (!_sweep.isAnimating) _sweep.repeat();
    } else {
      _sweep.stop();
    }
  }

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final color = _progressColor(context, widget.tone);
    final v = _clampProgress(widget.value);
    // The on-screen valueLabel ("2 of 3") is folded into the spoken label so a screen-reader user
    // hears the same count a sighted user reads; the percentage still comes through in [value].
    final label = widget.label ?? (v == null ? 'Loading' : 'Progress');
    return Semantics(
      container: true,
      label: widget.valueLabel == null ? label : '$label, ${widget.valueLabel}',
      value: v == null ? null : '${(v * 100).round()}%',
      excludeSemantics: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        if (widget.label != null || widget.valueLabel != null) ...[
          Row(children: [
            Expanded(child: Text(widget.label ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.labelSmall.copyWith(color: c.contentPrimary))),
            if (widget.valueLabel != null) ...[
              const SizedBox(width: WsSpace.s200),
              Text(widget.valueLabel!, style: WsType.paragraphXsmall.copyWith(color: c.contentSecondary, fontFeatures: const [FontFeature.tabularFigures()])),
            ],
          ]),
          const SizedBox(height: WsSpace.s200),
        ],
        ClipRRect(
          borderRadius: BorderRadius.circular(WsRadius.pill),
          child: SizedBox(
            height: _trackHeight,
            child: LayoutBuilder(builder: (context, box) {
              return Stack(children: [
                Positioned.fill(child: ColoredBox(color: c.backgroundTertiary)),
                if (v != null)
                  AnimatedContainer(
                    duration: context.wsDuration(WsDuration.moderate),
                    curve: WsEasing.standard,
                    width: box.maxWidth * v,
                    color: color,
                  )
                else
                  // Under reduced motion the sweep rests in the middle: still visibly "working".
                  AnimatedBuilder(
                    animation: _sweep,
                    // Directional, so the sweep runs from the reading start in RTL too.
                    builder: (context, _) => PositionedDirectional(
                      start: context.wsReduceMotion ? box.maxWidth * 0.3 : (box.maxWidth * 1.4) * WsEasing.standard.transform(_sweep.value) - box.maxWidth * 0.4,
                      width: box.maxWidth * 0.4,
                      top: 0,
                      bottom: 0,
                      child: ColoredBox(color: color),
                    ),
                  ),
              ]);
            }),
          ),
        ),
      ]),
    );
  }
}

/// A circular progress indicator with an optional center value; indeterminate when [value] is null.
class WsProgressCircle extends StatelessWidget {
  /// Creates a progress ring.
  const WsProgressCircle({super.key, this.value, this.size = 48, this.center, this.tone, this.semanticLabel});

  /// 0–1, or null for indeterminate.
  final double? value;

  /// Diameter: 24, 48 or 72 are the standard sizes.
  final double size;

  /// Text in the middle, e.g. "60%" or "2/3" (shown from 48px up).
  final String? center;

  /// Ring color; null is `content-primary`.
  final WsTone? tone;

  /// What is progressing: "Uploading photos". Defaults to "Progress".
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final stroke = size <= 24 ? 3.0 : (size >= 72 ? 6.0 : 4.0);
    final v = _clampProgress(value);
    return Semantics(
      container: true,
      excludeSemantics: true,
      // Matches WsProgressBar: an indeterminate ring reads as "Loading", a determinate one as
      // "Progress", so the two siblings announce the same state the same way.
      label: semanticLabel ?? (v == null ? 'Loading' : 'Progress'),
      value: v == null ? null : '${(v * 100).round()}%',
      child: SizedBox.square(
        dimension: size,
        child: Stack(alignment: Alignment.center, children: [
          SizedBox.expand(
            child: v == null && !context.wsReduceMotion
                ? CircularProgressIndicator(strokeWidth: stroke, color: _progressColor(context, tone), backgroundColor: c.backgroundTertiary, strokeCap: StrokeCap.round)
                : TweenAnimationBuilder<double>(
                    tween: Tween(end: v ?? 0.25),
                    duration: context.wsDuration(WsDuration.moderate),
                    curve: WsEasing.standard,
                    builder: (context, v, _) => CustomPaint(painter: _RingPainter(v, stroke, _progressColor(context, tone), c.backgroundTertiary)),
                  ),
          ),
          if (center != null && size >= 48)
            // Kept inside the ring: large text scales shrink the value instead of spilling over the stroke.
            Padding(
              padding: EdgeInsets.all(stroke),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(center!, maxLines: 1, style: (size >= 72 ? WsType.headingSmall : WsType.labelSmall).copyWith(color: c.contentPrimary, fontFeatures: const [FontFeature.tabularFigures()])),
              ),
            ),
        ]),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value, this.stroke, this.color, this.track);

  final double value;
  final double stroke;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final r = rect.deflate(stroke / 2);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(r, 0, math.pi * 2, false, p..color = track);
    if (value > 0) canvas.drawArc(r, -math.pi / 2, math.pi * 2 * value, false, p..color = color);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.value != value || old.stroke != stroke || old.color != color || old.track != track;
}

// The first line of a vertical stage (label-large and paragraph-medium share it) and its dot.
const double _stageLine = 22;
const double _stageDot = 12;

/// The six delivery stages every order moves through.
const List<String> wsDeliveryStages = ['Ordered', 'Packed', 'Shipped', 'In transit', 'Out for delivery', 'Delivered'];

/// Shows how far an order is through its stages: a segmented bar (horizontal) or a dotted list
/// (vertical). Done and current stages fill with `content-primary`; an overdue current stage turns
/// `negative` and says why.
class WsProgressSteps extends StatelessWidget {
  /// Creates a stage tracker at stage [current].
  const WsProgressSteps({super.key, this.steps = wsDeliveryStages, required this.current, this.overdue = false, this.axis = Axis.horizontal, this.captions = const {}});

  /// Stage names, in order.
  final List<String> steps;

  /// Index of the stage in progress. `steps.length` means all done; out-of-range values are clamped.
  final int current;

  /// The current stage is late (a carrier scan is overdue).
  final bool overdue;

  /// Segmented bar (horizontal) or a dotted timeline with captions (vertical).
  final Axis axis;

  /// Optional detail per stage index, shown in the vertical layout: "Thu, 9:41 am".
  final Map<int, String> captions;

  @override
  Widget build(BuildContext context) {
    if (steps.isEmpty) return const SizedBox.shrink();
    final c = context.ws;
    final current = math.max(0, math.min(this.current, steps.length));
    final done = current >= steps.length;
    final label = done ? steps.last : '${steps[current]}, step ${current + 1} of ${steps.length}${overdue ? ', delayed' : ''}';
    Color fillFor(int i) {
      if (i < current || done) return c.contentPrimary;
      if (i == current) return overdue ? c.negative : c.contentPrimary;
      return c.backgroundTertiary;
    }

    if (axis == Axis.horizontal) {
      return Semantics(
        container: true,
        label: label,
        excludeSemantics: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            for (var i = 0; i < steps.length; i++) ...[
              if (i > 0) const SizedBox(width: WsSpace.s100),
              Expanded(
                child: AnimatedContainer(
                  duration: context.wsDuration(WsDuration.moderate),
                  curve: WsEasing.standard,
                  height: _trackHeight,
                  decoration: BoxDecoration(color: fillFor(i), borderRadius: BorderRadius.circular(WsRadius.pill)),
                ),
              ),
            ],
          ]),
          const SizedBox(height: WsSpace.s200),
          Row(children: [
            Expanded(
              child: Text(
                done ? steps.last : steps[current],
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: WsType.labelSmall.copyWith(color: overdue && !done ? c.negative : c.contentPrimary),
              ),
            ),
            Text(done ? '${steps.length} of ${steps.length}' : 'Step ${current + 1} of ${steps.length}', style: WsType.paragraphXsmall.copyWith(color: c.contentSecondary)),
          ]),
        ]),
      );
    }

    // Each stage is one node ("Packed, done, Mon, 4:10 pm"), so a screen reader walks the timeline
    // in order and hears the state and time of each stage once.
    String stageLabel(int i) {
      final state = i < current || done ? 'done' : (i == current ? (overdue ? 'current, waiting for carrier update' : 'current') : 'upcoming');
      return [steps[i], state, if (captions[i] != null && !(i == current && overdue && !done)) captions[i]!].join(', ');
    }

    final dotTop = (MediaQuery.textScalerOf(context).scale(_stageLine) - _stageDot) / 2;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < steps.length; i++)
          Semantics(
            container: true,
            label: stageLabel(i),
            excludeSemantics: true,
            child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SizedBox(
                width: WsSpace.s500,
                child: Column(children: [
                  Container(
                    width: _stageDot,
                    height: _stageDot,
                    // Centers the dot on the 22px first line (label-large and paragraph-medium alike),
                    // which grows with the text scale.
                    margin: EdgeInsets.only(top: math.max(0.0, dotTop)),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i <= current || done ? fillFor(i) : Colors.transparent,
                      border: Border.all(color: i <= current || done ? fillFor(i) : c.borderInput, width: WsSpace.s0),
                    ),
                  ),
                  if (i < steps.length - 1)
                    Expanded(child: Container(width: WsSpace.s0, margin: const EdgeInsets.symmetric(vertical: WsSpace.s0), color: i < current || done ? c.contentPrimary : c.borderOpaque)),
                ]),
              ),
              const SizedBox(width: WsSpace.s300),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: WsSpace.s400),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    // The current stage steps up to label-large; both styles share a 22px line.
                    Text(
                      steps[i],
                      style: (i == current && !done ? WsType.labelLarge : WsType.paragraphMedium).copyWith(
                        color: i == current && overdue && !done ? c.negative : (i <= current || done ? c.contentPrimary : c.contentSecondary),
                      ),
                    ),
                    if (i == current && overdue && !done)
                      Text('Waiting for carrier update', style: WsType.paragraphXsmall.copyWith(color: c.negative))
                    else if (captions[i] != null)
                      Text(captions[i]!, style: WsType.paragraphXsmall.copyWith(color: c.contentSecondary)),
                  ]),
                ),
              ),
            ]),
            ),
          ),
      ]),
    );
  }
}

/// Numbered page navigation with previous and next; [compact] shows "Page 2 of 12" instead of
/// numbers for narrow spaces.
class WsPagination extends StatelessWidget {
  /// Creates pagination for [pageCount] pages.
  const WsPagination({super.key, required this.page, required this.pageCount, required this.onChanged, this.compact = false, this.tapTargetSize})
      : assert(tapTargetSize == null || tapTargetSize >= 44, 'tapTargetSize must be at least 44');

  /// Current page, 1-based. Out of range, the arrows step to the nearest real page.
  final int page;

  /// Number of pages.
  final int pageCount;

  /// Called with the 1-based page to show.
  final ValueChanged<int> onChanged;

  /// Shows "Page 2 of 12" between the arrows instead of page numbers.
  final bool compact;

  /// Minimum hit area of the arrows and page numbers, at least 44; null keeps 44 by 44. Each keeps
  /// its painted size.
  final double? tapTargetSize;

  List<int?> _pages() {
    if (pageCount <= 7) return List.generate(math.max(0, pageCount), (i) => i + 1);
    final set = <int>{1, pageCount, page - 1, page, page + 1}.where((p) => p >= 1 && p <= pageCount).toList()..sort();
    final out = <int?>[];
    for (var i = 0; i < set.length; i++) {
      if (i > 0 && set[i] - set[i - 1] > 1) out.add(null);
      out.add(set[i]);
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final prev = WsIconButton(icon: Icons.chevron_left_rounded, semanticLabel: 'Previous page', onPressed: page > 1 && pageCount > 0 ? () => onChanged(math.min(page - 1, pageCount)) : null, kind: WsIconButtonKind.tertiary, size: WsButtonSize.small, tapTargetSize: tapTargetSize);
    final next = WsIconButton(icon: Icons.chevron_right_rounded, semanticLabel: 'Next page', onPressed: page < pageCount ? () => onChanged(math.max(page + 1, 1)) : null, kind: WsIconButtonKind.tertiary, size: WsButtonSize.small, tapTargetSize: tapTargetSize);
    return Semantics(
      container: true,
      label: 'Pagination',
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        prev,
        if (compact)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: WsSpace.s300),
            // Out of range, it names the nearest real page, the one the arrows step from.
            child: Text('Page ${pageCount < 1 ? 0 : math.max(1, math.min(page, pageCount))} of ${math.max(0, pageCount)}', style: WsType.labelMedium.copyWith(color: c.contentPrimary, fontFeatures: const [FontFeature.tabularFigures()])),
          )
        else
          for (final p in _pages())
            p == null
                ? ExcludeSemantics(child: SizedBox(width: WsSpace.s600, child: Center(child: Text('…', style: WsType.labelMedium.copyWith(color: c.contentSecondary)))))
                // The current page stays enabled (announced as selected, not "dimmed"); tapping it
                // does nothing.
                : WsPressable(
                    onPressed: () {
                      if (p != page) onChanged(p);
                    },
                    selected: p == page,
                    semanticLabel: p == page ? 'Page $p, current' : 'Page $p',
                    excludeSemantics: true,
                    minSize: wsTapTargetSize(tapTargetSize),
                    builder: (context, s) => AnimatedContainer(
                      duration: context.wsDuration(WsDuration.fast),
                      curve: WsEasing.standard,
                      // A 36px circle (the small icon button's diameter) that stretches into a pill
                      // for long page numbers or large text instead of wrapping the digits.
                      constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                      padding: const EdgeInsets.symmetric(horizontal: WsSpace.s200),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(WsRadius.pill),
                        color: p == page ? c.contentPrimary : (s.active ? c.backgroundTertiary : Colors.transparent),
                      ),
                      child: Center(widthFactor: 1, heightFactor: 1, child: Text('$p', maxLines: 1, softWrap: false, style: WsType.labelMedium.copyWith(color: p == page ? c.backgroundPrimary : c.contentPrimary, fontFeatures: const [FontFeature.tabularFigures()]))),
                    ),
                  ),
        next,
      ]),
    );
  }
}

/// "Show more" paging for feeds and product grids, with a count of what's shown.
class WsLoadMore extends StatelessWidget {
  /// Creates a load-more footer.
  const WsLoadMore({super.key, required this.shown, required this.total, required this.onPressed, this.loading = false, this.noun = 'items', this.tapTargetSize})
      : assert(tapTargetSize == null || tapTargetSize >= 44, 'tapTargetSize must be at least 44');

  /// How many are on screen.
  final int shown;

  /// How many exist.
  final int total;

  /// Loads the next page; the button hides once everything is shown.
  final VoidCallback? onPressed;

  /// Shows the button's loading state.
  final bool loading;

  /// What's being counted: "products", "orders".
  final String noun;

  /// Minimum hit area of the button, passed to [WsButton.tapTargetSize].
  final double? tapTargetSize;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final done = shown >= total;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Text(done ? "You've seen all $total $noun" : 'Showing $shown of $total $noun', style: WsType.paragraphSmall.copyWith(color: c.contentSecondary)),
      const SizedBox(height: WsSpace.s200),
      // The sentence above already says how far along the list is.
      ExcludeSemantics(child: SizedBox(width: _loadMoreBarWidth, child: WsProgressBar(value: total == 0 ? 0 : shown / total))),
      if (!done) ...[
        const SizedBox(height: WsSpace.s400),
        WsButton(label: 'Show more', semanticLabel: 'Show more $noun', onPressed: onPressed, kind: WsButtonKind.secondary, loading: loading, tapTargetSize: tapTargetSize),
      ],
    ]);
  }
}
