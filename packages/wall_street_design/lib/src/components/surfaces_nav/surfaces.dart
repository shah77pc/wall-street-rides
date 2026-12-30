import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../foundation/interaction.dart';
import '../../foundation/theme.dart';
import '../../foundation/tokens.g.dart';
import '../../motion/motion_specs.dart';
import '../action/buttons.dart';
import '../data_display/data_display_widgets.dart';
import '../feedback/progress.dart';

/// Visual treatment of a [WsCard].
enum WsCardVariant {
  /// Raised with `shadow-400`; for cards on the page ground.
  elevated,

  /// 1px `border-opaque` outline, no shadow; for dense lists of cards.
  outlined,

  /// `background-tertiary` fill; for cards inside a sheet.
  filled,
}

/// A contained unit about one topic, such as an order summary or a promo. Optional media on top,
/// then title, body and actions. Tappable when [onPressed] is set: hover raises an elevated card
/// to `shadow-500`, darkens an outlined card's border or a filled card's fill, and a press scales
/// it to 99%.
class WsCard extends StatelessWidget {
  /// Creates a card.
  const WsCard({super.key, this.title, this.body, this.child, this.media, this.actions = const [], this.onPressed, this.variant = WsCardVariant.elevated, this.semanticLabel});

  /// Card title in `heading-small`, up to two lines.
  final String? title;

  /// Supporting text in `paragraph-small` `content-secondary`.
  final String? body;

  /// Custom content below the body.
  final Widget? child;

  /// Full-bleed top media, e.g. a product color block or photo.
  final Widget? media;

  /// Buttons along the bottom.
  final List<Widget> actions;

  /// Makes the whole card one tap target (then avoid [actions]).
  final VoidCallback? onPressed;

  /// Elevated, outlined or filled.
  final WsCardVariant variant;

  /// Spoken label for a tappable card; defaults to the title and body.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final radius = BorderRadius.circular(WsRadius.r300);
    Widget card(WsInteraction s) {
      final fill = switch (variant) {
        WsCardVariant.elevated => dark ? c.backgroundSecondary : c.backgroundPrimary,
        WsCardVariant.outlined => c.backgroundPrimary,
        WsCardVariant.filled => s.active ? c.borderOpaque : c.backgroundTertiary,
      };
      return AnimatedScale(
        scale: s.pressed ? 0.99 : 1,
        duration: context.wsDuration(WsDuration.instant),
        curve: WsEasing.standard,
        child: AnimatedContainer(
          duration: context.wsDuration(WsDuration.fast),
          curve: WsEasing.standard,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: radius,
            border: variant == WsCardVariant.outlined ? Border.all(color: s.active ? c.borderInput : c.borderOpaque) : null,
            boxShadow: variant == WsCardVariant.elevated ? (s.active ? context.wsShadows.s500 : context.wsShadows.s400) : null,
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            ?media,
            Padding(
              // `scale-300` inside cards, the same inset as tiles.
              padding: const EdgeInsets.all(WsSpace.s300),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                if (title != null) Text(title!, maxLines: 2, overflow: TextOverflow.ellipsis, style: WsType.headingSmall.copyWith(color: c.contentPrimary)),
                if (body != null) ...[
                  if (title != null) const SizedBox(height: WsSpace.s100),
                  Text(body!, style: WsType.paragraphSmall.copyWith(color: c.contentSecondary)),
                ],
                if (child != null) ...[const SizedBox(height: WsSpace.s300), child!],
                if (actions.isNotEmpty) ...[
                  const SizedBox(height: WsSpace.s400),
                  Wrap(spacing: WsSpace.s200, runSpacing: WsSpace.s200, children: actions),
                ],
              ]),
            ),
          ]),
        ),
      );
    }

    if (onPressed == null) return card(const WsInteraction());
    // A plain card is one node labeled with its title and body. Custom content or actions stay
    // reachable, so then the card reads its own text instead of a label that would repeat it.
    final custom = child != null || actions.isNotEmpty;
    // A media-only card has no text to fall back on, so its media keeps its own semantics.
    final text = [title, body].whereType<String>().join(', ');
    final label = semanticLabel ?? (custom || text.isEmpty ? null : text);
    return WsPressable(
      onPressed: onPressed,
      semanticLabel: label,
      excludeSemantics: label != null,
      borderRadius: radius,
      builder: (context, s) => card(s),
    );
  }
}

// Sheets, dialogs and drawers sit on `background-primary`, like the page and WsButtonDock, and
// separate from what is behind them with a `border-opaque` hairline plus their shadow.
BoxDecoration _surface(BuildContext context, {BorderRadius? radius, List<BoxShadow>? shadow}) =>
    BoxDecoration(color: context.ws.backgroundPrimary, borderRadius: radius, border: Border.all(color: context.ws.borderOpaque), boxShadow: shadow);

// Dialogs, full-screen modals and drawers are each their own route for assistive tech, named by
// their [title]; their header and actions stay separate nodes.
Widget _routeSemantics({required String title, required Widget child}) =>
    Semantics(scopesRoute: true, namesRoute: true, explicitChildNodes: true, label: title, child: child);

// Keeps a modal's content above the on-screen keyboard (e.g. while typing an address or a price)
// and inside the safe area.
Widget _keyboardSafe(BuildContext context, Widget child) =>
    Padding(padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom), child: SafeArea(child: child));

/// A single-step decision that blocks the app until answered: a title, a short body and stacked
/// full-width actions, primary on top (danger for destructive). Show it with [showWsDialog].
/// Focus starts on the primary action, or on the safe secondary one when [destructive].
class WsDialog extends StatelessWidget {
  /// Creates a dialog; show it with [showWsDialog].
  const WsDialog({super.key, required this.title, this.body, this.content, this.icon, required this.primaryLabel, required this.onPrimary, this.primaryLoading = false, this.primaryAutofocus = true, this.secondaryLabel, this.onSecondary, this.destructive = false});

  /// A question or outcome: "Cancel this order?". Names the dialog for assistive tech.
  final String title;

  /// What happens next, in one or two sentences.
  final String? body;

  /// Optional interactive content below the description, such as form fields.
  final Widget? content;

  /// Optional 32px icon above the title.
  final IconData? icon;

  /// The answer that does the thing: "Cancel order".
  final String primaryLabel;

  /// Called by the primary button; usually pops the dialog with a result.
  final VoidCallback? onPrimary;

  /// Shows progress while the primary action is running.
  final bool primaryLoading;

  /// Set to false when a control in [content] should receive initial focus.
  final bool primaryAutofocus;

  /// The way out: "Keep order".
  final String? secondaryLabel;

  /// Called by the secondary button; defaults to closing the dialog.
  final VoidCallback? onSecondary;

  /// Makes the primary action red for irreversible removals.
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final hasSecondary = secondaryLabel != null;
    return _routeSemantics(
      title: title,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 400),
        decoration: _surface(context, radius: BorderRadius.circular(WsRadius.r400), shadow: context.wsShadows.s700),
        // Scrolls once text scaling or a short window leaves too little height. The padding sits
        // inside the scroll view so a full-width action's focus ring is never clipped by it.
        child: SingleChildScrollView(
          primary: false,
          padding: const EdgeInsets.all(WsSpace.s600),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[
            Align(alignment: AlignmentDirectional.centerStart, child: Icon(icon, size: 32, color: destructive ? c.negative : c.contentPrimary)),
            const SizedBox(height: WsSpace.s400),
          ],
          Semantics(header: true, child: Text(title, style: WsType.headingMedium.copyWith(color: c.contentPrimary))),
          if (body != null) ...[
            const SizedBox(height: WsSpace.s200),
            Text(body!, style: WsType.paragraphMedium.copyWith(color: c.contentSecondary)),
          ],
          if (content != null) ...[
            const SizedBox(height: WsSpace.s400),
            content!,
          ],
          const SizedBox(height: WsSpace.s600),
          WsButton(
            label: primaryLabel,
            onPressed: onPrimary,
            kind: destructive ? WsButtonKind.danger : WsButtonKind.primary,
            size: WsButtonSize.large,
            fullWidth: true,
            loading: primaryLoading,
            autofocus: primaryAutofocus && !(destructive && hasSecondary),
          ),
          if (hasSecondary) ...[
            const SizedBox(height: WsSpace.s200),
            WsButton(
              label: secondaryLabel!,
              onPressed: onSecondary ?? () => Navigator.of(context).maybePop(),
              kind: WsButtonKind.secondary,
              size: WsButtonSize.large,
              fullWidth: true,
              autofocus: destructive,
            ),
          ],
        ]),
        ),
      ),
    );
  }
}

// A dialog route whose exit runs shorter than its enter, as the motion spec asks. It curves its
// animation once for its whole life and disposes that with the route, instead of creating a new
// CurvedAnimation (and a status listener on the route animation) each time the transition builds.
class _WsModalRoute<T> extends RawDialogRoute<T> {
  _WsModalRoute({
    required super.pageBuilder,
    required this.motion,
    required this.transition,
    required super.transitionDuration,
    required this.exitDuration,
    required super.barrierColor,
    super.barrierDismissible,
    super.barrierLabel,
  });

  final WsMotionSpec motion;
  final Widget Function(BuildContext context, Animation<double> curved, Widget child) transition;
  final Duration exitDuration;
  CurvedAnimation? _curved;

  @override
  Duration get reverseTransitionDuration => exitDuration;

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) =>
      transition(context, _curved ??= CurvedAnimation(parent: animation, curve: motion.curve, reverseCurve: motion.reverseCurve), child);

  @override
  void dispose() {
    _curved?.dispose();
    super.dispose();
  }
}

// Pushes a modal over a `background-overlay` scrim on the root navigator, carrying the caller's
// theme (including a product morph) into the route.
Future<T?> _pushWsModal<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  required WsMotionSpec motion,
  required Widget Function(BuildContext context, Animation<double> curved, Widget child) transition,
  bool barrierDismissible = true,
}) {
  final navigator = Navigator.of(context, rootNavigator: true);
  final themes = InheritedTheme.capture(from: context, to: navigator.context);
  return navigator.push<T>(_WsModalRoute<T>(
    barrierDismissible: barrierDismissible,
    barrierLabel: 'Dismiss',
    barrierColor: context.ws.backgroundOverlay,
    transitionDuration: context.wsDuration(motion.duration),
    exitDuration: context.wsDuration(motion.exitDuration),
    motion: motion,
    pageBuilder: (context, _, _) => themes.wrap(Builder(builder: builder)),
    transition: transition,
  ));
}

/// Shows [builder]'s dialog centered over a `background-overlay` scrim: it scales in from 96%
/// with a fade (`duration-moderate`, `easing-enter`) and leaves in `duration-fast`. Focus moves
/// into the dialog and is trapped there; Escape and a tap on the scrim close it unless
/// [barrierDismissible] is false.
Future<T?> showWsDialog<T>(BuildContext context, {required WidgetBuilder builder, bool barrierDismissible = true}) {
  return _pushWsModal<T>(
    context,
    barrierDismissible: barrierDismissible,
    motion: WsMotion.enter,
    // Keeps the dialog above the on-screen keyboard when it holds a field.
    builder: (context) => _keyboardSafe(
      context,
      Center(
        child: Padding(padding: const EdgeInsets.all(WsSpace.s400), child: Material(type: MaterialType.transparency, child: builder(context))),
      ),
    ),
    transition: (context, curved, child) =>
        FadeTransition(opacity: curved, child: ScaleTransition(scale: Tween(begin: 0.96, end: 1.0).animate(curved), child: child)),
  );
}

/// A full-screen task with its own header (close or back), a scrolling body and an optional
/// footer, such as entering a new address or reading the size guide. The header stays on
/// `background-primary` and gains a `border-opaque` hairline once the body scrolls under it.
class WsFullScreenModal extends StatefulWidget {
  /// Creates a full-screen modal; push it with [wsFullScreenRoute].
  const WsFullScreenModal({super.key, required this.title, required this.body, this.footer, this.onClose, this.back = false, this.trailing});

  /// Centered header title: "New address". Also names the screen for assistive tech.
  final String title;

  /// The scrolling content, padded by `scale-400`.
  final Widget body;

  /// Usually a [WsButtonDock].
  final Widget? footer;

  /// Close (or back) action; defaults to popping the route.
  final VoidCallback? onClose;

  /// Shows a back arrow instead of a close X, for a step inside a flow.
  final bool back;

  /// Trailing header action, e.g. a "Reset" link.
  final Widget? trailing;

  @override
  State<WsFullScreenModal> createState() => _WsFullScreenModalState();
}

class _WsFullScreenModalState extends State<WsFullScreenModal> {
  bool _scrolled = false;

  // Scroll notifications cover the user scrolling; metrics notifications cover the body changing
  // size under the header (e.g. shrinking back to fit), which moves the offset without a scroll.
  bool _onScroll(Notification n) {
    final (depth, metrics) = switch (n) {
      ScrollNotification(:final depth, :final metrics) => (depth, metrics),
      ScrollMetricsNotification(:final depth, :final metrics) => (depth, metrics),
      _ => (-1, null),
    };
    if (depth == 0 && metrics != null) {
      final scrolled = metrics.pixels > metrics.minScrollExtent;
      if (scrolled != _scrolled) setState(() => _scrolled = scrolled);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final w = widget;
    // The 56px header band grows once text scaling makes the title taller than the 22px line it
    // was drawn for, so the title is never clipped. At text scale 1.0 it stays 56.
    final titleLine = MediaQuery.textScalerOf(context).scale(WsType.headingSmall.fontSize!) * WsType.headingSmall.height!;
    return _routeSemantics(
      title: w.title,
      child: Material(
        color: c.backgroundPrimary,
        // Keeps the body and footer above the on-screen keyboard, e.g. while typing an address.
        child: _keyboardSafe(
          context,
          Column(children: [
            SizedBox(
              height: math.max(56, titleLine + 56 - 22),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: WsSpace.s200),
                // NavigationToolbar keeps the title centered on the screen whatever the widths of
                // the close button and the trailing action, and ellipsizes it before it touches them.
                child: NavigationToolbar(
                  middleSpacing: WsSpace.s200,
                  leading: WsIconButton(
                    icon: w.back ? Icons.arrow_back_rounded : Icons.close_rounded,
                    semanticLabel: w.back ? 'Back' : 'Close',
                    kind: WsIconButtonKind.tertiary,
                    onPressed: w.onClose ?? () => Navigator.of(context).maybePop(),
                  ),
                  middle: Semantics(header: true, child: Text(w.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.headingSmall.copyWith(color: c.contentPrimary))),
                  trailing: w.trailing,
                ),
              ),
            ),
            AnimatedContainer(duration: context.wsDuration(WsDuration.fast), curve: WsEasing.standard, height: 1, color: _scrolled ? c.borderOpaque : c.borderOpaque.withValues(alpha: 0)),
            Expanded(
              child: NotificationListener<Notification>(
                onNotification: _onScroll,
                child: SingleChildScrollView(padding: const EdgeInsets.all(WsSpace.s400), child: w.body),
              ),
            ),
            ?w.footer,
          ]),
        ),
      ),
    );
  }
}

/// A route that slides a [WsFullScreenModal] up from the bottom (`duration-sheet`,
/// `easing-sheet`) and back down in `duration-fast`. Under reduced motion it appears in place.
Route<T> wsFullScreenRoute<T>(WidgetBuilder builder) => _WsFullScreenRoute<T>(builder);

// Curves its animation once and disposes it with the route, like [_WsModalRoute].
class _WsFullScreenRoute<T> extends PageRouteBuilder<T> {
  _WsFullScreenRoute(WidgetBuilder builder)
      : super(
          fullscreenDialog: true,
          transitionDuration: WsMotion.sheetRise.duration,
          reverseTransitionDuration: WsMotion.sheetRise.exitDuration,
          pageBuilder: (context, _, _) => builder(context),
        );

  CurvedAnimation? _curved;

  // Under reduced motion the modal appears in place, so the route also skips the wait a slide would
  // take; otherwise taps and focus would stay blocked for `duration-sheet` with nothing moving.
  bool get _reduceMotion => navigator?.context.wsReduceMotion ?? false;

  @override
  Duration get transitionDuration => _reduceMotion ? Duration.zero : super.transitionDuration;

  @override
  Duration get reverseTransitionDuration => _reduceMotion ? Duration.zero : super.reverseTransitionDuration;

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) {
    if (context.wsReduceMotion) return child;
    final curved = _curved ??= CurvedAnimation(parent: animation, curve: WsMotion.sheetRise.curve, reverseCurve: WsMotion.sheetRise.reverseCurve);
    return SlideTransition(position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(curved), child: child);
  }

  @override
  void dispose() {
    _curved?.dispose();
    super.dispose();
  }
}

// Present above a header inside [WsBottomSheet], which draws its own interactive grabber on
// phones and none when docked, so the header hides its decorative one. [band] is true on phones,
// where the sheet already reserves the handle's 48px band above the header, so the header adds no
// top padding of its own there.
class _SheetChrome extends InheritedWidget {
  const _SheetChrome({required super.child, this.band = false});

  final bool band;

  static _SheetChrome? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_SheetChrome>();

  @override
  bool updateShouldNotify(_SheetChrome old) => false;
}

/// The header of a [WsBottomSheet]: optional grabber, centered title and description, a round
/// leading action (back) and trailing action (close), and an optional progress bar or divider.
class WsSheetHeader extends StatelessWidget {
  /// Creates a sheet header.
  const WsSheetHeader({super.key, this.title, this.description, this.onBack, this.onClose, this.progress, this.divider = false, this.grabber = true});

  /// Centered title in `heading-small`, up to two lines.
  final String? title;

  /// One or two centered lines under the title: "To 1420 Sunset Blvd".
  final String? description;

  /// Shows a round back button on the left.
  final VoidCallback? onBack;

  /// Shows a round close button on the right.
  final VoidCallback? onClose;

  /// 0–1 shows a progress bar under the header (multi-step flows).
  final double? progress;

  /// Shows a hairline under the header when the content scrolls.
  final bool divider;

  /// Shows the drag handle on a standalone header. Inside a [WsBottomSheet] the sheet draws its
  /// own interactive handle on phones and none when docked, whatever this says.
  final bool grabber;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final chrome = _SheetChrome.maybeOf(context);
    final showGrabber = grabber && chrome == null;
    final flushTop = showGrabber || (chrome?.band ?? false);
    final hasActions = onBack != null || onClose != null;
    final hasRow = title != null || description != null || hasActions;
    // Centers the first title line on the round buttons when there are any; without buttons the
    // title starts flush so the header doesn't float low under the handle band (peek).
    final titleStyle = WsType.headingSmall;
    final titleLine = MediaQuery.textScalerOf(context).scale(titleStyle.fontSize ?? 0) * (titleStyle.height ?? 1);
    final titleTop = hasActions ? math.max(0.0, (wsMinTapTarget - titleLine) / 2) : 0.0;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      if (showGrabber) const _GrabberBar(),
      if (hasRow)
        Padding(
          padding: EdgeInsetsDirectional.fromSTEB(WsSpace.s300, flushTop ? WsSpace.s0 : WsSpace.s300, WsSpace.s300, WsSpace.s300),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              width: wsMinTapTarget,
              child: onBack == null ? null : WsIconButton(icon: Icons.arrow_back_rounded, semanticLabel: 'Back', onPressed: onBack, size: WsButtonSize.small),
            ),
            Expanded(
              child: Padding(
                padding: EdgeInsetsDirectional.only(top: titleTop, start: WsSpace.s200, end: WsSpace.s200),
                child: Column(children: [
                  if (title != null)
                    Semantics(header: true, child: Text(title!, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: titleStyle.copyWith(color: c.contentPrimary))),
                  if (description != null)
                    Text(description!, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: WsType.paragraphSmall.copyWith(color: c.contentSecondary)),
                ]),
              ),
            ),
            SizedBox(
              width: wsMinTapTarget,
              child: onClose == null ? null : WsIconButton(icon: Icons.close_rounded, semanticLabel: 'Close', onPressed: onClose, size: WsButtonSize.small),
            ),
          ]),
        ),
      if (progress != null)
        Padding(padding: const EdgeInsetsDirectional.symmetric(horizontal: WsSpace.s400), child: WsProgressBar(value: progress))
      else if (divider)
        const WsDivider(),
    ]);
  }
}

// The 36x4 grabber pill, in `border-input` so it keeps 3:1, centered in a 20px band.
// 36 has no WsSpace step (32/40); token request filed for a `grabber-width` size token.
const double _grabberWidth = 36;

class _GrabberBar extends StatelessWidget {
  const _GrabberBar({this.active = false});

  final bool active;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    return SizedBox(
      height: WsSpace.s500,
      child: Center(
        child: AnimatedContainer(
          duration: context.wsDuration(WsDuration.fast),
          curve: WsEasing.standard,
          width: _grabberWidth,
          height: WsSpace.s100,
          decoration: BoxDecoration(color: active ? c.contentSecondary : c.borderInput, borderRadius: BorderRadius.circular(WsRadius.pill)),
        ),
      ),
    );
  }
}

/// Snap points of a [WsBottomSheet], as fractions of the available height.
@immutable
class WsSheetSnaps {
  /// Creates snap points; each must be larger than the one before.
  const WsSheetSnaps({this.peek = 0.22, this.half = 0.5, this.full = 0.92}) : assert(0 < peek && peek < half && half < full && full <= 1);

  /// Lowest point: the header and a glimpse of content over the map.
  final double peek;

  /// Default resting point.
  final double half;

  /// Nearly full height; the map stays visible above.
  final double full;

  /// [peek], [half] and [full], low to high.
  List<double> get all => [peek, half, full];
}

/// THE core surface: a sheet over the map that the customer drags between peek, half and full,
/// by its content or by its header. Keyboard users focus the grabber and press Up, Down or
/// Enter; screen readers adjust it like a slider. From `WsBreakpoint.large` up it docks to the
/// start side (left, or right in right-to-left layouts) at 420px instead.
class WsBottomSheet extends StatefulWidget {
  /// Creates a bottom sheet.
  const WsBottomSheet({super.key, required this.builder, this.header, this.dock, this.snaps = const WsSheetSnaps(), this.initialSnap = 1, this.controller})
      : assert(initialSnap >= 0 && initialSnap <= 2);

  /// Builds the scrolling content. Attach the [ScrollController] to the content's scroll view so
  /// dragging the content also drags the sheet.
  final Widget Function(BuildContext context, ScrollController controller) builder;

  /// Usually a [WsSheetHeader]; dragging it moves the sheet.
  final Widget? header;

  /// Pinned actions under the content, e.g. a [WsButtonDock].
  final Widget? dock;

  /// Where the sheet rests when released.
  final WsSheetSnaps snaps;

  /// Index into [WsSheetSnaps.all] to start at.
  final int initialSnap;

  /// Drive snapping from outside (e.g. expand when a search field gains focus). Must not change
  /// for the lifetime of the sheet.
  final DraggableScrollableController? controller;

  @override
  State<WsBottomSheet> createState() => _WsBottomSheetState();
}

class _WsBottomSheetState extends State<WsBottomSheet> with SingleTickerProviderStateMixin {
  // Ownership is fixed when the sheet is created, so a caller's controller is never disposed here
  // even if a later rebuild stops passing it.
  late final bool _ownsCtrl;
  late final DraggableScrollableController _ctrl;

  @override
  void initState() {
    super.initState();
    _ownsCtrl = widget.controller == null;
    _ctrl = widget.controller ?? DraggableScrollableController();
  }

  // Drives the sheet's size along a WsMotion.settle spring after a drag is released.
  late final AnimationController _settle = AnimationController.unbounded(vsync: this)
    ..addListener(() {
      if (_ctrl.isAttached) _ctrl.jumpTo(_settle.value.clamp(widget.snaps.peek, widget.snaps.full));
    });

  static const _snapNames = ['Collapsed', 'Half height', 'Full height'];

  // Release builds skip the constructor's assert; keep an out-of-range index from throwing.
  int get _initialSnap => widget.initialSnap.clamp(0, 2);

  @override
  void dispose() {
    _settle.dispose();
    if (_ownsCtrl) _ctrl.dispose();
    super.dispose();
  }

  int _nearest() {
    final snaps = widget.snaps.all;
    var i = 0;
    for (var k = 1; k < snaps.length; k++) {
      if ((snaps[k] - _ctrl.size).abs() < (snaps[i] - _ctrl.size).abs()) i = k;
    }
    return i;
  }

  void _snapTo(int i) {
    if (!_ctrl.isAttached) return;
    _settle.stop();
    final spec = WsMotion.sheet.resolve(context);
    // Reduced motion resolves to a zero duration, which animateTo rejects; jump instead.
    if (spec.duration == Duration.zero) {
      _ctrl.jumpTo(widget.snaps.all[i]);
    } else {
      _ctrl.animateTo(widget.snaps.all[i], duration: spec.duration, curve: spec.curve);
    }
  }

  // dir 1 expands, -1 collapses, 0 cycles peek, half, full, peek.
  void _snapBy(int dir) {
    if (!_ctrl.isAttached) return;
    final i = _nearest();
    _snapTo(dir == 0 ? (i + 1) % 3 : (i + dir).clamp(0, 2));
  }

  void _drag(DragUpdateDetails d, double height) {
    if (!_ctrl.isAttached || height <= 0) return;
    // The finger takes over from any settle still running.
    _settle.stop();
    _ctrl.jumpTo((_ctrl.size - d.primaryDelta! / height).clamp(widget.snaps.peek, widget.snaps.full));
  }

  // A fling moves one snap in its direction; a slow release settles on the nearest snap. Either
  // way the sheet lands on a WsMotion spring that carries the release velocity (sizes per second).
  void _release(DragEndDetails d, double height) {
    if (!_ctrl.isAttached || height <= 0) return;
    final velocity = -(d.primaryVelocity ?? 0) / height;
    final snaps = widget.snaps.all;
    var target = _nearest();
    final fling = velocity.abs() > 0.6;
    if (velocity > 0.6) {
      target = snaps.indexWhere((s) => s > _ctrl.size + 0.01);
      if (target < 0) target = snaps.length - 1;
    } else if (velocity < -0.6) {
      target = snaps.lastIndexWhere((s) => s < _ctrl.size - 0.01);
      if (target < 0) target = 0;
    }
    _settle.value = _ctrl.size;
    _settle.animateWith(WsMotion.settle(
      from: _ctrl.size,
      to: snaps[target],
      velocity: velocity,
      spring: fling ? WsMotion.flingSpring : WsMotion.settleSpring,
      reduceMotion: context.wsReduceMotion,
    ));
  }

  // The grabber: one node that is focusable, cycles on Enter, snaps with Up and Down, and is
  // adjustable (increase / decrease) for screen readers, with the current snap as its value.
  Widget _handle() {
    return ListenableBuilder(
      listenable: _ctrl,
      builder: (context, _) {
        final i = _ctrl.isAttached ? _nearest() : _initialSnap;
        return MergeSemantics(
          child: Semantics(
            value: _snapNames[i],
            increasedValue: i < 2 ? _snapNames[i + 1] : null,
            decreasedValue: i > 0 ? _snapNames[i - 1] : null,
            onIncrease: i < 2 ? () => _snapTo(i + 1) : null,
            onDecrease: i > 0 ? () => _snapTo(i - 1) : null,
            child: CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.arrowUp): () => _snapBy(1),
                const SingleActivator(LogicalKeyboardKey.arrowDown): () => _snapBy(-1),
              },
              child: WsPressable(
                onPressed: () => _snapBy(0),
                button: false,
                semanticLabel: 'Sheet handle',
                excludeSemantics: true,
                borderRadius: BorderRadius.circular(WsRadius.r200),
                // A 56 by 48 target (iOS 44 and Android 48 both met) that fills the header strip's
                // reserved 48px band; the pill stays in the band's top 20px.
                minSize: const Size(56, 48),
                builder: (context, s) => SizedBox(
                  width: 56,
                  height: 48,
                  child: Align(alignment: Alignment.topCenter, child: _GrabberBar(active: s.active)),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      if (box.maxWidth >= WsBreakpoint.large) {
        return Align(
          alignment: AlignmentDirectional.centerStart,
          child: Container(
            width: 420,
            margin: const EdgeInsets.all(WsSpace.s400),
            clipBehavior: Clip.antiAlias,
            decoration: _surface(context, radius: BorderRadius.circular(WsRadius.r400), shadow: context.wsShadows.s500),
            child: Column(children: [
              if (widget.header case final h?) _SheetChrome(child: h),
              Expanded(child: _DockedContent(builder: widget.builder)),
              ?widget.dock,
            ]),
          ),
        );
      }
      final height = box.maxHeight;
      const radius = BorderRadius.vertical(top: Radius.circular(WsRadius.r400));
      return DraggableScrollableSheet(
        controller: _ctrl,
        initialChildSize: widget.snaps.all[_initialSnap],
        minChildSize: widget.snaps.peek,
        maxChildSize: widget.snaps.full,
        snap: true,
        snapSizes: widget.snaps.all,
        // DraggableScrollableSheet asserts a non-zero snap duration, so reduced motion snaps in
        // one frame instead of zero.
        snapAnimationDuration: context.wsReduceMotion ? const Duration(milliseconds: 1) : WsDuration.sheet,
        builder: (context, scroll) => DecoratedBox(
          decoration: _surface(context, radius: radius, shadow: context.wsShadows.s600),
          child: ClipRRect(
            borderRadius: radius,
            child: _SheetLayout(
              // The header strip is a pointer target only (tap cycles, drag moves the sheet). Its
              // gestures stay out of the semantics tree: the handle is the one labeled node that
              // carries tap and the adjustable snap, and the content keeps its own scroll node.
              header: GestureDetector(
                excludeFromSemantics: true,
                behavior: HitTestBehavior.opaque,
                onTap: () => _snapBy(0),
                onVerticalDragUpdate: (d) => _drag(d, height),
                onVerticalDragEnd: (d) => _release(d, height),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                  // Reserves the handle's whole 48px target (the pill shows in its top 20px), so the
                  // handle, laid over this band, never covers the header or the content below.
                  const SizedBox(height: 48),
                  if (widget.header case final h?) _SheetChrome(band: true, child: h),
                ]),
              ),
              handle: GestureDetector(
                excludeFromSemantics: true,
                onVerticalDragUpdate: (d) => _drag(d, height),
                onVerticalDragEnd: (d) => _release(d, height),
                child: _handle(),
              ),
              content: widget.builder(context, scroll),
              dock: widget.dock,
            ),
          ),
        ),
      );
    });
  }
}

enum _SheetSlot { header, content, dock, handle }

// Header on top, dock at the bottom, content in between. Once the space under the header is less
// than twice the dock (toward peek), the dock slides down past the bottom edge, clipped, so at peek
// the header has the sheet to itself and nothing overflows. The handle is laid last, centered at
// the top, inside the 48px band the header strip reserves for it, so it overlaps nothing else.
class _SheetLayout extends StatelessWidget {
  const _SheetLayout({required this.header, required this.content, required this.handle, this.dock});

  final Widget header;
  final Widget content;
  final Widget handle;
  final Widget? dock;

  @override
  Widget build(BuildContext context) => CustomMultiChildLayout(
        delegate: _SheetLayoutDelegate(),
        children: [
          LayoutId(id: _SheetSlot.header, child: header),
          LayoutId(id: _SheetSlot.content, child: content),
          if (dock != null) LayoutId(id: _SheetSlot.dock, child: dock!),
          LayoutId(id: _SheetSlot.handle, child: handle),
        ],
      );
}

class _SheetLayoutDelegate extends MultiChildLayoutDelegate {
  @override
  void performLayout(Size size) {
    final width = BoxConstraints.tightFor(width: size.width);
    final header = layoutChild(_SheetSlot.header, width).height;
    positionChild(_SheetSlot.header, Offset.zero);
    final dock = hasChild(_SheetSlot.dock) ? layoutChild(_SheetSlot.dock, width).height : 0.0;
    final room = math.max(0.0, size.height - header);
    final dockTop = size.height - (room - dock).clamp(0.0, dock);
    layoutChild(_SheetSlot.content, BoxConstraints.tightFor(width: size.width, height: math.max(0, dockTop - header)));
    positionChild(_SheetSlot.content, Offset(0, header));
    if (hasChild(_SheetSlot.dock)) positionChild(_SheetSlot.dock, Offset(0, dockTop));
    final handle = layoutChild(_SheetSlot.handle, BoxConstraints.loose(size));
    positionChild(_SheetSlot.handle, Offset((size.width - handle.width) / 2, 0));
  }

  @override
  bool shouldRelayout(_SheetLayoutDelegate old) => false;
}

// Owns the scroll controller the builder expects when the sheet is docked and not draggable.
class _DockedContent extends StatefulWidget {
  const _DockedContent({required this.builder});

  final Widget Function(BuildContext context, ScrollController controller) builder;

  @override
  State<_DockedContent> createState() => _DockedContentState();
}

class _DockedContentState extends State<_DockedContent> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _scroll);
}

/// Which edge a [WsDrawer] slides from.
enum WsDrawerSide {
  /// From the left: menus.
  left,

  /// From the right: filters.
  right,
}

/// A side panel for filters or menus over a scrim, on `background-primary` with a
/// `border-opaque` hairline along its inner edge. Show it with [showWsDrawer].
class WsDrawer extends StatelessWidget {
  /// Creates a drawer.
  const WsDrawer({super.key, required this.title, required this.child, this.footer, this.onClose, this.width = 360});

  /// Header title in `heading-medium`: "Filters". Also names the panel for assistive tech.
  final String title;

  /// The scrolling content, padded by `scale-400`.
  final Widget child;

  /// Usually a [WsButtonDock] ("Clear all" / "Show 214 results").
  final Widget? footer;

  /// Close action; defaults to popping the route.
  final VoidCallback? onClose;

  /// Preferred width; on narrow screens the drawer leaves 48px of scrim to tap.
  final double width;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    return _routeSemantics(
      title: title,
      child: Material(
        color: c.backgroundPrimary,
        // Drawn in front, so a footer with its own fill never hides the edge hairline.
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(border: Border.symmetric(vertical: BorderSide(color: c.borderOpaque))),
          child: SizedBox(
            width: math.max(0, math.min(width, MediaQuery.sizeOf(context).width - 48)),
            // Keeps the content and footer above the on-screen keyboard, e.g. a price field.
            child: _keyboardSafe(
              context,
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(WsSpace.s400, WsSpace.s200, WsSpace.s200, WsSpace.s200),
                  child: Row(children: [
                    Expanded(child: Semantics(header: true, child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.headingMedium.copyWith(color: c.contentPrimary)))),
                    WsIconButton(icon: Icons.close_rounded, semanticLabel: 'Close', kind: WsIconButtonKind.tertiary, onPressed: onClose ?? () => Navigator.of(context).maybePop()),
                  ]),
                ),
                const WsDivider(),
                Expanded(child: SingleChildScrollView(padding: const EdgeInsets.all(WsSpace.s400), child: child)),
                ?footer,
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Slides a drawer in from [side] over a scrim (`duration-sheet`, `easing-sheet`) and out in
/// `duration-fast`; Escape or a scrim tap closes it.
Future<T?> showWsDrawer<T>(BuildContext context, {required WidgetBuilder builder, WsDrawerSide side = WsDrawerSide.right}) {
  final left = side == WsDrawerSide.left;
  return _pushWsModal<T>(
    context,
    motion: WsMotion.sheetRise,
    builder: (context) => Align(alignment: left ? Alignment.centerLeft : Alignment.centerRight, child: builder(context)),
    transition: (context, curved, child) => SlideTransition(
      position: Tween(begin: Offset(left ? -1 : 1, 0), end: Offset.zero).animate(curved),
      child: child,
    ),
  );
}
