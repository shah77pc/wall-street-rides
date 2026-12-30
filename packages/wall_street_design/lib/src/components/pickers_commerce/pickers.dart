import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../foundation/interaction.dart';
import '../../foundation/theme.dart';
import '../../foundation/tokens.g.dart';
import '../action/buttons.dart';
import '../feedback/progress.dart';
import 'choice_cell.dart';

const _months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
const _weekdays = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// A month calendar for picking one date or a range, e.g. a return pickup date or a delivery
/// window. Arrow keys move day by day, Page Up and Page Down change month, Enter picks.
class WsDatePicker extends StatefulWidget {
  /// Creates a calendar.
  const WsDatePicker({super.key, required this.onChanged, this.start, this.end, this.range = false, this.firstDate, this.lastDate, this.isDisabled, this.initialMonth, this.today});

  /// Selected date (single mode) or range start.
  final DateTime? start;

  /// Range end; null while the second date hasn't been picked.
  final DateTime? end;

  /// Picks a start and an end instead of one date.
  final bool range;

  /// Called with the new selection. In single mode `end` equals `start`.
  final void Function(DateTime start, DateTime? end) onChanged;

  /// Earliest pickable day; earlier days fade and are announced as unavailable.
  final DateTime? firstDate;

  /// Latest pickable day.
  final DateTime? lastDate;

  /// Extra blocked days, e.g. carrier holidays.
  final bool Function(DateTime day)? isDisabled;

  /// Month shown first; defaults to [start] or today.
  final DateTime? initialMonth;

  /// Overrides "today" (tests and previews).
  final DateTime? today;

  @override
  State<WsDatePicker> createState() => _WsDatePickerState();
}

class _WsDatePickerState extends State<WsDatePicker> {
  // Read on every build, so a calendar left open past midnight moves its "today" ring.
  DateTime get _today => _day(widget.today ?? DateTime.now());
  late DateTime _month;
  late DateTime _focusDay;
  DateTime? _hoverDay;
  final _gridFocus = FocusNode(debugLabel: 'calendar');

  // Set here, not by lazy initializers: those first run when read, which could be after the widget
  // has already changed, so the calendar would start from the new widget instead of the first.
  @override
  void initState() {
    super.initState();
    final shown = widget.initialMonth ?? widget.start ?? _today;
    _month = DateTime(shown.year, shown.month);
    _focusDay = _day(widget.start ?? _today);
  }

  @override
  void didUpdateWidget(WsDatePicker old) {
    super.didUpdateWidget(old);
    // A selection set from outside (not by a pick here, which already moved the focused day) brings
    // its month into view, so the chosen day is never left on a page the customer can't see.
    final start = widget.start == null ? null : _day(widget.start!);
    if (start != null && start != (old.start == null ? null : _day(old.start!)) && start != _focusDay) {
      _focusDay = start;
      _month = DateTime(start.year, start.month);
    }
  }

  @override
  void dispose() {
    _gridFocus.dispose();
    super.dispose();
  }

  DateTime? get _first => widget.firstDate == null ? null : _day(widget.firstDate!);
  DateTime? get _last => widget.lastDate == null ? null : _day(widget.lastDate!);

  // Months wholly before firstDate or after lastDate hold nothing to pick, so paging stops there.
  bool get _canGoBack => _first == null || DateTime(_month.year, _month.month).isAfter(DateTime(_first!.year, _first!.month));
  bool get _canGoForward => _last == null || DateTime(_month.year, _month.month).isBefore(DateTime(_last!.year, _last!.month));

  // Keeps the focused day within firstDate and lastDate, so arrows never walk into empty months.
  DateTime _clampDay(DateTime d) {
    if (_first != null && d.isBefore(_first!)) return _first!;
    if (_last != null && d.isAfter(_last!)) return _last!;
    return d;
  }

  bool _blocked(DateTime d) =>
      (widget.firstDate != null && d.isBefore(_day(widget.firstDate!))) ||
      (widget.lastDate != null && d.isAfter(_day(widget.lastDate!))) ||
      (widget.isDisabled?.call(d) ?? false);

  void _pick(DateTime d) {
    if (_blocked(d)) return;
    setState(() => _focusDay = d);
    if (!widget.range) {
      widget.onChanged(d, d);
    } else if (widget.start == null || widget.end != null || d.isBefore(_day(widget.start!))) {
      widget.onChanged(d, null);
    } else {
      widget.onChanged(_day(widget.start!), d);
    }
  }

  void _moveFocus(int days) {
    // Calendar arithmetic, not Duration: adding 24h across a daylight-saving change lands on 23:00
    // of the day before (or 01:00 of the same day), which would skip or repeat a day.
    setState(() {
      _focusDay = _clampDay(DateTime(_focusDay.year, _focusDay.month, _focusDay.day + days));
      _month = DateTime(_focusDay.year, _focusDay.month);
    });
  }

  void _shiftMonth(int delta) {
    if (delta < 0 ? !_canGoBack : !_canGoForward) return;
    setState(() {
      _month = DateTime(_month.year, _month.month + delta);
      _focusDay = _clampDay(DateTime(_month.year, _month.month, math.min(_focusDay.day, DateUtils.getDaysInMonth(_month.year, _month.month))));
    });
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    // The grid lays out right to left in RTL, so the arrows follow what is on screen.
    final forward = Directionality.of(context) == TextDirection.rtl ? -1 : 1;
    if (k == LogicalKeyboardKey.arrowLeft) {
      _moveFocus(-forward);
    } else if (k == LogicalKeyboardKey.arrowRight) {
      _moveFocus(forward);
    } else if (k == LogicalKeyboardKey.arrowUp) {
      _moveFocus(-7);
    } else if (k == LogicalKeyboardKey.arrowDown) {
      _moveFocus(7);
    } else if (k == LogicalKeyboardKey.pageUp) {
      _shiftMonth(-1);
    } else if (k == LogicalKeyboardKey.pageDown) {
      _shiftMonth(1);
    } else if (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.space) {
      _pick(_focusDay);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final days = DateUtils.getDaysInMonth(_month.year, _month.month);
    final lead = DateTime(_month.year, _month.month).weekday % 7;
    final start = widget.start == null ? null : _day(widget.start!);
    final end = widget.end == null ? null : _day(widget.end!);
    // In RTL the chevrons swap sides with the row, and the icons mirror with them, so "previous"
    // still points toward the start edge.
    return SizedBox(
      width: 7 * wsMinTapTarget,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Expanded(child: Text('${_months[_month.month - 1]} ${_month.year}', maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.headingSmall.copyWith(color: c.contentPrimary))),
          WsIconButton(icon: Icons.chevron_left_rounded, semanticLabel: 'Previous month', kind: WsIconButtonKind.tertiary, size: WsButtonSize.small, onPressed: _canGoBack ? () => _shiftMonth(-1) : null),
          WsIconButton(icon: Icons.chevron_right_rounded, semanticLabel: 'Next month', kind: WsIconButtonKind.tertiary, size: WsButtonSize.small, onPressed: _canGoForward ? () => _shiftMonth(1) : null),
        ]),
        const SizedBox(height: WsSpace.s200),
        ExcludeSemantics(
          child: Row(children: [
            for (final d in ['S', 'M', 'T', 'W', 'T', 'F', 'S'])
              SizedBox(width: wsMinTapTarget, height: 28, child: Center(child: Text(d, style: WsType.labelSmall.copyWith(color: c.contentSecondary)))),
          ]),
        ),
        Focus(
          focusNode: _gridFocus,
          onKeyEvent: _onKey,
          onFocusChange: (_) => setState(() {}),
          child: Wrap(children: [
            for (var i = 0; i < lead; i++) const SizedBox.square(dimension: wsMinTapTarget),
            for (var n = 1; n <= days; n++) _cell(context, DateTime(_month.year, _month.month, n), start, end),
          ]),
        ),
      ]),
    );
  }

  Widget _cell(BuildContext context, DateTime d, DateTime? start, DateTime? end) {
    final c = context.ws;
    final blocked = _blocked(d);
    final isStart = start != null && d == start;
    final isEnd = end != null && d == end;
    final selected = isStart || isEnd;
    final inRange = start != null && end != null && d.isAfter(start) && d.isBefore(end);
    final today = d == _today;
    final focused = _gridFocus.hasFocus && d == _focusDay;
    final label = '${_weekdays[d.weekday % 7]}, ${_months[d.month - 1]} ${d.day}, ${d.year}'
        '${today ? ', today' : ''}${selected ? ', selected' : ''}${inRange ? ', in range' : ''}${blocked ? ', unavailable' : ''}';
    // The range band stops at the week's edges so it never pokes out of the grid. It reaches toward
    // the previous day (start) and the next day (end), which RTL places on the other side.
    final col = d.weekday % 7;
    final bandStart = (inRange || (isEnd && start != end)) && start != null && col != 0;
    final bandEnd = (inRange || (isStart && end != null && start != end)) && col != 6;
    final hovered = !blocked && d == _hoverDay;
    // Each day is its own node for screen readers; keyboard focus stays on the grid (one Tab stop)
    // and arrows move the focused day.
    return Semantics(
      container: true,
      selected: selected,
      button: true,
      enabled: !blocked,
      label: label,
      excludeSemantics: true,
      onTap: blocked ? null : () => _pick(d),
      child: MouseRegion(
        cursor: blocked ? SystemMouseCursors.basic : SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hoverDay = d),
        // Only clear this day's hover, so an exit that lands after the next day's enter keeps it.
        onExit: (_) {
          if (_hoverDay == d) setState(() => _hoverDay = null);
        },
        child: GestureDetector(
          onTap: blocked
              ? null
              : () {
                  _gridFocus.requestFocus();
                  _pick(d);
                },
          child: SizedBox.square(
            dimension: wsMinTapTarget,
            child: Stack(alignment: Alignment.center, children: [
              if (bandStart || bandEnd)
                PositionedDirectional(
                  top: WsSpace.s100,
                  bottom: WsSpace.s100,
                  start: bandStart ? 0 : wsMinTapTarget / 2,
                  end: bandEnd ? 0 : wsMinTapTarget / 2,
                  child: ColoredBox(color: c.backgroundTertiary),
                ),
              AnimatedContainer(
                duration: context.wsDuration(WsDuration.fast),
                curve: WsEasing.standard,
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected ? c.contentPrimary : (hovered ? c.borderOpaque : Colors.transparent),
                  shape: BoxShape.circle,
                  border: focused ? Border.all(color: c.focusRing, width: 2) : (today && !selected ? Border.all(color: c.contentPrimary) : null),
                ),
              child: Text(
                '${d.day}',
                // Unavailable days fade (and are announced as unavailable) rather than strike through.
                style: WsType.paragraphSmall.copyWith(
                  color: selected ? c.backgroundPrimary : (blocked ? c.contentTertiary.withValues(alpha: 0.6) : c.contentPrimary),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ]),
          ),
        ),
      ),
    );
  }
}

/// One delivery window in a [WsTimePicker].
@immutable
class WsTimeSlot {
  /// Creates a slot.
  const WsTimeSlot({required this.id, required this.label, this.detail, this.enabled = true});

  /// Stable id reported to [WsTimePicker.onChanged].
  final String id;

  /// The window: "8–10 am".
  final String label;

  /// Price or note: "Free", "+$4.99", "Few left".
  final String? detail;

  /// False shows the window struck through and skips it.
  final bool enabled;
}

/// Delivery or pickup windows as a grid of choices; the chosen window is solid `content-primary`.
/// One Tab stop; arrow keys move between windows like a radio group.
class WsTimePicker extends StatefulWidget {
  /// Creates a time-window grid.
  const WsTimePicker({super.key, required this.slots, required this.value, required this.onChanged, this.label, this.columns = 3});

  /// The windows, in time order.
  final List<WsTimeSlot> slots;

  /// Selected slot id.
  final String? value;

  /// Called with the chosen slot's id.
  final ValueChanged<String> onChanged;

  /// Heading above the grid: "Thursday, Nov 13".
  final String? label;

  /// Columns in the grid.
  final int columns;

  @override
  State<WsTimePicker> createState() => _WsTimePickerState();
}

class _WsTimePickerState extends State<WsTimePicker> with WsRovingFocus<WsTimePicker> {
  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final slots = widget.slots;
    final from = focusNodes.indexWhere((n) => n.hasFocus);
    if (from < 0) return KeyEventResult.ignored;
    final next = choiceGridStep(e.logicalKey, from, slots.length, widget.columns, (i) => slots[i].enabled, textDirection: Directionality.of(context));
    if (next == null) return KeyEventResult.ignored;
    if (next != from) {
      focusNodes[next].requestFocus();
      widget.onChanged(slots[next].id);
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final slots = widget.slots;
    syncFocusNodes(slots.length);
    final selected = slots.indexWhere((s) => s.id == widget.value);
    // A selected window that has since filled up can't take focus, so Tab lands on the first open one.
    syncTabStop(selected >= 0 && slots[selected].enabled ? selected : slots.indexWhere((s) => s.enabled));
    return Semantics(
      container: true,
      label: widget.label,
      child: Focus(
        skipTraversal: true,
        onKeyEvent: _onKey,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          if (widget.label != null) ...[
            ExcludeSemantics(child: Text(widget.label!, style: WsType.labelMedium.copyWith(color: c.contentPrimary))),
            const SizedBox(height: WsSpace.s200),
          ],
          LayoutBuilder(builder: (context, box) {
            // At least one column; unbounded width (a horizontal scroll view) sizes each cell to its
            // label instead of making it infinitely wide.
            final columns = math.max(1, widget.columns);
            // Whole pixels: fractional widths blur every cell edge, and rounding could push the last
            // cell of a row onto the next.
            final w = box.hasBoundedWidth ? math.max(0.0, (box.maxWidth - (columns - 1) * WsSpace.s200) / columns).floorToDouble() : null;
            return Wrap(spacing: WsSpace.s200, runSpacing: WsSpace.s200, children: [
              for (var i = 0; i < slots.length; i++)
                WsPressable(
                  button: false,
                  focusNode: focusNodes[i],
                  inMutuallyExclusiveGroup: true,
                  checked: slots[i].id == widget.value,
                  onPressed: slots[i].enabled ? () => widget.onChanged(slots[i].id) : null,
                  semanticLabel: [slots[i].label, slots[i].detail, if (!slots[i].enabled) 'unavailable'].whereType<String>().join(', '),
                  excludeSemantics: true,
                  borderRadius: BorderRadius.circular(WsRadius.r200),
                  builder: (context, st) => ChoiceCell(
                    label: slots[i].label,
                    detail: slots[i].detail,
                    selected: slots[i].id == widget.value,
                    enabled: slots[i].enabled,
                    hovered: st.active,
                    height: 56,
                    width: w,
                  ),
                ),
            ]);
          }),
        ]),
      ),
    );
  }
}

/// A file attached to a [WsFileUpload].
@immutable
class WsUploadFile {
  /// Creates a file row.
  const WsUploadFile({required this.name, required this.sizeLabel, this.progress, this.error});

  /// File name: "IMG_2041.jpg".
  final String name;

  /// "2.4 MB".
  final String sizeLabel;

  /// 0–1 while uploading; null when done.
  final double? progress;

  /// Why it failed: "File is over 10 MB".
  final String? error;
}

/// A drop zone plus the list of attached files with progress, errors and remove. The app supplies
/// the files and progress (no picker plugin here); [onBrowse] opens its picker.
class WsFileUpload extends StatelessWidget {
  /// Creates a drop zone with its file list.
  const WsFileUpload({super.key, required this.files, required this.onBrowse, required this.onRemove, this.hint = 'PNG or JPG, up to 10 MB each', this.dragging = false, this.label});

  /// Attached files, oldest first.
  final List<WsUploadFile> files;

  /// Opens the app's file picker; null disables the zone.
  final VoidCallback? onBrowse;

  /// Called with the index of the file to remove.
  final ValueChanged<int> onRemove;

  /// Accepted types and limits, under the prompt.
  final String hint;

  /// Highlights the zone while a file is dragged over it.
  final bool dragging;

  /// Field label above the zone: "Photos of the damage".
  final String? label;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    // Without onBrowse the zone takes no files, so it fades like other disabled controls.
    final enabled = onBrowse != null;
    final fg = enabled ? c.contentPrimary : c.contentTertiary;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      if (label != null) ...[Text(label!, style: WsType.labelMedium.copyWith(color: c.contentPrimary)), const SizedBox(height: WsSpace.s200)],
      WsPressable(
        onPressed: onBrowse,
        semanticLabel: 'Add files. $hint',
        excludeSemantics: true,
        borderRadius: BorderRadius.circular(WsRadius.r300),
        builder: (context, s) => CustomPaint(
          painter: _DashedBorder(color: enabled && (dragging || s.active) ? c.contentPrimary : (enabled ? c.borderInput : c.borderOpaque), radius: WsRadius.r300),
          child: AnimatedContainer(
            duration: context.wsDuration(WsDuration.fast),
            curve: WsEasing.standard,
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: WsSpace.s600, horizontal: WsSpace.s400),
            decoration: BoxDecoration(color: enabled && (dragging || s.active) ? c.backgroundTertiary : Colors.transparent, borderRadius: BorderRadius.circular(WsRadius.r300)),
            child: Column(children: [
              Icon(Icons.upload_rounded, size: 28, color: fg),
              const SizedBox(height: WsSpace.s200),
              Text.rich(
                TextSpan(children: [
                  TextSpan(text: dragging ? 'Drop to attach' : 'Drag photos here or '),
                  // Same paragraph style as the sentence, emphasized as a link: underline + SemiBold.
                  if (!dragging)
                    TextSpan(
                      text: 'browse',
                      style: WsType.paragraphMedium.copyWith(
                        color: fg,
                        decoration: TextDecoration.underline,
                        decorationColor: fg,
                        fontWeight: FontWeight.w600,
                        fontVariations: const [FontVariation('wght', 600)],
                      ),
                    ),
                ]),
                textAlign: TextAlign.center,
                style: WsType.paragraphMedium.copyWith(color: fg),
              ),
              Text(hint, textAlign: TextAlign.center, style: WsType.paragraphXsmall.copyWith(color: c.contentSecondary)),
            ]),
          ),
        ),
      ),
      for (var i = 0; i < files.length; i++) ...[
        const SizedBox(height: WsSpace.s200),
        Container(
          padding: const EdgeInsetsDirectional.fromSTEB(WsSpace.s300, WsSpace.s300, WsSpace.s100, WsSpace.s300),
          decoration: BoxDecoration(color: c.backgroundTertiary, borderRadius: BorderRadius.circular(WsRadius.r200)),
          child: Row(children: [
            Icon(files[i].error != null ? Icons.error_rounded : Icons.image_rounded, size: 20, color: files[i].error != null ? c.negative : c.contentSecondary),
            const SizedBox(width: WsSpace.s300),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(files[i].name, maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.labelSmall.copyWith(color: c.contentPrimary)),
                if (files[i].error != null)
                  Text(files[i].error!, style: WsType.paragraphXsmall.copyWith(color: c.negative))
                else if (files[i].progress != null) ...[
                  const SizedBox(height: WsSpace.s100),
                  WsProgressBar(value: files[i].progress),
                ] else
                  Text(files[i].sizeLabel, style: WsType.paragraphXsmall.copyWith(color: c.contentSecondary)),
              ]),
            ),
            WsIconButton(icon: Icons.close_rounded, semanticLabel: 'Remove ${files[i].name}', kind: WsIconButtonKind.tertiary, size: WsButtonSize.small, onPressed: () => onRemove(i)),
          ]),
        ),
      ],
    ]);
  }
}

class _DashedBorder extends CustomPainter {
  _DashedBorder({required this.color, required this.radius});

  final Color color;
  final double radius;

  static const double _stroke = 1.5;

  // A 6px dash and 4px gap, stretched slightly so a whole number of them fits the outline.
  static const double _period = 10;
  static const double _dashShare = 0.6;

  @override
  void paint(Canvas canvas, Size size) {
    // The stroke is centered on the path, so the outline is inset by half of it: the whole line
    // stays inside the box (nothing clipped at the edges) and follows the fill's rounded corners.
    const inset = _stroke / 2;
    final rect = (Offset.zero & size).deflate(inset);
    if (rect.isEmpty) return;
    final path = Path()..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(math.max(0.0, radius - inset))));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stroke;
    for (final metric in path.computeMetrics()) {
      // Evenly spaced, so the seam where the outline closes has no short dash or doubled gap.
      final count = math.max(1, (metric.length / _period).round());
      final period = metric.length / count;
      for (var i = 0; i < count; i++) {
        canvas.drawPath(metric.extractPath(i * period, i * period + period * _dashShare), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) => old.color != color || old.radius != radius;
}

SliderThemeData _sliderTheme(BuildContext context) {
  final c = context.ws;
  return SliderThemeData(
    trackHeight: 4,
    activeTrackColor: c.contentPrimary,
    inactiveTrackColor: c.backgroundTertiary,
    thumbColor: c.contentPrimary,
    overlayColor: c.contentPrimary.withValues(alpha: 0.08),
    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 10, elevation: 0, pressedElevation: 0),
    rangeThumbShape: const RoundRangeSliderThumbShape(enabledThumbRadius: 10, elevation: 0, pressedElevation: 0),
    overlayShape: const RoundSliderOverlayShape(overlayRadius: 20),
    trackShape: const RoundedRectSliderTrackShape(),
    rangeTrackShape: const RoundedRectRangeSliderTrackShape(),
    tickMarkShape: SliderTickMarkShape.noTickMark,
    showValueIndicator: ShowValueIndicator.never,
    disabledActiveTrackColor: c.borderInput,
    disabledThumbColor: c.borderInput,
  );
}

/// The label row above a slider: name on the left in `label-medium`, the current value on the
/// right in tabular figures, so field labels read the same across inputs, selects and sliders.
Widget _sliderLabel(BuildContext context, String? label, String value) {
  final c = context.ws;
  return Row(children: [
    if (label != null) Expanded(child: Text(label, style: WsType.labelMedium.copyWith(color: c.contentPrimary))) else const Spacer(),
    Text(value, style: WsType.labelMedium.copyWith(color: c.contentPrimary, fontFeatures: const [FontFeature.tabularFigures()])),
  ]);
}

/// A slider under its label row, grouped so screen readers name the thumbs after [label]; the
/// visible value is left out, since each thumb already announces its own.
Widget _sliderGroup(BuildContext context, String? label, String value, Widget slider) => Semantics(
      container: true,
      label: label,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        ExcludeSemantics(child: _sliderLabel(context, label, value)),
        SliderTheme(data: _sliderTheme(context), child: slider),
      ]),
    );

/// Picks one value on a continuous or stepped scale. Arrow keys move by one step.
class WsSlider extends StatelessWidget {
  /// Creates a slider; [onChanged] null disables it.
  const WsSlider({super.key, required this.value, required this.onChanged, this.min = 0, this.max = 100, this.divisions, this.label, this.format});

  /// Current value, between [min] and [max].
  final double value;

  /// Called while dragging and on arrow keys. Null disables.
  final ValueChanged<double>? onChanged;

  /// Lowest value.
  final double min;

  /// Highest value.
  final double max;

  /// Number of steps; null is continuous.
  final int? divisions;

  /// Name shown left of the value: "Max delivery fee".
  final String? label;

  /// Formats the shown value, e.g. `(v) => '\$${v.round()}'`.
  final String Function(double value)? format;

  @override
  Widget build(BuildContext context) {
    String f(double v) => format?.call(v) ?? (v.isFinite ? v.round().toString() : '');
    // Slider asserts min <= value <= max; an out-of-range or NaN value pins to the nearest end.
    final hi = math.max(min, max);
    final v = value.isNaN ? min : value.clamp(min, hi);
    return _sliderGroup(
      context,
      label,
      f(v),
      // Slider asserts divisions > 0; zero or fewer steps reads as continuous.
      Slider(value: v, min: min, max: hi, divisions: divisions != null && divisions! > 0 ? divisions : null, onChanged: onChanged, semanticFormatterCallback: f),
    );
  }
}

/// Picks a range, such as a price filter, with two thumbs.
class WsRangeSlider extends StatelessWidget {
  /// Creates a range slider; [onChanged] null disables it.
  const WsRangeSlider({super.key, required this.values, required this.onChanged, this.min = 0, this.max = 100, this.divisions, this.label, this.format});

  /// The chosen range.
  final RangeValues values;

  /// Called while dragging either thumb. Null disables.
  final ValueChanged<RangeValues>? onChanged;

  /// Lowest value.
  final double min;

  /// Highest value.
  final double max;

  /// Number of steps; null is continuous.
  final int? divisions;

  /// Name shown left of the range: "Price".
  final String? label;

  /// Formats each end, e.g. `(v) => '\$${v.round()}'`.
  final String Function(double value)? format;

  @override
  Widget build(BuildContext context) {
    String f(double v) => format?.call(v) ?? (v.isFinite ? v.round().toString() : '');
    // RangeSlider asserts min <= start <= end <= max; out-of-range ends pin to the limits and a
    // reversed pair is put in order.
    final hi = math.max(min, max);
    double pin(double v) => v.isNaN ? min : v.clamp(min, hi);
    final a = pin(values.start), b = pin(values.end);
    final v = RangeValues(math.min(a, b), math.max(a, b));
    return _sliderGroup(
      context,
      label,
      '${f(v.start)} – ${f(v.end)}',
      RangeSlider(values: v, min: min, max: hi, divisions: divisions != null && divisions! > 0 ? divisions : null, onChanged: onChanged, semanticFormatterCallback: f),
    );
  }
}

/// Shows a rating, or collects one when [onChanged] is set. Display supports half stars and a
/// review count; input uses large stars, taps and arrow keys.
class WsStarRating extends StatelessWidget {
  /// Creates a rating display, or an input when [onChanged] is set.
  const WsStarRating({super.key, required this.value, this.onChanged, this.count, this.size, this.showValue = true});

  /// 0–5.
  final double value;

  /// Makes it an input (whole stars).
  final ValueChanged<int>? onChanged;

  /// Number of reviews, shown as "(1,284)".
  final int? count;

  /// Star size; 16 for display, 36 for input by default.
  final double? size;

  /// Shows "4.6" before the stars in display mode.
  final bool showValue;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final input = onChanged != null;
    final s = size ?? (input ? 36 : 16);
    // Display reads within 0–5, so a stray 5.4 or NaN never shows "5.4" or "NaN" beside the stars.
    final shown = value.isNaN ? 0.0 : value.clamp(0.0, 5.0);
    IconData iconFor(int i) => shown >= i + 1 ? Icons.star_rounded : (shown >= i + 0.5 ? Icons.star_half_rounded : Icons.star_outline_rounded);
    if (!input) {
      return Semantics(
        container: true,
        label: '${shown.toStringAsFixed(1)} out of 5 stars${count == null ? '' : ', ${_thousands(count!)} reviews'}',
        excludeSemantics: true,
        // The count is the one part that may give way: compact ratings (cards, 12px stars) shorten
        // it to "1.3k", and in any size it ellipsizes instead of overflowing a narrow card.
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (showValue) ...[Text(shown.toStringAsFixed(1), style: WsType.labelSmall.copyWith(color: c.contentPrimary)), const SizedBox(width: WsSpace.s100)],
          for (var i = 0; i < 5; i++) Icon(iconFor(i), size: s, color: c.contentPrimary),
          if (count != null) ...[
            const SizedBox(width: WsSpace.s100),
            Flexible(
              child: Text(
                '(${s <= 12 ? _compact(count!) : _thousands(count!)})',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: WsType.paragraphXsmall.copyWith(color: c.contentSecondary),
              ),
            ),
          ],
        ]),
      );
    }
    // round() throws on NaN and infinities: NaN reads as unrated, infinities as the nearest end.
    return _RatingInput(value: value.isFinite ? value.round() : (value > 0 ? 5 : 0), size: s, onChanged: onChanged!);
  }
}

/// The input form of [WsStarRating]: one Tab stop with the standard focus ring around all five
/// stars, arrows to change, a tap on any star to set it, and slider-style screen-reader actions.
class _RatingInput extends StatefulWidget {
  const _RatingInput({required this.value, required this.size, required this.onChanged});

  final int value;
  final double size;
  final ValueChanged<int> onChanged;

  @override
  State<_RatingInput> createState() => _RatingInputState();
}

class _RatingInputState extends State<_RatingInput> {
  bool _focused = false;
  int? _hover;

  void _set(int v) => widget.onChanged(v.clamp(1, 5));

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final v = widget.value;
    final shown = _hover ?? v;
    final forward = Directionality.of(context) == TextDirection.rtl ? -1 : 1;
    return Semantics(
      container: true,
      label: 'Rating',
      value: '$v of 5 stars',
      // No increase at five stars and no decrease at one, like the stepper at its limits.
      increasedValue: v < 5 ? '${math.max(1, v + 1)} of 5 stars' : null,
      decreasedValue: v > 1 ? '${math.min(5, v - 1)} of 5 stars' : null,
      onIncrease: v < 5 ? () => _set(v + 1) : null,
      onDecrease: v > 1 ? () => _set(v - 1) : null,
      child: FocusableActionDetector(
        onShowFocusHighlight: (f) => setState(() => _focused = f),
        // The stars fill from the start edge, so in RTL Left adds a star and Right takes one away.
        shortcuts: {
          const SingleActivator(LogicalKeyboardKey.arrowRight): _StepIntent(forward),
          const SingleActivator(LogicalKeyboardKey.arrowUp): const _StepIntent(1),
          const SingleActivator(LogicalKeyboardKey.arrowLeft): _StepIntent(-forward),
          const SingleActivator(LogicalKeyboardKey.arrowDown): const _StepIntent(-1),
        },
        actions: {_StepIntent: CallbackAction<_StepIntent>(onInvoke: (i) => _set(v + i.delta))},
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: _focused ? c.focusRing : Colors.transparent, width: 2),
            borderRadius: BorderRadius.circular(WsRadius.r200),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            for (var i = 0; i < 5; i++)
              MouseRegion(
                cursor: SystemMouseCursors.click,
                onEnter: (_) => setState(() => _hover = i + 1),
                onExit: (_) => setState(() => _hover = null),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _set(i + 1),
                  child: Padding(
                    padding: const EdgeInsets.all(WsSpace.s100),
                    child: Icon(i < shown ? Icons.star_rounded : Icons.star_outline_rounded, size: widget.size, color: i < shown ? c.contentPrimary : c.borderInput),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

class _StepIntent extends Intent {
  const _StepIntent(this.delta);

  final int delta;
}

String _thousands(int n) => n.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');

/// A review count for tight spaces: 984, 1.3k, 12k, 1.2M.
String _compact(int n) {
  String f(double v) => v >= 10 || v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);
  if (n < 1000) return '$n';
  if (n < 1000000) return '${f(n / 1000)}k';
  return '${f(n / 1000000)}M';
}

/// Increases or decreases a whole number within limits, such as a quantity in the bag. Minus and
/// plus are round secondary buttons around the value; each disables at its limit.
class WsStepper extends StatelessWidget {
  /// Creates a stepper; [onChanged] null disables it.
  const WsStepper({super.key, required this.value, required this.onChanged, this.min = 0, this.max = 10, this.label, this.description, this.semanticLabel, this.tapTargetSize = wsMinTapTarget})
      : assert(tapTargetSize >= wsMinTapTarget, 'tapTargetSize must be at least 44');

  /// Current number.
  final int value;

  /// Called with the new number. Null disables.
  final ValueChanged<int>? onChanged;

  /// Lowest number; minus disables here.
  final int min;

  /// Highest number; plus disables here.
  final int max;

  /// Shown to the left: "Quantity".
  final String? label;

  /// Under the label: "Max 10 per order".
  final String? description;

  /// Names the value when there's no visible label: "Quantity of Linen shirt". Minus and plus
  /// are named after it (or [label]): "Decrease quantity of Linen shirt".
  final String? semanticLabel;

  /// Square hit area of minus and plus; pass 48 for touch layouts. The 36px buttons keep their
  /// visual size, centered; only the stepper's footprint grows.
  final double tapTargetSize;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final enabled = onChanged != null;
    // "Quantity of Linen shirt" becomes "Decrease quantity of Linen shirt"; acronyms keep their case.
    final named = semanticLabel ?? label;
    final what = named == null || named.isEmpty
        ? null
        : (named.length > 1 && named[1].toUpperCase() == named[1] && named[1].toLowerCase() != named[1] ? named : named[0].toLowerCase() + named.substring(1));
    Widget step(IconData icon, String verb, VoidCallback? onPressed) => SizedBox.square(
          dimension: tapTargetSize,
          child: WsIconButton(icon: icon, semanticLabel: what == null ? verb : '$verb $what', size: WsButtonSize.small, onPressed: onPressed),
        );
    final control = Semantics(
      container: true,
      label: semanticLabel ?? label ?? 'Quantity',
      value: '$value',
      increasedValue: value < max ? '${value + 1}' : null,
      decreasedValue: value > min ? '${value - 1}' : null,
      onIncrease: enabled && value < max ? () => onChanged!(value + 1) : null,
      onDecrease: enabled && value > min ? () => onChanged!(value - 1) : null,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        step(Icons.remove_rounded, 'Decrease', enabled && value > min ? () => onChanged!(value - 1) : null),
        // The value slot grows with text scale above 1.0, so four digits never overflow it.
        SizedBox(
          width: math.max(WsSpace.s1000, MediaQuery.textScalerOf(context).scale(WsSpace.s1000)),
          child: Text('$value', textAlign: TextAlign.center, style: WsType.labelMedium.copyWith(color: enabled ? c.contentPrimary : c.contentTertiary, fontFeatures: const [FontFeature.tabularFigures()])),
        ),
        step(Icons.add_rounded, 'Increase', enabled && value < max ? () => onChanged!(value + 1) : null),
      ]),
    );
    if (label == null) return control;
    return Row(children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label!, style: WsType.labelMedium.copyWith(color: c.contentPrimary)),
          if (description != null) Text(description!, style: WsType.paragraphXsmall.copyWith(color: c.contentSecondary)),
        ]),
      ),
      control,
    ]);
  }
}
