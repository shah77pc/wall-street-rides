import 'package:flutter/material.dart';

import 'theme.dart';
import 'tokens.g.dart';

// Shared glyph geometry, so the check and the radio stay the same size.
const double _glyphSize = 20;
const double _ringWidth = 2;
const double _radioSelectedRingWidth = 6;
const double _checkIconSize = 16;

/// The 20px square check mark shared by [WsCheck], selectable tiles and list rows, so every
/// checkbox in the system looks and animates the same.
///
/// Checked and indeterminate marks are a solid `content-primary` fill with a `background-primary`
/// glyph; unchecked is a 2px `border-input` outline that keeps 3:1 against its ground.
class WsCheckGlyph extends StatelessWidget {
  /// Creates a check mark for [value]: true checked, false unchecked, null indeterminate.
  const WsCheckGlyph({super.key, required this.value, this.error = false, this.hovered = false});

  /// Checked, unchecked, or null for the indeterminate dash.
  final bool? value;

  /// Draws the mark in `negative`, e.g. an unaccepted required agreement.
  final bool error;

  /// Tints the empty box while the pointer is over its control.
  final bool hovered;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final on = value != false;
    final tone = error ? c.negative : c.contentPrimary;
    return AnimatedContainer(
      duration: context.wsDuration(WsDuration.instant),
      curve: WsEasing.standard,
      width: _glyphSize,
      height: _glyphSize,
      decoration: BoxDecoration(
        color: on ? tone : (hovered ? c.backgroundTertiary : Colors.transparent),
        borderRadius: BorderRadius.circular(WsRadius.r100),
        border: on ? null : Border.all(color: error ? c.negative : c.borderInput, width: _ringWidth),
      ),
      // Decorative: the owning control announces checked or mixed state.
      child: on ? ExcludeSemantics(child: Icon(value == null ? Icons.remove_rounded : Icons.check_rounded, size: _checkIconSize, color: c.backgroundPrimary)) : null,
    );
  }
}

/// The 20px radio dot shared by [WsRadioGroup] and selectable tiles.
///
/// Selected is a 6px `content-primary` ring around the ground; unselected is a 2px `border-input`
/// ring.
class WsRadioGlyph extends StatelessWidget {
  /// Creates a radio dot.
  const WsRadioGlyph({super.key, required this.selected, this.error = false, this.hovered = false});

  /// Whether this option is the chosen one.
  final bool selected;

  /// Draws the ring in `negative`, e.g. a required choice left empty.
  final bool error;

  /// Tints the empty dot while the pointer is over its control.
  final bool hovered;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    return AnimatedContainer(
      duration: context.wsDuration(WsDuration.instant),
      curve: WsEasing.standard,
      width: _glyphSize,
      height: _glyphSize,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: hovered && !selected ? c.backgroundTertiary : Colors.transparent,
        border: Border.all(color: error ? c.negative : (selected ? c.contentPrimary : c.borderInput), width: selected ? _radioSelectedRingWidth : _ringWidth),
      ),
    );
  }
}
