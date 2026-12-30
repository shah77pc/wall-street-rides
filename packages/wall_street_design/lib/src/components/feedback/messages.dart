import 'dart:async';
import 'dart:collection';
import 'dart:ui' show FlutterView;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../foundation/color_math.dart';
import '../../foundation/interaction.dart';
import '../../foundation/theme.dart';
import '../../foundation/tokens.g.dart';
import '../../motion/motion_specs.dart';
import '../action/action_extras.dart';

/// Solid fill and foreground for high-priority messages (system banner, toast). The same in both
/// themes so a red strip always reads as a problem; every pair meets 4.5:1.
({Color fill, Color fg}) wsSolidTone(BuildContext context, WsTone tone) {
  final c = context.ws;
  return switch (tone) {
    WsTone.neutral => (fill: c.backgroundInverse, fg: c.contentInverse),
    WsTone.accent || WsTone.info => (fill: WsPrimitives.blue500, fg: WsPrimitives.white),
    WsTone.positive => (fill: WsPrimitives.green700, fg: WsPrimitives.white),
    WsTone.warning => (fill: WsPrimitives.yellow400, fg: WsPrimitives.black),
    WsTone.negative => (fill: WsPrimitives.red600, fg: WsPrimitives.white),
  };
}

// How much of its own foreground a message control keeps while hovered or pressed.
const double _hoverAlpha = 0.72;

// Message icons sit in dense rows, so they use the 20px dense icon size.
const double _iconSize = 20;

// How much of its own foreground a tappable strip lays over itself while hovered or pressed.
const double _tintAlpha = 0.08;

/// Underlined SemiBold `label-small` text action on a colored strip or card (system banner,
/// snackbar), the link treatment in the message's own foreground, with a 44px hit area (or
/// [tapTargetSize] when set). Dimmed while [onPressed] is null.
class _InlineAction extends StatelessWidget {
  const _InlineAction({required this.label, required this.onPressed, required this.color, this.tapTargetSize});

  final String label;
  final VoidCallback? onPressed;
  final Color color;
  final double? tapTargetSize;

  @override
  Widget build(BuildContext context) => WsPressable(
        onPressed: onPressed,
        semanticLabel: label,
        excludeSemantics: true,
        borderRadius: BorderRadius.circular(WsRadius.r100),
        focusRingColor: color,
        minSize: wsTapTargetSize(tapTargetSize),
        builder: (context, s) {
          final fg = s.active ? color.withValues(alpha: _hoverAlpha) : color;
          return AnimatedOpacity(
            opacity: onPressed == null ? WsOpacity.disabled : 1,
            duration: context.wsDuration(WsDuration.fast),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: WsSpace.s200),
              child: Text(
                label,
                maxLines: 1,
                style: WsType.labelSmall.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w600,
                  fontVariations: const [FontVariation('wght', 600)],
                  decoration: TextDecoration.underline,
                  decorationColor: fg,
                ),
              ),
            ),
          );
        },
      );
}

/// A 20px close button with a 44px hit area (or [tapTargetSize]) for message surfaces, drawn in
/// the surface's own foreground so it works on subtle, solid, inverse and raised fills alike.
class _CloseButton extends StatelessWidget {
  const _CloseButton({required this.label, required this.onPressed, required this.color, this.tapTargetSize});

  final String label;
  final VoidCallback onPressed;
  final Color color;
  final double? tapTargetSize;

  @override
  Widget build(BuildContext context) => WsPressable(
        onPressed: onPressed,
        semanticLabel: label,
        excludeSemantics: true,
        focusRingColor: color,
        minSize: wsTapTargetSize(tapTargetSize),
        builder: (context, s) => Icon(Icons.close_rounded, size: _iconSize, color: s.active ? color.withValues(alpha: _hoverAlpha) : color),
      );
}

/// An inline message about the page or feature it sits in, e.g. a carrier exception on an order.
/// Stays until dismissed or until the state that caused it is resolved.
class WsBanner extends StatelessWidget {
  /// Creates a banner.
  const WsBanner({super.key, required this.message, this.title, this.tone = WsTone.info, this.icon, this.actionLabel, this.onAction, this.onDismiss, this.tapTargetSize})
      : assert(tapTargetSize == null || tapTargetSize >= 44, 'tapTargetSize must be at least 44');

  /// One or two sentences: what happened and what to do.
  final String message;

  /// Optional lead in `label-medium`: "Carrier exception".
  final String? title;

  /// State color. Neutral sits on `background-tertiary`, info on `accent-subtle` with an
  /// `content-accent` icon; the others on their subtle fill.
  final WsTone tone;

  /// Overrides the tone's default icon.
  final IconData? icon;

  /// A link-style action: "View details".
  final String? actionLabel;

  /// Called by the action link.
  final VoidCallback? onAction;

  /// Shows a close button.
  final VoidCallback? onDismiss;

  /// Minimum hit area of the action link and the close button, at least 44; null keeps 44 by 44.
  /// Both keep their painted size.
  final double? tapTargetSize;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final t = wsToneColors(context, tone);
    // Info gets the accent tint so it never reads as the untoned neutral banner.
    final fill = switch (tone) {
      WsTone.neutral => c.backgroundTertiary,
      WsTone.info => c.accentSubtle,
      _ => t.background,
    };
    final iconColor = switch (tone) {
      WsTone.neutral => c.contentPrimary,
      WsTone.info => c.contentAccent,
      _ => t.foreground,
    };
    // The first line of text, the tone icon and the 44px dismiss target all center on the same
    // line (22px below the top edge), so the close button never floats above or below the title.
    // The link's own 44px target supplies the space under it, so the text column drops its bottom
    // padding when there is one.
    return Semantics(
      container: true,
      liveRegion: tone == WsTone.negative || tone == WsTone.warning,
      child: Container(
        // Directional, so the close button keeps its tight edge at the reading end in RTL too.
        padding: EdgeInsetsDirectional.only(start: WsSpace.s400, end: onDismiss == null ? WsSpace.s400 : WsSpace.s100),
        decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(WsRadius.r300)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: WsSpace.s300), child: Icon(icon ?? wsToneIcon(tone), size: _iconSize, color: iconColor)),
          const SizedBox(width: WsSpace.s300),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: WsSpace.s300, bottom: actionLabel == null ? WsSpace.s300 : 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (title != null) Text(title!, style: WsType.labelMedium.copyWith(color: c.contentPrimary)),
                Text(message, style: WsType.paragraphSmall.copyWith(color: c.contentPrimary)),
                if (actionLabel != null) WsLink(label: actionLabel!, onPressed: onAction, style: WsType.labelSmall, tapTargetSize: tapTargetSize),
              ]),
            ),
          ),
          if (onDismiss != null) _CloseButton(label: 'Dismiss', onPressed: onDismiss!, color: c.contentSecondary, tapTargetSize: tapTargetSize),
        ]),
      ),
    );
  }
}

/// Connection state of the live WebSocket, for [WsSystemBanner.connection].
enum WsConnectionState {
  /// First connection in progress.
  connecting,

  /// Live; the banner hides.
  connected,

  /// Dropped; retrying on a countdown.
  reconnecting,

  /// No network.
  offline,

  /// Back after a drop; shown briefly before hiding.
  restored,
}

/// A full-width strip pinned to the top of the app for global, high-priority states that affect
/// everything, such as the live connection dropping. It pushes content down, extends behind the
/// status bar, and stays until the state resolves. Supports up to two actions.
class WsSystemBanner extends StatelessWidget {
  /// Creates a system banner.
  const WsSystemBanner({super.key, required this.message, this.tone = WsTone.warning, this.icon, this.actions = const [], this.onPressed, this.tapTargetSize})
      : assert(tapTargetSize == null || tapTargetSize >= 44, 'tapTargetSize must be at least 44');

  /// The live-connection banner the app shows from its socket state. Hidden (returns an empty box)
  /// once connected.
  factory WsSystemBanner.connection({Key? key, required WsConnectionState state, int? retryInSeconds, VoidCallback? onRetry}) {
    return switch (state) {
      WsConnectionState.connecting => WsSystemBanner(key: key, tone: WsTone.info, icon: Icons.sync_rounded, message: 'Connecting to live updates'),
      WsConnectionState.reconnecting => WsSystemBanner(
          key: key,
          tone: WsTone.warning,
          icon: Icons.wifi_tethering_error_rounded,
          message: retryInSeconds == null ? 'Connection lost. Reconnecting' : 'Connection lost. Reconnecting in $retryInSeconds s',
          actions: [if (onRetry != null) WsSystemBannerAction('Retry now', onRetry)],
        ),
      WsConnectionState.offline => WsSystemBanner(
          key: key,
          tone: WsTone.negative,
          icon: Icons.wifi_off_rounded,
          message: "You're offline. Tracking will update when you reconnect",
          actions: [if (onRetry != null) WsSystemBannerAction('Retry', onRetry)],
        ),
      WsConnectionState.restored => WsSystemBanner(key: key, tone: WsTone.positive, icon: Icons.check_circle_rounded, message: 'Back online. Tracking is live again'),
      WsConnectionState.connected => WsSystemBanner._hidden(key: key),
    };
  }

  const WsSystemBanner._hidden({super.key})
      : message = '',
        tone = WsTone.neutral,
        icon = null,
        actions = const [],
        onPressed = null,
        tapTargetSize = null;

  /// One sentence on the state and what happens next: "Connection lost. Reconnecting in 4 s".
  final String message;

  /// Solid strip color from [wsSolidTone].
  final WsTone tone;

  /// Overrides the tone's default icon.
  final IconData? icon;

  /// Up to two actions, shown as underlined text at the end.
  final List<WsSystemBannerAction> actions;

  /// Makes the whole strip one tap target with a chevron (single-action banners).
  final VoidCallback? onPressed;

  /// Minimum hit area of each action, at least 44; null keeps 44 by 44. The actions keep their
  /// painted size.
  final double? tapTargetSize;

  @override
  Widget build(BuildContext context) {
    if (message.isEmpty) return const SizedBox.shrink();
    final s = wsSolidTone(context, tone);
    // One line is a 44px strip; longer messages wrap with 12px above and below.
    Widget body(WsInteraction p) => AnimatedContainer(
          duration: context.wsDuration(WsDuration.fast),
          curve: WsEasing.standard,
          // A tappable strip lightens (or darkens) by a tint of its own foreground on hover.
          color: p.active ? s.fg.withValues(alpha: _tintAlpha) : s.fg.withValues(alpha: 0),
          padding: EdgeInsetsDirectional.only(start: WsSpace.s400, end: actions.isEmpty ? WsSpace.s400 : WsSpace.s200),
          constraints: const BoxConstraints(minHeight: wsMinTapTarget),
          child: Row(children: [
            Icon(icon ?? wsToneIcon(tone), size: _iconSize, color: s.fg),
            const SizedBox(width: WsSpace.s300),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: WsSpace.s300),
                child: Text(message, style: WsType.labelSmall.copyWith(color: s.fg)),
              ),
            ),
            for (final a in actions.take(2)) _InlineAction(label: a.label, onPressed: a.onPressed, color: s.fg, tapTargetSize: tapTargetSize),
            if (onPressed != null && actions.isEmpty) ...[const SizedBox(width: WsSpace.s200), Icon(Icons.chevron_right_rounded, size: _iconSize, color: s.fg)],
          ]),
        );
    return Semantics(
      container: true,
      liveRegion: true,
      child: ColoredBox(
        color: s.fill,
        child: SafeArea(
          bottom: false,
          child: onPressed == null || actions.isNotEmpty
              ? body(const WsInteraction())
              : WsPressable(onPressed: onPressed, semanticLabel: message, excludeSemantics: true, borderRadius: BorderRadius.zero, builder: (context, p) => body(p)),
        ),
      ),
    );
  }
}

/// An action in a [WsSystemBanner].
@immutable
class WsSystemBannerAction {
  /// Creates an action.
  const WsSystemBannerAction(this.label, this.onPressed);

  /// What it does: "Retry now".
  final String label;

  /// Called when used.
  final VoidCallback onPressed;
}

/// A brief confirmation of something the customer just did, e.g. "Removed from bag. Undo".
/// Black (white in dark), floats at the top, and leaves on its own. Show it with
/// [showWsSnackbar], which also announces it to screen readers.
class WsSnackbar extends StatelessWidget {
  /// Creates a snackbar; usually shown with [showWsSnackbar].
  const WsSnackbar({super.key, required this.message, this.icon, this.actionLabel, this.onAction, this.tapTargetSize})
      : assert(tapTargetSize == null || tapTargetSize >= 44, 'tapTargetSize must be at least 44');

  /// One short sentence in past tense: "Address saved".
  final String message;

  /// Optional 20px leading icon.
  final IconData? icon;

  /// At most one action, such as "Undo" or "View".
  final String? actionLabel;

  /// Called by the action.
  final VoidCallback? onAction;

  /// Minimum hit area of the action, at least 44; null keeps 44 by 44. The link keeps its size.
  final double? tapTargetSize;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    return Semantics(
      container: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48, maxWidth: 560),
        padding: const EdgeInsetsDirectional.only(start: WsSpace.s400, end: WsSpace.s200),
        decoration: BoxDecoration(color: c.backgroundInverse, borderRadius: BorderRadius.circular(WsRadius.r300), boxShadow: context.wsShadows.s700),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: _iconSize, color: c.contentInverse), const SizedBox(width: WsSpace.s300)],
          Flexible(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: WsSpace.s300),
              child: Text(message, style: WsType.paragraphSmall.copyWith(color: c.contentInverse)),
            ),
          ),
          if (actionLabel != null) ...[
            const SizedBox(width: WsSpace.s100),
            _InlineAction(label: actionLabel!, onPressed: onAction, color: c.contentInverse, tapTargetSize: tapTargetSize),
          ] else
            const SizedBox(width: WsSpace.s200),
        ]),
      ),
    );
  }
}

// One pending snackbar.
class _SnackRequest {
  _SnackRequest({required this.message, required this.icon, required this.actionLabel, required this.onAction, required this.duration, required this.view, required this.direction, required this.tapTargetSize});

  final String message;
  final IconData? icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Duration duration;
  final FlutterView view;
  final TextDirection direction;
  final double? tapTargetSize;
}

// Snackbars waiting for one overlay, shown one at a time. Kept per overlay (and dropped with it),
// so a torn-down app or test never leaves a stuck queue behind.
class _SnackQueue {
  final Queue<_SnackRequest> pending = Queue();
  bool showing = false;
}

final Expando<_SnackQueue> _snackQueues = Expando('WsSnackbar queues');

/// Shows a [WsSnackbar] at the top of the root overlay, one at a time, and announces it. It slides
/// in with `duration-moderate` / `easing-enter`, stays [duration] (paused while hovered or while
/// its action has keyboard focus), and leaves with `duration-fast` / `easing-exit`.
/// [tapTargetSize] is passed to [WsSnackbar.tapTargetSize].
void showWsSnackbar(BuildContext context, {required String message, IconData? icon, String? actionLabel, VoidCallback? onAction, Duration duration = const Duration(seconds: 4), double? tapTargetSize}) {
  assert(tapTargetSize == null || tapTargetSize >= 44, 'tapTargetSize must be at least 44');
  final overlay = Overlay.of(context, rootOverlay: true);
  final queue = _snackQueues[overlay] ??= _SnackQueue();
  queue.pending.add(_SnackRequest(
    message: message,
    icon: icon,
    actionLabel: actionLabel,
    onAction: onAction,
    duration: duration,
    view: View.of(context),
    direction: Directionality.of(context),
    tapTargetSize: tapTargetSize,
  ));
  if (!queue.showing) _showNextSnack(overlay, queue);
}

void _showNextSnack(OverlayState overlay, _SnackQueue queue) {
  if (!overlay.mounted || queue.pending.isEmpty) {
    queue.showing = false;
    return;
  }
  queue.showing = true;
  final request = queue.pending.removeFirst();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (context) => _SnackbarHost(
      request: request,
      onDone: () {
        entry.remove();
        entry.dispose();
        _showNextSnack(overlay, queue);
      },
    ),
  );
  overlay.insert(entry);
  SemanticsService.sendAnnouncement(request.view, request.message, request.direction);
}

// Owns one shown snackbar: its enter and exit motion and its timer, all disposed with it.
class _SnackbarHost extends StatefulWidget {
  const _SnackbarHost({required this.request, required this.onDone});

  final _SnackRequest request;
  final VoidCallback onDone;

  @override
  State<_SnackbarHost> createState() => _SnackbarHostState();
}

class _SnackbarHostState extends State<_SnackbarHost> with SingleTickerProviderStateMixin {
  // Leaves the queue in the same frame the exit ends, so the next snackbar follows at once.
  late final AnimationController _motion = AnimationController(vsync: this)
    ..addStatusListener((status) {
      if (status == AnimationStatus.dismissed && _closing && mounted) widget.onDone();
    });
  Timer? _timer;
  bool _started = false;
  bool _closing = false;
  bool _hovered = false;
  bool _focused = false;
  bool? _screenReader;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _motion.wsAnimateTo(1, WsMotion.enter.resolve(context));
    }
    // Turning a screen reader off releases a held snackbar (and turning one on holds it). Other
    // dependency changes (a theme switch, the keyboard opening) leave the countdown running, so a
    // busy screen never keeps restarting it and holding the snackbar open forever.
    final screenReader = MediaQuery.maybeAccessibleNavigationOf(context) ?? false;
    if (screenReader == _screenReader) return;
    _screenReader = screenReader;
    _restartTimer();
  }

  void _restartTimer() {
    _timer?.cancel();
    // Hover, focus, or an active screen reader hold the snackbar open: time-limited
    // content must not auto-dismiss while assistive tech reads it (WCAG 2.2.1).
    if (_closing || _hovered || _focused || (_screenReader ?? false)) return;
    _timer = Timer(widget.request.duration, _close);
  }

  void _close() {
    if (_closing || !mounted) return;
    _closing = true;
    _timer?.cancel();
    // Leaves on the exit half of the same spec: duration-fast, easing-exit. Always animateBack, as
    // wsAnimateTo would run forward (ending completed, never dismissed, so never leaving the queue)
    // when closed before the enter's first frame, at 0: a timer firing while frames are paused.
    final spec = WsMotion.enter.resolve(context);
    _motion.animateBack(0, duration: spec.exitDuration, curve: spec.exitCurve);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.request;
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(WsSpace.s400),
          child: Center(
            child: AnimatedBuilder(
              animation: _motion,
              builder: (context, child) => Opacity(opacity: _motion.value.clamp(0, 1), child: Transform.translate(offset: Offset(0, -WsSpace.s400 * (1 - _motion.value)), child: child)),
              // A snackbar held open for a screen reader has no close button, so it offers the
              // platform dismiss action (escape gesture, "Dismiss" in the actions menu) instead.
              child: Semantics(
                onDismiss: _close,
                child: MouseRegion(
                  onEnter: (_) {
                    _hovered = true;
                    _restartTimer();
                  },
                  onExit: (_) {
                    _hovered = false;
                    _restartTimer();
                  },
                  child: Focus(
                    canRequestFocus: false,
                    skipTraversal: true,
                    onFocusChange: (f) {
                      _focused = f;
                      _restartTimer();
                    },
                    child: Material(
                      type: MaterialType.transparency,
                      child: WsSnackbar(
                        message: r.message,
                        icon: r.icon,
                        actionLabel: r.actionLabel,
                        tapTargetSize: r.tapTargetSize,
                        onAction: r.onAction == null
                            ? null
                            : () {
                                r.onAction!();
                                _close();
                              },
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A richer notification for web and tablet: a solid tone card with a title, body, close button
/// and one optional compact pill action, e.g. "Out for delivery". Stack several in a
/// [WsToastStack].
class WsToast extends StatelessWidget {
  /// Creates a toast.
  const WsToast({super.key, required this.title, this.body, this.tone = WsTone.neutral, this.icon, this.actionLabel, this.onAction, this.onClose, this.tapTargetSize})
      : assert(tapTargetSize == null || tapTargetSize >= 44, 'tapTargetSize must be at least 44');

  /// What happened: "Out for delivery".
  final String title;

  /// Detail: "Your order arrives by 8 pm".
  final String? body;

  /// Solid card color from [wsSolidTone]; neutral is inverse.
  final WsTone tone;

  /// Optional 20px leading icon.
  final IconData? icon;

  /// Label of the compact pill action: "Track".
  final String? actionLabel;

  /// Called by the pill action.
  final VoidCallback? onAction;

  /// Shows a close button.
  final VoidCallback? onClose;

  /// Minimum hit area of the pill action and the close button, at least 44; null keeps 44 by 44.
  /// Both keep their painted size.
  final double? tapTargetSize;

  @override
  Widget build(BuildContext context) {
    final s = wsSolidTone(context, tone);
    // Same alignment rule as the banner: icon, title and the 44px close target share one center
    // line 22px below the top edge. Up to 340px wide; narrower when the screen is.
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 340),
        padding: EdgeInsetsDirectional.fromSTEB(WsSpace.s400, 0, onClose == null ? WsSpace.s400 : WsSpace.s100, WsSpace.s400),
        // Inside a WsToastStack the stack paints every shadow beneath every card instead.
        decoration: BoxDecoration(
          color: s.fill,
          borderRadius: BorderRadius.circular(WsRadius.r300),
          boxShadow: _WsToastStackScope.contains(context) ? null : context.wsShadows.s700,
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // Status tones fall back to their tone icon (as WsBanner and WsSystemBanner do), so a
          // negative or warning toast never signals its state by color alone. Neutral stays bare.
          if ((icon ?? (tone == WsTone.neutral ? null : wsToneIcon(tone))) case final glyph?) ...[
            Padding(padding: const EdgeInsets.only(top: WsSpace.s300), child: Icon(glyph, size: _iconSize, color: s.fg)),
            const SizedBox(width: WsSpace.s300),
          ],
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: WsSpace.s300),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(title, style: WsType.labelMedium.copyWith(color: s.fg)),
                if (body != null) Text(body!, style: WsType.paragraphSmall.copyWith(color: s.fg)),
                if (actionLabel != null) ...[
                  const SizedBox(height: WsSpace.s200),
                  WsPressable(
                    onPressed: onAction,
                    semanticLabel: actionLabel,
                    excludeSemantics: true,
                    minSize: wsTapTargetSize(tapTargetSize),
                    builder: (context, p) => AnimatedOpacity(
                      opacity: onAction == null ? WsOpacity.disabled : 1,
                      duration: context.wsDuration(WsDuration.fast),
                      child: AnimatedContainer(
                      duration: context.wsDuration(WsDuration.fast),
                      curve: WsEasing.standard,
                      height: WsSpace.s800,
                      padding: const EdgeInsets.symmetric(horizontal: WsSpace.s300),
                      // White-on-color toasts darken the pill so its label gains contrast. A black
                      // card (neutral in light) or dark text (warning, neutral in dark) tints it with
                      // the text color instead, so the pill always stands off its card.
                      decoration: BoxDecoration(
                        color: relativeLuminance(s.fill) < 0.05 || relativeLuminance(s.fg) < 0.5
                            ? Color.alphaBlend(s.fg.withValues(alpha: p.active ? 0.28 : 0.2), s.fill)
                            : Color.lerp(s.fill, WsPrimitives.black, p.active ? 0.3 : 0.18),
                        borderRadius: BorderRadius.circular(WsRadius.pill),
                      ),
                      // Sized to the label: a compact pill, not a full-width bar.
                      child: Center(widthFactor: 1, child: Text(actionLabel!, maxLines: 1, style: WsType.labelSmall.copyWith(color: s.fg))),
                      ),
                    ),
                  ),
                ],
              ]),
            ),
          ),
          if (onClose != null) _CloseButton(label: 'Close notification', onPressed: onClose!, color: s.fg, tapTargetSize: tapTargetSize),
        ]),
      ),
    );
  }
}

/// Lays out [WsToast]s in a column, right-aligned with `scale-200` between them, newest first.
/// Place it in the top-right corner of the app (at `z-toast`).
class WsToastStack extends StatelessWidget {
  /// Creates a stack of [toasts], newest first.
  const WsToastStack({super.key, required this.toasts});

  /// The toasts, newest first.
  final List<Widget> toasts;

  // The modal shadow blurs much further than the gap between toasts, so a toast's own shadow
  // would always smudge a neighbouring card. The stack paints every toast's shadow first and
  // every card on top, and the toasts drop their own shadow via [_WsToastStackScope].
  @override
  Widget build(BuildContext context) => _WsToastStackScope(
        child: _ToastShadows(
          shadows: context.wsShadows.s700,
          radius: WsRadius.r300,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < toasts.length; i++) ...[
                if (i > 0) const SizedBox(height: WsSpace.s200),
                _ToastSlot(child: toasts[i]),
              ],
            ],
          ),
        ),
      );
}

/// Tells [WsToast]s that their [WsToastStack] paints their shadow.
class _WsToastStackScope extends InheritedWidget {
  const _WsToastStackScope({required super.child});

  static bool contains(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_WsToastStackScope>() != null;

  @override
  bool updateShouldNotify(_WsToastStackScope oldWidget) => false;
}

/// Marks one toast of a [WsToastStack] so [_RenderToastShadows] can find its rect.
class _ToastSlot extends SingleChildRenderObjectWidget {
  const _ToastSlot({required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderToastSlot();
}

class _RenderToastSlot extends RenderProxyBox {}

/// Paints a rounded shadow under every [_ToastSlot] of its column before painting the column.
class _ToastShadows extends SingleChildRenderObjectWidget {
  const _ToastShadows({required this.shadows, required this.radius, required super.child});

  final List<BoxShadow> shadows;
  final double radius;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderToastShadows(shadows, radius);

  @override
  void updateRenderObject(BuildContext context, _RenderToastShadows renderObject) => renderObject
    ..shadows = shadows
    ..radius = radius;
}

class _RenderToastShadows extends RenderProxyBox {
  _RenderToastShadows(this._shadows, this._radius);

  List<BoxShadow> _shadows;
  set shadows(List<BoxShadow> value) {
    if (listEquals(value, _shadows)) return;
    _shadows = value;
    markNeedsPaint();
  }

  double _radius;
  set radius(double value) {
    if (value == _radius) return;
    _radius = value;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final flex = child;
    if (flex is RenderFlex) {
      var slot = flex.firstChild;
      while (slot != null) {
        final data = slot.parentData! as FlexParentData;
        if (slot is _RenderToastSlot && slot.hasSize && !slot.size.isEmpty) {
          final card = RRect.fromRectAndRadius((offset + data.offset) & slot.size, Radius.circular(_radius));
          for (final shadow in _shadows) {
            context.canvas.drawRRect(card.shift(shadow.offset).inflate(shadow.spreadRadius), shadow.toPaint());
          }
        }
        slot = data.nextSibling;
      }
    }
    super.paint(context, offset);
  }
}

/// A short inverse label that explains an icon or control. It shows on hover and long press, and
/// on keyboard focus of the control it wraps; it never carries essential information.
class WsTooltip extends StatefulWidget {
  /// Wraps [child] with a tooltip.
  const WsTooltip({super.key, required this.message, required this.child, this.preferBelow = true, this.excludeFromSemantics = false});

  /// A few words: "Recenter map".
  final String message;

  /// The control it explains.
  final Widget child;

  /// Shows below the control when there is room, else above.
  final bool preferBelow;

  /// Leaves the message out of the semantics tree, for controls whose label already says it.
  final bool excludeFromSemantics;

  @override
  State<WsTooltip> createState() => _WsTooltipState();
}

class _WsTooltipState extends State<WsTooltip> {
  final _tooltip = GlobalKey<TooltipState>();

  // Keyboard users get the same hint as pointer users when focus lands on the control.
  void _onFocus(bool focused) {
    if (focused && FocusManager.instance.highlightMode == FocusHighlightMode.traditional) {
      _tooltip.currentState?.ensureTooltipVisible();
    } else if (!focused) {
      Tooltip.dismissAllToolTips();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: _onFocus,
      child: Tooltip(
        key: _tooltip,
        message: widget.message,
        preferBelow: widget.preferBelow,
        excludeFromSemantics: widget.excludeFromSemantics,
        waitDuration: WsDuration.number,
        showDuration: const Duration(seconds: 3),
        exitDuration: context.wsDuration(WsDuration.fast),
        padding: const EdgeInsets.symmetric(horizontal: WsSpace.s300, vertical: WsSpace.s200),
        verticalOffset: 28,
        decoration: BoxDecoration(color: c.backgroundInverse, borderRadius: BorderRadius.circular(WsRadius.r100)),
        textStyle: WsType.paragraphXsmall.copyWith(color: c.contentInverse),
        child: widget.child,
      ),
    );
  }
}

// Widest a popover panel grows; the anchor also uses it to decide which edge to align to.
const double _popoverMaxWidth = 300;

/// The panel shown by [WsPopoverAnchor]: title, content and actions on a raised surface
/// (`background-tertiary` in dark, `background-primary` with a hairline in light), `shadow-500`.
class WsPopover extends StatelessWidget {
  /// Creates a popover panel.
  const WsPopover({super.key, required this.title, required this.content, this.actions = const [], this.onClose, this.tapTargetSize})
      : assert(tapTargetSize == null || tapTargetSize >= 44, 'tapTargetSize must be at least 44');

  /// Panel title in `heading-small`.
  final String title;

  /// Body, set in `paragraph-small` `content-secondary` by default.
  final Widget content;

  /// Usually one or two small buttons.
  final List<Widget> actions;

  /// Shows a close button in the header.
  final VoidCallback? onClose;

  /// Minimum hit area of the close button, at least 44; null keeps 44 by 44. The icon keeps its
  /// painted size.
  final double? tapTargetSize;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: Container(
        constraints: const BoxConstraints(maxWidth: _popoverMaxWidth),
        // The header row is the close button's 44px target, so it needs only a hairline of top padding.
        padding: EdgeInsetsDirectional.fromSTEB(WsSpace.s400, onClose == null ? WsSpace.s400 : WsSpace.s100, onClose == null ? WsSpace.s400 : WsSpace.s100, WsSpace.s400),
        decoration: BoxDecoration(
          color: dark ? c.backgroundTertiary : c.backgroundPrimary,
          borderRadius: BorderRadius.circular(WsRadius.r300),
          border: dark ? null : Border.all(color: c.borderOpaque),
          boxShadow: context.wsShadows.s500,
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Expanded(child: Semantics(header: true, child: Text(title, style: WsType.headingSmall.copyWith(color: c.contentPrimary)))),
            if (onClose != null) _CloseButton(label: 'Close', onPressed: onClose!, color: c.contentSecondary, tapTargetSize: tapTargetSize),
          ]),
          if (onClose == null) const SizedBox(height: WsSpace.s100),
          Padding(
            padding: EdgeInsetsDirectional.only(end: onClose == null ? 0 : WsSpace.s300),
            child: DefaultTextStyle.merge(style: WsType.paragraphSmall.copyWith(color: c.contentSecondary), child: content),
          ),
          if (actions.isNotEmpty) ...[
            const SizedBox(height: WsSpace.s300),
            Wrap(spacing: WsSpace.s200, runSpacing: WsSpace.s200, children: actions),
          ],
        ]),
      ),
    );
  }
}

/// Opens a [WsPopover] next to its trigger. It opens below the trigger, or above it when there is
/// no room, and lines up with whichever edge keeps it on screen; it fades in with
/// `duration-fast`. Escape or a tap outside closes it; focus moves into the panel when it opens
/// and back to the trigger when it closes.
class WsPopoverAnchor extends StatefulWidget {
  /// Creates an anchor that opens [popover] from [trigger].
  const WsPopoverAnchor({super.key, required this.popover, required this.trigger});

  /// Builds the panel; receives a close callback.
  final Widget Function(BuildContext context, VoidCallback close) popover;

  /// Builds the trigger, e.g. an info `WsIconButton`; wire `toggle` to its `onPressed` so mouse,
  /// touch and keyboard all open the popover.
  final Widget Function(BuildContext context, VoidCallback toggle) trigger;

  @override
  State<WsPopoverAnchor> createState() => _WsPopoverAnchorState();
}

class _WsPopoverAnchorState extends State<WsPopoverAnchor> {
  final _portal = OverlayPortalController();
  final _link = LayerLink();
  final _panelFocus = FocusScopeNode(debugLabel: 'WsPopover');
  FocusNode? _returnFocus;

  @override
  void dispose() {
    _panelFocus.dispose();
    super.dispose();
  }

  void _toggle() => _portal.isShowing ? _close() : _open();

  void _open() {
    _returnFocus = FocusManager.instance.primaryFocus;
    setState(_portal.show);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _portal.isShowing) _panelFocus.requestFocus();
    });
  }

  void _close() {
    if (!_portal.isShowing) return;
    setState(_portal.hide);
    final back = _returnFocus;
    _returnFocus = null;
    if (back != null && back.context != null && back.canRequestFocus) back.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    return CompositedTransformTarget(
      link: _link,
      child: OverlayPortal(
        controller: _portal,
        overlayChildBuilder: (overlayContext) {
          // Flip above when the space below is short, and right-align when the panel would run
          // past the screen's right edge.
          final box = context.findRenderObject() as RenderBox?;
          final screen = MediaQuery.sizeOf(overlayContext);
          var above = false;
          var alignRight = false;
          if (box != null && box.hasSize) {
            final origin = box.localToGlobal(Offset.zero);
            final below = screen.height - origin.dy - box.size.height;
            above = below < 240 && origin.dy > below;
            // RTL lines up with the trigger's right (start) edge unless that runs past the left one.
            alignRight = Directionality.of(context) == TextDirection.rtl
                ? origin.dx + box.size.width - _popoverMaxWidth >= WsSpace.s400
                : origin.dx + _popoverMaxWidth > screen.width - WsSpace.s400;
          }
          final target = above ? (alignRight ? Alignment.topRight : Alignment.topLeft) : (alignRight ? Alignment.bottomRight : Alignment.bottomLeft);
          final follower = above ? (alignRight ? Alignment.bottomRight : Alignment.bottomLeft) : (alignRight ? Alignment.topRight : Alignment.topLeft);
          return CompositedTransformFollower(
            link: _link,
            targetAnchor: target,
            followerAnchor: follower,
            offset: Offset(0, above ? -WsSpace.s200 : WsSpace.s200),
            child: Align(
              alignment: follower,
              child: TapRegion(
                groupId: this,
                onTapOutside: (_) => _close(),
                child: CallbackShortcuts(
                  bindings: {const SingleActivator(LogicalKeyboardKey.escape): _close},
                  child: FocusScope(
                    node: _panelFocus,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: context.wsDuration(WsDuration.fast),
                      curve: WsEasing.standard,
                      builder: (context, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, (above ? WsSpace.s100 : -WsSpace.s100) * (1 - v)), child: child)),
                      child: Material(type: MaterialType.transparency, child: widget.popover(overlayContext, _close)),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
        // The trigger shares the panel's tap region, so tapping it while open closes the panel
        // once instead of closing and reopening it.
        child: TapRegion(groupId: this, child: widget.trigger(context, _toggle)),
      ),
    );
  }
}
