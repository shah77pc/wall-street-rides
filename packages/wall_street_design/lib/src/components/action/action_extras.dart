import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../foundation/interaction.dart';
import '../../foundation/selection.dart';
import '../../foundation/theme.dart';
import '../../foundation/tokens.g.dart';
import '../../motion/motion_specs.dart';
import '../../motion/primitives.dart';
import 'buttons.dart';

/// A text link for navigation: standalone ("View order details") or [inline] inside a sentence
/// (place it in a `WidgetSpan`). Use [WsButton] for actions that change state.
class WsLink extends StatelessWidget {
  /// Creates a link; [onPressed] null shows the disabled state.
  const WsLink({
    super.key,
    required this.label,
    required this.onPressed,
    this.external = false,
    this.inline = false,
    this.style,
    this.semanticLabel,
    this.focusNode,
    this.autofocus = false,
    this.tapTargetSize,
  }) : assert(tapTargetSize == null || tapTargetSize >= wsMinTapTarget, 'tapTargetSize must be at least 44');

  /// Describes the destination: "Size guide", "Return policy".
  final String label;

  /// Overrides the spoken label when the visible one needs context, e.g. "See all bestsellers".
  final String? semanticLabel;

  /// Called on tap, Enter or Space. Null disables the link.
  final VoidCallback? onPressed;

  /// Adds an arrow-out icon and an "opens in a new tab" hint.
  final bool external;

  /// Inline links inherit the surrounding paragraph size and stay underlined.
  final bool inline;

  /// Overrides the text style (size only; color comes from the theme).
  final TextStyle? style;

  /// Focus node for keyboard control.
  final FocusNode? focusNode;

  /// Requests focus on first build.
  final bool autofocus;

  /// Minimum hit area of a standalone link in each dimension, at least 44; the text keeps its size,
  /// centered. Null keeps the default 44 by 44. Inline links stay within their line and ignore it.
  final double? tapTargetSize;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final base = style ?? (inline ? WsType.paragraphMedium : WsType.labelMedium);
    return WsPressable(
      onPressed: onPressed,
      semanticLabel: semanticLabel ?? label,
      link: true,
      tooltip: external ? 'Opens in a new tab' : null,
      excludeSemantics: true,
      focusNode: focusNode,
      autofocus: autofocus,
      minSize: inline ? Size.zero : wsTapTargetSize(tapTargetSize),
      borderRadius: BorderRadius.circular(WsRadius.r100),
      // Links are content-primary text, always underlined; hover and press fade to content-secondary.
      // Color alone never marks a link, so they stay recognizable in both themes and to color-blind users.
      builder: (context, s) {
        final color = s.active ? c.contentSecondary : c.contentPrimary;
        return AnimatedOpacity(
          opacity: onPressed == null ? WsOpacity.disabled : 1,
          duration: context.wsDuration(WsDuration.fast),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: inline ? null : 1,
                  overflow: inline ? null : TextOverflow.ellipsis,
                  style: base.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                    fontVariations: const [FontVariation('wght', 600)],
                    decoration: TextDecoration.underline,
                    decorationColor: color,
                  ),
                ),
              ),
              if (external)
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: WsSpace.s100),
                  // Sized with the text, so the arrow keeps pace with the label under text scaling.
                  child: Icon(Icons.north_east_rounded, size: MediaQuery.textScalerOf(context).scale((base.fontSize ?? 14) + 2), color: color),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Slide-to-confirm for weighty, irreversible actions such as placing an order. Keyboard and
/// screen-reader users confirm with Enter, Space or a double tap; a pointer has to slide the thumb,
/// so a stray click never places the order. The thumb starts at the reading start (right in RTL).
class WsSlidingButton extends StatefulWidget {
  /// Creates a slide-to-confirm control.
  const WsSlidingButton({super.key, required this.label, required this.onConfirmed, this.confirmedLabel = 'Done', this.enabled = true, this.focusNode, this.autofocus = false});

  /// Instruction on the track: "Slide to place order".
  final String label;

  /// Called once when the thumb reaches the end (or on keyboard confirm).
  final VoidCallback onConfirmed;

  /// Shown after confirming: "Order placed".
  final String confirmedLabel;

  /// False shows the disabled state.
  final bool enabled;

  /// Focus node for keyboard control.
  final FocusNode? focusNode;

  /// Requests focus on first build.
  final bool autofocus;

  @override
  State<WsSlidingButton> createState() => _WsSlidingButtonState();
}

class _WsSlidingButtonState extends State<WsSlidingButton> with SingleTickerProviderStateMixin {
  static const _height = 56.0;
  static const _thumb = 48.0;
  // Gap between the thumb and the track's edge, the same on every side.
  static const _inset = (_height - _thumb) / 2;
  late final AnimationController _pos = AnimationController(vsync: this);
  bool _confirmed = false;

  @override
  void didUpdateWidget(WsSlidingButton old) {
    super.didUpdateWidget(old);
    // Disabled mid-slide: the thumb returns home instead of staying stranded on the track.
    if (old.enabled && !widget.enabled && !_confirmed && _pos.value > 0) _settle(0);
  }

  @override
  void dispose() {
    _pos.dispose();
    super.dispose();
  }

  // The thumb lands on a critically damped spring that carries the release speed (track widths
  // per second), so it settles without bouncing; under reduced motion it jumps.
  void _settle(double to, {double velocity = 0}) =>
      _pos.animateWith(WsMotion.settle(from: _pos.value, to: to, velocity: velocity, reduceMotion: context.wsReduceMotion));

  void _confirm({double velocity = 0}) {
    if (_confirmed || !widget.enabled) return;
    setState(() => _confirmed = true);
    _settle(1, velocity: velocity);
    SemanticsService.sendAnnouncement(View.of(context), widget.confirmedLabel, Directionality.of(context));
    widget.onConfirmed();
  }

  void _release(DragEndDetails d, double travel) {
    final velocity = travel <= 0 ? 0.0 : (d.primaryVelocity ?? 0) / travel * _forward;
    if (_pos.value > 0.85) {
      _confirm(velocity: velocity);
    } else {
      _settle(0, velocity: velocity);
    }
  }

  // Drags toward the reading end advance the thumb: rightward in LTR, leftward in RTL.
  double get _forward => Directionality.of(context) == TextDirection.rtl ? -1 : 1;

  void _drag(DragUpdateDetails d, double travel) {
    if (travel <= 0) return;
    _pos.value = (_pos.value + d.delta.dx * _forward / travel).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    return LayoutBuilder(builder: (context, box) {
      // Narrower than the thumb leaves nothing to slide; keyboard and screen readers still confirm.
      final travel = box.maxWidth.isFinite ? math.max(0.0, box.maxWidth - _thumb - 2 * _inset) : 0.0;
      final canDrag = widget.enabled && !_confirmed && travel > 0;
      return WsPressable(
        onPressed: widget.enabled && !_confirmed ? _confirm : null,
        semanticLabel: _confirmed ? widget.confirmedLabel : widget.label,
        tooltip: _confirmed ? null : 'Double tap to confirm',
        excludeSemantics: true,
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
        builder: (context, s) => AnimatedOpacity(
          opacity: widget.enabled ? 1 : WsOpacity.disabled,
          duration: context.wsDuration(WsDuration.fast),
          child: AnimatedBuilder(
            animation: _pos,
            // Swallows pointer taps on the track (the pressable would confirm on them); Enter, Space
            // and the screen-reader tap still go through the pressable.
            builder: (context, _) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTap: () {},
              child: Container(
              // At least 56 tall; scaled text that needs more grows the track instead of spilling out.
              constraints: const BoxConstraints(minHeight: _height),
              decoration: BoxDecoration(
                color: _confirmed ? c.contentPrimary : (s.active ? c.borderOpaque : c.backgroundTertiary),
                borderRadius: BorderRadius.circular(WsRadius.pill),
              ),
              child: Stack(
                alignment: AlignmentDirectional.centerStart,
                children: [
                  // The label keeps clear of the thumb at both ends so it never runs underneath it.
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: _thumb + WsSpace.s200),
                    child: Center(
                      heightFactor: 1,
                      child: Opacity(
                        opacity: _confirmed ? 1 : (1 - _pos.value * 1.4).clamp(0.0, 1.0),
                        child: Text(
                          _confirmed ? widget.confirmedLabel : widget.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: WsType.labelLarge.copyWith(color: _confirmed ? c.backgroundPrimary : c.contentPrimary),
                        ),
                      ),
                    ),
                  ),
                  PositionedDirectional(
                    start: _inset + travel * _pos.value,
                    child: GestureDetector(
                      onHorizontalDragUpdate: canDrag ? (d) => _drag(d, travel) : null,
                      onHorizontalDragEnd: canDrag ? (d) => _release(d, travel) : null,
                      // A drag the gesture arena takes away (e.g. a parent scroll) springs back home.
                      onHorizontalDragCancel: canDrag ? () => _settle(0) : null,
                      child: Container(
                        width: _thumb,
                        height: _thumb,
                        decoration: BoxDecoration(color: _confirmed ? c.backgroundPrimary : c.contentPrimary, shape: BoxShape.circle),
                        child: Icon(_confirmed ? Icons.check_rounded : Icons.arrow_forward_rounded, color: _confirmed ? c.contentPrimary : c.backgroundPrimary),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            ),
          ),
        ),
      );
    });
  }
}

/// The selection control or affordance shown in a [WsTile]'s top-right corner.
enum WsTileControl {
  /// Nothing; selection shows through the border only.
  none,

  /// A square check, for choosing several tiles.
  check,

  /// A round radio, for choosing exactly one tile.
  radio,

  /// A chevron, for tiles that navigate.
  chevron,
}

/// A card-shaped option for selections, actions or navigation: leading artwork top-left,
/// a control or badge top-right, then a label and up to two paragraphs. Tiles sit in a grid;
/// a selected tile gets a 2px `border-selected` outline.
class WsTile extends StatelessWidget {
  /// Creates a tile; [onPressed] null shows the disabled state.
  const WsTile({
    super.key,
    required this.label,
    required this.onPressed,
    this.paragraph,
    this.paragraph2,
    this.icon,
    this.leading,
    this.trailingText,
    this.trailing,
    this.control = WsTileControl.none,
    this.selected = false,
    this.focusNode,
    this.autofocus = false,
  });

  /// Option name: "Express".
  final String label;

  /// First detail line: "Tomorrow by 8 pm".
  final String? paragraph;

  /// Second detail line, e.g. a price: "$9.99".
  final String? paragraph2;

  /// Leading icon (24px). Ignored when [leading] is set.
  final IconData? icon;

  /// Any leading artwork, such as a product thumbnail.
  final Widget? leading;

  /// Short text top-right, e.g. "Free".
  final String? trailingText;

  /// Any top-right widget, such as a badge. Shown instead of [control].
  final Widget? trailing;

  /// Selection control shown top-right.
  final WsTileControl control;

  /// Whether this option is chosen.
  final bool selected;

  /// Called when tapped. Null disables (e.g. not available for this address).
  final VoidCallback? onPressed;

  /// Focus node for keyboard control.
  final FocusNode? focusNode;

  /// Requests focus on first build.
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final topRight = trailing ??
        switch (control) {
          WsTileControl.none => null,
          WsTileControl.chevron => Icon(Icons.chevron_right_rounded, size: 20, color: c.contentSecondary),
          WsTileControl.check => WsCheckGlyph(value: selected),
          WsTileControl.radio => WsRadioGlyph(selected: selected),
        };
    return WsPressable(
        onPressed: onPressed,
        button: control == WsTileControl.none || control == WsTileControl.chevron,
        inMutuallyExclusiveGroup: control == WsTileControl.radio,
        checked: control == WsTileControl.check || control == WsTileControl.radio ? selected : null,
        selected: control == WsTileControl.none ? selected : null,
        semanticLabel: [label, paragraph, paragraph2, trailingText].whereType<String>().join(', '),
        excludeSemantics: true,
        focusNode: focusNode,
        autofocus: autofocus,
        borderRadius: BorderRadius.circular(WsRadius.r300),
        builder: (context, s) => AnimatedOpacity(
          opacity: onPressed == null ? WsOpacity.disabled : 1,
          duration: context.wsDuration(WsDuration.fast),
          child: wsPressScale(
            s,
            AnimatedContainer(
              duration: context.wsDuration(WsDuration.fast),
              curve: WsEasing.standard,
              // A 2px border is always reserved (transparent at rest) so selecting a tile never
              // shifts its content; border plus padding keeps the `scale-300` card inset.
              padding: const EdgeInsets.all(WsSpace.s300 - WsSpace.s0),
              decoration: BoxDecoration(
                color: s.active ? c.borderOpaque : c.backgroundTertiary,
                borderRadius: BorderRadius.circular(WsRadius.r300),
                border: Border.all(color: selected ? c.borderSelected : Colors.transparent, width: WsSpace.s0),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (leading != null || icon != null || topRight != null || trailingText != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: WsSpace.s300),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          leading ?? (icon != null ? Icon(icon, size: 24, color: c.contentPrimary) : const SizedBox(height: 24)),
                          // The trailing text takes the free space, end-aligned, so a long or scaled
                          // one ellipsizes instead of overflowing the row.
                          Expanded(
                            child: trailingText == null
                                ? const SizedBox.shrink()
                                : Padding(
                                    padding: const EdgeInsets.only(top: WsSpace.s100),
                                    child: Text(trailingText!, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.end, style: WsType.labelSmall.copyWith(color: c.contentPrimary)),
                                  ),
                          ),
                          if (trailingText != null && topRight != null) const SizedBox(width: WsSpace.s200),
                          // Glyphs are 20px; a 2px nudge centers them on the 24px icon row.
                          if (topRight != null) Padding(padding: const EdgeInsets.only(top: WsSpace.s0), child: topRight),
                        ],
                      ),
                    ),
                  Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: WsType.labelMedium.copyWith(color: c.contentPrimary)),
                  if (paragraph != null)
                    Text(paragraph!, maxLines: 2, overflow: TextOverflow.ellipsis, style: WsType.paragraphSmall.copyWith(color: c.contentSecondary)),
                  if (paragraph2 != null)
                    Text(paragraph2!, maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.paragraphSmall.copyWith(color: c.contentSecondary)),
                ],
              ),
            ),
          ),
        ),
    );
  }
}

/// A primary button that runs itself after a countdown, e.g. "Track order in 5 s", unless the
/// customer acts first. The countdown pauses while hovered or focused so nobody is rushed.
class WsTimedButton extends StatefulWidget {
  /// Creates a self-running button that fires [onPressed] after [duration].
  const WsTimedButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.duration = const Duration(seconds: 5),
    this.paused = false,
    this.focusNode,
    this.autofocus = false,
    this.tapTargetSize,
  }) : assert(tapTargetSize == null || tapTargetSize >= wsMinTapTarget, 'tapTargetSize must be at least 44');

  /// Action: "Track order". The remaining seconds are appended.
  final String label;

  /// Called when pressed or when the countdown ends.
  final VoidCallback onPressed;

  /// Countdown length.
  final Duration duration;

  /// Holds the countdown, e.g. while a dialog is open.
  final bool paused;

  /// Focus node for keyboard control. Focus holds the countdown.
  final FocusNode? focusNode;

  /// Requests focus on first build, which holds the countdown until focus leaves.
  final bool autofocus;

  /// Minimum hit area in each dimension, at least 44; the painted button keeps its size, centered.
  /// Null keeps the default 44 by 44.
  final double? tapTargetSize;

  @override
  State<WsTimedButton> createState() => _WsTimedButtonState();
}

class _WsTimedButtonState extends State<WsTimedButton> with SingleTickerProviderStateMixin {
  late final AnimationController _t = AnimationController(vsync: this, duration: widget.duration)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed && !_fired) _fire();
    });
  bool _fired = false;
  bool _hovered = false;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    // A zero-length countdown completes synchronously; defer it so onPressed never runs while the
    // tree is still building.
    if (widget.duration == Duration.zero) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _sync();
      });
    } else {
      _sync();
    }
  }

  @override
  void didUpdateWidget(WsTimedButton old) {
    super.didUpdateWidget(old);
    // A running countdown keeps the length it started with until restarted, so stop it and let
    // _sync resume it at the new length from where it is.
    if (old.duration != widget.duration) {
      _t
        ..stop()
        ..duration = widget.duration;
      // Shortened to zero, the countdown would complete inside this build; finish it after the frame.
      if (widget.duration == Duration.zero) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _sync();
        });
        return;
      }
    }
    _sync();
  }

  void _hover(bool on) {
    _hovered = on;
    _sync();
  }

  void _focus(bool on) {
    _focused = on;
    _sync();
  }

  void _sync() {
    if (_fired) return;
    if (widget.paused || _hovered || _focused) {
      _t.stop();
    } else if (!_t.isAnimating) {
      _t.forward();
    }
  }

  void _fire() {
    _fired = true;
    _t.stop();
    widget.onPressed();
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = wsButtonColors(context, WsButtonKind.primary);
    // Focus anywhere inside (the pressable's own node) holds the countdown, as does hover.
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: _focus,
      child: AnimatedBuilder(
        animation: _t,
        builder: (context, _) {
          final left = (widget.duration.inMilliseconds * (1 - _t.value) / 1000).ceil();
          return WsPressable(
            onPressed: _fired ? null : _fire,
            onHoverChanged: _hover,
            semanticLabel: _fired ? widget.label : '${widget.label} in $left ${left == 1 ? 'second' : 'seconds'}',
            excludeSemantics: true,
            focusNode: widget.focusNode,
            autofocus: widget.autofocus,
            minSize: wsTapTargetSize(widget.tapTargetSize),
            builder: (context, s) => wsPressScale(
              s,
              ClipRRect(
                borderRadius: BorderRadius.circular(WsRadius.pill),
                child: AnimatedContainer(
                  duration: context.wsDuration(WsDuration.fast),
                  curve: WsEasing.standard,
                  // At least 48 tall; scaled text that needs more grows the button instead of clipping.
                  constraints: const BoxConstraints(minHeight: 48),
                  color: s.active ? colors.hover : colors.fill,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // The elapsed part of the countdown, filling from the reading start; under
                      // reduced motion only the number changes.
                      if (!context.wsReduceMotion)
                        Positioned.fill(
                          child: FractionallySizedBox(
                            alignment: AlignmentDirectional.centerStart,
                            widthFactor: _t.value,
                            child: ColoredBox(color: colors.fg.withValues(alpha: 0.18)),
                          ),
                        ),
                      Center(
                        heightFactor: 1,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: WsSpace.s400),
                          child: Text(
                            _fired ? widget.label : '${widget.label} in $left s',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: WsType.labelMedium.copyWith(color: colors.fg, fontFeatures: const [FontFeature.tabularFigures()]),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// One step of a [WsBreadcrumbs] trail.
@immutable
class WsBreadcrumb {
  /// Creates a crumb; leave [onPressed] null for the current page.
  const WsBreadcrumb(this.label, {this.onPressed});

  /// Page name: "Men", "Shoes".
  final String label;

  /// Null for the current page (the last crumb).
  final VoidCallback? onPressed;
}

/// Shows where a page sits in the catalog, e.g. Men > Shoes > Running, with links back up.
class WsBreadcrumbs extends StatelessWidget {
  /// Creates a breadcrumb trail.
  const WsBreadcrumbs({super.key, required this.items});

  /// From the top level down; the last item is the current page.
  final List<WsBreadcrumb> items;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    return Semantics(
      container: true,
      label: 'Breadcrumb',
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          // Each separator travels with the crumb after it, so a wrapped trail never ends a line on a
          // dangling chevron or starts the next line without one.
          for (var i = 0; i < items.length; i++)
            Row(mainAxisSize: MainAxisSize.min, children: [
            if (i > 0) ExcludeSemantics(child: Icon(Icons.chevron_right_rounded, size: WsSpace.s400, color: c.contentSecondary)),
            // Flexible bounds each label to the line width, so a long crumb wraps instead of
            // overflowing the row that holds it with its separator.
            if (i == items.length - 1)
              Flexible(child: Semantics(
                container: true,
                label: '${items[i].label}, current page',
                excludeSemantics: true,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: wsMinTapTarget),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: WsSpace.s100),
                    child: Center(widthFactor: 1, heightFactor: 1, child: Text(items[i].label, style: WsType.labelSmall.copyWith(color: c.contentPrimary))),
                  ),
                ),
              ))
            else
              // Ancestors are links: underlined at rest so color is never the only cue, and they
              // brighten to content-primary on hover.
              Flexible(child: WsPressable(
                onPressed: items[i].onPressed,
                semanticLabel: items[i].label,
                link: true,
                excludeSemantics: true,
                minSize: const Size(0, wsMinTapTarget),
                borderRadius: BorderRadius.circular(WsRadius.r100),
                builder: (context, s) {
                  final color = s.active ? c.contentPrimary : c.contentSecondary;
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: WsSpace.s100),
                    child: Text(
                      items[i].label,
                      style: WsType.labelSmall.copyWith(color: color, decoration: TextDecoration.underline, decorationColor: color),
                    ),
                  );
                },
              )),
            ]),
        ],
      ),
    );
  }
}

/// Dots with previous and next arrows for paging through a carousel, such as product photos or
/// hero promos.
class WsPageControls extends StatelessWidget {
  /// Creates page controls for [count] pages with [index] showing.
  const WsPageControls({super.key, required this.count, required this.index, required this.onChanged, this.showArrows = true, this.tapTargetSize})
      : assert(tapTargetSize == null || tapTargetSize >= wsMinTapTarget, 'tapTargetSize must be at least 44');

  /// Number of pages.
  final int count;

  /// Current page, zero-based.
  final int index;

  /// Called with the page to show.
  final ValueChanged<int> onChanged;

  /// Shows previous and next buttons around the dots.
  final bool showArrows;

  /// Minimum hit area of the previous and next buttons, at least 44; null keeps 44 by 44. The
  /// arrows keep their painted size.
  final double? tapTargetSize;

  @override
  Widget build(BuildContext context) {
    // Nothing to page through; an out-of-range index shows (and pages from) the nearest page.
    if (count <= 0) return const SizedBox.shrink();
    final c = context.ws;
    final index = this.index.clamp(0, count - 1);
    final prev = index > 0 ? () => onChanged(index - 1) : null;
    final next = index < count - 1 ? () => onChanged(index + 1) : null;
    // Screen readers adjust the dots like a slider (swipe up or down); pointers can tap a dot.
    final dots = Semantics(
      container: true,
      label: 'Page',
      value: '${index + 1} of $count',
      increasedValue: next == null ? null : '${index + 2} of $count',
      decreasedValue: prev == null ? null : '$index of $count',
      onIncrease: next,
      onDecrease: prev,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < count; i++)
            MouseRegion(
              cursor: i == index ? SystemMouseCursors.basic : SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: i == index ? null : () => onChanged(i),
                child: Padding(
                  // Vertical padding brings each dot's hit area to the minimum tap height.
                  // Dots are 8px (s200), the current one a 20px pill (s500), with an 8px gap.
                  padding: const EdgeInsets.symmetric(horizontal: WsSpace.s100, vertical: (wsMinTapTarget - WsSpace.s200) / 2),
                  child: AnimatedContainer(
                    duration: context.wsDuration(WsDuration.fast),
                    curve: WsEasing.standard,
                    width: i == index ? WsSpace.s500 : WsSpace.s200,
                    height: WsSpace.s200,
                    decoration: BoxDecoration(color: i == index ? c.contentPrimary : c.contentTertiary, borderRadius: BorderRadius.circular(WsRadius.pill)),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    if (!showArrows) return dots;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        WsIconButton(icon: Icons.chevron_left_rounded, semanticLabel: 'Previous page', size: WsButtonSize.small, onPressed: prev, tapTargetSize: tapTargetSize),
        const SizedBox(width: WsSpace.s200),
        dots,
        const SizedBox(width: WsSpace.s200),
        WsIconButton(icon: Icons.chevron_right_rounded, semanticLabel: 'Next page', size: WsButtonSize.small, onPressed: next, tapTargetSize: tapTargetSize),
      ],
    );
  }
}
