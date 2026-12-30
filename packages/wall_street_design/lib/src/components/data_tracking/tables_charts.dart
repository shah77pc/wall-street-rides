import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../foundation/interaction.dart';
import '../../foundation/theme.dart';
import '../../foundation/tokens.g.dart';
import '../data_display/data_display_widgets.dart';
import '../data_display/display_helpers.dart';
import '../input_controls/choice_controls.dart';

/// A column of a [WsTable] or [WsDataTable].
@immutable
class WsColumn {
  /// Creates a column.
  const WsColumn(this.label, {this.numeric = false, this.flex = 1, this.sortable = false});

  /// Header text: "Order", "Total".
  final String label;

  /// Right-aligns and sets values in the mono face with tabular figures (money, counts, IDs).
  final bool numeric;

  /// Share of the row width, like [Expanded.flex].
  final int flex;

  /// Shows a sort control in the header ([WsDataTable] only).
  final bool sortable;
}

/// Column headers: `label-small` in `content-secondary`, so the header reads as a quiet key and the
/// values carry the weight.
TextStyle _headerStyle(WsColors c) => WsType.labelSmall.copyWith(color: c.contentSecondary);

/// Numeric columns line up at the end edge (the right, or the left in right-to-left layouts).
AlignmentDirectional _cellAlignment(WsColumn col) => col.numeric ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart;

/// Cell [i] of [row]; a row shorter than the columns renders its missing cells empty.
Widget _cellText(BuildContext context, List<Object> row, int i, WsColumn col) {
  final value = i < row.length ? row[i] : '';
  if (value is Widget) return value;
  final c = context.ws;
  return Text(
    '$value',
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    textAlign: col.numeric ? TextAlign.end : TextAlign.start,
    style: (col.numeric ? WsType.monoSmall : WsType.paragraphSmall).copyWith(color: c.contentPrimary),
  );
}

/// A simple read-only table: header row, optional zebra rows, numeric columns right-aligned in mono.
class WsTable extends StatelessWidget {
  /// Creates a read-only table.
  const WsTable({super.key, required this.columns, required this.rows, this.zebra = true, this.dense = false});

  /// The columns, left to right.
  final List<WsColumn> columns;

  /// Each row's cells: strings, numbers or widgets. Missing trailing cells render empty.
  final List<List<Object>> rows;

  /// Tints every other row with `background-secondary` to guide the eye across wide rows.
  final bool zebra;

  /// 36px rows instead of 44px.
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final h = dense ? 36.0 : 44.0;
    // Same horizontal rhythm as WsDataTable: 8px row padding plus 8px around every cell. A minimum
    // height, so rows grow with large text instead of clipping it.
    Widget row(List<Widget> cells, {Color? color}) => Container(
          constraints: BoxConstraints(minHeight: h),
          color: color,
          padding: const EdgeInsets.symmetric(horizontal: WsSpace.s200),
          child: Row(children: [
            for (var i = 0; i < columns.length; i++)
              Expanded(
                flex: columns[i].flex,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: WsSpace.s200),
                  child: Align(alignment: _cellAlignment(columns[i]), child: cells[i]),
                ),
              ),
          ]),
        );
    return Semantics(
      container: true,
      label: 'Table, ${wsCountLabel(rows.length, 'row')}',
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        // Header cells carry `header: true` so a screen reader announces them as column headers,
        // not as plain cells, letting users tell the key row from the data rows.
        row([for (final col in columns) Semantics(header: true, child: Text(col.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: _headerStyle(c)))]),
        Container(height: 1, color: c.borderOpaque),
        for (var r = 0; r < rows.length; r++)
          row(
            [for (var i = 0; i < columns.length; i++) _cellText(context, rows[r], i, columns[i])],
            color: zebra && r.isOdd ? c.backgroundSecondary : null,
          ),
      ]),
    );
  }
}

/// A data table for operations work, such as the support console's orders: sortable columns, row
/// selection, status pills, loading and empty rows, and a pagination footer.
class WsDataTable extends StatelessWidget {
  /// Creates a data table.
  const WsDataTable({
    super.key,
    required this.columns,
    required this.rows,
    this.sortColumn,
    this.ascending = true,
    this.onSort,
    this.selected = const {},
    this.onSelect,
    this.loading = false,
    this.emptyMessage = 'No results',
    this.footer,
    this.onRowPressed,
  });

  /// The columns, left to right.
  final List<WsColumn> columns;

  /// Each row's cells: strings, numbers or widgets such as a status [WsBadge]. Missing trailing
  /// cells render empty.
  final List<List<Object>> rows;

  /// Index of the column the rows are sorted by.
  final int? sortColumn;

  /// Sort direction of [sortColumn].
  final bool ascending;

  /// Called with a sortable column's index when its header is pressed.
  final ValueChanged<int>? onSort;

  /// Selected row indexes; non-null [onSelect] adds a check column. Indexes outside [rows] are
  /// ignored.
  final Set<int> selected;

  /// Called with a row index and its new selection (every row, for the header check).
  final void Function(int row, bool selected)? onSelect;

  /// Shows skeleton rows.
  final bool loading;

  /// Shown when there are no rows: "No orders match these filters".
  final String emptyMessage;

  /// Usually a [WsPagination] with a "1–10 of 214" summary.
  final Widget? footer;

  /// Makes rows pressable, e.g. to open the order.
  final ValueChanged<int>? onRowPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final selectable = onSelect != null;
    Widget cells(List<Widget> children) => Row(children: [
          if (selectable) SizedBox(width: wsMinTapTarget, child: children.first),
          for (var i = 0; i < columns.length; i++)
            Expanded(
              flex: columns[i].flex,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: WsSpace.s200),
                child: Align(alignment: _cellAlignment(columns[i]), child: children[i + (selectable ? 1 : 0)]),
              ),
            ),
        ]);
    // Stale indexes past the end of a shorter list must not count toward "all selected".
    final selectedCount = selected.where((r) => r >= 0 && r < rows.length).length;
    final allSelected = rows.isNotEmpty && selectedCount == rows.length;
    final header = Container(
      constraints: const BoxConstraints(minHeight: wsMinTapTarget),
      padding: const EdgeInsets.symmetric(horizontal: WsSpace.s200),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.borderOpaque))),
      child: cells([
        if (selectable)
          WsCheck(
            value: allSelected ? true : (selectedCount == 0 ? false : null),
            semanticLabel: 'Select all rows',
            // Nothing to select while loading or empty, so the header check is disabled then.
            onChanged: loading || rows.isEmpty ? null : (v) {
              for (var r = 0; r < rows.length; r++) {
                onSelect!(r, v);
              }
            },
          ),
        for (var i = 0; i < columns.length; i++)
          // `header: true` marks every column header so a screen reader announces it as a header
          // rather than a plain cell, for both the sortable and the static header paths. The
          // sortable path wraps the pressable in MergeSemantics so the header flag and the button
          // land on one node instead of a bare header node nested above the button.
          columns[i].sortable && onSort != null
              // The sorted column's header turns content-primary with a direction arrow.
              ? MergeSemantics(child: Semantics(header: true, child: WsPressable(
                  onPressed: () => onSort!(i),
                  semanticLabel: '${columns[i].label}${sortColumn == i ? (ascending ? ', sorted ascending' : ', sorted descending') : ', sortable'}',
                  excludeSemantics: true,
                  borderRadius: BorderRadius.circular(WsRadius.r100),
                  builder: (context, s) {
                    final fg = sortColumn == i || s.active ? c.contentPrimary : c.contentSecondary;
                    return Row(mainAxisSize: MainAxisSize.min, children: [
                      Flexible(child: Text(columns[i].label, maxLines: 1, overflow: TextOverflow.ellipsis, style: _headerStyle(c).copyWith(color: fg))),
                      const SizedBox(width: WsSpace.s0),
                      Icon(sortColumn == i ? (ascending ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded) : Icons.unfold_more_rounded, size: 14, color: fg),
                    ]);
                  },
                )))
              : Semantics(header: true, child: Text(columns[i].label, maxLines: 1, overflow: TextOverflow.ellipsis, style: _headerStyle(c))),
      ]),
    );
    final body = <Widget>[];
    if (loading) {
      for (var r = 0; r < 4; r++) {
        body.add(Container(
          constraints: const BoxConstraints(minHeight: wsMinTapTarget),
          padding: const EdgeInsets.symmetric(horizontal: WsSpace.s200),
          child: cells([if (selectable) const SizedBox(), for (var i = 0; i < columns.length; i++) WsSkeleton(height: 10, width: columns[i].numeric ? 48 : 96)]),
        ));
      }
    } else if (rows.isEmpty) {
      body.add(Padding(padding: const EdgeInsets.all(WsSpace.s600), child: Center(child: Text(emptyMessage, style: WsType.paragraphSmall.copyWith(color: c.contentSecondary)))));
    } else {
      for (var r = 0; r < rows.length; r++) {
        final on = selected.contains(r);
        final rowCells = cells([
          if (selectable) WsCheck(value: on, semanticLabel: 'Select row ${r + 1}', onChanged: (v) => onSelect!(r, v)),
          for (var i = 0; i < columns.length; i++) _cellText(context, rows[r], i, columns[i]),
        ]);
        // Zebra rows on background-secondary; a selected or hovered row lifts to background-tertiary
        // (a neutral step, never a tint), and the checked box carries the selection.
        body.add(onRowPressed == null
            ? Container(constraints: const BoxConstraints(minHeight: wsMinTapTarget), padding: const EdgeInsets.symmetric(horizontal: WsSpace.s200), color: on ? c.backgroundTertiary : (r.isOdd ? c.backgroundSecondary : null), child: rowCells)
            : WsPressable(
                onPressed: () => onRowPressed!(r),
                selected: on,
                borderRadius: BorderRadius.zero,
                builder: (context, s) => AnimatedContainer(
                  duration: context.wsDuration(WsDuration.fast),
                  curve: WsEasing.standard,
                  constraints: const BoxConstraints(minHeight: wsMinTapTarget),
                  padding: const EdgeInsets.symmetric(horizontal: WsSpace.s200),
                  color: on || s.active ? c.backgroundTertiary : (r.isOdd ? c.backgroundSecondary : Colors.transparent),
                  child: rowCells,
                ),
              ));
      }
    }
    return Semantics(
      container: true,
      label: loading ? 'Data table, loading' : 'Data table, ${wsCountLabel(rows.length, 'row')}',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        header,
        ...body,
        if (footer != null) ...[
          Container(height: 1, color: c.borderOpaque),
          Padding(padding: const EdgeInsets.symmetric(vertical: WsSpace.s200), child: Align(alignment: AlignmentDirectional.centerEnd, child: footer)),
        ],
      ]),
    );
  }
}

/// A point in a [WsChart].
@immutable
class WsChartPoint {
  /// Creates a point.
  const WsChartPoint(this.label, this.value);

  /// X label: "Nov 10".
  final String label;

  /// Y value, zero or more. Negative, NaN and infinite values plot as zero.
  final double value;
}

/// Kind of [WsChart].
enum WsChartKind {
  /// A line with a faint area, axes and grid.
  line,

  /// Rounded bars, axes and grid.
  bar,

  /// A 40px line with no axes, for inline trends.
  sparkline,
}

/// Line, bar and sparkline charts in `content-primary` on a `border-opaque` grid. Hover or arrow
/// keys reveal an inverse value tooltip; screen readers get a one-line summary.
class WsChart extends StatefulWidget {
  /// Creates a chart.
  const WsChart({super.key, required this.points, this.kind = WsChartKind.line, required this.semanticSummary, this.format, this.height = 200});

  /// The values, left to right.
  final List<WsChartPoint> points;

  /// Line, bar or sparkline.
  final WsChartKind kind;

  /// What the chart shows in words: "Orders per day, Nov 4–10, rising from 32 to 58".
  final String semanticSummary;

  /// Formats values in the tooltip and axis: `(v) => '\$${v.round()}'`.
  final String Function(double)? format;

  /// Height of line and bar charts (sparklines are 40).
  final double height;

  @override
  State<WsChart> createState() => _WsChartState();
}

class _WsChartState extends State<WsChart> {
  int? _hover;
  bool _focused = false;

  // A NaN or infinite value has no number to show; [WsChart.format] only ever sees finite values.
  String _fmt(double v) {
    if (!v.isFinite) return '–';
    return widget.format?.call(v) ?? (v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1));
  }

  @override
  void didUpdateWidget(WsChart old) {
    super.didUpdateWidget(old);
    // A hovered index past the end of a shorter list would paint out of range.
    if (_hover != null && _hover! >= widget.points.length) _hover = null;
    // A sparkline has no focus stop or tooltip: drop the state so it isn't read as a value or
    // brought back as a stale ring if the kind changes back.
    if (widget.kind == WsChartKind.sparkline) {
      _hover = null;
      _focused = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final spark = widget.kind == WsChartKind.sparkline;
    final painter = _ChartPainter(
      points: widget.points,
      kind: widget.kind,
      colors: c,
      hover: _hover,
      format: _fmt,
      userFormat: widget.format,
      textScaler: MediaQuery.textScalerOf(context),
    );
    // Separate variables: the LayoutBuilder closure must capture the plain canvas, not itself.
    final canvas = SizedBox(height: spark ? 40 : widget.height, child: CustomPaint(painter: painter, size: Size.infinite));
    Widget chart = canvas;
    if (!spark) {
      chart = LayoutBuilder(builder: (context, box) {
        int? indexAt(double x) {
          final plot = box.maxWidth - _ChartPainter.leftGutter;
          if (widget.points.isEmpty || x < _ChartPainter.leftGutter) return null;
          final step = plot / widget.points.length;
          return ((x - _ChartPainter.leftGutter) / step).floor().clamp(0, widget.points.length - 1);
        }

        // One Tab stop: arrows walk the points, and the standard focus ring shows where focus is.
        return FocusableActionDetector(
          onShowFocusHighlight: (f) => setState(() {
            _focused = f;
            if (!f) _hover = null;
          }),
          onFocusChange: (f) {
            if (!f) setState(() => _hover = null);
          },
          shortcuts: const {
            SingleActivator(LogicalKeyboardKey.arrowRight): _PointIntent(1),
            SingleActivator(LogicalKeyboardKey.arrowLeft): _PointIntent(-1),
            // Home and End jump to the first and last point.
            SingleActivator(LogicalKeyboardKey.home): _PointIntent(-1, jump: true),
            SingleActivator(LogicalKeyboardKey.end): _PointIntent(1, jump: true),
          },
          actions: {
            _PointIntent: CallbackAction<_PointIntent>(
              onInvoke: (i) {
                // With no points the clamp below would throw.
                if (widget.points.isEmpty) return null;
                setState(() {
                  if (i.jump) {
                    _hover = i.delta > 0 ? widget.points.length - 1 : 0;
                  } else {
                    final from = _hover ?? (i.delta > 0 ? -1 : widget.points.length);
                    _hover = (from + i.delta).clamp(0, widget.points.length - 1);
                  }
                });
                return null;
              },
            ),
          },
          child: MouseRegion(
            // Repaints only when the pointer crosses into another point.
            onHover: (e) {
              final i = indexAt(e.localPosition.dx);
              if (i != _hover) setState(() => _hover = i);
            },
            onExit: (_) {
              if (_hover != null) setState(() => _hover = null);
            },
            child: Stack(clipBehavior: Clip.none, children: [
              canvas,
              if (_focused) wsFocusRing(context, BorderRadius.circular(WsRadius.r100)),
            ]),
          ),
        );
      });
    }
    // The point under the arrow keys or the pointer is read as the chart's value, so a screen
    // reader hears the same "Nov 10, 58" the tooltip shows.
    final h = _hover;
    final point = h != null && h < widget.points.length ? widget.points[h] : null;
    return Semantics(
      container: true,
      label: widget.semanticSummary,
      value: point == null ? null : wsJoinLabel([point.label, _fmt(point.value)]),
      excludeSemantics: true,
      child: chart,
    );
  }
}

class _PointIntent extends Intent {
  const _PointIntent(this.delta, {this.jump = false});

  /// Direction: -1 toward the first point, 1 toward the last.
  final int delta;

  /// Jumps to the first or last point instead of stepping one.
  final bool jump;
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({required this.points, required this.kind, required this.colors, required this.hover, required this.format, required this.userFormat, required this.textScaler});

  static const leftGutter = 40.0;
  static const bottomGutter = 24.0;

  final List<WsChartPoint> points;
  final WsChartKind kind;
  final WsColors colors;
  final int? hover;
  final String Function(double) format;

  // The caller's [WsChart.format]: [format] is a stable tear-off, so a new formatter is only seen
  // by comparing this one.
  final String Function(double)? userFormat;

  // Axis labels and the tooltip follow the user's text size, like every Text.
  final TextScaler textScaler;

  /// The top of the value axis: four equal steps of a round size (1, 1.5, 2, 2.5, 3, 4, 5, 6 or 8
  /// times a power of ten) that clear the highest value by at least 8%, so the grid reads 0, 20,
  /// 40, 60, 80 instead of 16.7, 33.3.
  static double _niceTop(double maxV) {
    if (maxV <= 0) return 4;
    final raw = maxV * 1.08 / 4;
    final mag = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
    for (final f in const [1.0, 1.5, 2.0, 2.5, 3.0, 4.0, 5.0, 6.0, 8.0, 10.0]) {
      if (f * mag >= raw) return f * mag * 4;
    }
    return 10 * mag * 4;
  }

  void _text(Canvas canvas, String s, Offset at, TextStyle style, {TextAlign align = TextAlign.left}) {
    final tp = TextPainter(text: TextSpan(text: s, style: style), textDirection: TextDirection.ltr, textScaler: textScaler)..layout();
    final dx = align == TextAlign.right ? at.dx - tp.width : (align == TextAlign.center ? at.dx - tp.width / 2 : at.dx);
    tp.paint(canvas, Offset(dx, at.dy - tp.height / 2));
    tp.dispose();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    final spark = kind == WsChartKind.sparkline;
    final left = spark ? 0.0 : leftGutter;
    final bottom = spark ? 0.0 : bottomGutter;
    final plot = Rect.fromLTRB(left, 4, size.width, size.height - bottom);
    // NaN or infinite values would break the axis math; they scale as zero.
    final maxV = points.map((p) => p.value).where((v) => v.isFinite).fold<double>(double.negativeInfinity, math.max);
    final top = spark ? (maxV <= 0 ? 1.0 : maxV * 1.15) : _niceTop(maxV);
    double y(double v) => plot.bottom - ((v.isFinite && v > 0 ? v : 0) / top) * plot.height;
    final step = plot.width / points.length;
    double x(int i) => plot.left + step * (i + 0.5);
    final axis = WsType.paragraphXsmall.copyWith(color: colors.contentSecondary);

    if (!spark) {
      final grid = Paint()
        ..color = colors.borderOpaque
        ..strokeWidth = 1;
      for (var k = 0; k <= 4; k++) {
        final v = top * k / 4;
        canvas.drawLine(Offset(plot.left, y(v)), Offset(plot.right, y(v)), grid);
        _text(canvas, format(v), Offset(left - 6, y(v)), axis, align: TextAlign.right);
      }
      final every = math.max(1, (points.length / 7).ceil());
      for (var i = 0; i < points.length; i += every) {
        _text(canvas, points[i].label, Offset(x(i), size.height - bottom / 2), axis, align: TextAlign.center);
      }
    }

    final ink = colors.contentPrimary;
    if (kind == WsChartKind.bar) {
      for (var i = 0; i < points.length; i++) {
        final r = RRect.fromRectAndCorners(
          Rect.fromLTRB(x(i) - step * 0.3, y(points[i].value), x(i) + step * 0.3, plot.bottom),
          topLeft: const Radius.circular(WsRadius.r100),
          topRight: const Radius.circular(WsRadius.r100),
        );
        canvas.drawRRect(r, Paint()..color = hover == null || hover == i ? ink : ink.withValues(alpha: 0.35));
      }
    } else {
      final line = Path();
      for (var i = 0; i < points.length; i++) {
        final o = Offset(x(i), y(points[i].value));
        i == 0 ? line.moveTo(o.dx, o.dy) : line.lineTo(o.dx, o.dy);
      }
      if (!spark) {
        final area = Path.from(line)
          ..lineTo(x(points.length - 1), plot.bottom)
          ..lineTo(x(0), plot.bottom)
          ..close();
        canvas.drawPath(area, Paint()..color = ink.withValues(alpha: 0.06));
      }
      canvas.drawPath(
        line,
        Paint()
          ..color = ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
      final last = Offset(x(points.length - 1), y(points.last.value));
      canvas.drawCircle(last, 3.5, Paint()..color = ink);
    }

    if (hover != null && !spark) {
      final i = hover!;
      final p = Offset(x(i), y(points[i].value));
      canvas.drawLine(Offset(p.dx, plot.top), Offset(p.dx, plot.bottom), Paint()..color = colors.borderInput);
      if (kind == WsChartKind.line) canvas.drawCircle(p, 5, Paint()..color = ink);
      final label = '${points[i].label}  ${format(points[i].value)}';
      final tp = TextPainter(text: TextSpan(text: label, style: WsType.labelSmall.copyWith(color: colors.contentInverse)), textDirection: TextDirection.ltr, textScaler: textScaler)..layout();
      final w = tp.width + WsSpace.s200 * 2, h = tp.height + 10;
      // Starts at the plot's left edge when the tooltip is wider than the plot (clamp would throw).
      final bx = math.max(plot.left, math.min(p.dx - w / 2, plot.right - w));
      final by = math.max(plot.top, p.dy - h - 10);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(bx, by, w, h), const Radius.circular(WsRadius.r200)), Paint()..color = colors.backgroundInverse);
      tp.paint(canvas, Offset(bx + WsSpace.s200, by + 5));
      tp.dispose();
    }
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.points != points || old.hover != hover || old.colors != colors || old.kind != kind || old.userFormat != userFormat || old.textScaler != textScaler;
}
