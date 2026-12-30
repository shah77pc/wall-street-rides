import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/widgets.dart';

import 'motion_specs.dart';

/// How a [WsNumberTicker] changes a digit.
enum WsTickerMode {
  /// Changing digits roll vertically and fade: up when the value grows, down when it shrinks.
  roll,

  /// Changing digits crossfade in place. For dense rows where a roll is too busy.
  fade,
}

// One position of a ticker's text: a character (or, outside numbers, a whole run) going from
// [from] to [to]. An empty side means the position is arriving or leaving.
@immutable
class _Slot {
  const _Slot(this.from, this.to);

  final String from;
  final String to;

  bool get changes => from != to;
}

// Numbers, including grouping and decimal separators between digits: "1,299.00", "12", "4".
final RegExp _number = RegExp(r'\d+(?:[.,]\d+)*');

// The text split into number and non-number runs.
List<(bool, String)> _runs(String s) {
  final out = <(bool, String)>[];
  var at = 0;
  for (final m in _number.allMatches(s)) {
    if (m.start > at) out.add((false, s.substring(at, m.start)));
    out.add((true, m[0]!));
    at = m.end;
  }
  if (at < s.length) out.add((false, s.substring(at)));
  return out;
}

// Lines [from] up with [to]. When both have the same shape (the same words around the same count
// of numbers, as in "12 min" and "9 min", or "$9.99" and "$10.49"), each number is aligned on its
// last digit and split into one slot per character, and every word is one slot. Otherwise the
// whole text is one slot that crossfades.
List<_Slot> _plan(String from, String to) {
  final a = _runs(from);
  final b = _runs(to);
  var sameShape = a.length == b.length;
  for (var i = 0; sameShape && i < a.length; i++) {
    sameShape = a[i].$1 == b[i].$1 && (a[i].$1 || a[i].$2 == b[i].$2);
  }
  if (!sameShape) return [_Slot(from, to)];
  final slots = <_Slot>[];
  for (var i = 0; i < a.length; i++) {
    if (!a[i].$1) {
      slots.add(_Slot(a[i].$2, b[i].$2));
      continue;
    }
    final x = a[i].$2;
    final y = b[i].$2;
    final n = x.length > y.length ? x.length : y.length;
    for (var k = 0; k < n; k++) {
      final xi = k - (n - x.length);
      final yi = k - (n - y.length);
      slots.add(_Slot(xi < 0 ? '' : x[xi], yi < 0 ? '' : y[yi]));
    }
  }
  return slots;
}

final RegExp _separator = RegExp('[.,]');

// The value of one number run. A last separator followed by exactly three digits groups thousands
// ("1,299", "1.299"); any other last separator is the decimal point, whichever character it is
// ("12,5" and "9,75" are 12.5 and 9.75, "1.299,00" is 1299).
double? _value(String s) {
  final last = s.lastIndexOf(_separator);
  if (last < 0 || s.length - last - 1 == 3) return double.tryParse(s.replaceAll(_separator, ''));
  return double.tryParse('${s.substring(0, last).replaceAll(_separator, '')}.${s.substring(last + 1)}');
}

// +1 when [to] reads as a larger number than [from], -1 when smaller, by the first number that
// differs ("2 d 4 h" to "2 d 3 h" is smaller). +1 when there is nothing to compare.
int _direction(String from, String to) {
  final a = _number.allMatches(from).map((m) => _value(m[0]!)).toList();
  final b = _number.allMatches(to).map((m) => _value(m[0]!)).toList();
  for (var i = 0; i < a.length && i < b.length; i++) {
    final x = a[i];
    final y = b[i];
    if (x == null || y == null || x == y) continue;
    return y > x ? 1 : -1;
  }
  return 1;
}

/// The positions a [WsNumberTicker] animates when [from] becomes [to], as (from, to) pairs. An
/// empty side marks a position that arrives or leaves. Exposed for tests.
@visibleForTesting
List<(String, String)> wsTickerSlots(String from, String to) => [for (final s in _plan(from, to)) (s.from, s.to)];

/// A price, count or ETA whose changing digits roll to the new value while everything else
/// stays still: "$94.50" to "$89.99", "12 min" to "11 min", "2 d 4 h" to "2 d 3 h".
///
/// Digits use tabular figures, so a digit that changes keeps its width and nothing beside it
/// moves. When the value gains or loses a digit ("9 min" to "10 min", "$9.99" to "$10.49") that
/// one position grows or shrinks smoothly; nothing ever jumps. Digits roll up when the value grows
/// and down when it shrinks (a countdown rolls down). Text whose words change ("12 min" to
/// "Thu 8 pm") changes as a whole: the old text is gone by 35% and the new one fades in, so the
/// two never overlap. Runs [WsMotion.number] (`duration-number`,
/// `easing-standard`); a change during a roll starts from the newest value. Under reduced motion
/// the value swaps at once.
///
/// Format the value first (`wsMoney`, an ETA formatter); the ticker never formats. It is one
/// line at its natural width; give it room rather than a tight width. When it gets less room
/// than it needs it scales down to fit instead of overflowing, so it never clips or wraps.
/// Right-to-left text always crossfades as a whole.
///
/// ```dart
/// WsNumberTicker(wsMoney(total), style: WsType.headingSmall)
/// WsNumberTicker('$minutes min', style: WsType.etaLarge.copyWith(color: context.ws.contentPrimary), liveRegion: true)
/// ```
class WsNumberTicker extends StatefulWidget {
  /// Creates a ticker showing [text].
  const WsNumberTicker(this.text, {super.key, this.style, this.mode = WsTickerMode.roll, this.spec = WsMotion.number, this.semanticsLabel, this.liveRegion = false});

  /// The formatted value: "$94.50", "12 min", "2 d 4 h".
  final String text;

  /// Merged over the ambient [DefaultTextStyle]. Tabular figures are always added.
  final TextStyle? style;

  /// Roll (the default) or crossfade changing digits.
  final WsTickerMode mode;

  /// Timing: [WsMotion.number] by default.
  final WsMotionSpec spec;

  /// What assistive tech reads; [text] by default. Spell units out: "Arriving in 12 minutes".
  final String? semanticsLabel;

  /// Announces each new value. Use it for the one live ETA on screen, not for every price.
  final bool liveRegion;

  @override
  State<WsNumberTicker> createState() => _WsNumberTickerState();
}

class _WsNumberTickerState extends State<WsNumberTicker> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this)..addStatusListener(_onStatus);
  late String _from = widget.text;
  late String _to = widget.text;
  late List<_Slot> _slots = _plan(_to, _to);
  bool _rolling = false;
  int _dir = 1;
  Curve _curve = WsMotion.number.curve;

  // Measured glyph sizes for the current style; cleared when the style or scale changes.
  final Map<String, Size> _sizes = {};
  Object? _sizesFor;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Reduced motion switched on mid-roll: show the new value at once.
    if (_rolling && widget.spec.resolve(context).duration == Duration.zero) _settle();
  }

  @override
  void didUpdateWidget(WsNumberTicker old) {
    super.didUpdateWidget(old);
    if (widget.text == _to) return;
    final spec = widget.spec.resolve(context);
    // A change mid-roll starts from the value it was rolling to.
    _from = _to;
    _to = widget.text;
    if (spec.duration == Duration.zero) {
      _settle();
      return;
    }
    _slots = _plan(_from, _to);
    _dir = _direction(_from, _to);
    _curve = spec.curve;
    _rolling = true;
    _c.duration = spec.duration;
    _c.forward(from: 0);
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && _rolling) setState(_settle);
  }

  // Back at rest: one slot per character of the shown value, laid out exactly as the roll ended.
  void _settle() {
    _c.stop();
    _rolling = false;
    _from = _to;
    _slots = _plan(_to, _to);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Size _size(String s, TextStyle style, TextScaler scaler, TextHeightBehavior? heightBehavior) {
    final key = (style, scaler, heightBehavior);
    if (_sizesFor != key) {
      _sizes.clear();
      _sizesFor = key;
    }
    return _sizes.putIfAbsent(s, () {
      final painter = TextPainter(
        text: TextSpan(text: s.isEmpty ? '0' : s, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        textHeightBehavior: heightBehavior,
        maxLines: 1,
      )..layout();
      final size = Size(s.isEmpty ? 0 : painter.width, painter.height);
      painter.dispose();
      return size;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ambient = DefaultTextStyle.of(context);
    final merged = ambient.style.merge(widget.style);
    final style = merged.copyWith(fontFeatures: [
      ...?merged.fontFeatures?.where((f) => f.feature != 'tnum'),
      const FontFeature.tabularFigures(),
    ]);
    final scaler = MediaQuery.textScalerOf(context);
    final heightBehavior = ambient.textHeightBehavior;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final roll = widget.mode == WsTickerMode.roll && widget.spec.resolve(context).moves;

    // Character slots sit in a left-to-right row; right-to-left text keeps its own direction so
    // its words stay in reading order.
    final direction = rtl ? TextDirection.rtl : TextDirection.ltr;
    Widget text(String s) => Text(s, style: style, maxLines: 1, softWrap: false, textScaler: scaler, textDirection: direction);

    // [t] is the linear progress of the change, [p] the same progress on the spec's curve.
    Widget slot(_Slot s, double t, double p, {bool asWhole = false}) {
      if (!s.changes || !_rolling) return text(s.to);
      final from = _size(s.from, style, scaler, heightBehavior);
      final to = _size(s.to, style, scaler, heightBehavior);
      // A character slot rolls (or crossfades in fade mode). A whole-text slot, where the words
      // changed (or any right-to-left text), hands off at 35% like a fade-through so the two
      // texts never overlap.
      final whole = asWhole || s.from.length > 1 || s.to.length > 1;
      final rolls = roll && !whole;
      final outOpacity = whole ? 1 - Interval(0, WsMotion.handoff, curve: _curve).transform(t) : 1 - p;
      final inOpacity = whole ? Interval(WsMotion.handoff, 1, curve: _curve).transform(t) : p;
      Widget glyph(String g, double opacity, double shift) => Opacity(
            opacity: opacity.clamp(0.0, 1.0),
            child: FractionalTranslation(translation: Offset(0, rolls ? shift : 0), child: text(g)),
          );
      return SizedBox(
        // A custom spec's curve may overshoot; a slot never gets a negative width.
        width: math.max(0.0, lerpDouble(from.width, to.width, p)!),
        height: to.height > from.height ? to.height : from.height,
        child: ClipRect(
          child: OverflowBox(
            minWidth: 0,
            maxWidth: double.infinity,
            child: Stack(alignment: Alignment.center, children: [
              if (s.from.isNotEmpty) glyph(s.from, outOpacity, -_dir * p),
              if (s.to.isNotEmpty) glyph(s.to, inOpacity, _dir * (1 - p)),
            ]),
          ),
        ),
      );
    }

    return Semantics(
      container: true,
      liveRegion: widget.liveRegion,
      label: widget.semanticsLabel ?? widget.text,
      excludeSemantics: true,
      // Scales down only when the natural width does not fit; at rest it lays out exactly like
      // the bare row, at the reading-start of any extra width.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final t = _c.value;
            final p = _curve.transform(t);
            if (rtl) return slot(_Slot(_rolling ? _from : _to, _to), t, p, asWhole: true);
            return Row(
              mainAxisSize: MainAxisSize.min,
              textDirection: TextDirection.ltr,
              children: [for (final s in _slots) slot(s, t, p)],
            );
          },
        ),
      ),
    );
  }
}
