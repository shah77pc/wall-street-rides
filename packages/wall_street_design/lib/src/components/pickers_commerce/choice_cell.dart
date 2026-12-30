import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../foundation/interaction.dart';
import '../../foundation/theme.dart';
import '../../foundation/tokens.g.dart';

/// Moves a roving selection through a grid of [count] cells laid out in [columns] columns: arrows
/// step by one cell (up and down by a row), Home and End jump to the ends; disabled cells are
/// skipped. Returns the next enabled index (or [from] at an edge), or null for other keys. Pass the
/// ambient [textDirection] so left and right follow the cells' visual order in right-to-left layouts;
/// [columns] below 1 counts as 1.
int? choiceGridStep(LogicalKeyboardKey key, int from, int count, int columns, bool Function(int) enabled, {TextDirection textDirection = TextDirection.ltr}) {
  if (key == LogicalKeyboardKey.home || key == LogicalKeyboardKey.end) {
    final order = key == LogicalKeyboardKey.end ? List.generate(count, (i) => count - 1 - i) : List.generate(count, (i) => i);
    for (final i in order) {
      if (enabled(i)) return i;
    }
    return from;
  }
  // A zero step would never leave a disabled cell, so the grid is at least one column wide. Moving
  // one row up or down jumps by this many cells (the row stride equals the column count).
  final stride = columns < 1 ? 1 : columns;
  final forward = textDirection == TextDirection.rtl ? -1 : 1;
  final delta = switch (key) {
    LogicalKeyboardKey.arrowRight => forward,
    LogicalKeyboardKey.arrowLeft => -forward,
    LogicalKeyboardKey.arrowDown => stride,
    LogicalKeyboardKey.arrowUp => -stride,
    _ => null,
  };
  if (delta == null) return null;
  var i = from + delta;
  while (i >= 0 && i < count && !enabled(i)) {
    i += delta.sign;
  }
  return i >= 0 && i < count ? i : from;
}

/// The selectable cell shared by [WsTimePicker] slots and [WsSizeSelector] sizes (internal, not
/// exported), so both pick the same way: `background-tertiary` at rest, `border-opaque` on hover,
/// solid `content-primary` with `background-primary` text when chosen, and struck-through
/// `content-tertiary` text when unavailable (still visible, so the full run reads at a glance).
class ChoiceCell extends StatelessWidget {
  /// Creates a cell.
  const ChoiceCell({super.key, required this.label, required this.selected, required this.enabled, required this.hovered, this.detail, this.height = wsMinTapTarget, this.width})
      : assert(height >= wsMinTapTarget, 'height must be at least 44');

  /// Main text: "8–10 am", "M", "9.5".
  final String label;

  /// Second line: "Free", "+$4.99".
  final String? detail;

  /// Chosen.
  final bool selected;

  /// Available.
  final bool enabled;

  /// The pointer is over it.
  final bool hovered;

  /// Cell height; at least 44. Grows past it when scaled text needs more room.
  final double height;

  /// Fixed width (grid columns); null sizes to the label with a 56px minimum.
  final double? width;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final fg = selected ? c.backgroundPrimary : (enabled ? c.contentPrimary : c.contentTertiary);
    final sub = selected ? c.backgroundPrimary : (enabled ? c.contentSecondary : c.contentTertiary);
    final strike = enabled ? null : TextDecoration.lineThrough;
    return AnimatedContainer(
      duration: context.wsDuration(WsDuration.fast),
      curve: WsEasing.standard,
      width: width,
      constraints: BoxConstraints(minWidth: 56, minHeight: height),
      padding: const EdgeInsets.symmetric(horizontal: WsSpace.s300),
      decoration: BoxDecoration(
        color: selected ? c.contentPrimary : (hovered && enabled ? c.borderOpaque : c.backgroundTertiary),
        borderRadius: BorderRadius.circular(WsRadius.r200),
      ),
      child: Center(
        widthFactor: width == null ? 1 : null,
        heightFactor: 1,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.labelSmall.copyWith(color: fg, decoration: strike, decorationColor: fg)),
          if (detail != null)
            Text(detail!, maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.paragraphXsmall.copyWith(color: sub, decoration: strike, decorationColor: sub)),
        ]),
      ),
    );
  }
}
