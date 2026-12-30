import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../foundation/interaction.dart';
import '../../foundation/selection.dart';
import '../../foundation/theme.dart';
import '../../foundation/tokens.g.dart';

/// What assistive tech reads for a choice: the given parts joined, or null when there are none, so
/// an unlabeled control is not announced with an empty label.
String? _spoken(List<String?> parts) {
  final text = parts.whereType<String>().where((p) => p.isNotEmpty).join(', ');
  return text.isEmpty ? null : text;
}

/// Label plus optional description, the text half of every check, radio and switch row.
class _ChoiceText extends StatelessWidget {
  const _ChoiceText({required this.label, this.description});

  final String label;
  final String? description;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: WsType.paragraphMedium.copyWith(color: c.contentPrimary)),
        if (description != null) Text(description!, style: WsType.paragraphSmall.copyWith(color: c.contentSecondary)),
      ],
    );
  }
}

/// A 20px glyph followed by its text, padded to a 44px row. Next to a label the glyph sits 1px down
/// so its center lines up with the first line of `paragraph-medium`; alone (a check in a table row)
/// it keeps the row at exactly 44px.
class _ChoiceRow extends StatelessWidget {
  const _ChoiceRow({required this.glyph, this.label, this.description});

  final Widget glyph;
  final String? label;
  final String? description;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: WsSpace.s300),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (label == null) glyph else Padding(padding: const EdgeInsets.only(top: 1), child: glyph),
          if (label != null) ...[
            const SizedBox(width: WsSpace.s300),
            Flexible(child: _ChoiceText(label: label!, description: description)),
          ],
        ],
      ),
    );
  }
}

/// A checkbox with label and optional description. `value: null` shows the indeterminate state,
/// used by a "select all" parent when only some children are checked.
class WsCheck extends StatelessWidget {
  /// Creates a checkbox; [onChanged] null shows the disabled state.
  const WsCheck({super.key, required this.value, required this.onChanged, this.label, this.description, this.error = false, this.semanticLabel})
      : assert(label != null || semanticLabel != null, 'WsCheck needs a label or a semanticLabel so it is not announced nameless');

  /// Checked, unchecked, or null for indeterminate.
  final bool? value;

  /// Called with the next value (indeterminate goes to checked). Null disables.
  final ValueChanged<bool>? onChanged;

  /// Visible label: "Gift wrap this order".
  final String? label;

  /// Supporting line under the label.
  final String? description;

  /// Shows the error border, e.g. an unaccepted required agreement.
  final bool error;

  /// Spoken label when there is no visible [label], e.g. a check inside a table row.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return WsPressable(
      button: false,
      checked: value == true,
      mixed: value == null,
      onPressed: onChanged == null ? null : () => onChanged!(value != true),
      semanticLabel: semanticLabel ?? _spoken([label, description]),
      excludeSemantics: true,
      borderRadius: BorderRadius.circular(WsRadius.r100),
      builder: (context, s) => AnimatedOpacity(
        opacity: onChanged == null ? WsOpacity.disabled : 1,
        duration: context.wsDuration(WsDuration.fast),
        child: _ChoiceRow(glyph: WsCheckGlyph(value: value, error: error, hovered: s.hovered), label: label, description: description),
      ),
    );
  }
}

/// A labeled set of related [WsCheck]s with an optional error message.
class WsCheckGroup extends StatelessWidget {
  /// Creates a group of checks under a [legend].
  const WsCheckGroup({super.key, required this.legend, required this.children, this.description, this.errorText});

  /// Group label: "Notify me about".
  final String legend;

  /// Supporting line under the legend.
  final String? description;

  /// The checks.
  final List<Widget> children;

  /// Error shown under the group: "Choose at least one".
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    return Semantics(
      container: true,
      label: legend,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(child: Text(legend, style: WsType.labelMedium.copyWith(color: c.contentPrimary))),
          if (description != null) Text(description!, style: WsType.paragraphSmall.copyWith(color: c.contentSecondary)),
          ...children,
          if (errorText != null) _ErrorLine(errorText!),
        ],
      ),
    );
  }
}

/// The error under a group of choices: icon plus `paragraph-xsmall`, the same as a field message.
class _ErrorLine extends StatelessWidget {
  const _ErrorLine(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    // Spaced from the last choice like a field message sits under its box.
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.only(top: WsSpace.s200),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.error_rounded, size: WsSpace.s400, color: c.negative),
        const SizedBox(width: WsSpace.s100),
          Flexible(child: Text(text, style: WsType.paragraphXsmall.copyWith(color: c.negative))),
        ]),
      ),
    );
  }
}

/// One choice in a [WsRadioGroup].
@immutable
class WsRadioOption<T> {
  /// Creates a radio option.
  const WsRadioOption({required this.value, required this.label, this.description, this.enabled = true});

  /// The value reported to [WsRadioGroup.onChanged].
  final T value;

  /// Visible label: "Drop off at UPS".
  final String label;

  /// Supporting line: "Free. Print-free QR code."
  final String? description;

  /// False greys the option out and skips it with the arrow keys.
  final bool enabled;
}

/// A single-choice list. Arrow keys move the selection, as screen-reader and keyboard users expect.
class WsRadioGroup<T> extends StatefulWidget {
  /// Creates a radio group; [onChanged] null disables every option.
  const WsRadioGroup({super.key, required this.options, required this.value, required this.onChanged, this.label, this.axis = Axis.vertical, this.errorText});

  /// The choices, in order.
  final List<WsRadioOption<T>> options;

  /// The selected value, or null for none yet.
  final T? value;

  /// Called with the newly chosen value. Null disables the whole group.
  final ValueChanged<T>? onChanged;

  /// Group label: "Return method".
  final String? label;

  /// Stacked (default) or in a row for two or three short options.
  final Axis axis;

  /// Error under the group.
  final String? errorText;

  @override
  State<WsRadioGroup<T>> createState() => _WsRadioGroupState<T>();
}

class _WsRadioGroupState<T> extends State<WsRadioGroup<T>> with WsRovingFocus<WsRadioGroup<T>> {
  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent || widget.onChanged == null || widget.options.isEmpty) return KeyEventResult.ignored;
    // A row of options lays out right to left in RTL, so Left and Right follow what is on screen.
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final next = rtl ? LogicalKeyboardKey.arrowLeft : LogicalKeyboardKey.arrowRight;
    final previous = rtl ? LogicalKeyboardKey.arrowRight : LogicalKeyboardKey.arrowLeft;
    final forward = e.logicalKey == LogicalKeyboardKey.arrowDown || e.logicalKey == next;
    final back = e.logicalKey == LogicalKeyboardKey.arrowUp || e.logicalKey == previous;
    if (!forward && !back) return KeyEventResult.ignored;
    final current = focusNodes.indexWhere((n) => n.hasFocus);
    var i = current < 0 ? 0 : current;
    for (var step = 0; step < widget.options.length; step++) {
      i = (i + (forward ? 1 : -1)) % widget.options.length;
      if (i < 0) i += widget.options.length;
      if (widget.options[i].enabled) break;
    }
    // No other enabled option: never report a disabled value, or the current one again.
    if (!widget.options[i].enabled || i == current) return KeyEventResult.ignored;
    focusNodes[i].requestFocus();
    widget.onChanged!(widget.options[i].value);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    syncFocusNodes(widget.options.length);
    final selected = widget.options.indexWhere((o) => o.value == widget.value);
    syncTabStop(selected >= 0 ? selected : widget.options.indexWhere((o) => o.enabled));
    final items = <Widget>[
      for (var i = 0; i < widget.options.length; i++) _radio(context, widget.options[i], focusNodes[i]),
    ];
    return Semantics(
      container: true,
      label: widget.label,
      child: Focus(
        skipTraversal: true,
        onKeyEvent: _onKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.label != null) ExcludeSemantics(child: Text(widget.label!, style: WsType.labelMedium.copyWith(color: c.contentPrimary))),
            widget.axis == Axis.vertical
                ? Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: items)
                : Wrap(spacing: WsSpace.s600, children: items),
            if (widget.errorText != null) _ErrorLine(widget.errorText!),
          ],
        ),
      ),
    );
  }

  Widget _radio(BuildContext context, WsRadioOption<T> o, FocusNode node) {
    final selected = o.value == widget.value;
    final enabled = o.enabled && widget.onChanged != null;
    return WsPressable(
      button: false,
      focusNode: node,
      inMutuallyExclusiveGroup: true,
      checked: selected,
      onPressed: enabled ? () => widget.onChanged!(o.value) : null,
      semanticLabel: _spoken([o.label, o.description]),
      excludeSemantics: true,
      borderRadius: BorderRadius.circular(WsRadius.r100),
      builder: (context, s) => AnimatedOpacity(
        opacity: enabled ? 1 : WsOpacity.disabled,
        duration: context.wsDuration(WsDuration.fast),
        child: _ChoiceRow(
          glyph: WsRadioGlyph(selected: selected, error: widget.errorText != null, hovered: s.hovered),
          label: o.label,
          description: o.description,
        ),
      ),
    );
  }
}

/// An on/off setting that takes effect immediately, such as "Delivery notifications".
class WsSwitch extends StatelessWidget {
  /// Creates a switch; [onChanged] null shows the disabled state.
  const WsSwitch({super.key, required this.value, required this.onChanged, this.label, this.description, this.semanticLabel})
      : assert(label != null || semanticLabel != null, 'WsSwitch needs a label or a semanticLabel so it is not announced nameless');

  /// On or off.
  final bool value;

  /// Called with the new value. Null disables.
  final ValueChanged<bool>? onChanged;

  /// Setting name.
  final String? label;

  /// What the setting does.
  final String? description;

  /// Spoken label when there is no visible [label].
  final String? semanticLabel;

  /// Track height.
  static const double _trackHeight = WsSpace.s800; // 32
  /// Track width.
  static const double _trackWidth = 52;
  /// Inset between track edge and thumb on all sides.
  static const double _trackPadding = 3;
  /// Thumb diameter.
  static const double _thumbSize = WsSpace.s600; // 24

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    Widget track(WsInteraction s) => AnimatedContainer(
          duration: context.wsDuration(WsDuration.fast),
          curve: WsEasing.standard,
          width: _trackWidth,
          height: _trackHeight,
          padding: const EdgeInsets.all(_trackPadding),
          // On: content-primary track with a background-primary thumb. Off: tertiary track with a
          // border-input outline and a content-secondary thumb, so both the edge and the thumb keep
          // 3:1 and on/off never depends on position alone.
          decoration: BoxDecoration(
            color: value ? (s.active ? Color.lerp(c.contentPrimary, c.backgroundPrimary, 0.2) : c.contentPrimary) : (s.active ? c.borderOpaque : c.backgroundTertiary),
            borderRadius: BorderRadius.circular(WsRadius.pill),
            border: Border.all(color: value ? Colors.transparent : c.borderInput),
          ),
          child: AnimatedAlign(
            duration: context.wsDuration(WsDuration.fast),
            curve: WsEasing.standard,
            // Directional, so "on" sits at the end of the track in RTL too, where the label reads from.
            alignment: value ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
            child: AnimatedContainer(
              duration: context.wsDuration(WsDuration.fast),
              curve: WsEasing.standard,
              width: _thumbSize,
              height: _thumbSize,
              decoration: BoxDecoration(color: value ? c.backgroundPrimary : c.contentSecondary, shape: BoxShape.circle),
            ),
          ),
        );
    return WsPressable(
      button: false,
      toggled: value,
      onPressed: onChanged == null ? null : () => onChanged!(!value),
      semanticLabel: semanticLabel ?? _spoken([label, description]),
      excludeSemantics: true,
      borderRadius: BorderRadius.circular(label == null ? WsRadius.pill : WsRadius.r200),
      builder: (context, s) => AnimatedOpacity(
        opacity: onChanged == null ? WsOpacity.disabled : 1,
        duration: context.wsDuration(WsDuration.fast),
        child: label == null
            ? track(s)
            : Padding(
                padding: const EdgeInsets.symmetric(vertical: WsSpace.s200),
                child: Row(
                  children: [
                    Expanded(child: _ChoiceText(label: label!, description: description)),
                    const SizedBox(width: WsSpace.s400),
                    track(s),
                  ],
                ),
              ),
      ),
    );
  }
}

/// One segment of a [WsSegmentedControl].
@immutable
class WsSegment<T> {
  /// Creates a segment.
  const WsSegment({required this.value, required this.label, this.icon, this.paragraph});

  /// The value reported to [WsSegmentedControl.onChanged].
  final T value;

  /// One or two words: "Men", "Map".
  final String label;

  /// Optional 18px icon before the label.
  final IconData? icon;

  /// Optional second line, e.g. a price or an ETA: "3–5 days".
  final String? paragraph;
}

/// Switches between 2–5 views of the same content, e.g. Men / Women or Map / List. The selected
/// segment is a solid `content-primary` pill that slides between options.
class WsSegmentedControl<T> extends StatefulWidget {
  /// Creates a segmented control; [onChanged] null disables it.
  const WsSegmentedControl({super.key, required this.segments, required this.value, required this.onChanged, this.semanticLabel, this.tapTargetSize})
      : assert(tapTargetSize == null || tapTargetSize >= wsMinTapTarget, 'tapTargetSize must be at least 44');

  /// The segments, in order. Keep labels to one or two words.
  final List<WsSegment<T>> segments;

  /// The selected segment's value.
  final T value;

  /// Called with the chosen value. Null disables.
  final ValueChanged<T>? onChanged;

  /// Names the control for assistive tech: "Size system".
  final String? semanticLabel;

  /// Minimum hit area of each segment, at least 44, e.g. 48 for touch. The segments keep their
  /// painted size; the control grows just enough to take the taps. Null keeps the segment height.
  final double? tapTargetSize;

  @override
  State<WsSegmentedControl<T>> createState() => _WsSegmentedControlState<T>();
}

class _WsSegmentedControlState<T> extends State<WsSegmentedControl<T>> with WsRovingFocus<WsSegmentedControl<T>> {
  // An empty control has no valid index; clamp the upper bound at 0 so segments.isEmpty yields 0
  // (and an empty track) instead of clamp(0, -1), which throws lowerLimit > upperLimit.
  int get _index => widget.segments.isEmpty
      ? 0
      : widget.segments.indexWhere((s) => s.value == widget.value).clamp(0, widget.segments.length - 1);

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent || widget.onChanged == null) return KeyEventResult.ignored;
    final i = _index;
    // The row lays out right to left in RTL, so the arrows follow what is on screen.
    final step = Directionality.of(context) == TextDirection.rtl ? -1 : 1;
    final next = switch (e.logicalKey) {
      LogicalKeyboardKey.arrowRight => i + step,
      LogicalKeyboardKey.arrowLeft => i - step,
      LogicalKeyboardKey.home => 0,
      LogicalKeyboardKey.end => widget.segments.length - 1,
      _ => null,
    };
    if (next == null || next < 0 || next >= widget.segments.length || next == i) return KeyEventResult.ignored;
    focusNodes[next].requestFocus();
    widget.onChanged!(widget.segments[next].value);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final segments = widget.segments;
    syncFocusNodes(segments.length);
    final index = _index;
    syncTabStop(index);
    // No segments: render a labeled but empty group. The track divides its width by segments.length
    // to place the selection pill, so an empty list would divide by zero and force an infinite width.
    if (segments.isEmpty) {
      return Semantics(container: true, label: widget.semanticLabel, child: const SizedBox.shrink());
    }
    final twoLine = segments.any((s) => s.paragraph != null);
    final segHeight = twoLine ? 48.0 : 36.0;
    final target = widget.tapTargetSize;
    final hitHeight = target == null ? segHeight : math.max(segHeight, target);
    final options = Row(
      children: [
        for (var i = 0; i < segments.length; i++)
          Expanded(
            child: WsPressable(
              focusNode: focusNodes[i],
              inMutuallyExclusiveGroup: true,
              selected: i == index,
              onPressed: widget.onChanged == null ? null : () => widget.onChanged!(segments[i].value),
              semanticLabel: _spoken([segments[i].label, segments[i].paragraph]),
              excludeSemantics: true,
              minSize: Size(target ?? wsMinTapTarget, hitHeight),
              builder: (context, s) => _segment(context, segments[i], selected: i == index, hovered: s.active, height: segHeight),
            ),
          ),
      ],
    );
    // Directional, so the pill sits under the selected segment in RTL as well.
    Widget track(List<Widget> layers) => Container(
          height: segHeight + 2 * WsSpace.s100,
          padding: const EdgeInsets.all(WsSpace.s100),
          decoration: BoxDecoration(color: c.backgroundTertiary, borderRadius: BorderRadius.circular(WsRadius.pill)),
          child: LayoutBuilder(builder: (context, box) {
            final w = box.maxWidth / segments.length;
            return Stack(
              children: [
                AnimatedPositionedDirectional(
                  duration: context.wsDuration(WsDuration.fast),
                  curve: WsEasing.standard,
                  start: w * index,
                  top: 0,
                  bottom: 0,
                  width: w,
                  child: DecoratedBox(decoration: BoxDecoration(color: c.contentPrimary, borderRadius: BorderRadius.circular(WsRadius.pill))),
                ),
                ...layers,
              ],
            );
          }),
        );
    // A hit area taller than the track reaches past its padding, so the options move to a layer
    // over the centered track, inside a box tall enough to receive those taps.
    final control = target == null
        ? track([options])
        : SizedBox(
            height: math.max(segHeight + 2 * WsSpace.s100, hitHeight),
            child: Stack(
              alignment: Alignment.center,
              children: [
                track(const []),
                Padding(padding: const EdgeInsets.symmetric(horizontal: WsSpace.s100), child: options),
              ],
            ),
          );
    return Semantics(
      container: true,
      label: widget.semanticLabel,
      child: Focus(
        skipTraversal: true,
        onKeyEvent: _onKey,
        child: AnimatedOpacity(
          opacity: widget.onChanged == null ? WsOpacity.disabled : 1,
          duration: context.wsDuration(WsDuration.fast),
          // A fixed-height parent (a form row, a toolbar slot) must not stretch the track and thumb:
          // the control keeps its own height and centers in the extra space, as it already does
          // with a tapTargetSize.
          child: Center(heightFactor: 1, child: control),
        ),
      ),
    );
  }

  Widget _segment(BuildContext context, WsSegment<T> segment, {required bool selected, required bool hovered, required double height}) {
    final c = context.ws;
    final fg = selected ? c.backgroundPrimary : (hovered ? c.contentPrimary : c.contentSecondary);
    return AnimatedDefaultTextStyle(
      duration: context.wsDuration(WsDuration.fast),
      curve: WsEasing.standard,
      style: WsType.labelMedium.copyWith(color: fg),
      child: SizedBox(
        height: height,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: WsSpace.s200),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (segment.icon != null) ...[
                    Icon(segment.icon, size: 18, color: fg),
                    const SizedBox(width: WsSpace.s100),
                  ],
                  Flexible(child: Text(segment.label, maxLines: 1, overflow: TextOverflow.ellipsis)),
                ],
              ),
              if (segment.paragraph != null)
                Text(
                  segment.paragraph!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: WsType.paragraphXsmall.copyWith(color: selected ? c.backgroundPrimary : c.contentSecondary),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
