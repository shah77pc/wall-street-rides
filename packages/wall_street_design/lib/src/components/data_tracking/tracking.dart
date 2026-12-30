import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../foundation/theme.dart';
import '../../foundation/tokens.g.dart';
import '../action/buttons.dart';
import '../data_display/display_helpers.dart';
import '../feedback/progress.dart';
import '../../motion/number_ticker.dart';
import '../../motion/primitives.dart';

/// Inline glyph beside `label-small` text (ETA pill status icon).
const double _kGlyphSmall = 14;

/// Glyph inside a checkpoint/origin node.
const double _kGlyphNode = 16;

/// The overdue [WsEstimatedChip] text. A [WsTrackingCard] status that already says it drops the chip.
const String _kWaitingText = 'Waiting for carrier update';

/// Timeliness of a delivery, used by [WsEtaPill], [WsTrackingCard] and [WsVehicleMarker].
enum WsEtaTone {
  /// On schedule.
  onTime,

  /// Late but still moving (a carrier exception, weather).
  @Deprecated('WsEtaPill no longer colors delays; it renders like onTime. Use onTime and say why in the status line.')
  delayed,

  /// A carrier scan is overdue; the parcel is parked at its last checkpoint.
  overdue,
}

/// The live ETA on one slim line: "Arrives" in `label-small` `content-secondary`, then the time in
/// SemiBold `label-medium` `content-primary` with tabular figures ("Arrives Thu 8 pm", "Arriving
/// in 12 min"), on a `background-secondary` pill. Monochrome in every ordinary state, including
/// inside a product scope. Overdue is the one colored state: a 6px `negative` dot and the label
/// "Late" in `negative`, while the time stays `content-primary`. An overdue [eta] with no digits
/// is a word, not a time ("scan"), and reads as one SemiBold `negative` label: "Late scan".
/// Changing digits roll in with `duration-number`.
class WsEtaPill extends StatelessWidget {
  /// Creates an ETA pill.
  const WsEtaPill({super.key, required this.eta, this.label = 'Arrives', this.tone = WsEtaTone.onTime, this.compact = false, this.inverse = false});

  /// "Thu 8 pm", "2 d 4 h", "12 min".
  final String eta;

  /// Words before the time, in sentence case: "Arrives", "Arriving in", "Delivered". Overdue
  /// replaces it with "Late".
  final String label;

  /// On time or overdue.
  final WsEtaTone tone;

  /// 24px tall instead of 28px, for dense rows and cards.
  final bool compact;

  /// A `content-primary` pill with `content-inverse` text, for use over the map or a photo.
  final bool inverse;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final isLate = tone == WsEtaTone.overdue;
    // Overdue with a word instead of a time ("scan") is one status label, "Late scan", not a
    // caption plus a value; splitting it would style "scan" as if it were the time.
    final lateWord = isLate && !RegExp(r'\d').hasMatch(eta);
    final fill = inverse ? c.contentPrimary : c.backgroundSecondary;
    final fg = inverse ? c.contentInverse : c.contentPrimary;
    // On the inverse fill the dot carries the alarm; red text there would miss 4.5:1.
    final labelColor = isLate && !inverse ? c.negative : (inverse ? c.contentInverse : c.contentSecondary);
    final time = WsType.labelMedium.copyWith(
      color: fg,
      fontWeight: FontWeight.w600,
      fontVariations: const [FontVariation('wght', 600)],
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Semantics(
      container: true,
      liveRegion: true,
      label: lateWord
          ? wsJoinLabel(['Late', eta], separator: ' ')
          : (isLate ? wsJoinLabel(['Late', if (wsNonBlank(eta) != null) 'was due $eta']) : wsJoinLabel([label, eta], separator: ' ')),
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: context.wsDuration(WsDuration.moderate),
        curve: WsEasing.standard,
        // A minimum height, so the pill grows with large text instead of clipping it.
        constraints: BoxConstraints(minHeight: compact ? 24 : 28),
        padding: const EdgeInsets.symmetric(horizontal: WsSpace.s300),
        decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(WsRadius.pill)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (isLate) ...[
            Container(width: 6, height: 6, decoration: BoxDecoration(color: c.negative, shape: BoxShape.circle)),
            const SizedBox(width: WsSpace.s100),
          ],
          if (lateWord)
            Flexible(child: Text(wsJoinLabel(['Late', eta], separator: ' '), maxLines: 1, overflow: TextOverflow.ellipsis, style: time.copyWith(color: labelColor)))
          else ...[
            Text(isLate ? 'Late' : label, maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.labelSmall.copyWith(color: labelColor)),
            const SizedBox(width: WsSpace.s100),
            // Only the digits that change roll, and the width eases between values.
            Flexible(child: WsNumberTicker(eta, style: time)),
          ],
        ]),
      ),
    );
  }
}

/// Says that the map position is a calculation: "Estimated location", or "Waiting for carrier
/// update" when a scan is overdue and the marker has stopped.
class WsEstimatedChip extends StatelessWidget {
  /// Creates the chip; [overdue] switches to the waiting state.
  const WsEstimatedChip({super.key, this.overdue = false});

  /// The scan is late and the marker has stopped: "Waiting for carrier update" in `negative`.
  final bool overdue;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final fg = overdue ? c.negative : c.contentPrimary;
    final text = overdue ? _kWaitingText : 'Estimated location';
    return Semantics(
      container: true,
      liveRegion: overdue,
      label: text,
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 24),
        padding: const EdgeInsets.symmetric(horizontal: WsSpace.s300),
        decoration: BoxDecoration(color: overdue ? c.negativeSubtle : c.backgroundTertiary, borderRadius: BorderRadius.circular(WsRadius.pill)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(overdue ? Icons.hourglass_top_rounded : Icons.my_location_rounded, size: _kGlyphSmall, color: fg),
          const SizedBox(width: WsSpace.s100),
          Flexible(child: Text(text.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.labelCaps.copyWith(color: fg))),
        ]),
      ),
    );
  }
}

/// State of a [WsVehicleMarker].
enum WsVehicleState {
  /// Moving on schedule: the live `positive` pulse.
  onTime,

  /// A scan is late: a static `negative` ring, and the marker stops.
  overdue,

  /// At the door: a `positive` disc with a check.
  delivered,
}

/// The parcel on the map: a 40px `map-marker` disc with a truck, centered in a 64px box that
/// leaves room for its ring. On time it sends out the live [WsPulse] in `positive` (one ring of
/// `duration-pulse` every `WsMotion.pulsePeriod`, a static ring under reduced motion); overdue it
/// shows a static `negative` ring and stops; delivered it turns `positive` with a check.
class WsVehicleMarker extends StatelessWidget {
  /// Creates a vehicle marker.
  const WsVehicleMarker({super.key, this.state = WsVehicleState.onTime, this.heading});

  /// On time, overdue or delivered.
  final WsVehicleState state;

  /// Optional travel direction in radians, clockwise from east (0 east, pi/2 south, pi west). The
  /// truck turns to face it and is mirrored for westward headings, so it never drives upside down.
  /// Null, NaN or infinite faces east.
  final double? heading;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final delivered = state == WsVehicleState.delivered;
    final overdue = state == WsVehicleState.overdue;
    return Semantics(
      container: true,
      label: switch (state) {
        WsVehicleState.onTime => 'Your parcel, estimated location',
        WsVehicleState.overdue => 'Your parcel, waiting for carrier update',
        WsVehicleState.delivered => 'Your parcel, delivered',
      },
      image: true,
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: WsSpace.s1600,
        child: Stack(alignment: Alignment.center, children: [
          if (overdue)
            Container(width: 48, height: 48, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: c.negative, width: 3))),
          // The ring spreads 12px, from the 40px disc to the edge of the 64px box.
          WsPulse(
            active: state == WsVehicleState.onTime,
            color: c.positive,
            spread: WsSpace.s300,
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: delivered ? c.positive : c.mapMarker, shape: BoxShape.circle, boxShadow: context.wsShadows.s400),
              child: delivered
                  ? Icon(Icons.check_rounded, size: 20, color: c.backgroundPrimary)
                  : _Truck(heading: heading != null && heading!.isFinite ? heading! : 0, color: c.backgroundPrimary),
            ),
          ),
        ]),
      ),
    );
  }
}

/// The side-view truck glyph turned toward [heading]. The glyph faces east, so a westward heading
/// (cos < 0) mirrors it and rotates by `heading - pi`: the wheels stay down and the cab leads.
class _Truck extends StatelessWidget {
  const _Truck({required this.heading, required this.color});

  final double heading;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final west = math.cos(heading) < 0;
    return Transform.rotate(
      angle: west ? heading - math.pi : heading,
      child: Transform.flip(flipX: west, child: Icon(Icons.local_shipping_rounded, size: 20, color: color)),
    );
  }
}

/// The delivery address on the map: a `content-primary` square with a hole, the destination glyph.
class WsDestinationPin extends StatelessWidget {
  /// Creates the destination pin.
  const WsDestinationPin({super.key, this.label});

  /// Optional callout above the pin: "Home". Blank shows no callout.
  final String? label;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final label = wsNonBlank(this.label);
    return Semantics(
      container: true,
      label: wsJoinLabel(['Delivery address', label]),
      excludeSemantics: true,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (label != null) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: WsSpace.s200, vertical: WsSpace.s0),
            decoration: BoxDecoration(color: c.backgroundPrimary, borderRadius: BorderRadius.circular(WsRadius.r100), boxShadow: context.wsShadows.s400),
            child: Text(label, style: WsType.labelSmall.copyWith(color: c.contentPrimary)),
          ),
          const SizedBox(height: WsSpace.s100),
        ],
        Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(color: c.contentPrimary, borderRadius: BorderRadius.circular(WsRadius.r100), boxShadow: context.wsShadows.s400),
          child: Center(child: Container(width: 6, height: 6, color: c.backgroundPrimary)),
        ),
      ]),
    );
  }
}

/// The warehouse the parcel left from: a round `background-primary` badge with a warehouse icon.
class WsWarehousePin extends StatelessWidget {
  /// Creates the warehouse pin.
  const WsWarehousePin({super.key, this.label});

  /// Spoken name: "Los Angeles warehouse". Null or blank reads "Warehouse".
  final String? label;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    return Semantics(
      container: true,
      label: wsNonBlank(label) ?? 'Warehouse',
      excludeSemantics: true,
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(color: c.backgroundPrimary, shape: BoxShape.circle, border: Border.all(color: c.contentPrimary, width: 2), boxShadow: context.wsShadows.s400),
        child: Icon(Icons.warehouse_rounded, size: _kGlyphNode, color: c.contentPrimary),
      ),
    );
  }
}

/// The header of the tracking sheet: status, headline and ETA, stage progress, the carrier and a
/// copyable tracking number, the estimated-location note and a support action.
class WsTrackingCard extends StatelessWidget {
  /// Creates the tracking header.
  const WsTrackingCard({
    super.key,
    required this.status,
    required this.headline,
    required this.eta,
    required this.stage,
    required this.carrier,
    required this.trackingNumber,
    this.detail,
    this.tone = WsEtaTone.onTime,
    this.onCopy,
    this.onMessageSupport,
    this.onShare,
  });

  /// Carrier event in words: "Left the Los Angeles sort facility".
  final String status;

  /// "Arriving Thursday".
  final String headline;

  /// "Thu 8 pm".
  final String eta;

  /// Under the headline: "By 8 pm · 2 items".
  final String? detail;

  /// Index into [wsDeliveryStages]; its length means delivered.
  final int stage;

  /// Carrier and service: "USPS Ground Advantage".
  final String carrier;

  /// Shown grouped in fours; whitespace is ignored. Empty disables the copy button.
  final String trackingNumber;

  /// On time, delayed or overdue; overdue also stops the estimate and says why.
  final WsEtaTone tone;

  /// Called after the tracking number is copied, e.g. to show a snackbar.
  final VoidCallback? onCopy;

  /// Shows "Message support".
  final VoidCallback? onMessageSupport;

  /// Shows a share button for the tracking link.
  final VoidCallback? onShare;

  // [digits] has no whitespace.
  static String _group(String digits) {
    final out = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && i % 4 == 0) out.write(' ');
      out.write(digits[i]);
    }
    return out.toString();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final overdue = tone == WsEtaTone.overdue;
    final delivered = stage >= wsDeliveryStages.length;
    // The overdue chip says "Waiting for carrier update"; when the status line above already says
    // it in `negative`, the chip would only repeat it.
    final chipRepeatsStatus = overdue && status.trim().toLowerCase() == _kWaitingText.toLowerCase();
    final number = trackingNumber.replaceAll(RegExp(r'\s'), '');
    final copy = WsIconButton(
      icon: Icons.content_copy_rounded,
      semanticLabel: 'Copy tracking number',
      kind: WsIconButtonKind.tertiary,
      size: WsButtonSize.small,
      // Confirms only once the clipboard holds the number, so a snackbar never runs ahead of it.
      onPressed: () async {
        try {
          await Clipboard.setData(ClipboardData(text: number));
        } on PlatformException {
          // The clipboard refused the write; confirming would claim a copy that never happened.
          return;
        }
        onCopy?.call();
      },
    );
    return Semantics(
      container: true,
      label: 'Delivery details',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(status, style: WsType.paragraphSmall.copyWith(color: overdue ? c.negative : c.contentSecondary)),
              const SizedBox(height: WsSpace.s0),
              Semantics(header: true, child: Text(headline, style: WsType.headingXlarge.copyWith(color: c.contentPrimary))),
              if (wsNonBlank(detail) != null) Text(detail!, style: WsType.paragraphSmall.copyWith(color: c.contentSecondary)),
            ]),
          ),
          const SizedBox(width: WsSpace.s300),
          WsEtaPill(eta: eta, label: delivered ? 'Delivered' : 'Arrives', tone: tone),
        ]),
        const SizedBox(height: WsSpace.s400),
        // A negative stage reads as the first one rather than reaching the steps out of range.
        WsProgressSteps(current: math.max(0, stage), overdue: overdue),
        const SizedBox(height: WsSpace.s400),
        Container(
          padding: const EdgeInsetsDirectional.fromSTEB(WsSpace.s300, WsSpace.s200, WsSpace.s100, WsSpace.s200),
          decoration: BoxDecoration(color: c.backgroundTertiary, borderRadius: BorderRadius.circular(WsRadius.r300)),
          child: Row(children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: c.backgroundPrimary, shape: BoxShape.circle),
              child: Icon(Icons.local_shipping_rounded, size: 20, color: c.contentPrimary),
            ),
            const SizedBox(width: WsSpace.s300),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(carrier, style: WsType.labelMedium.copyWith(color: c.contentPrimary)),
                SelectableText(_group(number), style: WsType.monoSmall.copyWith(color: c.contentSecondary)),
              ]),
            ),
            if (number.isEmpty)
              // Never copies an empty string: with no number the control keeps its look but takes
              // no pointer, focus or tap, and is announced as unavailable.
              Semantics(
                container: true,
                button: true,
                enabled: false,
                label: 'Copy tracking number',
                excludeSemantics: true,
                child: ExcludeFocus(child: IgnorePointer(child: copy)),
              )
            else
              copy,
          ]),
        ),
        const SizedBox(height: WsSpace.s300),
        // Chip first, actions grouped at the end. When both don't fit (the long overdue chip at phone
        // width), the actions drop to their own line, still end-aligned, and the chip keeps its
        // place at the start.
        _StartEndBar(children: [
          if (delivered || chipRepeatsStatus) const SizedBox.shrink() else WsEstimatedChip(overdue: overdue),
          Row(mainAxisSize: MainAxisSize.min, children: [
            if (onShare != null) WsIconButton(icon: Icons.ios_share_rounded, semanticLabel: 'Share tracking link', kind: WsIconButtonKind.tertiary, size: WsButtonSize.small, onPressed: onShare),
            if (onShare != null && onMessageSupport != null) const SizedBox(width: WsSpace.s100),
            if (onMessageSupport != null) WsButton(label: 'Message support', onPressed: onMessageSupport, kind: WsButtonKind.secondary, size: WsButtonSize.small, leadingIcon: Icons.chat_bubble_rounded),
          ]),
        ]),
      ]),
    );
  }
}

/// Two children on one line, the first at the start and the second at the end, vertically
/// centered. When they don't fit side by side, the second drops to its own line below, still
/// end-aligned, `scale-200` under the first (a Wrap would left-align it on the new line). Start and
/// end follow the ambient [Directionality].
class _StartEndBar extends MultiChildRenderObjectWidget {
  const _StartEndBar({required super.children}) : assert(children.length == 2);

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderStartEndBar(Directionality.of(context));

  @override
  void updateRenderObject(BuildContext context, _RenderStartEndBar renderObject) => renderObject.textDirection = Directionality.of(context);
}

class _StartEndBarData extends ContainerBoxParentData<RenderBox> {}

class _RenderStartEndBar extends RenderBox
    with ContainerRenderObjectMixin<RenderBox, _StartEndBarData>, RenderBoxContainerDefaultsMixin<RenderBox, _StartEndBarData> {
  _RenderStartEndBar(this._textDirection);

  static const _gap = WsSpace.s200;

  TextDirection _textDirection;
  set textDirection(TextDirection value) {
    if (value == _textDirection) return;
    _textDirection = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _StartEndBarData) child.parentData = _StartEndBarData();
  }

  // Lays both children out with [layoutChild] and returns the bar's size; with [place], also sets
  // their offsets. Shared by [performLayout] and [computeDryLayout] so the two never disagree.
  Size _layout(BoxConstraints constraints, ChildLayouter layoutChild, {bool place = false}) {
    final start = firstChild!, end = lastChild!;
    final loose = constraints.loosen();
    final s = layoutChild(start, loose), e = layoutChild(end, loose);
    final inline = s.width + _gap + e.width;
    final w = constraints.hasBoundedWidth ? constraints.maxWidth : inline;
    final rtl = _textDirection == TextDirection.rtl;
    final startX = rtl ? w - s.width : 0.0;
    // An end child wider than the bar stays pinned to the end edge instead of sliding past start.
    final endX = rtl ? 0.0 : math.max(0.0, w - e.width);
    final fits = inline <= w;
    final h = fits ? math.max(s.height, e.height) : s.height + _gap + e.height;
    if (place) {
      final a = start.parentData! as _StartEndBarData, b = end.parentData! as _StartEndBarData;
      a.offset = Offset(startX, fits ? (h - s.height) / 2 : 0);
      b.offset = Offset(endX, fits ? (h - e.height) / 2 : s.height + _gap);
    }
    return constraints.constrain(Size(w, h));
  }

  @override
  void performLayout() => size = _layout(constraints, ChildLayoutHelper.layoutChild, place: true);

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) => _layout(constraints, ChildLayoutHelper.dryLayoutChild);

  @override
  double computeMinIntrinsicWidth(double height) => math.max(firstChild!.getMinIntrinsicWidth(height), lastChild!.getMinIntrinsicWidth(height));

  @override
  double computeMaxIntrinsicWidth(double height) => firstChild!.getMaxIntrinsicWidth(height) + _gap + lastChild!.getMaxIntrinsicWidth(height);

  @override
  double computeMinIntrinsicHeight(double width) => _layout(BoxConstraints(maxWidth: width), ChildLayoutHelper.dryLayoutChild).height;

  @override
  double computeMaxIntrinsicHeight(double width) => computeMinIntrinsicHeight(width);

  @override
  void paint(PaintingContext context, Offset offset) => defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) => defaultHitTestChildren(result, position: position);
}

/// State of a [WsCheckpoint].
enum WsCheckpointState {
  /// A scan that happened: solid dot.
  done,

  /// The latest scan: ringed dot, `label-medium` title.
  current,

  /// An expected scan: hollow dot, `content-secondary` title.
  next,

  /// The latest scan, now overdue: `negative` ring and "Waiting for carrier update".
  overdue,
}

/// One carrier scan (or expected scan) in a [WsCheckpointTimeline].
@immutable
class WsCheckpoint {
  /// Creates a checkpoint.
  const WsCheckpoint({required this.title, this.place, this.time, this.state = WsCheckpointState.done});

  /// The carrier's event: "Arrived at USPS sort facility".
  final String title;

  /// "Phoenix, AZ". Blank shows nothing.
  final String? place;

  /// "Wed 6:55 pm" or, for upcoming ones, "Expected Thu". Blank shows nothing.
  final String? time;

  /// Done, current, next or overdue.
  final WsCheckpointState state;
}

/// The carrier's scans, newest first: done scans in `content-primary`, the current one ringed, the
/// expected ones hollow in `content-secondary`, and an overdue one in `negative` with "Waiting for
/// carrier update".
class WsCheckpointTimeline extends StatelessWidget {
  /// Creates a timeline.
  const WsCheckpointTimeline({super.key, required this.checkpoints});

  /// The scans, newest first.
  final List<WsCheckpoint> checkpoints;

  static bool _strong(WsCheckpointState s) => s == WsCheckpointState.current || s == WsCheckpointState.overdue;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      for (var i = 0; i < checkpoints.length; i++)
        Semantics(
          container: true,
          label: wsJoinLabel([
            checkpoints[i].title,
            checkpoints[i].place,
            checkpoints[i].time,
            switch (checkpoints[i].state) {
              WsCheckpointState.current => 'latest',
              WsCheckpointState.next => 'expected',
              WsCheckpointState.overdue => 'waiting for carrier update',
              WsCheckpointState.done => null,
            },
          ]),
          excludeSemantics: true,
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SizedBox(
                width: 24,
                child: Column(children: [
                  // Centers each dot on its title's first line: 16px rings on label-medium (20px
                  // line), 10px dots on paragraph-medium (22px line).
                  SizedBox(height: _strong(checkpoints[i].state) ? 2 : 6),
                  _dot(c, checkpoints[i].state),
                  if (i < checkpoints.length - 1)
                    Expanded(
                      child: Container(
                        width: 2,
                        margin: const EdgeInsets.symmetric(vertical: WsSpace.s0),
                        color: checkpoints[i + 1].state == WsCheckpointState.next || checkpoints[i].state == WsCheckpointState.next ? c.borderOpaque : c.contentPrimary,
                      ),
                    ),
                ]),
              ),
              const SizedBox(width: WsSpace.s300),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: WsSpace.s400),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(
                      checkpoints[i].title,
                      style: (_strong(checkpoints[i].state) ? WsType.labelMedium : WsType.paragraphMedium).copyWith(
                        color: switch (checkpoints[i].state) {
                          WsCheckpointState.next => c.contentSecondary,
                          WsCheckpointState.overdue => c.negative,
                          _ => c.contentPrimary,
                        },
                      ),
                    ),
                    if (checkpoints[i].state == WsCheckpointState.overdue)
                      Text('Waiting for carrier update', style: WsType.paragraphXsmall.copyWith(color: c.negative)),
                    if (wsNonBlank(checkpoints[i].place) != null || wsNonBlank(checkpoints[i].time) != null)
                      Text(wsJoinLabel([checkpoints[i].place, checkpoints[i].time], separator: ' · '), style: WsType.paragraphXsmall.copyWith(color: c.contentSecondary)),
                  ]),
                ),
              ),
            ]),
          ),
        ),
    ]);
  }

  Widget _dot(WsColors c, WsCheckpointState s) => switch (s) {
        WsCheckpointState.done => Container(width: 10, height: 10, decoration: BoxDecoration(color: c.contentPrimary, shape: BoxShape.circle)),
        WsCheckpointState.current => Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(color: c.backgroundPrimary, shape: BoxShape.circle, border: Border.all(color: c.contentPrimary, width: 4)),
          ),
        WsCheckpointState.overdue => Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(color: c.backgroundPrimary, shape: BoxShape.circle, border: Border.all(color: c.negative, width: 4)),
          ),
        WsCheckpointState.next => Container(width: 10, height: 10, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: c.borderInput, width: 2))),
      };
}
