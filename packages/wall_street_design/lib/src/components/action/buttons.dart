import 'package:flutter/material.dart';

import '../../foundation/interaction.dart';
import '../../foundation/theme.dart';
import '../../foundation/tokens.g.dart';
import '../../motion/primitives.dart';

/// Visual weight of a [WsButton] or [WsIconButton].
enum WsButtonKind {
  /// The one main action on a screen: solid `content-primary` (black in light, white in dark).
  primary,

  /// A product-scoped call to action that takes the focused product's design color, e.g.
  /// "Add to bag" inside a product's [WsMorphScope]. Outside a product scope it shows signal blue.
  accent,

  /// Supporting actions: neutral fill.
  secondary,

  /// Low-emphasis actions: no fill until hovered.
  tertiary,

  /// Destructive actions such as "Cancel order".
  danger,
}

/// Size of a [WsButton] or [WsIconButton].
///
/// Canonical control scale, reused by every button-like control so sizes stay consistent without
/// a token. [WsButton] height: xsmall 32, small 36, medium 48, large 56. [WsIconButton] diameter:
/// xsmall 32, small 36, medium 44, large 56. Icon glyph: [WsButton] 16/16/20/20,
/// [WsIconButton] 16/20/24/24. The hit area is always at least 44 regardless of size.
enum WsButtonSize {
  /// 32px: inline controls inside another control, such as a field's clear button. The hit
  /// area stays 44px.
  xsmall,

  /// 36px: dense rows, cards and toolbars.
  small,

  /// 48px (44px for [WsIconButton]): the default.
  medium,

  /// 56px: the main action docked at the bottom of a sheet.
  large,
}

/// Corner style of a [WsButton].
enum WsButtonShape {
  /// Fully rounded. The default everywhere.
  pill,

  /// `radius-200` corners, for full-width buttons docked to a sheet or form.
  rectangle,
}

/// Fill, foreground and hover/pressed fill of a button in the active theme.
typedef WsButtonColors = ({Color fill, Color fg, Color hover});

/// Colors for a button of [kind] in the active theme (and product morph). Shared by every
/// button-like control so a primary fill, hover and pressed state look the same everywhere.
WsButtonColors wsButtonColors(BuildContext context, WsButtonKind kind) {
  final c = context.ws;
  return switch (kind) {
    WsButtonKind.primary => (
      fill: c.contentPrimary,
      fg: c.backgroundPrimary,
      hover: Color.lerp(c.contentPrimary, c.backgroundPrimary, 0.2)!,
    ),
    WsButtonKind.accent => (fill: c.accent, fg: c.contentOnAccent, hover: c.accentHover),
    WsButtonKind.secondary => (fill: c.backgroundTertiary, fg: c.contentPrimary, hover: c.borderOpaque),
    WsButtonKind.tertiary => (fill: Colors.transparent, fg: c.contentPrimary, hover: c.backgroundTertiary),
    // Hover moves away from the label color (toward content-primary) so contrast only grows.
    WsButtonKind.danger => (
      fill: c.negative,
      fg: c.backgroundPrimary,
      hover: Color.lerp(c.negative, c.contentPrimary, 0.16)!,
    ),
  };
}

/// A labeled action button: primary, accent, secondary, tertiary or danger, in four sizes, with
/// optional icons, a loading state and full width.
class WsButton extends StatelessWidget {
  /// Creates a button; [onPressed] null shows the disabled state.
  const WsButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.kind = WsButtonKind.primary,
    this.size = WsButtonSize.medium,
    this.shape = WsButtonShape.pill,
    this.leadingIcon,
    this.trailingIcon,
    this.loading = false,
    this.fullWidth = false,
    this.semanticLabel,
    this.focusNode,
    this.autofocus = false,
    this.tapTargetSize,
  }) : assert(tapTargetSize == null || tapTargetSize >= wsMinTapTarget, 'tapTargetSize must be at least 44');

  /// What happens when pressed, in sentence case: "Add to bag", "Checkout on Shopify".
  final String label;

  /// Called on tap, Enter or Space. Null shows the disabled state.
  final VoidCallback? onPressed;

  /// Visual weight. Use one [WsButtonKind.primary] per screen.
  final WsButtonKind kind;

  /// Height: xsmall 32, small 36, medium 48, large 56. The hit area is always at least 44.
  final WsButtonSize size;

  /// Pill (default) or rectangle.
  final WsButtonShape shape;

  /// Icon before the label that reinforces it, e.g. a bag for "Add to bag".
  final IconData? leadingIcon;

  /// Icon after the label that signals what comes next, e.g. an arrow or a chevron.
  final IconData? trailingIcon;

  /// Shows a spinner in place of the leading icon and ignores presses.
  final bool loading;

  /// Stretches to the parent's width. Automatic inside a stacked or equal-width [WsButtonGroup].
  final bool fullWidth;

  /// Overrides the accessible label when the visible label needs context.
  final String? semanticLabel;

  /// Focus node for keyboard control.
  final FocusNode? focusNode;

  /// Requests focus on first build.
  final bool autofocus;

  /// Minimum hit area in each dimension, at least 44; the painted button keeps its size, centered.
  /// Null keeps the default 44 by 44.
  final double? tapTargetSize;

  @override
  Widget build(BuildContext context) {
    final colors = wsButtonColors(context, kind);
    final (height, padH, iconSize, text) = switch (size) {
      WsButtonSize.xsmall => (32.0, WsSpace.s300, 16.0, WsType.labelSmall),
      WsButtonSize.small => (36.0, WsSpace.s300, 16.0, WsType.labelSmall),
      WsButtonSize.medium => (48.0, WsSpace.s400, 20.0, WsType.labelMedium),
      WsButtonSize.large => (56.0, WsSpace.s500, 20.0, WsType.labelLarge),
    };
    final radius = BorderRadius.circular(shape == WsButtonShape.pill ? WsRadius.pill : WsRadius.r200);
    final fullWidth = this.fullWidth || _WsFill.of(context);
    final enabled = onPressed != null && !loading;
    // Above 1.0 text scale the height becomes a minimum so an enlarged label isn't clipped.
    final grow = MediaQuery.textScalerOf(context).scale(1) > 1;
    return Semantics(
      liveRegion: loading,
      child: WsPressable(
        onPressed: enabled ? onPressed : null,
        // A custom label still announces the loading state.
        semanticLabel: loading ? '${semanticLabel ?? label}, loading' : (semanticLabel ?? label),
        excludeSemantics: true,
        focusNode: focusNode,
        autofocus: autofocus,
        borderRadius: radius,
        minSize: wsTapTargetSize(tapTargetSize),
        builder: (context, s) {
          final fill = s.active ? colors.hover : colors.fill;
          return wsPressScale(
            s,
            AnimatedOpacity(
              opacity: onPressed == null ? WsOpacity.disabled : 1,
              duration: context.wsDuration(WsDuration.fast),
              child: AnimatedContainer(
                duration: context.wsDuration(WsDuration.fast),
                curve: WsEasing.standard,
                height: grow ? null : height,
                constraints: grow ? BoxConstraints(minHeight: height) : null,
                width: fullWidth ? double.infinity : null,
                padding: EdgeInsets.symmetric(horizontal: padH),
                decoration: BoxDecoration(color: fill, borderRadius: radius),
                child: Row(
                  mainAxisSize: fullWidth ? MainAxisSize.max : MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (loading)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: WsSpace.s200),
                        child: SizedBox.square(
                          dimension: iconSize - WsSpace.s0,
                          // Under reduced motion the spinner holds still as a three-quarter arc.
                          child: CircularProgressIndicator(strokeWidth: WsSpace.s0, color: colors.fg, value: context.wsReduceMotion ? 0.75 : null),
                        ),
                      )
                    else if (leadingIcon != null)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: WsSpace.s200),
                        child: Icon(leadingIcon, size: iconSize, color: colors.fg),
                      ),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.copyWith(color: colors.fg),
                      ),
                    ),
                    if (trailingIcon != null)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(start: WsSpace.s200),
                        child: Icon(trailingIcon, size: iconSize, color: colors.fg),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Visual weight of a [WsIconButton].
enum WsIconButtonKind {
  /// Solid `content-primary`, like a primary [WsButton].
  primary,

  /// Neutral `background-tertiary` fill.
  secondary,

  /// No fill until hovered: headers, rows and dismiss buttons.
  tertiary,

  /// A raised surface with a shadow, for use over the map.
  floating,
}

/// An icon-only circular button. Always give it a [semanticLabel].
class WsIconButton extends StatelessWidget {
  /// Creates an icon button; [onPressed] null shows the disabled state.
  const WsIconButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.onPressed,
    this.kind = WsIconButtonKind.secondary,
    this.size = WsButtonSize.medium,
    this.selected,
    this.selectedIcon,
    this.badge,
    this.loading = false,
    this.focusNode,
    this.autofocus = false,
    this.tapTargetSize,
  }) : assert(tapTargetSize == null || tapTargetSize >= wsMinTapTarget, 'tapTargetSize must be at least 44');

  /// Shows a spinner in place of the icon and ignores presses, like [WsButton.loading]. The
  /// circle keeps its size, so nothing around it moves.
  final bool loading;

  /// The icon, from `Icons.*_rounded`.
  final IconData icon;

  /// Spoken label, e.g. "Recenter map", "Add Linen shirt to wishlist".
  final String semanticLabel;

  /// Called on tap, Enter or Space. Null disables.
  final VoidCallback? onPressed;

  /// Visual weight.
  final WsIconButtonKind kind;

  /// Diameter: xsmall 32 (16px icon), small 36, medium 44, large 56. The hit area is always at
  /// least 44.
  final WsButtonSize size;

  /// Toggle state. Non-null makes this a toggle button (announced as pressed or not).
  final bool? selected;

  /// Icon shown while [selected] is true, e.g. a filled heart.
  final IconData? selectedIcon;

  /// Optional overlay, such as a count badge, placed at the top-right.
  final Widget? badge;

  /// Focus node for keyboard control.
  final FocusNode? focusNode;

  /// Requests focus on first build.
  final bool autofocus;

  /// Minimum hit area in each dimension, at least 44; the painted circle keeps its size, centered.
  /// Null keeps the default 44 by 44.
  final double? tapTargetSize;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final (dim, iconSize) = switch (size) {
      WsButtonSize.xsmall => (32.0, 16.0),
      WsButtonSize.small => (36.0, 20.0),
      WsButtonSize.medium => (44.0, 24.0),
      WsButtonSize.large => (56.0, 24.0),
    };
    final on = selected ?? false;
    final colors = switch (kind) {
      WsIconButtonKind.primary => wsButtonColors(context, WsButtonKind.primary),
      WsIconButtonKind.secondary => wsButtonColors(context, WsButtonKind.secondary),
      WsIconButtonKind.tertiary => wsButtonColors(context, WsButtonKind.tertiary),
      WsIconButtonKind.floating => (fill: c.backgroundSecondary, fg: c.contentPrimary, hover: c.backgroundTertiary),
    };
    final glyph = loading
        ? SizedBox.square(
            dimension: iconSize - WsSpace.s100,
            // Under reduced motion the spinner holds still as a three-quarter arc, as in WsButton.
            child: CircularProgressIndicator(strokeWidth: WsSpace.s0, color: colors.fg, value: context.wsReduceMotion ? 0.75 : null),
          )
        : Icon(on ? (selectedIcon ?? icon) : icon, size: iconSize, color: colors.fg);
    return Semantics(
      liveRegion: loading,
      child: WsPressable(
      onPressed: loading ? null : onPressed,
      semanticLabel: loading ? '$semanticLabel, loading' : semanticLabel,
      toggled: selected,
      excludeSemantics: true,
      focusNode: focusNode,
      autofocus: autofocus,
      minSize: wsTapTargetSize(tapTargetSize),
      builder: (context, s) => wsPressScale(
        s,
        AnimatedOpacity(
          opacity: onPressed == null ? WsOpacity.disabled : 1,
          duration: context.wsDuration(WsDuration.fast),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              AnimatedContainer(
                duration: context.wsDuration(WsDuration.fast),
                curve: WsEasing.standard,
                width: dim,
                height: dim,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: s.active ? colors.hover : colors.fill,
                  shape: BoxShape.circle,
                  boxShadow: kind == WsIconButtonKind.floating ? context.wsShadows.s500 : null,
                ),
                child: glyph,
              ),
              // At the top-end corner, so the badge mirrors to the top-left in RTL.
              if (badge != null) PositionedDirectional(top: -WsSpace.s0, end: -WsSpace.s0, child: badge!),
            ],
          ),
        ),
      ),
      ),
    );
  }
}

/// Lays out related buttons side by side at equal widths, or stacked full-width.
class WsButtonGroup extends StatelessWidget {
  /// Creates a group of [children] laid out along [axis].
  const WsButtonGroup({super.key, required this.children, this.axis = Axis.horizontal, this.equalWidth = true});

  /// The buttons, most important first. Give at most one a primary kind.
  final List<Widget> children;

  /// Row or column.
  final Axis axis;

  /// In a row, gives every button the same width.
  final bool equalWidth;

  @override
  Widget build(BuildContext context) {
    // Buttons inside fill their share of the group (stacked, or equal-width in a row) without each
    // one having to set fullWidth.
    if (axis == Axis.vertical) {
      return _WsFill(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(height: WsSpace.s200), children[i]],
          ],
        ),
      );
    }
    final row = Row(
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const SizedBox(width: WsSpace.s200),
          equalWidth ? Expanded(child: children[i]) : children[i],
        ],
      ],
    );
    return equalWidth ? _WsFill(child: row) : row;
  }
}

/// Tells [WsButton]s below a [WsButtonGroup] to stretch to the width they are given.
class _WsFill extends InheritedWidget {
  const _WsFill({required super.child});

  static bool of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_WsFill>() != null;

  @override
  bool updateShouldNotify(_WsFill old) => false;
}

/// Actions pinned to the bottom of a sheet or screen: optional summary line, a primary action and
/// an optional secondary one. Pads for the device's bottom safe area.
class WsButtonDock extends StatelessWidget {
  /// Creates a dock around a [primary] action.
  const WsButtonDock({
    super.key,
    required this.primary,
    this.secondary,
    this.summaryLabel,
    this.summaryValue,
    this.helper,
    this.axis = Axis.vertical,
  });

  /// The main action, usually a large full-width [WsButton].
  final Widget primary;

  /// A supporting action, shown beside or below [primary].
  final Widget? secondary;

  /// Left side of the summary row, e.g. "Total".
  final String? summaryLabel;

  /// Right side of the summary row, e.g. "$84.99".
  final String? summaryValue;

  /// One line of fine print under the actions, e.g. "You'll finish paying on Shopify".
  final String? helper;

  /// Stacked (vertical) or side by side (horizontal) actions.
  final Axis axis;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    // background-primary, the same ground as the sheet or page it is pinned to; only the top
    // hairline separates it from the content scrolling underneath.
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.backgroundPrimary,
        border: Border(top: BorderSide(color: c.borderOpaque)),
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.all(WsSpace.s400),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (summaryLabel != null || summaryValue != null) ...[
              // Read as one phrase ("Total, $84.99") rather than two disconnected stops.
              MergeSemantics(
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        summaryLabel ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: WsType.paragraphMedium.copyWith(color: c.contentSecondary),
                      ),
                    ),
                    const SizedBox(width: WsSpace.s200),
                    Text(
                      summaryValue ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: WsType.headingSmall.copyWith(color: c.contentPrimary),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: WsSpace.s300),
            ],
            if (secondary == null)
              primary
            else
              WsButtonGroup(
                axis: axis,
                children: axis == Axis.horizontal ? [secondary!, primary] : [primary, secondary!],
              ),
            if (helper != null) ...[
              const SizedBox(height: WsSpace.s200),
              Text(
                helper!,
                textAlign: TextAlign.center,
                style: WsType.paragraphXsmall.copyWith(color: c.contentSecondary),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
