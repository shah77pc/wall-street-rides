import 'package:flutter/widgets.dart';

import '../foundation/theme.dart';
import '../foundation/tokens.g.dart';
import 'motion_specs.dart';

/// How old content hands off to new content in a [WsSwitcher].
enum WsSwitchKind {
  /// Both cross at once ([WsMotion.fade]). For tab content and small swaps.
  fade,

  /// The old content fades out, then the new content fades in and settles from 98%
  /// ([WsMotion.fadeThrough]). For unrelated content in the same place.
  fadeThrough,

  /// Both shift 24px along the reading direction while they hand off ([WsMotion.sharedAxis]).
  /// For steps of a flow (address, delivery, review).
  axisX,

  /// Both shift 24px vertically while they hand off. For moving down or up a list's hierarchy
  /// inside one surface, such as a sheet going from orders to one order.
  axisY,

  /// The new content grows out of the old (forward) or the old shrinks away (back), with the
  /// hand-off. For parent to child within one surface.
  axisZ,
}

/// The axis of a shared-axis route transition.
enum WsSharedAxis {
  /// Horizontal, following the reading direction: forward moves toward the start edge.
  x,

  /// Vertical: forward moves up.
  y,

  /// Depth: forward grows in, back shrinks away.
  z,
}

WsMotionSpec _specFor(WsSwitchKind kind) => switch (kind) {
      WsSwitchKind.fade => WsMotion.fade,
      WsSwitchKind.fadeThrough => WsMotion.fadeThrough,
      WsSwitchKind.axisX || WsSwitchKind.axisY || WsSwitchKind.axisZ => WsMotion.sharedAxis,
    };

WsSwitchKind _kindFor(WsSharedAxis axis) => switch (axis) {
      WsSharedAxis.x => WsSwitchKind.axisX,
      WsSharedAxis.y => WsSwitchKind.axisY,
      WsSharedAxis.z => WsSwitchKind.axisZ,
    };

// The incoming half of a phased hand-off: invisible until the outgoing content is gone.
Animatable<double> _late(WsMotionSpec spec) => CurveTween(curve: Interval(WsMotion.handoff, 1, curve: spec.curve));

// The outgoing half: gone by the hand-off point.
Animatable<double> _early(WsMotionSpec spec) => Tween<double>(begin: 1, end: 0).chain(CurveTween(curve: Interval(0, WsMotion.handoff, curve: spec.curve)));

// Content arriving. [a] runs from 0 to 1 in time; [back] reverses the direction of travel. A
// reduced [spec] keeps every kind's widgets as identities and plain crossfades, so the content
// keeps its state when reduced motion is switched on or off.
Widget _appear(WsSwitchKind kind, WsMotionSpec spec, Animation<double> a, Widget child, {required bool back, required bool rtl}) {
  final move = CurveTween(curve: spec.curve);
  final late = spec.moves ? _late(spec) : move;
  switch (kind) {
    case WsSwitchKind.fade:
      return FadeTransition(opacity: a.drive(move), child: child);
    case WsSwitchKind.fadeThrough:
      final from = spec.moves ? WsMotion.fadeThroughScale : 1.0;
      return FadeTransition(
        opacity: a.drive(late),
        child: ScaleTransition(scale: a.drive(Tween<double>(begin: from, end: 1).chain(late)), child: child),
      );
    case WsSwitchKind.axisX:
    case WsSwitchKind.axisY:
      final d = spec.moves ? WsMotion.axisDistance * (back ? -1 : 1) : 0.0;
      final from = kind == WsSwitchKind.axisX ? Offset(rtl ? -d : d, 0) : Offset(0, d);
      return FadeTransition(opacity: a.drive(late), child: _Shift(progress: a.drive(move), from: from, to: Offset.zero, child: child));
    case WsSwitchKind.axisZ:
      final from = !spec.moves ? 1.0 : back ? 2 - WsMotion.scaleFrom : WsMotion.scaleFrom;
      return FadeTransition(opacity: a.drive(late), child: ScaleTransition(scale: a.drive(Tween<double>(begin: from, end: 1).chain(move)), child: child));
  }
}

// Content leaving. [a] runs from 0 to 1 in time; [back] reverses the direction of travel. A
// reduced [spec] keeps the widgets, as in [_appear].
Widget _leave(WsSwitchKind kind, WsMotionSpec spec, Animation<double> a, Widget child, {required bool back, required bool rtl}) {
  final move = CurveTween(curve: spec.curve);
  final fadeOut = Tween<double>(begin: 1, end: 0).chain(CurveTween(curve: spec.exitCurve));
  final early = spec.moves ? _early(spec) : fadeOut;
  switch (kind) {
    case WsSwitchKind.fade:
      return FadeTransition(opacity: a.drive(fadeOut), child: child);
    case WsSwitchKind.fadeThrough:
      return FadeTransition(opacity: a.drive(early), child: child);
    case WsSwitchKind.axisX:
    case WsSwitchKind.axisY:
      final d = spec.moves ? WsMotion.axisDistance * (back ? 1 : -1) : 0.0;
      final to = kind == WsSwitchKind.axisX ? Offset(rtl ? -d : d, 0) : Offset(0, d);
      return FadeTransition(opacity: a.drive(early), child: _Shift(progress: a.drive(move), from: Offset.zero, to: to, child: child));
    case WsSwitchKind.axisZ:
      final to = !spec.moves ? 1.0 : back ? WsMotion.scaleFrom : 2 - WsMotion.scaleFrom;
      return FadeTransition(opacity: a.drive(early), child: ScaleTransition(scale: a.drive(Tween<double>(begin: 1, end: to).chain(move)), child: child));
  }
}

// Takes a switcher child that has started to leave away from pointers, keyboard focus and
// assistive tech, as [WsAppear] does, so a tap, Tab or a screen reader acts on the new content.
// [leaving] runs while it goes and is dismissed otherwise.
class _Leaving extends AnimatedWidget {
  const _Leaving({required Animation<double> leaving, required this.child}) : super(listenable: leaving);

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final gone = !(listenable as Animation<double>).isDismissed;
    return IgnorePointer(ignoring: gone, child: ExcludeFocus(excluding: gone, child: ExcludeSemantics(excluding: gone, child: child)));
  }
}

// Translates its child by logical pixels, from [from] to [to] as [progress] runs 0 to 1.
class _Shift extends AnimatedWidget {
  const _Shift({required Animation<double> progress, required this.from, required this.to, required this.child}) : super(listenable: progress);

  final Offset from;
  final Offset to;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = (listenable as Animation<double>).value;
    return Transform.translate(offset: Offset.lerp(from, to, t)!, child: child);
  }
}

/// Swaps its [child] with a Wall Street hand-off whenever [switchKey] changes, and only then.
///
/// [switchKey] is the identity of what is shown: the selected tab, the step of a flow, an order
/// id. A rebuild with the same key updates the child in place with no transition, so live
/// values inside it never flash; a new key plays [kind]. Set [reverse] when the change goes back
/// (previous step, up a level) so shared-axis moves travel the other way. Changes during a
/// transition act on the newest content at once.
///
/// Children stack while they cross, aligned by [alignment]. When they differ in height, wrap the
/// switcher in an `AnimatedSize` with [WsMotion.expand]. Under reduced motion every kind becomes
/// a `duration-instant` crossfade. Leaving content ignores taps, gives up keyboard focus and drops
/// out of semantics at once.
///
/// ```dart
/// WsSwitcher(
///   switchKey: step,
///   kind: WsSwitchKind.axisX,
///   reverse: goingBack,
///   child: switch (step) { 0 => const AddressStep(), 1 => const DeliveryStep(), _ => const ReviewStep() },
/// )
/// ```
class WsSwitcher extends StatelessWidget {
  /// Creates a switcher showing [child] for [switchKey].
  const WsSwitcher({
    super.key,
    required this.switchKey,
    required this.child,
    this.kind = WsSwitchKind.fadeThrough,
    this.reverse = false,
    this.spec,
    this.alignment = AlignmentDirectional.topStart,
  });

  /// Identity of the current content. A new value plays the transition.
  final Object switchKey;

  /// The current content.
  final Widget child;

  /// The hand-off. Fade-through by default.
  final WsSwitchKind kind;

  /// Travel backwards: shared-axis moves go the other way.
  final bool reverse;

  /// Timing; null uses the spec named by [kind] ([WsMotion.fade], [WsMotion.fadeThrough] or
  /// [WsMotion.sharedAxis]).
  final WsMotionSpec? spec;

  /// Where children sit while they cross.
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    final resolved = (spec ?? _specFor(kind)).resolve(context);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return AnimatedSwitcher(
      duration: resolved.duration,
      // A phased hand-off keeps the outgoing child for the whole move, in step with the incoming.
      // The reduced form has one duration, so its crossfade lines up either way.
      reverseDuration: kind == WsSwitchKind.fade ? resolved.exitDuration : resolved.duration,
      layoutBuilder: (current, previous) => Stack(alignment: alignment, children: [...previous, ?current]),
      // The status-aware builder picks the leaving transform as soon as a child starts to go, even
      // though AnimatedSwitcher built its transition while it was still the current child.
      transitionBuilder: (child, animation) => DualTransitionBuilder(
        animation: animation,
        forwardBuilder: (context, a, child) => _appear(kind, resolved, a, child!, back: reverse, rtl: rtl),
        reverseBuilder: (context, a, child) => _Leaving(leaving: a, child: _leave(kind, resolved, a, child!, back: reverse, rtl: rtl)),
        child: child,
      ),
      child: KeyedSubtree(key: ValueKey<Object>(switchKey), child: child),
    );
  }
}

// Under reduced motion a route still runs for its full duration; the page fades over the first
// duration-instant of it and does not move.
Widget _reducedRoute(WsMotionSpec base, Animation<double> animation, Widget page) {
  double share(Duration d) => d == Duration.zero ? 1 : (WsDuration.instant.inMicroseconds / d.inMicroseconds).clamp(0.0, 1.0);
  return DualTransitionBuilder(
    animation: animation,
    forwardBuilder: (context, a, child) => FadeTransition(opacity: a.drive(CurveTween(curve: Interval(0, share(base.duration)))), child: child),
    reverseBuilder: (context, a, child) =>
        FadeTransition(opacity: a.drive(Tween<double>(begin: 1, end: 0).chain(CurveTween(curve: Interval(0, share(base.exitDuration))))), child: child),
    child: page,
  );
}

// A phased page transition. The page on top moves and fades as a whole, fill included; the page
// below changes only its content, over its own opaque `background-primary` fill, so the screen
// never shows through while both are faint.
class _WsRouteTransition extends StatelessWidget {
  const _WsRouteTransition({required this.kind, required this.animation, required this.secondaryAnimation, required this.reverse, required this.child});

  final WsSwitchKind kind;
  final Animation<double> animation;
  final Animation<double> secondaryAnimation;
  final bool reverse;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final base = _specFor(kind);
    final spec = base.resolve(context);
    final fill = context.ws.backgroundPrimary;
    if (spec.isReduced) return _reducedRoute(base, animation, ColoredBox(color: fill, child: child));
    final rtl = Directionality.of(context) == TextDirection.rtl;
    // A pushed route leaves forward and comes back backwards; a popped route leaves backwards.
    final page = ColoredBox(
      color: fill,
      child: DualTransitionBuilder(
        animation: ReverseAnimation(secondaryAnimation),
        forwardBuilder: (context, a, child) => _appear(kind, spec, a, child!, back: !reverse, rtl: rtl),
        reverseBuilder: (context, a, child) => _leave(kind, spec, a, child!, back: reverse, rtl: rtl),
        child: child,
      ),
    );
    return DualTransitionBuilder(
      animation: animation,
      forwardBuilder: (context, a, child) => _appear(kind, spec, a, child!, back: reverse, rtl: rtl),
      reverseBuilder: (context, a, child) => _leave(kind, spec, a, child!, back: !reverse, rtl: rtl),
      child: page,
    );
  }
}

/// Fade-through page transition for unrelated destinations (home to orders, orders to account):
/// the old page's content fades out over its fill, then the new page fades in and settles from
/// 98%. [WsMotion.fadeThrough]: `duration-moderate`, `easing-standard`. Under reduced motion the
/// page fades in over `duration-instant` without scaling.
///
/// It has the shape of a `RouteTransitionsBuilder`, so it plugs into any router:
///
/// ```dart
/// PageRouteBuilder<void>(
///   pageBuilder: (context, _, _) => const OrdersScreen(),
///   transitionDuration: WsMotion.fadeThrough.duration,
///   reverseTransitionDuration: WsMotion.fadeThrough.exitDuration,
///   transitionsBuilder: wsFadeThroughTransition,
/// )
/// ```
Widget wsFadeThroughTransition(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) =>
    _WsRouteTransition(kind: WsSwitchKind.fadeThrough, animation: animation, secondaryAnimation: secondaryAnimation, reverse: false, child: child);

/// Shared-axis page transition for destinations in a sequence or hierarchy (a product to its
/// size guide, checkout steps): pushing moves forward along [axis], popping moves back.
/// [WsMotion.sharedAxis] (`duration-moderate`, `easing-standard`), the same both ways; the
/// pages shift 24px on X (with the reading direction) and Y, or scale between 96% and 104% on Z,
/// and hand off at 35%. Set [reverse] for a push that means going back (a router `go` to a
/// parent). Under reduced motion the page fades in over `duration-instant` without moving.
///
/// Its tear-off is a `RouteTransitionsBuilder` (X axis):
///
/// ```dart
/// CustomTransitionPage<void>(
///   key: state.pageKey,
///   child: const SizeGuideScreen(),
///   transitionDuration: WsMotion.sharedAxis.duration,
///   reverseTransitionDuration: WsMotion.sharedAxis.exitDuration,
///   transitionsBuilder: wsSharedAxisTransition,
/// )
/// ```
Widget wsSharedAxisTransition(
  BuildContext context,
  Animation<double> animation,
  Animation<double> secondaryAnimation,
  Widget child, {
  WsSharedAxis axis = WsSharedAxis.x,
  bool reverse = false,
}) =>
    _WsRouteTransition(kind: _kindFor(axis), animation: animation, secondaryAnimation: secondaryAnimation, reverse: reverse, child: child);

/// Sheet-style page transition for pages that sit over the current one (bag, support chat):
/// the page rises from the bottom edge over [WsMotion.sheetRise] (`duration-sheet`,
/// `easing-sheet`) casting `shadow-600` upward, and drops away in `duration-fast` on
/// `easing-exit`. The page below stays still. Under reduced motion the page fades in over
/// `duration-instant` without moving.
///
/// ```dart
/// PageRouteBuilder<void>(
///   pageBuilder: (context, _, _) => const BagScreen(),
///   transitionDuration: WsMotion.sheetRise.duration,
///   reverseTransitionDuration: WsMotion.sheetRise.exitDuration,
///   transitionsBuilder: wsSheetRiseTransition,
/// )
/// ```
Widget wsSheetRiseTransition(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) =>
    _WsSheetRise(animation: animation, child: child);

class _WsSheetRise extends StatelessWidget {
  const _WsSheetRise({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  static final Animatable<Offset> _rise = Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero).chain(CurveTween(curve: WsMotion.sheetRise.curve));
  static final Animatable<Offset> _drop = Tween<Offset>(begin: Offset.zero, end: const Offset(0, 1)).chain(CurveTween(curve: WsMotion.sheetRise.exitCurve));

  @override
  Widget build(BuildContext context) {
    const base = WsMotion.sheetRise;
    final page = DecoratedBox(
      decoration: BoxDecoration(color: context.ws.backgroundPrimary, boxShadow: context.wsShadows.s600),
      child: child,
    );
    if (base.resolve(context).isReduced) return _reducedRoute(base, animation, page);
    return DualTransitionBuilder(
      animation: animation,
      forwardBuilder: (context, a, child) => SlideTransition(position: a.drive(_rise), child: child),
      reverseBuilder: (context, a, child) => SlideTransition(position: a.drive(_drop), child: child),
      child: page,
    );
  }
}

// The covered page's half of a phased transition, for a route below that was built with another
// transition. It replaces that route's own reaction to the page above.
Widget? _covered(WsSwitchKind kind, BuildContext context, Animation<double> secondaryAnimation, Widget? child) {
  if (child == null) return null;
  final spec = _specFor(kind).resolve(context);
  if (spec.isReduced) return child;
  final rtl = Directionality.of(context) == TextDirection.rtl;
  return ColoredBox(
    color: context.ws.backgroundPrimary,
    child: DualTransitionBuilder(
      animation: ReverseAnimation(secondaryAnimation),
      forwardBuilder: (context, a, child) => _appear(kind, spec, a, child!, back: true, rtl: rtl),
      reverseBuilder: (context, a, child) => _leave(kind, spec, a, child!, back: false, rtl: rtl),
      child: child,
    ),
  );
}

// Top-level, so every route of one kind hands the page below the identical builder and a stack of
// same-kind routes keeps using each route's own transitions.
Widget? _coveredFadeThrough(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, bool allowSnapshotting, Widget? child) =>
    _covered(WsSwitchKind.fadeThrough, context, secondaryAnimation, child);
Widget? _coveredAxisX(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, bool allowSnapshotting, Widget? child) =>
    _covered(WsSwitchKind.axisX, context, secondaryAnimation, child);
Widget? _coveredAxisY(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, bool allowSnapshotting, Widget? child) =>
    _covered(WsSwitchKind.axisY, context, secondaryAnimation, child);
Widget? _coveredAxisZ(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, bool allowSnapshotting, Widget? child) =>
    _covered(WsSwitchKind.axisZ, context, secondaryAnimation, child);
// A sheet-style page leaves the page below exactly where it is.
Widget? _coveredStill(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, bool allowSnapshotting, Widget? child) => child;

Widget _sharedAxisY(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) =>
    wsSharedAxisTransition(context, animation, secondaryAnimation, child, axis: WsSharedAxis.y);
Widget _sharedAxisZ(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) =>
    wsSharedAxisTransition(context, animation, secondaryAnimation, child, axis: WsSharedAxis.z);

/// A Wall Street page transition: its builder, its timing, and the matching move for the page
/// below, as one value. Used by [WsPageRoute], [WsTransitionPage] and the
/// `PageTransitionsBuilder`s.
enum WsPageTransition {
  /// [wsFadeThroughTransition]: unrelated destinations.
  fadeThrough(WsMotion.fadeThrough, wsFadeThroughTransition, _coveredFadeThrough),

  /// [wsSharedAxisTransition] on X: a sequence or a hierarchy. The default.
  sharedAxisX(WsMotion.sharedAxis, wsSharedAxisTransition, _coveredAxisX),

  /// [wsSharedAxisTransition] on Y.
  sharedAxisY(WsMotion.sharedAxis, _sharedAxisY, _coveredAxisY),

  /// [wsSharedAxisTransition] on Z.
  sharedAxisZ(WsMotion.sharedAxis, _sharedAxisZ, _coveredAxisZ),

  /// [wsSheetRiseTransition]: a page over the current one; the page below stays still.
  sheetRise(WsMotion.sheetRise, wsSheetRiseTransition, _coveredStill);

  const WsPageTransition(this.spec, this.transitionsBuilder, this.delegatedTransition);

  /// Timing: the route's transition duration is [WsMotionSpec.duration], its reverse
  /// [WsMotionSpec.exitDuration].
  final WsMotionSpec spec;

  /// The route's own transition.
  final RouteTransitionsBuilder transitionsBuilder;

  /// What the page below does while this one arrives or leaves, when that page was pushed with a
  /// different transition (Flutter's `ModalRoute.delegatedTransition`).
  final DelegatedTransitionBuilder delegatedTransition;
}

/// A page route with a Wall Street [transition], durations to match, and a delegated transition
/// so the page below moves in step even when it was pushed with another route type.
///
/// ```dart
/// Navigator.of(context).push(WsPageRoute<void>(transition: WsPageTransition.sheetRise, builder: (_) => const BagScreen()));
/// ```
class WsPageRoute<T> extends PageRoute<T> {
  /// Creates a route that shows [builder]'s page.
  WsPageRoute({required WidgetBuilder builder, WsPageTransition transition = WsPageTransition.sharedAxisX, super.settings, bool maintainState = true, super.fullscreenDialog})
      : _builder = builder,
        _transition = transition,
        _maintainState = maintainState;

  WsPageRoute._page(WsTransitionPage<T> page)
      : _builder = null,
        _transition = page.transition,
        _maintainState = page.maintainState,
        super(settings: page, fullscreenDialog: page.fullscreenDialog);

  final WidgetBuilder? _builder;
  final WsPageTransition _transition;
  final bool _maintainState;

  // A page-based route follows its page as the navigator updates it.
  WsTransitionPage<T>? get _page => _builder == null ? settings as WsTransitionPage<T> : null;

  /// The transition this route plays.
  WsPageTransition get transition => _page?.transition ?? _transition;

  @override
  bool get maintainState => _page?.maintainState ?? _maintainState;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  Duration get transitionDuration => transition.spec.duration;

  @override
  Duration get reverseTransitionDuration => transition.spec.exitDuration;

  @override
  DelegatedTransitionBuilder? get delegatedTransition => transition.delegatedTransition;

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) => _builder?.call(context) ?? _page!.child;

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) =>
      transition.transitionsBuilder(context, animation, secondaryAnimation, child);
}

/// A [Page] that shows [child] in a [WsPageRoute], for declarative navigators and routers whose
/// page builders return a `Page`:
///
/// ```dart
/// GoRoute(path: '/bag', pageBuilder: (context, state) => WsTransitionPage<void>(key: state.pageKey, transition: WsPageTransition.sheetRise, child: const BagScreen()))
/// ```
class WsTransitionPage<T> extends Page<T> {
  /// Creates the page.
  const WsTransitionPage({required this.child, this.transition = WsPageTransition.sharedAxisX, this.maintainState = true, this.fullscreenDialog = false, super.key, super.name, super.arguments, super.restorationId});

  /// The screen.
  final Widget child;

  /// The transition into and out of this page.
  final WsPageTransition transition;

  /// Keeps the page's state while it is covered.
  final bool maintainState;

  /// Presents the page as a full-screen dialog.
  final bool fullscreenDialog;

  @override
  Route<T> createRoute(BuildContext context) => WsPageRoute<T>._page(this);
}

/// [wsFadeThroughTransition] for a theme's `PageTransitionsTheme`, with matching durations.
///
/// ```dart
/// theme.copyWith(pageTransitionsTheme: const PageTransitionsTheme(builders: {
///   TargetPlatform.android: WsFadeThroughPageTransitionsBuilder(),
///   TargetPlatform.iOS: WsFadeThroughPageTransitionsBuilder(),
/// }))
/// ```
class WsFadeThroughPageTransitionsBuilder extends PageTransitionsBuilder {
  /// Creates the builder.
  const WsFadeThroughPageTransitionsBuilder();

  @override
  Duration get transitionDuration => WsMotion.fadeThrough.duration;

  @override
  Duration get reverseTransitionDuration => WsMotion.fadeThrough.exitDuration;

  @override
  DelegatedTransitionBuilder? get delegatedTransition => WsPageTransition.fadeThrough.delegatedTransition;

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) =>
      wsFadeThroughTransition(context, animation, secondaryAnimation, child);
}

/// [wsSharedAxisTransition] along [axis] for a theme's `PageTransitionsTheme`, with matching
/// durations.
class WsSharedAxisPageTransitionsBuilder extends PageTransitionsBuilder {
  /// Creates the builder; X by default.
  const WsSharedAxisPageTransitionsBuilder({this.axis = WsSharedAxis.x});

  /// The axis pages travel along.
  final WsSharedAxis axis;

  @override
  Duration get transitionDuration => WsMotion.sharedAxis.duration;

  @override
  Duration get reverseTransitionDuration => WsMotion.sharedAxis.exitDuration;

  @override
  DelegatedTransitionBuilder? get delegatedTransition => switch (axis) {
        WsSharedAxis.x => WsPageTransition.sharedAxisX.delegatedTransition,
        WsSharedAxis.y => WsPageTransition.sharedAxisY.delegatedTransition,
        WsSharedAxis.z => WsPageTransition.sharedAxisZ.delegatedTransition,
      };

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) =>
      wsSharedAxisTransition(context, animation, secondaryAnimation, child, axis: axis);
}

/// [wsSheetRiseTransition] for a theme's `PageTransitionsTheme`, with matching durations: rises
/// in `duration-sheet`, drops away in `duration-fast`.
class WsSheetRisePageTransitionsBuilder extends PageTransitionsBuilder {
  /// Creates the builder.
  const WsSheetRisePageTransitionsBuilder();

  @override
  Duration get transitionDuration => WsMotion.sheetRise.duration;

  @override
  Duration get reverseTransitionDuration => WsMotion.sheetRise.exitDuration;

  @override
  DelegatedTransitionBuilder? get delegatedTransition => WsPageTransition.sheetRise.delegatedTransition;

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) =>
      wsSheetRiseTransition(context, animation, secondaryAnimation, child);
}
