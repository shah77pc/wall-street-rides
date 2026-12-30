import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'color_math.dart';
import 'theme.dart';
import 'tokens.g.dart';

/// Smallest hit area of any control, in each dimension.
const double wsMinTapTarget = 44;

/// The [WsPressable.minSize] for a control's optional `tapTargetSize`: [wsMinTapTarget] square when null.
Size wsTapTargetSize(double? tapTargetSize) => Size.square(tapTargetSize ?? wsMinTapTarget);

/// Live interaction state passed to a [WsPressable] builder.
@immutable
class WsInteraction {
  /// Creates an interaction snapshot; every flag defaults to the resting, enabled state.
  const WsInteraction({this.hovered = false, this.pressed = false, this.focused = false, this.enabled = true});

  /// The pointer is over an enabled control.
  final bool hovered;

  /// A pointer is down on an enabled control.
  final bool pressed;

  /// The control shows its keyboard focus ring.
  final bool focused;

  /// The control reacts to input.
  final bool enabled;

  /// Hovered or pressed: the moment a fill should shift to its hover color.
  bool get active => hovered || pressed;
}

/// The shared tappable surface: hover, press and keyboard focus states, Enter/Space activation,
/// button semantics and the 2px `focus-ring` outline offset by 2px. Every Wall Street control
/// builds on it so they all behave the same way.
class WsPressable extends StatefulWidget {
  /// Creates a pressable surface; [onPressed] and [onLongPress] both null disables it.
  const WsPressable({
    super.key,
    required this.builder,
    this.onPressed,
    this.onLongPress,
    this.onHoverChanged,
    this.semanticLabel,
    this.tooltip,
    this.button = true,
    this.link = false,
    this.selected,
    this.toggled,
    this.checked,
    this.mixed,
    this.expanded,
    this.inMutuallyExclusiveGroup = false,
    this.focusNode,
    this.autofocus = false,
    this.borderRadius = const BorderRadius.all(Radius.circular(WsRadius.pill)),
    this.focusRingColor,
    this.excludeSemantics = false,
    this.minSize = const Size.square(wsMinTapTarget),
  });

  /// Builds the visual for the current [WsInteraction].
  final Widget Function(BuildContext context, WsInteraction state) builder;

  /// Called on tap, Enter or Space. Null disables the control.
  final VoidCallback? onPressed;

  /// Called on long press.
  final VoidCallback? onLongPress;

  /// Called when the pointer enters (true) or leaves (false).
  final ValueChanged<bool>? onHoverChanged;

  /// Accessible label. Required when the visual has no text.
  final String? semanticLabel;

  /// Accessible hint, read after the label.
  final String? tooltip;

  /// Exposes the control as a button to assistive tech.
  final bool button;

  /// Exposes the control as a link (navigation) instead of a button.
  final bool link;

  /// Selected state for assistive tech, e.g. a chosen tile.
  final bool? selected;

  /// Toggled state for assistive tech, e.g. a pressed icon button or a switch.
  final bool? toggled;

  /// Checked state for assistive tech: checkboxes, radios and selectable tiles.
  final bool? checked;

  /// Indeterminate state of a checkbox ("some selected"); takes precedence over [checked].
  final bool? mixed;

  /// Expanded state of a disclosure such as an accordion header or a select.
  final bool? expanded;

  /// Marks one choice of a single-choice group (radio, segment) so its checked state is read as
  /// "1 of n, selected".
  final bool inMutuallyExclusiveGroup;

  /// Focus node to control focus from outside.
  final FocusNode? focusNode;

  /// Requests focus on first build.
  final bool autofocus;

  /// Shape of the focus ring; match the control's own corners.
  final BorderRadius borderRadius;

  /// Optional override for the focus ring color on solid colored surfaces.
  final Color? focusRingColor;

  /// Replaces the children's semantics with this widget's.
  final bool excludeSemantics;

  /// Minimum hit area. Defaults to [wsMinTapTarget] square.
  final Size minSize;

  @override
  State<WsPressable> createState() => _WsPressableState();
}

class _WsPressableState extends State<WsPressable> {
  // The `focus-ring` outline: 2px wide, 2px clear of the control, so it sits 4px outside it.
  static const double _ringWidth = 2;
  static const double _ringOutset = _ringWidth + 2;

  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;
  FocusNode? _ownNode;

  FocusNode get _node => widget.focusNode ?? (_ownNode ??= FocusNode());

  bool get _enabled => widget.onPressed != null || widget.onLongPress != null;

  // Enter, numpad Enter and Space activate on every platform (the web defaults route Enter only to
  // buttons and let Space scroll). Holding a key does not repeat the action, e.g. add to bag.
  static const Map<ShortcutActivator, Intent> _activateShortcuts = {
    SingleActivator(LogicalKeyboardKey.enter, includeRepeats: false): ActivateIntent(),
    SingleActivator(LogicalKeyboardKey.numpadEnter, includeRepeats: false): ActivateIntent(),
    SingleActivator(LogicalKeyboardKey.space, includeRepeats: false): ActivateIntent(),
  };

  @override
  void didUpdateWidget(WsPressable oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A control disabled mid-press gets no tap up or cancel, so it would show pressed when re-enabled.
    if (!_enabled) _pressed = false;
    // An external node replaced the one this state created; drop ours once nothing else uses it.
    if (widget.focusNode != null && _ownNode != null) {
      final old = _ownNode!;
      _ownNode = null;
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    }
  }

  void _set(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  @override
  void dispose() {
    _ownNode?.dispose();
    super.dispose();
  }

  // A tap also moves focus here, so arrow keys work right after a click (radio, segments, tabs).
  // The ring stays hidden for pointer input because Flutter only highlights focus in keyboard mode.
  void _tap() {
    _node.requestFocus();
    _activate();
  }

  void _activate() {
    if (widget.onPressed == null) return;
    HapticFeedback.selectionClick();
    widget.onPressed!();
  }

  @override
  Widget build(BuildContext context) {
    // A control disabled while focused keeps no ring: it can no longer be activated from the keyboard.
    final focused = _focused && _enabled;
    final state = WsInteraction(hovered: _hovered && _enabled, pressed: _pressed && _enabled, focused: focused, enabled: _enabled);
    Widget child = widget.builder(context, state);
    child = Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        if (focused)
          Positioned(
            left: -_ringOutset,
            top: -_ringOutset,
            right: -_ringOutset,
            bottom: -_ringOutset,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: widget.focusRingColor ?? context.ws.focusRing, width: _ringWidth),
                  borderRadius: widget.borderRadius.add(BorderRadius.circular(_ringOutset)),
                ),
              ),
            ),
          ),
      ],
    );
    // Semantics sits inside the focus detector so the node keeps its focus action for keyboard and
    // switch-access users even when the visual's own semantics are excluded.
    return FocusableActionDetector(
        enabled: _enabled,
        focusNode: _node,
        // Focus semantics are declared on the single Semantics node below instead, so assistive tech
        // sees one node that is both focusable and tappable.
        includeFocusSemantics: false,
        autofocus: widget.autofocus,
        mouseCursor: _enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        shortcuts: widget.onPressed == null ? null : _activateShortcuts,
        onShowFocusHighlight: (v) => _set(() => _focused = v),
        // Rebuilds so the Semantics node reports focus in touch mode too, where no ring shows.
        onFocusChange: (_) => _set(() {}),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => _activate()),
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(onInvoke: (_) => _activate()),
        },
        child: Semantics(
        container: true,
        focusable: _enabled,
        focused: _enabled && _node.hasFocus,
        onFocus: _enabled ? _node.requestFocus : null,
        button: widget.button && !widget.link,
        link: widget.link,
        enabled: _enabled,
        selected: widget.selected,
        toggled: widget.toggled,
        checked: widget.mixed == true ? null : widget.checked,
        mixed: widget.mixed,
        expanded: widget.expanded,
        inMutuallyExclusiveGroup: widget.inMutuallyExclusiveGroup,
        label: widget.semanticLabel,
        hint: widget.tooltip,
        excludeSemantics: widget.excludeSemantics,
        onTap: widget.onPressed == null ? null : _activate,
        onLongPress: widget.onLongPress,
        // Hover is tracked with its own MouseRegion so enter/exit always fire, independent of the
        // focus highlight mode; the product-color morph depends on every hover arriving.
        child: MouseRegion(
        onEnter: (_) {
          _set(() => _hovered = true);
          widget.onHoverChanged?.call(true);
        },
        onExit: (_) {
          _set(() => _hovered = false);
          widget.onHoverChanged?.call(false);
        },
        // The Semantics above already carries tap and long press; the detector's own semantics
        // would add a second, unlabeled tap node.
        child: GestureDetector(
          excludeFromSemantics: true,
          behavior: HitTestBehavior.opaque,
          onTapDown: _enabled ? (_) => _set(() => _pressed = true) : null,
          onTapUp: _enabled ? (_) => _set(() => _pressed = false) : null,
          onTapCancel: _enabled ? () => _set(() => _pressed = false) : null,
          onTap: widget.onPressed == null ? null : _tap,
          onLongPress: widget.onLongPress,
          // The hit area grows to minSize; the visual keeps its own size, centered, with the ring hugging it.
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: widget.minSize.width, minHeight: widget.minSize.height),
            child: Align(widthFactor: 1, heightFactor: 1, child: child),
          ),
        ),
        ),
      ),
    );
  }
}

/// Roving focus for a group of options (radios, segments, tabs, time slots): one [FocusNode] per
/// option, and only one of them in the Tab order, so Tab enters and leaves the group while the
/// arrow keys move within it. Call [syncFocusNodes] and [syncTabStop] at the top of `build`.
mixin WsRovingFocus<W extends StatefulWidget> on State<W> {
  List<FocusNode> _rovingNodes = const [];

  /// The option nodes, one per option; pass each to its [WsPressable.focusNode].
  List<FocusNode> get focusNodes => _rovingNodes;

  /// Makes sure there is exactly one node per option when [count] changes. Existing nodes are kept
  /// so focus stays on its option; nodes past the new count are disposed after the frame, once the
  /// options that used them are gone. If the focused option is among them, focus moves to the new
  /// last option instead of leaving the group. A negative [count] counts as zero.
  void syncFocusNodes(int count) {
    if (count < 0) count = 0;
    if (_rovingNodes.length == count) return;
    if (count < _rovingNodes.length) {
      final removed = _rovingNodes.sublist(count);
      _rovingNodes = _rovingNodes.sublist(0, count);
      final hadFocus = removed.any((n) => n.hasFocus);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (hadFocus && mounted && _rovingNodes.isNotEmpty) _rovingNodes.last.requestFocus();
        for (final n in removed) {
          n.dispose();
        }
      });
    } else {
      _rovingNodes = [
        ..._rovingNodes,
        for (var i = _rovingNodes.length; i < count; i++) FocusNode(debugLabel: 'option $i'),
      ];
    }
  }

  /// Keeps only option [index] (usually the selected one) reachable with Tab; -1 removes them all.
  void syncTabStop(int index) {
    for (var i = 0; i < _rovingNodes.length; i++) {
      _rovingNodes[i].skipTraversal = i != index;
    }
  }

  @override
  void dispose() {
    for (final n in _rovingNodes) {
      n.dispose();
    }
    super.dispose();
  }
}

/// Semantic tone shared by badges, banners, tags, toasts and progress.
enum WsTone { neutral, accent, positive, warning, negative, info }

/// Resolved colors for a [WsTone] in the active theme.
@immutable
class WsToneColors {
  const WsToneColors({required this.foreground, required this.background, required this.solid, required this.onSolid});

  /// Text and icon color on [background].
  final Color foreground;

  /// Subtle fill (banner, tag).
  final Color background;

  /// Strong fill (count badge, progress).
  final Color solid;

  /// Text on [solid].
  final Color onSolid;
}

/// Colors for [tone] in the active theme. Every pairing meets 4.5:1.
WsToneColors wsToneColors(BuildContext context, WsTone tone) {
  final c = context.ws;
  // Inside a product's morph scope the grounds and accent-subtle are tinted with the design color,
  // so the fixed status text can drop under 4.5:1 on its subtle fill; shift it just enough to keep it.
  WsToneColors tc(Color fg, Color bg, Color solid, Color onSolid) => WsToneColors(
      foreground: ensureContrast(fg, Color.alphaBlend(bg, c.backgroundSecondary), 4.5), background: bg, solid: solid, onSolid: onSolid);
  switch (tone) {
    case WsTone.neutral:
      return tc(c.contentPrimary, c.backgroundTertiary, c.contentPrimary, c.backgroundPrimary);
    case WsTone.accent:
      return tc(c.contentAccent, c.accentSubtle, c.accent, c.contentOnAccent);
    case WsTone.positive:
      return tc(c.positive, c.positiveSubtle, c.positive, c.backgroundPrimary);
    case WsTone.warning:
      return tc(c.warning, c.warningSubtle, c.warning, c.backgroundPrimary);
    case WsTone.negative:
      return tc(c.negative, c.negativeSubtle, c.negative, c.backgroundPrimary);
    case WsTone.info:
      return tc(c.info, c.accentSubtle, c.info, c.backgroundPrimary);
  }
}

/// Default icon for a [WsTone], so state never relies on color alone.
IconData wsToneIcon(WsTone tone) => switch (tone) {
      WsTone.positive => Icons.check_circle_rounded,
      WsTone.warning => Icons.schedule_rounded,
      WsTone.negative => Icons.error_rounded,
      WsTone.info || WsTone.accent || WsTone.neutral => Icons.info_rounded,
    };

/// A labeled caption in `label-caps`, upper-cased, in `content-secondary`.
class WsCaption extends StatelessWidget {
  /// Creates a caption; [text] is upper-cased for display.
  const WsCaption(this.text, {super.key, this.color});

  /// The caption, written in sentence case.
  final String text;

  /// Overrides `content-secondary`.
  final Color? color;

  // Screen readers get the sentence-case text, so an all-caps word is not spelled out letter by letter.
  @override
  Widget build(BuildContext context) =>
      Text(text.toUpperCase(), semanticsLabel: text, style: WsType.labelCaps.copyWith(color: color ?? context.ws.contentSecondary));
}
