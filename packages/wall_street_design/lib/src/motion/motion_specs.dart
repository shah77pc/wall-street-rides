import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';

import '../foundation/theme.dart';
import '../foundation/tokens.g.dart';

/// What a [WsMotionSpec] becomes when the system asks to reduce motion.
enum WsReducedMotion {
  /// An instant change: zero duration. For motion whose end state reads well without the
  /// journey: sheet snaps, expand and collapse, number rolls, the theme morph, camera moves.
  cut,

  /// A `duration-instant` crossfade with no movement and no scale. For changes where a cut would
  /// be jarring or where the change itself must stay visible: elements arriving and leaving,
  /// page and content swaps, press and hover feedback.
  fade,
}

/// One named motion: how long it runs and on which curve, on the way in and on the way out, and
/// what it becomes under reduced motion.
///
/// Read the named specs from [WsMotion]; call [resolve] with the widget's context right before
/// animating so reduced motion applies:
///
/// ```dart
/// final spec = WsMotion.enter.resolve(context);
/// controller.animateTo(1, duration: spec.duration, curve: spec.curve);
/// ```
///
/// When the exit plays by running an animation backwards (a route pop, an outgoing
/// [AnimatedSwitcher] child, `CurvedAnimation.reverseCurve`), use [reverseCurve], not
/// [exitCurve]: the curve is applied to a value that runs from 1 to 0, so it must be flipped to
/// keep its shape in time.
@immutable
class WsMotionSpec {
  /// Creates a spec. [exitDuration] and [exitCurve] default to [duration] and [curve].
  const WsMotionSpec({
    required this.duration,
    required this.curve,
    Duration? exitDuration,
    Curve? exitCurve,
    this.reduced = WsReducedMotion.cut,
  })  : _exitDuration = exitDuration,
        _exitCurve = exitCurve,
        isReduced = false;

  const WsMotionSpec._reduced({required this.duration, required this.curve, required this.reduced})
      : _exitDuration = null,
        _exitCurve = null,
        isReduced = true;

  /// How long the motion runs on the way in (or for a change that stays on screen).
  final Duration duration;

  /// The curve on the way in, in time order.
  final Curve curve;

  final Duration? _exitDuration;
  final Curve? _exitCurve;

  /// How long the motion runs on the way out. Exits run about two thirds of their enter.
  Duration get exitDuration => _exitDuration ?? duration;

  /// The curve on the way out, in time order. Use it with `animateTo` / `animateBack`, whose
  /// curves always run forward in time.
  Curve get exitCurve => _exitCurve ?? curve;

  /// [exitCurve] for an animation that plays the exit by running backwards from 1 to 0, such as
  /// `CurvedAnimation(reverseCurve: spec.reverseCurve)`, a route pop, or an outgoing
  /// [AnimatedSwitcher] child. It is [exitCurve] flipped, so an exit that accelerates away still
  /// accelerates away when played in reverse.
  Curve get reverseCurve => exitCurve.flipped;

  /// What this spec becomes under reduced motion.
  final WsReducedMotion reduced;

  /// True for the reduced form returned by [resolve] and [reducedForm]. Primitives drop every
  /// offset and scale when it is set and keep only opacity.
  final bool isReduced;

  /// Whether the motion may move or scale things. False in the reduced form.
  bool get moves => !isReduced;

  /// This spec under reduced motion: zero duration for [WsReducedMotion.cut], or a
  /// `duration-instant` crossfade on `easing-standard` for [WsReducedMotion.fade].
  WsMotionSpec get reducedForm {
    if (isReduced) return this;
    return switch (reduced) {
      WsReducedMotion.cut => WsMotionSpec._reduced(duration: Duration.zero, curve: WsEasing.linear, reduced: reduced),
      WsReducedMotion.fade => WsMotionSpec._reduced(duration: WsDuration.instant, curve: WsEasing.standard, reduced: reduced),
    };
  }

  /// This spec, or its [reducedForm] when the system asks to reduce motion
  /// (`MediaQuery.disableAnimations`). Call it in `build` or right before animating, never once in
  /// `initState`, so a change to the setting takes effect.
  WsMotionSpec resolve(BuildContext context) => resolveFor(reduceMotion: context.wsReduceMotion);

  /// This spec, or its [reducedForm] when [reduceMotion] is true.
  WsMotionSpec resolveFor({required bool reduceMotion}) => reduceMotion ? reducedForm : this;

  /// A copy with the given fields replaced.
  WsMotionSpec copyWith({Duration? duration, Curve? curve, Duration? exitDuration, Curve? exitCurve, WsReducedMotion? reduced}) {
    return WsMotionSpec(
      duration: duration ?? this.duration,
      curve: curve ?? this.curve,
      exitDuration: exitDuration ?? _exitDuration,
      exitCurve: exitCurve ?? _exitCurve,
      reduced: reduced ?? this.reduced,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is WsMotionSpec &&
      other.duration == duration &&
      other.curve == curve &&
      other.exitDuration == exitDuration &&
      other.exitCurve == exitCurve &&
      other.reduced == reduced &&
      other.isReduced == isReduced;

  @override
  int get hashCode => Object.hash(duration, curve, exitDuration, exitCurve, reduced, isReduced);

  @override
  String toString() => 'WsMotionSpec(${duration.inMilliseconds}ms in, ${exitDuration.inMilliseconds}ms out, ${reduced.name}${isReduced ? ', reduced' : ''})';
}

/// Never runs: already at [_to] with no velocity. What a settle becomes under reduced motion.
class _WsJumpSimulation extends Simulation {
  _WsJumpSimulation(this._to);

  final double _to;

  @override
  double x(double time) => _to;

  @override
  double dx(double time) => 0;

  @override
  bool isDone(double time) => true;
}

/// The Wall Street motion catalog: every named motion, tied to the `duration` and `easing`
/// tokens, plus the springs, distances and choreography numbers the motion guide uses.
///
/// Pick the spec by the change it explains, not by how it looks:
///
/// | Change | Spec |
/// | --- | --- |
/// | A control is pressed | [press] |
/// | A pointer rests on a control | [hover] |
/// | Something fades without moving; tab content swaps | [fade] |
/// | An element arrives (toast, modal, card, row) | [enter] |
/// | An element leaves on its own | [exit] |
/// | A value on screen changed and needs a glance | [emphasize] |
/// | A section opens or closes | [expand] |
/// | A bottom sheet snaps | [sheet], then [settleSpring] / [flingSpring] after a drag |
/// | A page rises as a sheet (bag, support chat) | [sheetRise] |
/// | A page is pushed or popped | [page] |
/// | Unrelated content replaces content in place | [fadeThrough] |
/// | Content moves along a navigation axis | [sharedAxis] |
/// | Price or ETA digits change | [number] |
/// | The map camera moves | [camera] |
/// | The theme takes a product's color | [themeMorph] |
/// | A card grows into its product sheet | [grow] |
/// | Live state (the vehicle ring) | [pulse] every [pulsePeriod] |
/// | The vehicle moves to the next estimate | [glide] |
abstract final class WsMotion {
  /// Press feedback: `duration-instant` down, `duration-fast` back up, `easing-standard`; the
  /// fill darkens and the control scales to [pressScale]. Reduced: the color change only.
  static const WsMotionSpec press = WsMotionSpec(
    duration: WsDuration.instant,
    curve: WsEasing.standard,
    exitDuration: WsDuration.fast,
    reduced: WsReducedMotion.fade,
  );

  /// Hover glow and hover fills: `duration-fast`, `easing-standard`. Reduced: an instant fade.
  static const WsMotionSpec hover = WsMotionSpec(duration: WsDuration.fast, curve: WsEasing.standard, reduced: WsReducedMotion.fade);

  /// A plain fade, and the crossfade of tab content (the tab bar and map stay still):
  /// `duration-fast`, `easing-standard`. Reduced: kept at `duration-instant`.
  static const WsMotionSpec fade = WsMotionSpec(duration: WsDuration.fast, curve: WsEasing.standard, reduced: WsReducedMotion.fade);

  /// An element arriving (fade up, scale in, toast, modal): `duration-moderate` on
  /// `easing-enter`; it leaves in `duration-fast` on `easing-exit`. Reduced: fade only.
  static const WsMotionSpec enter = WsMotionSpec(
    duration: WsDuration.moderate,
    curve: WsEasing.enter,
    exitDuration: WsDuration.fast,
    exitCurve: WsEasing.exit,
    reduced: WsReducedMotion.fade,
  );

  /// An element leaving on its own (toast timeout, a removed row): `duration-fast` on
  /// `easing-exit`. Exits never stagger. Reduced: an instant fade.
  static const WsMotionSpec exit = WsMotionSpec(duration: WsDuration.fast, curve: WsEasing.exit, reduced: WsReducedMotion.fade);

  /// A value on screen changed and deserves a glance (a bag count, a price that dropped):
  /// `duration-moderate`, `easing-standard`. Reduced: the color change only.
  static const WsMotionSpec emphasize = WsMotionSpec(duration: WsDuration.moderate, curve: WsEasing.standard, reduced: WsReducedMotion.fade);

  /// Expand and collapse (accordion, a timeline opening, list reorder): `duration-moderate`,
  /// `easing-standard`. Reduced: instant.
  static const WsMotionSpec expand = WsMotionSpec(duration: WsDuration.moderate, curve: WsEasing.standard);

  /// A bottom sheet snapping between peek, half and full: `duration-sheet`, `easing-sheet`. After
  /// a drag, settle with [settle] instead. Reduced: instant.
  static const WsMotionSpec sheet = WsMotionSpec(duration: WsDuration.sheet, curve: WsEasing.sheet);

  /// A page that rises from the bottom edge like a sheet (bag, support chat): `duration-sheet` on
  /// `easing-sheet`; it drops away in `duration-fast` on `easing-exit`. Reduced: an instant fade.
  static const WsMotionSpec sheetRise = WsMotionSpec(
    duration: WsDuration.sheet,
    curve: WsEasing.sheet,
    exitDuration: WsDuration.fast,
    exitCurve: WsEasing.exit,
    reduced: WsReducedMotion.fade,
  );

  /// The default page push and pop (a shared-axis X move): `duration-moderate`,
  /// `easing-standard`, the same both ways because a pop also brings a page in. Reduced: an
  /// instant fade.
  static const WsMotionSpec page = WsMotionSpec(duration: WsDuration.moderate, curve: WsEasing.standard, reduced: WsReducedMotion.fade);

  /// Unrelated content replacing content in place: the old content fades out over the first
  /// [handoff] of `duration-moderate`, then the new content fades in and settles from
  /// [fadeThroughScale]. `easing-standard`. Reduced: an instant fade.
  static const WsMotionSpec fadeThrough = WsMotionSpec(duration: WsDuration.moderate, curve: WsEasing.standard, reduced: WsReducedMotion.fade);

  /// Content moving along a navigation axis (steps of a flow on X, a list to its detail on Y,
  /// parent to child on Z): both contents shift by [axisDistance] (or scale on Z) while they hand
  /// off at [handoff]. `duration-moderate`, `easing-standard`. Reduced: an instant fade.
  static const WsMotionSpec sharedAxis = WsMotionSpec(duration: WsDuration.moderate, curve: WsEasing.standard, reduced: WsReducedMotion.fade);

  /// ETA and price digits rolling to a new value: `duration-number`, `easing-standard`. Reduced:
  /// an instant swap.
  static const WsMotionSpec number = WsMotionSpec(duration: WsDuration.number, curve: WsEasing.standard);

  /// The map camera fitting a route or flying to the vehicle: up to `duration-camera` on
  /// `easing-morph`; shorter moves take less (see `wsCameraDuration`). Reduced: an instant jump.
  static const WsMotionSpec camera = WsMotionSpec(duration: WsDuration.camera, curve: WsEasing.morph);

  /// The whole palette blending to a product's design color: `duration-slow`, `easing-morph`.
  /// Reduced: an instant swap.
  static const WsMotionSpec themeMorph = WsMotionSpec(duration: WsDuration.slow, curve: WsEasing.morph);

  /// A shared element growing into its destination (a product card's color block becoming the
  /// sheet's media): `duration-slow`, `easing-morph`. Reduced: an instant crossfade, because a
  /// card vanishing into a sheet with no transition loses the customer's place.
  static const WsMotionSpec grow = WsMotionSpec(duration: WsDuration.slow, curve: WsEasing.morph, reduced: WsReducedMotion.fade);

  /// One live ring: `duration-pulse`, decelerating (`easing-enter`), once every [pulsePeriod].
  /// Reduced: off; show a static ring instead.
  static const WsMotionSpec pulse = WsMotionSpec(duration: WsDuration.pulse, curve: WsEasing.enter);

  /// The vehicle gliding to its next estimate: `easing-linear` for exactly the time until that
  /// estimate, so the marker moves at the speed the estimate implies. An estimate already due
  /// (a negative wait) jumps. Reduced: it jumps.
  static WsMotionSpec glide(Duration untilNextEstimate) =>
      WsMotionSpec(duration: untilNextEstimate.isNegative ? Duration.zero : untilNextEstimate, curve: WsEasing.linear);

  /// One live ring every 2400ms: [pulse] runs for the first 1600ms, then the marker rests.
  static const Duration pulsePeriod = Duration(milliseconds: 2400);

  /// Delay between consecutive items of a staggered entrance: `duration-stagger`.
  static const Duration staggerStep = WsDuration.stagger;

  /// Only this many items stagger; later items start with the last of them, so a long list
  /// finishes as fast as a short one.
  static const int staggerMaxItems = 6;

  /// How far an element rises while it fades up: 8px (`scale-200`).
  static const double riseDistance = WsSpace.s200;

  /// The scale an element grows from while it scales in (modals, confirmations): 96%.
  static const double scaleFrom = 0.96;

  /// The scale of a pressed control: 98%.
  static const double pressScale = 0.98;

  /// How far content shifts in a shared-axis X or Y move: 24px (`scale-600`).
  static const double axisDistance = WsSpace.s600;

  /// The scale incoming content settles from in a fade-through: 98%, subtle because it moves a
  /// whole content area.
  static const double fadeThroughScale = 0.98;

  /// The point of a fade-through or shared-axis move where the outgoing content is gone and the
  /// incoming content starts to appear: 35% of the duration.
  static const double handoff = 0.35;

  /// Settle after a slow drag release: critically damped (no bounce), mass 1, stiffness 400,
  /// so it lands within about the time of a `duration-sheet` snap.
  static const SpringDescription settleSpring = SpringDescription(mass: 1, stiffness: 400, damping: 40);

  /// Settle after a fling: critically damped, firmer (stiffness 625) so a fast release keeps
  /// more of its speed and still lands without passing its snap point.
  static const SpringDescription flingSpring = SpringDescription(mass: 1, stiffness: 625, damping: 50);

  /// The delay of item [index] in a staggered entrance: [step] times the index, capped at
  /// [maxItems] - 1 steps.
  static Duration staggerDelay(int index, {Duration step = staggerStep, int maxItems = staggerMaxItems}) {
    if (index <= 0 || maxItems <= 1) return Duration.zero;
    return step * math.min(index, maxItems - 1);
  }

  /// How long a staggered entrance of [count] items takes from the first item's start to the
  /// last item's end. Never more than `(maxItems - 1) * step + spec.duration`.
  static Duration staggerTotal(int count, {WsMotionSpec spec = enter, Duration step = staggerStep, int maxItems = staggerMaxItems}) {
    if (count <= 0) return Duration.zero;
    return staggerDelay(count - 1, step: step, maxItems: maxItems) + spec.duration;
  }

  /// A spring that settles a dragged surface (a bottom sheet, a sliding control) from [from] to
  /// [to], carrying the release [velocity] (units per second, same units as the positions).
  ///
  /// Pass [flingSpring] when the gesture ended as a fling. Velocity toward the target is capped
  /// so the critically damped spring never passes it: the surface lands, it never bounces.
  /// Under reduced motion it jumps to [to] at once, as it does from a non-finite [from]; a
  /// non-finite [velocity] counts as none. Drive it with
  /// `controller.animateWith(WsMotion.settle(...))`.
  static Simulation settle({
    required double from,
    required double to,
    double velocity = 0,
    SpringDescription spring = settleSpring,
    bool reduceMotion = false,
    Tolerance tolerance = Tolerance.defaultTolerance,
  }) {
    var v = velocity.isFinite ? velocity : 0.0;
    if (reduceMotion || !from.isFinite || from == to && v == 0) return _WsJumpSimulation(to);
    final omega = math.sqrt(spring.stiffness / spring.mass);
    final distance = to - from;
    // A critically damped spring passes its target only when it starts toward it faster than
    // omega times the distance; cap the carried speed there.
    if (v * distance > 0) v = v.sign * math.min(v.abs(), omega * distance.abs());
    return SpringSimulation(spring, from, to, v, tolerance: tolerance);
  }
}

/// Runs an [AnimationController] with a [WsMotionSpec].
extension WsMotionAnimate on AnimationController {
  /// Animates to [target] with [spec]: its enter duration and curve when moving up, its exit
  /// duration and curve when moving down (via `animateBack`, so the status ends dismissed).
  /// A [target] equal to the current value counts as moving down when it is the lower bound or
  /// the controller is already heading down, so asking to close a closed controller still ends
  /// dismissed. Resolve [spec] first so reduced motion applies.
  TickerFuture wsAnimateTo(double target, WsMotionSpec spec) {
    final down = target < value ||
        target == value && (target <= lowerBound || status == AnimationStatus.reverse || status == AnimationStatus.dismissed);
    if (!down) return animateTo(target, duration: spec.duration, curve: spec.curve);
    return animateBack(target, duration: spec.exitDuration, curve: spec.exitCurve);
  }
}
