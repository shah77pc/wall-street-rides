import 'dart:ui' show lerpDouble;

import 'package:flutter/widgets.dart';

import '../foundation/interaction.dart';
import '../foundation/theme.dart';
import '../foundation/tokens.g.dart';
import 'motion_specs.dart';

/// Brings [child] in with a fade plus a small rise ([offset]) or scale ([scale]), and takes it
/// out again when [visible] turns false.
///
/// It enters on first build (unless [animateOnMount] is false) and whenever [visible] turns true,
/// with [spec]'s enter duration and curve after [delay]; it leaves with the exit duration and
/// curve, never delayed. The child keeps its layout space while hidden, ignores pointers and
/// drops out of semantics as soon as it starts to leave, so a tap during the exit acts on what
/// remains. While hidden it also leaves keyboard focus traversal, and a focused control inside it
/// gives up focus, so Tab never lands on something invisible. Under reduced motion only the fade
/// remains, at `duration-instant`.
///
/// ```dart
/// WsAppear(child: WsBanner(...))                     // fade up 8px, duration-moderate
/// WsAppear.scale(child: confirmationCard)            // scale in from 96%
/// WsAppear.fade(visible: showHint, child: hint)      // plain fade, duration-fast
/// ```
class WsAppear extends StatefulWidget {
  /// Fades [child] up from [offset] (8px below by default).
  const WsAppear({
    super.key,
    required this.child,
    this.visible = true,
    this.animateOnMount = true,
    this.spec = WsMotion.enter,
    this.offset = const Offset(0, WsMotion.riseDistance),
    this.scale = 1,
    this.delay = Duration.zero,
    this.alignment = Alignment.center,
  });

  /// Scales [child] in from [scale] (96% by default) while it fades in.
  const WsAppear.scale({
    super.key,
    required this.child,
    this.visible = true,
    this.animateOnMount = true,
    this.spec = WsMotion.enter,
    this.scale = WsMotion.scaleFrom,
    this.delay = Duration.zero,
    this.alignment = Alignment.center,
  }) : offset = Offset.zero;

  /// Fades [child] in place, with `duration-fast` by default.
  const WsAppear.fade({
    super.key,
    required this.child,
    this.visible = true,
    this.animateOnMount = true,
    this.spec = WsMotion.fade,
    this.delay = Duration.zero,
  })  : offset = Offset.zero,
        scale = 1,
        alignment = Alignment.center;

  /// The content.
  final Widget child;

  /// Shown or hidden. Changing it plays the enter or the exit.
  final bool visible;

  /// Plays the enter on first build. False starts in the [visible] state without animating.
  final bool animateOnMount;

  /// Timing and curves. [WsMotion.enter] by default.
  final WsMotionSpec spec;

  /// Where the child starts, in logical pixels relative to its resting place, and where it
  /// returns to on exit. Point it from where the element lives: `Offset(0, 8)` rises from below,
  /// `Offset(0, -8)` drops from a top bar.
  final Offset offset;

  /// The scale the child starts from and returns to; 1 for no scale.
  final double scale;

  /// Wait before the enter starts. Exits never wait. Ignored under reduced motion.
  final Duration delay;

  /// The origin of [scale].
  final Alignment alignment;

  @override
  State<WsAppear> createState() => _WsAppearState();
}

class _WsAppearState extends State<WsAppear> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, value: widget.visible && !widget.animateOnMount ? 1 : 0);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (widget.visible && widget.animateOnMount) _show();
  }

  @override
  void didUpdateWidget(WsAppear old) {
    super.didUpdateWidget(old);
    if (widget.visible == old.visible) return;
    widget.visible ? _show() : _hide();
  }

  void _show() {
    final spec = widget.spec.resolve(context);
    // A negative delay (a negative stagger step) counts as none.
    final delay = spec.isReduced || widget.delay.isNegative ? Duration.zero : widget.delay;
    final total = delay + spec.duration;
    if (total == Duration.zero) {
      _c.value = 1;
      return;
    }
    // The delay is the front of one timeline, so no timer outlives the widget.
    final start = delay.inMicroseconds / total.inMicroseconds;
    _c.animateTo(1, duration: total, curve: start == 0 ? spec.curve : Interval(start, 1, curve: spec.curve));
  }

  void _hide() {
    final spec = widget.spec.resolve(context);
    _c.animateBack(0, duration: spec.exitDuration, curve: spec.exitCurve);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final moves = widget.spec.resolve(context).moves;
    final hidden = !widget.visible;
    return IgnorePointer(
      ignoring: hidden,
      child: ExcludeFocus(
        excluding: hidden,
        child: ExcludeSemantics(
          excluding: hidden,
          child: AnimatedBuilder(
            animation: _c,
            child: widget.child,
            builder: (context, child) {
              final t = _c.value;
              // The transforms stay in the tree at rest (as identities) so the child keeps its state.
              return Opacity(
                opacity: t.clamp(0.0, 1.0),
                child: Transform.translate(
                  offset: moves ? widget.offset * (1 - t) : Offset.zero,
                  child: Transform.scale(
                    scale: moves ? lerpDouble(widget.scale, 1, t)! : 1,
                    alignment: widget.alignment,
                    child: child,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Staggers the first appearance of the [WsStaggerItem]s below it, in reading order: item `i`
/// starts `i` x [step] after the first, and items from [maxItems] on start with the last
/// staggered one, so a long list finishes as quickly as a short one
/// (`(maxItems - 1) * step + spec.duration`, 450ms by default).
///
/// Only items built in the stagger's first frame take part. Items that mount later (scrolled into
/// a lazy list, or added afterwards) and items seen before (scrolled away and back) appear without
/// animation. To replay the entrance, for example for new search results, give the [WsStagger] a
/// new key. Exits never stagger. Under reduced motion every item fades in at once.
///
/// ```dart
/// WsStagger(child: Column(children: WsStagger.items([for (final o in orders) OrderRow(o)])))
///
/// WsStagger(
///   child: GridView.builder(
///     itemBuilder: (context, i) => WsStaggerItem(index: i, id: products[i].id, child: ProductTile(products[i])),
///   ),
/// )
/// ```
class WsStagger extends StatefulWidget {
  /// Creates a stagger scope around [child].
  const WsStagger({
    super.key,
    required this.child,
    this.step = WsMotion.staggerStep,
    this.maxItems = WsMotion.staggerMaxItems,
    this.spec = WsMotion.enter,
    this.offset = const Offset(0, WsMotion.riseDistance),
    this.scale = 1,
  });

  /// The subtree holding the [WsStaggerItem]s, in any layout.
  final Widget child;

  /// Delay between consecutive items: `duration-stagger` (30ms).
  final Duration step;

  /// How many items stagger; later ones start with the last of them. 6 by default.
  final int maxItems;

  /// Each item's enter: [WsMotion.enter] by default.
  final WsMotionSpec spec;

  /// Where each item rises from; see [WsAppear.offset].
  final Offset offset;

  /// The scale each item grows from; see [WsAppear.scale].
  final double scale;

  /// Wraps each of [children] in a [WsStaggerItem] numbered in order, identified by its key
  /// when it has one.
  static List<Widget> items(List<Widget> children) => [
        for (var i = 0; i < children.length; i++) WsStaggerItem(index: i, id: children[i].key, child: children[i]),
      ];

  @override
  State<WsStagger> createState() => _WsStaggerState();
}

class _WsStaggerState extends State<WsStagger> {
  final Set<Object> _seen = <Object>{};
  bool _entering = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _entering = false);
  }

  // The delay for a newly built item, or null when it should appear without animating.
  Duration? _admit(int index, Object id) {
    final firstTime = _seen.add(id);
    if (!firstTime || !_entering) return null;
    return WsMotion.staggerDelay(index, step: widget.step, maxItems: widget.maxItems);
  }

  @override
  Widget build(BuildContext context) => _WsStaggerScope(state: this, child: widget.child);
}

class _WsStaggerScope extends InheritedWidget {
  const _WsStaggerScope({required this.state, required super.child});

  final _WsStaggerState state;

  // Items read the scope once, when they first build.
  @override
  bool updateShouldNotify(_WsStaggerScope old) => false;
}

/// One item of a [WsStagger]: fades up after its turn on the stagger's first frame, and otherwise
/// shows its [child] as is. Without a [WsStagger] above it, it shows the child as is.
class WsStaggerItem extends StatefulWidget {
  /// Creates a staggered item at [index] in reading order.
  const WsStaggerItem({super.key, required this.index, this.id, required this.child});

  /// Position in reading order (top to bottom, then start to end in a grid row).
  final int index;

  /// Identity of the item across rebuilds and scrolling, such as an order number. Defaults to
  /// [index]. An item whose id was seen before never animates again.
  final Object? id;

  /// The item.
  final Widget child;

  @override
  State<WsStaggerItem> createState() => _WsStaggerItemState();
}

class _WsStaggerItemState extends State<WsStaggerItem> {
  _WsStaggerScope? _scope;
  Duration? _delay;
  bool _admitted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_admitted) return;
    _admitted = true;
    _scope = context.getInheritedWidgetOfExactType<_WsStaggerScope>();
    _delay = _scope?.state._admit(widget.index, widget.id ?? widget.index);
  }

  @override
  Widget build(BuildContext context) {
    final stagger = _scope?.state.widget;
    if (stagger == null) return widget.child;
    return WsAppear(
      animateOnMount: _delay != null,
      delay: _delay ?? Duration.zero,
      spec: stagger.spec,
      offset: stagger.offset,
      scale: stagger.scale,
      child: widget.child,
    );
  }
}

/// A calm attention ring: one ring leaves the edge of [child], grows by [spread] and fades out
/// over `duration-pulse` on a decelerating curve, then rests until the next one
/// ([WsMotion.pulsePeriod], 2.4s). Use it for live state (pass `context.ws.positive`) and, with
/// [repeat] false, for a single "this just changed" cue.
///
/// The ring paints outside the child's box, so leave [spread] of room around it. Under reduced
/// motion the ring stops; [restingRing] then shows a static ring instead so live state stays
/// visible. Nothing ever blinks: one ring takes 1.6s.
class WsPulse extends StatefulWidget {
  /// Creates a pulse around [child].
  const WsPulse({
    super.key,
    required this.child,
    this.active = true,
    this.repeat = true,
    this.trigger,
    this.color,
    this.borderRadius,
    this.spread = WsSpace.s300,
    this.strokeWidth = 2,
    this.restingRing = true,
  });

  /// The element the ring surrounds.
  final Widget child;

  /// Pulses while true. False removes the ring.
  final bool active;

  /// One ring every [WsMotion.pulsePeriod] while [active]. False plays a single ring when it
  /// becomes active and each time [trigger] changes.
  final bool repeat;

  /// With [repeat] false, each new value plays one more ring (a bag count, an order id).
  final Object? trigger;

  /// Ring color. `accent` by default; pass `positive` for live delivery state.
  final Color? color;

  /// Corner radius of the ring for rectangular children; null draws a circle around the child.
  final BorderRadius? borderRadius;

  /// How far the ring travels beyond the child's edge: 12px (`scale-300`).
  final double spread;

  /// Ring stroke width.
  final double strokeWidth;

  /// Under reduced motion, a static ring 4px outside the child while [active] and [repeat].
  final bool restingRing;

  @override
  State<WsPulse> createState() => _WsPulseState();
}

class _WsPulseState extends State<WsPulse> with SingleTickerProviderStateMixin {
  // The controller runs one period; the ring uses the first `duration-pulse` of it.
  late final AnimationController _c = AnimationController(vsync: this, duration: WsMotion.pulsePeriod);

  // A single ring (repeat: false) plays once on mount; later rings need a new trigger.
  bool _playedOnce = false;

  bool get _reduced => context.wsReduceMotion;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync(restart: false);
  }

  @override
  void didUpdateWidget(WsPulse old) {
    super.didUpdateWidget(old);
    final retrigger = !widget.repeat && (widget.trigger != old.trigger || (widget.active && !old.active));
    _sync(restart: retrigger || widget.repeat != old.repeat);
  }

  void _sync({required bool restart}) {
    if (!widget.active || _reduced) {
      _c.stop();
      _c.value = 0;
      return;
    }
    if (widget.repeat) {
      if (!_c.isAnimating) _c.repeat();
    } else if (restart || (!_c.isAnimating && _c.value == 0 && !_playedOnce)) {
      _playedOnce = true;
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? context.ws.accent;
    final resting = widget.active && widget.repeat && widget.restingRing && _reduced;
    return CustomPaint(
      painter: _WsRingPainter(
        progress: _c,
        color: color,
        spread: widget.spread,
        strokeWidth: widget.strokeWidth,
        borderRadius: widget.borderRadius,
        resting: resting,
      ),
      child: widget.child,
    );
  }
}

class _WsRingPainter extends CustomPainter {
  _WsRingPainter({required this.progress, required this.color, required this.spread, required this.strokeWidth, required this.borderRadius, required this.resting})
      : super(repaint: progress);

  final AnimationController progress;
  final Color color;
  final double spread;
  final double strokeWidth;
  final BorderRadius? borderRadius;
  final bool resting;

  // The ring's share of each period: duration-pulse of pulsePeriod.
  static final double _ringShare = WsDuration.pulse.inMicroseconds / WsMotion.pulsePeriod.inMicroseconds;

  // The resting ring sits just outside the child (scale-100).
  static const double _restingGap = WsSpace.s100;

  @override
  void paint(Canvas canvas, Size size) {
    double grow;
    double alpha;
    if (resting) {
      grow = _restingGap;
      alpha = 1;
    } else {
      final t = progress.value / _ringShare;
      // Stopped at zero means no pulse; a running pulse at zero is a ring leaving the edge.
      if ((!progress.isAnimating && progress.value == 0) || t >= 1) return;
      final e = WsMotion.pulse.curve.transform(t);
      grow = spread * e;
      alpha = 1 - e;
    }
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..color = color.withValues(alpha: color.a * alpha);
    final rect = (Offset.zero & size).inflate(grow + strokeWidth / 2);
    if (borderRadius == null) {
      canvas.drawCircle(rect.center, rect.longestSide / 2, paint);
    } else {
      final r = borderRadius!;
      final g = grow + strokeWidth / 2;
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          rect,
          topLeft: r.topLeft + Radius.circular(g),
          topRight: r.topRight + Radius.circular(g),
          bottomLeft: r.bottomLeft + Radius.circular(g),
          bottomRight: r.bottomRight + Radius.circular(g),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_WsRingPainter old) =>
      old.color != color || old.spread != spread || old.strokeWidth != strokeWidth || old.borderRadius != borderRadius || old.resting != resting || old.progress != progress;
}

/// Press feedback by scale: [child] settles to [scale] (98%) in `duration-instant` while
/// [pressed], and returns in `duration-fast`, both on `easing-standard`. Under reduced motion it
/// never scales; the control's color change carries the press alone.
///
/// Pair it with the fill change a control already makes. With [WsPressable], use [wsPressScale]
/// in the builder.
class WsPressScale extends StatelessWidget {
  /// Creates press feedback around [child].
  const WsPressScale({super.key, required this.pressed, required this.child, this.scale = WsMotion.pressScale, this.alignment = Alignment.center});

  /// Whether a pointer is down on the control.
  final bool pressed;

  /// The control's visual.
  final Widget child;

  /// The pressed scale: 98% by default. Keep it subtle; large controls look best at 99%.
  final double scale;

  /// The origin of the scale.
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final spec = WsMotion.press.resolve(context);
    return AnimatedScale(
      scale: pressed && spec.moves ? scale : 1,
      alignment: alignment,
      duration: pressed ? spec.duration : spec.exitDuration,
      curve: pressed ? spec.curve : spec.exitCurve,
      child: child,
    );
  }
}

/// Press feedback for a [WsPressable] builder: scales [child] while [state] is pressed. See
/// [WsPressScale].
///
/// ```dart
/// WsPressable(
///   onPressed: open,
///   builder: (context, state) => wsPressScale(state, ProductTile(product, hovered: state.hovered)),
/// )
/// ```
Widget wsPressScale(WsInteraction state, Widget child, {double scale = WsMotion.pressScale}) =>
    WsPressScale(pressed: state.pressed, scale: scale, child: child);
