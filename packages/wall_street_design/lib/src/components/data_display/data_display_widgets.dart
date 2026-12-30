import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../../foundation/interaction.dart';
import '../../foundation/theme.dart';
import '../../foundation/tokens.g.dart';
import '../../motion/motion_specs.dart';
import '../action/action_extras.dart';
import '../action/buttons.dart';
import 'display_helpers.dart';

// Layout sizes no token covers, named once so the widgets below share them.
// Standard 24px icon in a non-dense row (accordion header); the body indents past it.
const double _kRowIcon = 24;
// Badge dot: a 12px disc inside the 2px separating ring.
const double _kBadgeDot = 12;
// Count badge: a 16px pill plus the 2px ring on each side, one `label-small` line tall.
const double _kBadgeCount = 20;
// Icon inside a status badge, sized to the `label-small` cap height.
const double _kBadgeIcon = 14;
// Empty state: the round medallion and the icon inside it.
const double _kEmptyMedallion = 72;
const double _kEmptyIcon = 32;
// Empty state line lengths: the heading may run a little wider than the message under it.
const double _kEmptyTitleWidth = 360;
const double _kEmptyMessageWidth = 320;
// How much of its foreground a tag's secondary count keeps.
const double _kSecondaryAlpha = 0.72;
// List row leading slot: as wide as the row's avatar (medium 40px, small 32px when dense), so icon,
// avatar and thumbnail rows all start their titles on the same line.
const double _kRowLeading = 40;
const double _kRowLeadingDense = 32;
// Leading icon size inside a dense list row.
const double _kRowIconDense = 20;

/// Trailing disclosure chevron in a [WsListItem] row.
const double _kRowChevron = 20;

/// One collapsible section of a [WsAccordion].
@immutable
class WsAccordionItem {
  /// Creates a section; [title] is also its accessible name.
  const WsAccordionItem({required this.title, required this.body, this.subtitle, this.icon, this.enabled = true});

  /// Section name: "Shipping".
  final String title;

  /// One line under the title, visible while collapsed: "Free over $50".
  final String? subtitle;

  /// Optional 24px leading icon; the body indents to line up with the title.
  final IconData? icon;

  /// The detail revealed when open, set in `paragraph-medium` `content-secondary` by default.
  final Widget body;

  /// False dims the section and keeps it closed.
  final bool enabled;
}

/// Stacked sections that expand to reveal detail, such as Shipping, Returns and Materials on a
/// product page. Allows one open section at a time unless [multiple] is true. Each header is a
/// disclosure button: Enter or Space toggles it and assistive tech hears expanded or collapsed.
class WsAccordion extends StatefulWidget {
  /// Creates an accordion.
  const WsAccordion({super.key, required this.items, this.multiple = false, this.initiallyExpanded = const {}});

  /// The sections, top to bottom.
  final List<WsAccordionItem> items;

  /// Lets several sections stay open together.
  final bool multiple;

  /// Indexes open on first build; indexes out of range or of disabled sections are ignored.
  /// Without [multiple], only the first valid one opens.
  final Set<int> initiallyExpanded;

  @override
  State<WsAccordion> createState() => _WsAccordionState();
}

class _WsAccordionState extends State<WsAccordion> {
  late final Set<int> _open = () {
    final valid = widget.initiallyExpanded.where((i) => i >= 0 && i < widget.items.length && widget.items[i].enabled);
    return widget.multiple ? valid.toSet() : valid.take(1).toSet();
  }();

  @override
  void didUpdateWidget(WsAccordion old) {
    super.didUpdateWidget(old);
    // A section that went away or was disabled forgets it was open, so re-enabling it later does
    // not spring it back open.
    _open.removeWhere((i) => i >= widget.items.length || !widget.items[i].enabled);
    // Turning [WsAccordion.multiple] off keeps only the first open section.
    if (!widget.multiple && _open.length > 1) _open.retainAll({_open.first});
  }

  void _toggle(int i) => setState(() {
        if (!_open.remove(i)) {
          if (!widget.multiple) _open.clear();
          _open.add(i);
        }
      });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < widget.items.length; i++) ...[
          if (i > 0) const WsDivider(),
          _section(context, i),
        ],
      ],
    );
  }

  Widget _section(BuildContext context, int i) {
    final c = context.ws;
    final item = widget.items[i];
    // A disabled section stays closed, even when listed in initiallyExpanded.
    final open = item.enabled && _open.contains(i);
    final subtitle = wsNonBlank(item.subtitle);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WsPressable(
          onPressed: item.enabled ? () => _toggle(i) : null,
          semanticLabel: wsJoinLabel([item.title, item.subtitle]),
          expanded: open,
          excludeSemantics: true,
          borderRadius: BorderRadius.circular(WsRadius.r200),
          builder: (context, s) => AnimatedOpacity(
            opacity: item.enabled ? 1 : WsOpacity.disabled,
            duration: context.wsDuration(WsDuration.fast),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: WsSpace.s300),
              child: Row(children: [
                if (item.icon != null) ...[Icon(item.icon, size: _kRowIcon, color: c.contentPrimary), const SizedBox(width: WsSpace.s300)],
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: WsType.labelLarge.copyWith(color: c.contentPrimary)),
                    if (subtitle != null)
                      Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.paragraphSmall.copyWith(color: c.contentSecondary)),
                  ]),
                ),
                const SizedBox(width: WsSpace.s200),
                // The chevron sits in a round hover target, like a tertiary icon button, so the row
                // keeps its flush text edge and still reacts to the pointer.
                AnimatedContainer(
                  duration: context.wsDuration(WsDuration.fast),
                  curve: WsEasing.standard,
                  width: WsSpace.s800,
                  height: WsSpace.s800,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: s.active ? c.backgroundTertiary : Colors.transparent),
                  child: AnimatedRotation(
                    turns: open ? 0.5 : 0,
                    duration: WsMotion.expand.resolve(context).duration,
                    curve: WsMotion.expand.curve,
                    child: Icon(Icons.expand_more_rounded, size: _kRowIcon, color: s.active ? c.contentPrimary : c.contentSecondary),
                  ),
                ),
              ]),
            ),
          ),
        ),
        _Collapsible(
          open: open,
          child: Padding(
            // Indents past the 24px icon and its gap so the body lines up with the title, and stops
            // short of the chevron column.
            padding: EdgeInsetsDirectional.only(bottom: WsSpace.s400, start: item.icon != null ? _kRowIcon + WsSpace.s300 : 0, end: WsSpace.s800 + WsSpace.s200),
            child: DefaultTextStyle.merge(style: WsType.paragraphMedium.copyWith(color: c.contentSecondary), child: item.body),
          ),
        ),
      ],
    );
  }
}

// Expands and collapses [child] with [WsMotion.expand]. The content stays on screen while it
// closes and leaves the tree once closed.
class _Collapsible extends StatefulWidget {
  const _Collapsible({required this.open, required this.child});

  final bool open;
  final Widget child;

  @override
  State<_Collapsible> createState() => _CollapsibleState();
}

class _CollapsibleState extends State<_Collapsible> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(vsync: this, value: widget.open ? 1 : 0);

  @override
  void didUpdateWidget(_Collapsible old) {
    super.didUpdateWidget(old);
    if (widget.open != old.open) _ctrl.wsAnimateTo(widget.open ? 1 : 0, WsMotion.expand.resolve(context));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, child) => _ctrl.isDismissed
          ? const SizedBox(width: double.infinity)
          : ClipRect(child: Align(alignment: AlignmentDirectional.topStart, heightFactor: _ctrl.value, child: child)),
      child: widget.child,
    );
  }
}

/// Availability dot on a [WsAvatar].
enum WsAvatarStatus {
  /// No dot.
  none,

  /// `positive` dot: available now.
  online,

  /// `warning` dot: away for a moment.
  away,

  /// `content-tertiary` dot: not available.
  offline,
}

extension on WsAvatarStatus {
  /// Spoken form of the status, or null when there is no dot to announce.
  String? get label => switch (this) {
        WsAvatarStatus.none => null,
        WsAvatarStatus.online => 'Online',
        WsAvatarStatus.away => 'Away',
        WsAvatarStatus.offline => 'Offline',
      };
}

/// Size of a [WsAvatar].
enum WsAvatarSize {
  /// 24px, inline with text.
  xsmall,

  /// 32px, dense rows and stacks.
  small,

  /// 40px, list rows and chat.
  medium,

  /// 56px, profile headers.
  large,

  /// 72px, the account screen.
  xlarge,
}

/// A person's picture, initials or an icon in a circle, with an optional status dot. Used for
/// support agents and the account screen.
class WsAvatar extends StatelessWidget {
  /// Creates an avatar; it shows [image], else the initials of [name], else [icon].
  const WsAvatar({super.key, this.name, this.image, this.icon, this.size = WsAvatarSize.medium, this.status = WsAvatarStatus.none});

  /// Full name; supplies initials and the spoken label.
  final String? name;

  /// Photo. Falls back to initials, then [icon].
  final ImageProvider? image;

  /// Fallback icon, e.g. the assistant's route icon. Defaults to a person.
  final IconData? icon;

  /// Diameter.
  final WsAvatarSize size;

  /// Availability dot, also read out after the name.
  final WsAvatarStatus status;

  /// Diameter in logical pixels for [s].
  static double dimension(WsAvatarSize s) => switch (s) {
        WsAvatarSize.xsmall => 24,
        WsAvatarSize.small => 32,
        WsAvatarSize.medium => 40,
        WsAvatarSize.large => 56,
        WsAvatarSize.xlarge => 72,
      };

  String get _initials {
    final parts = (name ?? '').trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '';
    // Whole grapheme clusters, so an emoji or accented letter is never split in half.
    return (parts.first.characters.first + (parts.length > 1 ? parts.last.characters.first : '')).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final d = dimension(size);
    final initials = _initials;
    // Initials, fallback icon and status dot scale per size on the 4px grid.
    final (text, iconSize, dot) = switch (size) {
      WsAvatarSize.xsmall => (WsType.labelSmall, 16.0, 8.0),
      WsAvatarSize.small => (WsType.labelSmall, 20.0, 10.0),
      WsAvatarSize.medium => (WsType.labelLarge, 24.0, 12.0),
      WsAvatarSize.large => (WsType.headingMedium, 32.0, 14.0),
      WsAvatarSize.xlarge => (WsType.headingLarge, 40.0, 16.0),
    };
    final label = wsJoinLabel([name, status.label]);
    // Initials scale down rather than spill out of the circle at large text sizes.
    final Widget fallback = initials.isNotEmpty
        ? FittedBox(fit: BoxFit.scaleDown, child: Text(initials, maxLines: 1, style: text.copyWith(color: c.contentPrimary)))
        : Icon(icon ?? Icons.person_rounded, size: iconSize, color: c.contentSecondary);
    final avatar = SizedBox.square(
      dimension: d,
      child: Stack(clipBehavior: Clip.none, children: [
        Container(
          width: d,
          height: d,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: c.backgroundTertiary, shape: BoxShape.circle),
          // The photo shows once its first frame arrives; until then, and if it fails to load, the
          // initials or icon stand in instead of an empty disc.
          child: image == null
              ? fallback
              : ClipOval(
                  child: Image(
                    image: image!,
                    width: d,
                    height: d,
                    fit: BoxFit.cover,
                    excludeFromSemantics: true,
                    frameBuilder: (context, child, frame, sync) => frame == null && !sync ? Center(child: fallback) : child,
                    errorBuilder: (context, error, stack) => Center(child: fallback),
                  ),
                ),
        ),
        if (status != WsAvatarStatus.none)
          PositionedDirectional(
            end: 0,
            bottom: 0,
            child: Container(
              width: dot,
              height: dot,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: switch (status) {
                  WsAvatarStatus.online => c.positive,
                  WsAvatarStatus.away => c.warning,
                  _ => c.contentTertiary,
                },
                border: Border.all(color: c.backgroundPrimary, width: WsSpace.s0),
              ),
            ),
          ),
      ]),
    );
    // A nameless avatar without a status is decorative.
    if (label.isEmpty) return ExcludeSemantics(child: avatar);
    return Semantics(container: true, label: label, image: true, excludeSemantics: true, child: avatar);
  }
}

/// Overlapping avatars with a "+N" counter, e.g. the support team online now. The first avatar
/// sits on top and each one is ringed in `background-primary`, so the overlap reads clearly.
class WsAvatarStack extends StatelessWidget {
  /// Creates a stack of initials avatars for [names].
  const WsAvatarStack({super.key, required this.names, this.max = 4, this.size = WsAvatarSize.small});

  /// Full names, most relevant first.
  final List<String> names;

  /// Avatars shown before the counter; a negative value counts as zero.
  final int max;

  /// Diameter of each avatar.
  final WsAvatarSize size;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    const ring = WsSpace.s0;
    final d = WsAvatar.dimension(size);
    final slot = d + ring * 2;
    // Each avatar (ring included) hides only a sliver of the next one, so its initials stay whole.
    final step = d - WsSpace.s100;
    final shown = names.take(max < 0 ? 0 : max).toList();
    final extra = names.length - shown.length;
    final count = shown.length + (extra > 0 ? 1 : 0);
    // A blank name shows the fallback icon and is spoken as one of the others, never as an empty
    // gap in the list.
    final named = shown.map(wsNonBlank).whereType<String>().toList();
    final unnamed = names.length - named.length;
    final others = unnamed == 1 ? '1 other' : '$unnamed others';
    final spoken = unnamed > 0
        ? (named.isEmpty ? others : '${named.join(', ')} and $others')
        : (named.length < 2 ? named.join() : '${named.sublist(0, named.length - 1).join(', ')} and ${named.last}');
    Widget slotAt(int i) => PositionedDirectional(
          start: i * step,
          top: 0,
          child: Container(
            padding: const EdgeInsets.all(ring),
            decoration: BoxDecoration(shape: BoxShape.circle, color: c.backgroundPrimary),
            child: i < shown.length
                ? WsAvatar(name: shown[i], size: size)
                : Container(
                    width: d,
                    height: d,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: c.borderOpaque, shape: BoxShape.circle),
                    child: FittedBox(fit: BoxFit.scaleDown, child: Text('+$extra', maxLines: 1, style: WsType.labelSmall.copyWith(color: c.contentPrimary))),
                  ),
          ),
        );
    final stack = SizedBox(
      width: count == 0 ? 0 : slot + (count - 1) * step,
      height: slot,
      // Painted last to first so the first avatar overlaps the rest.
      child: Stack(children: [for (var i = count - 1; i >= 0; i--) slotAt(i)]),
    );
    // With no names there is nothing to announce; skip the empty semantics node.
    if (spoken.isEmpty) return ExcludeSemantics(child: stack);
    return Semantics(container: true, label: spoken, excludeSemantics: true, child: stack);
  }
}

/// A small status or count marker: a [dot], a number, or a short label in a tone. Count and dot
/// badges are ringed in `background-primary`, so they stay distinct when anchored on an icon.
class WsBadge extends StatelessWidget {
  /// Creates a badge: a [dot], a [count], or a [label] (checked in that order).
  const WsBadge({super.key, this.label, this.count, this.tone = WsTone.accent, this.icon, this.dot = false, this.max = 99});

  /// Short label: "New", "Low stock", "Delivered". For a [count] or [dot], the spoken label.
  final String? label;

  /// Number; shows "99+" above [max]. A negative count shows as 0.
  final int? count;

  /// Color role. Label badges use the subtle fill, counts and dots the solid one.
  final WsTone tone;

  /// Optional 14px icon before a label, so state never relies on color alone.
  final IconData? icon;

  /// An 8px dot in a 2px `background-primary` ring, with no text, e.g. a live update.
  final bool dot;

  /// Largest count shown in full; a negative value counts as zero.
  final int max;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final t = wsToneColors(context, tone);
    // A blank label reads and renders as no label.
    final label = wsNonBlank(this.label);
    if (dot) {
      return Semantics(
        container: true,
        label: label ?? 'New',
        excludeSemantics: true,
        child: Container(
          width: _kBadgeDot,
          height: _kBadgeDot,
          decoration: BoxDecoration(color: t.solid, shape: BoxShape.circle, border: Border.all(color: c.backgroundPrimary, width: WsSpace.s0)),
        ),
      );
    }
    if (count != null) {
      final n = count! < 0 ? 0 : count!;
      final cap = max < 0 ? 0 : max;
      final text = n > cap ? '$cap+' : '$n';
      return Semantics(
        container: true,
        label: label ?? text,
        excludeSemantics: true,
        // A 16px pill inside the 2px ring holds exactly one `label-small` line, so the digits
        // center without overriding the type.
        child: Container(
          constraints: const BoxConstraints(minWidth: _kBadgeCount),
          height: _kBadgeCount,
          padding: const EdgeInsets.symmetric(horizontal: WsSpace.s100),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: t.solid, borderRadius: BorderRadius.circular(WsRadius.pill), border: Border.all(color: c.backgroundPrimary, width: WsSpace.s0)),
          child: Text(text, maxLines: 1, style: WsType.labelSmall.copyWith(color: t.onSolid, fontFeatures: const [FontFeature.tabularFigures()])),
        ),
      );
    }
    // Nothing to show: no empty tinted pill.
    if (label == null && icon == null) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: WsSpace.s200, vertical: WsSpace.s0),
      decoration: BoxDecoration(color: t.background, borderRadius: BorderRadius.circular(WsRadius.r100)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) Icon(icon, size: _kBadgeIcon, color: t.foreground),
        if (icon != null && label != null) const SizedBox(width: WsSpace.s100),
        if (label != null) Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.labelSmall.copyWith(color: t.foreground))),
      ]),
    );
  }
}

/// Places a [badge] on the top end corner of [child] (top-right, or top-left in right-to-left
/// layouts), e.g. a count on the bag icon.
class WsBadgeAnchor extends StatelessWidget {
  /// Anchors [badge] to [child].
  const WsBadgeAnchor({super.key, required this.child, required this.badge});

  /// The icon or avatar carrying the badge, usually 24px.
  final Widget child;

  /// Usually a count or dot [WsBadge].
  final Widget badge;

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    // The badge starts a fixed inset before the child's end edge and grows outward, so a wide
    // "99+" never covers more of the icon than a single digit does.
    return Stack(clipBehavior: Clip.none, children: [
      child,
      PositionedDirectional(
        top: -WsSpace.s100,
        bottom: 0,
        start: 0,
        end: WsSpace.s200,
        child: OverflowBox(
          alignment: AlignmentDirectional.topEnd,
          maxWidth: double.infinity,
          maxHeight: double.infinity,
          child: FractionalTranslation(translation: Offset(rtl ? -1 : 1, 0), child: badge),
        ),
      ),
    ]);
  }
}

/// A `border-opaque` hairline, horizontal or vertical, optionally inset or labeled ("or").
class WsDivider extends StatelessWidget {
  /// Creates a 1px divider.
  const WsDivider({super.key, this.axis = Axis.horizontal, this.inset = 0, this.label});

  /// Horizontal (a row) or vertical (fills the height of its parent).
  final Axis axis;

  /// Start indent of a horizontal divider, e.g. to line up with list text after an icon.
  final double inset;

  /// Centered label such as "or", for horizontal dividers.
  final String? label;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    if (axis == Axis.vertical) return Container(width: 1, color: c.borderOpaque);
    final label = wsNonBlank(this.label);
    return Padding(
      padding: EdgeInsetsDirectional.only(start: inset),
      child: label == null
          ? Container(height: 1, color: c.borderOpaque)
          // A long label wraps, centered, and leaves a short line on each side instead of
          // overflowing the row.
          : LayoutBuilder(
              builder: (context, constraints) => Row(children: [
                Expanded(child: Container(height: 1, color: c.borderOpaque)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: WsSpace.s300),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: constraints.hasBoundedWidth ? (constraints.maxWidth - 2 * (WsSpace.s300 + WsSpace.s400)).clamp(0.0, double.infinity) : double.infinity),
                    child: Text(label, textAlign: TextAlign.center, style: WsType.paragraphSmall.copyWith(color: c.contentSecondary)),
                  ),
                ),
                Expanded(child: Container(height: 1, color: c.borderOpaque)),
              ]),
            ),
    );
  }
}

/// A reorderable list of cards with drag handles. Keyboard users move the focused row with
/// Alt+Up and Alt+Down; screen readers get "Move up" and "Move down" actions and hear the new
/// position.
class WsDraggableList<T> extends StatelessWidget {
  /// Creates a reorderable list.
  const WsDraggableList({super.key, required this.items, required this.itemBuilder, required this.onReorder, required this.labelOf});

  /// The items, in their current order. Each needs a stable identity (it keys its row).
  final List<T> items;

  /// Builds the content of a row, usually a [WsListItem] without `onPressed`; the card, handle and
  /// keyboard support are added around it.
  final Widget Function(BuildContext context, T item) itemBuilder;

  /// Called with old and new index (already adjusted for removal).
  final void Function(int from, int to) onReorder;

  /// Spoken name of an item for announcements.
  final String Function(T item) labelOf;

  void _move(BuildContext context, int from, int to) {
    if (to < 0 || to >= items.length) return;
    // Read the name first: the caller may reorder [items] in place.
    final name = labelOf(items[from]);
    final count = items.length;
    onReorder(from, to);
    // The reorder can rebuild the list away; only announce from a row still on screen.
    if (!context.mounted) return;
    SemanticsService.sendAnnouncement(View.of(context), '$name moved to position ${to + 1} of $count', Directionality.of(context));
  }

  @override
  Widget build(BuildContext context) {
    return ReorderableListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false,
      itemCount: items.length,
      onReorderItem: onReorder,
      proxyDecorator: (child, index, animation) => Material(type: MaterialType.transparency, child: _Lifted(child: child)),
      itemBuilder: (context, i) => _DraggableRow(
        key: ValueKey(items[i]),
        index: i,
        onMoveUp: i > 0 ? () => _move(context, i, i - 1) : null,
        onMoveDown: i < items.length - 1 ? () => _move(context, i, i + 1) : null,
        child: itemBuilder(context, items[i]),
      ),
    );
  }
}

// Marks the copy of a row that follows the pointer while dragging, so the row casts its shadow
// from the card itself rather than from the spacing around it.
class _Lifted extends InheritedWidget {
  const _Lifted({required super.child});

  @override
  bool updateShouldNotify(_Lifted old) => false;
}

class _MoveIntent extends Intent {
  const _MoveIntent({required this.down});

  final bool down;
}

// The card around one row: focusable for the Alt+arrow moves, with the standard focus ring, one
// merged semantics node carrying the move actions, and a handle that is a pointer target only.
class _DraggableRow extends StatefulWidget {
  const _DraggableRow({super.key, required this.index, required this.child, this.onMoveUp, this.onMoveDown});

  final int index;
  final Widget child;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;

  @override
  State<_DraggableRow> createState() => _DraggableRowState();
}

class _DraggableRowState extends State<_DraggableRow> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final lifted = context.dependOnInheritedWidgetOfExactType<_Lifted>() != null;
    final radius = BorderRadius.circular(WsRadius.r300);
    return Padding(
      padding: const EdgeInsets.only(bottom: WsSpace.s200),
      child: MergeSemantics(
        child: Semantics(
          customSemanticsActions: {
            if (widget.onMoveUp != null) const CustomSemanticsAction(label: 'Move up'): widget.onMoveUp!,
            if (widget.onMoveDown != null) const CustomSemanticsAction(label: 'Move down'): widget.onMoveDown!,
          },
          child: FocusableActionDetector(
            shortcuts: const {
              SingleActivator(LogicalKeyboardKey.arrowUp, alt: true): _MoveIntent(down: false),
              SingleActivator(LogicalKeyboardKey.arrowDown, alt: true): _MoveIntent(down: true),
            },
            actions: {
              _MoveIntent: CallbackAction<_MoveIntent>(onInvoke: (i) => (i.down ? widget.onMoveDown : widget.onMoveUp)?.call()),
            },
            onShowFocusHighlight: (v) {
              if (mounted) setState(() => _focused = v);
            },
            child: Stack(clipBehavior: Clip.none, children: [
              AnimatedContainer(
                duration: context.wsDuration(WsDuration.fast),
                curve: WsEasing.standard,
                decoration: BoxDecoration(
                  color: c.backgroundPrimary,
                  borderRadius: radius,
                  border: Border.all(color: c.borderOpaque),
                  boxShadow: lifted ? context.wsShadows.s500 : null,
                ),
                child: Row(children: [
                  Expanded(child: widget.child),
                  ReorderableDragStartListener(
                    index: widget.index,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.grab,
                      child: SizedBox.square(dimension: wsMinTapTarget, child: Icon(Icons.drag_indicator_rounded, size: 20, color: c.contentSecondary)),
                    ),
                  ),
                ]),
              ),
              if (_focused) wsFocusRing(context, radius),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Row density of a [WsListItem].
enum WsListDensity {
  /// 12px vertical padding: the default.
  comfortable,

  /// 8px vertical padding and a 20px icon, for long lists.
  dense,
}

/// The standard list row: leading visual, title, subtitle, meta and a trailing value, control or
/// chevron. Used for orders, addresses, settings and notifications. A selected row shows a
/// trailing check, never a tinted background.
class WsListItem extends StatelessWidget {
  /// Creates a list row; it is one tappable control when [onPressed] is set.
  const WsListItem({
    super.key,
    required this.title,
    this.subtitle,
    this.meta,
    this.leading,
    this.leadingIcon,
    this.trailing,
    this.trailingText,
    this.chevron = false,
    this.onPressed,
    this.selected = false,
    this.enabled = true,
    this.density = WsListDensity.comfortable,
  });

  /// First line: "Order #WS-10482".
  final String title;

  /// Second line, up to two lines: "Running shoes, Hoodie".
  final String? subtitle;

  /// Third line, e.g. a timestamp: "Updated 4 min ago".
  final String? meta;

  /// Any leading widget: avatar, thumbnail.
  final Widget? leading;

  /// Leading icon (24px, 20px when dense) when no [leading] is given.
  final IconData? leadingIcon;

  /// Trailing control: switch, button, badge. Replaces the selected check.
  final Widget? trailing;

  /// Trailing value text, e.g. "$84.99", in tabular figures.
  final String? trailingText;

  /// Shows a chevron for rows that open a detail page.
  final bool chevron;

  /// Makes the whole row one button. Null keeps it static.
  final VoidCallback? onPressed;

  /// Shows a trailing check and announces the row as selected.
  final bool selected;

  /// False dims the row and ignores taps.
  final bool enabled;

  /// Comfortable or dense.
  final WsListDensity density;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final dense = density == WsListDensity.dense;
    final gap = dense ? WsSpace.s300 : WsSpace.s400;
    // Blank optional lines take no space, so the row does not grow an empty line.
    final subtitle = wsNonBlank(this.subtitle);
    final meta = wsNonBlank(this.meta);
    final text = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.labelMedium.copyWith(color: c.contentPrimary)),
      if (subtitle != null) Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: WsType.paragraphSmall.copyWith(color: c.contentSecondary)),
      if (meta != null) Text(meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.paragraphXsmall.copyWith(color: c.contentSecondary)),
    ]);
    Widget row(WsInteraction s, {bool excludeText = false}) => AnimatedContainer(
          duration: context.wsDuration(WsDuration.fast),
          curve: WsEasing.standard,
          padding: EdgeInsetsDirectional.symmetric(horizontal: WsSpace.s400, vertical: dense ? WsSpace.s200 : WsSpace.s300),
          decoration: BoxDecoration(color: s.active ? c.backgroundTertiary : Colors.transparent, borderRadius: BorderRadius.circular(WsRadius.r200)),
          child: Opacity(
            opacity: enabled ? 1 : WsOpacity.disabled,
            child: Row(children: [
              // A fixed-width leading slot keeps every row's title on one start line.
              if (leading != null || leadingIcon != null) ...[
                ConstrainedBox(
                  constraints: BoxConstraints(minWidth: dense ? _kRowLeadingDense : _kRowLeading),
                  child: Center(
                    widthFactor: 1,
                    child: leading ?? Icon(leadingIcon, size: dense ? _kRowIconDense : _kRowIcon, color: c.contentPrimary),
                  ),
                ),
                SizedBox(width: gap),
              ],
              Expanded(child: excludeText ? ExcludeSemantics(child: text) : text),
              if (trailingText != null) ...[
                const SizedBox(width: WsSpace.s300),
                Text(trailingText!, style: WsType.labelMedium.copyWith(color: c.contentPrimary, fontFeatures: const [FontFeature.tabularFigures()])),
              ],
              if (trailing != null) ...[const SizedBox(width: WsSpace.s300), trailing!]
              else if (selected) ...[const SizedBox(width: WsSpace.s300), Icon(Icons.check_rounded, size: _kRowIcon, color: c.contentPrimary)],
              if (chevron) ...[const SizedBox(width: WsSpace.s200), Icon(Icons.chevron_right_rounded, size: _kRowChevron, color: c.contentTertiary)],
            ]),
          ),
        );
    if (onPressed == null) {
      // A static row (with an optional trailing switch) is read as one node.
      return MergeSemantics(child: Semantics(selected: selected ? true : null, child: row(const WsInteraction(enabled: false))));
    }
    return WsPressable(
      onPressed: enabled ? onPressed : null,
      selected: selected,
      semanticLabel: wsJoinLabel([title, subtitle, meta, trailingText]),
      // With a trailing control, the control stays its own node and the text is spoken once, from
      // the label.
      excludeSemantics: trailing == null,
      borderRadius: BorderRadius.circular(WsRadius.r200),
      builder: (context, s) => row(s, excludeText: trailing != null),
    );
  }
}

/// Placeholder shapes shown while content loads, with a slow shimmer that becomes a still block
/// under reduced motion. Match the shape of the content that will replace it.
class WsSkeleton extends StatefulWidget {
  /// Creates one placeholder block, announced as "Loading".
  const WsSkeleton({super.key, this.width, this.height = 16, this.circle = false, this.radius = WsRadius.r100});

  /// A block of [lines] text lines, the last one shorter, announced once.
  static Widget text({int lines = 3, double lineHeight = 12}) => _SkeletonGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < lines; i++) ...[
              if (i > 0) const SizedBox(height: WsSpace.s200),
              FractionallySizedBox(widthFactor: i == lines - 1 && lines > 1 ? 0.6 : 1, child: WsSkeleton(height: lineHeight)),
            ],
          ],
        ),
      );

  /// A product card placeholder: media block plus two lines, announced once.
  static Widget card({double width = 180}) => _SkeletonGroup(
        child: SizedBox(
          width: width,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            WsSkeleton(height: width, radius: WsRadius.r300),
            const SizedBox(height: WsSpace.s300),
            const FractionallySizedBox(widthFactor: 0.8, child: WsSkeleton(height: 12)),
            const SizedBox(height: WsSpace.s200),
            const FractionallySizedBox(widthFactor: 0.4, child: WsSkeleton(height: 12)),
          ]),
        ),
      );

  /// A [WsListItem] placeholder: a 40px circle and two lines, announced once.
  static Widget listItem() => const _SkeletonGroup(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: WsSpace.s400, vertical: WsSpace.s300),
          child: Row(children: [
            WsSkeleton(width: 40, circle: true),
            SizedBox(width: WsSpace.s400),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                FractionallySizedBox(widthFactor: 0.6, child: WsSkeleton(height: 12)),
                SizedBox(height: WsSpace.s200),
                FractionallySizedBox(widthFactor: 0.9, child: WsSkeleton(height: 10)),
              ]),
            ),
          ]),
        ),
      );

  /// Width; null fills the parent.
  final double? width;

  /// Height; a [circle] uses [width] (or this) as its diameter.
  final double height;

  /// Draws a circle, e.g. for an avatar.
  final bool circle;

  /// Corner radius of a rectangle.
  final double radius;

  @override
  State<WsSkeleton> createState() => _WsSkeletonState();
}

// Announces a composite placeholder once instead of once per block.
class _SkeletonGroup extends StatelessWidget {
  const _SkeletonGroup({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(container: true, label: 'Loading', excludeSemantics: true, child: child);
}

class _WsSkeletonState extends State<WsSkeleton> with SingleTickerProviderStateMixin {
  // One slow sweep; no motion token covers a looping shimmer.
  static const Duration _period = WsDuration.pulse;

  late final AnimationController _shimmer = AnimationController(vsync: this, duration: _period);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.wsReduceMotion) {
      _shimmer.stop();
    } else if (!_shimmer.isAnimating) {
      _shimmer.repeat();
    }
  }

  @override
  void dispose() {
    _shimmer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final still = context.wsReduceMotion;
    final side = widget.circle ? (widget.width ?? widget.height) : null;
    return Semantics(
      label: 'Loading',
      excludeSemantics: true,
      child: AnimatedBuilder(
        animation: _shimmer,
        builder: (context, _) => Container(
          width: side ?? widget.width,
          height: side ?? widget.height,
          decoration: BoxDecoration(
            shape: widget.circle ? BoxShape.circle : BoxShape.rectangle,
            borderRadius: widget.circle ? null : BorderRadius.circular(widget.radius),
            color: still ? c.backgroundTertiary : null,
            gradient: still
                ? null
                : LinearGradient(
                    // Sweeps in reading direction: right to left in RTL layouts.
                    begin: AlignmentDirectional(-1 + _shimmer.value * 3, 0),
                    end: AlignmentDirectional(_shimmer.value * 3, 0),
                    colors: [c.backgroundTertiary, c.borderOpaque, c.backgroundTertiary],
                  ),
          ),
        ),
      ),
    );
  }
}

/// Size of a [WsSectionHeading].
enum WsHeadingSize {
  /// `heading-small`: card and summary sections.
  small,

  /// `heading-medium`: rails and sheet sections.
  medium,

  /// `heading-large`: page sections.
  large,
}

/// Title for a section or rail with an optional subtitle and a trailing link such as "See all".
class WsSectionHeading extends StatelessWidget {
  /// Creates a section heading; the title is announced as a header.
  const WsSectionHeading({super.key, required this.title, this.subtitle, this.actionLabel, this.onAction, this.size = WsHeadingSize.medium});

  /// The section name, up to two lines: "Trending near you".
  final String title;

  /// Supporting line under the title, up to two lines.
  final String? subtitle;

  /// Trailing link: "See all". It is read with the title for context ("See all, Trending near you").
  final String? actionLabel;

  /// Called when the trailing link is used.
  final VoidCallback? onAction;

  /// Title size.
  final WsHeadingSize size;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final style = switch (size) { WsHeadingSize.small => WsType.headingSmall, WsHeadingSize.medium => WsType.headingMedium, WsHeadingSize.large => WsType.headingLarge };
    final subtitle = wsNonBlank(this.subtitle);
    final actionLabel = wsNonBlank(this.actionLabel);
    // The link sits on the title's baseline, so it lines up with the title, not the subtitle.
    return Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Semantics(header: true, child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: style.copyWith(color: c.contentPrimary))),
          if (subtitle != null) Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: WsType.paragraphSmall.copyWith(color: c.contentSecondary)),
        ]),
      ),
      if (actionLabel != null) ...[
        const SizedBox(width: WsSpace.s300),
        WsLink(label: actionLabel, onPressed: onAction, semanticLabel: '$actionLabel, $title'),
      ],
    ]);
  }
}

/// A compact 32px chip for filters and attributes, with `radius-200` corners like every chip.
/// Selectable when [onSelected] is set, removable when [onRemove] is set. Selected tags take the
/// `content-primary` fill with `background-primary` text, like every selected control, and every
/// control in a tag keeps a 44px hit area, or [tapTargetSize] when set.
class WsTag extends StatefulWidget {
  /// Creates a tag: read-only, a filter toggle ([onSelected]) or an applied filter ([onRemove]).
  const WsTag({super.key, required this.label, this.icon, this.count, this.selected = false, this.onSelected, this.onRemove, this.tone = WsTone.neutral, this.semanticLabel, this.tapTargetSize})
      : assert(tapTargetSize == null || tapTargetSize >= wsMinTapTarget, 'tapTargetSize must be at least 44');

  /// Short text: "Under $50", "Organic cotton".
  final String label;

  /// Optional 16px leading icon.
  final IconData? icon;

  /// Result count shown after the label.
  final int? count;

  /// Selected (applied) state.
  final bool selected;

  /// Makes the tag a filter toggle; called with the new state.
  final ValueChanged<bool>? onSelected;

  /// Adds a remove button, e.g. an applied filter. Without [onSelected] the whole tag removes.
  final VoidCallback? onRemove;

  /// Tone for read-only attribute tags.
  final WsTone tone;

  /// What screen readers say instead of [label] when the short text needs context: "Size M"
  /// for "M". The count and "Remove" are still added around it.
  final String? semanticLabel;

  /// Minimum hit area of each control in the tag, in both dimensions; the 32px chip keeps its
  /// size. Null keeps 44.
  final double? tapTargetSize;

  @override
  State<WsTag> createState() => _WsTagState();
}

class _WsTagState extends State<WsTag> {
  bool _hoverBody = false;
  bool _hoverRemove = false;

  // Height of the visible chip; the hit area around it is [wsMinTapTarget], or [WsTag.tapTargetSize].
  static const double _chip = 32;

  @override
  void didUpdateWidget(WsTag old) {
    super.didUpdateWidget(old);
    // A hover target that unmounts under the pointer never reports its exit; clear the shared
    // hover once the tag stops being a toggle with a remove button, so it cannot stick.
    if (widget.onSelected == null || widget.onRemove == null) _hoverBody = _hoverRemove = false;
  }

  void _setHover(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  Widget _label(Color fg) {
    final w = widget;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      if (w.icon != null) ...[Icon(w.icon, size: 16, color: fg), const SizedBox(width: WsSpace.s100)],
      Flexible(child: Text(w.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.labelSmall.copyWith(color: fg))),
      if (w.count != null) ...[
        const SizedBox(width: WsSpace.s100),
        Text('${w.count}', style: WsType.labelSmall.copyWith(color: fg.withValues(alpha: _kSecondaryAlpha), fontFeatures: const [FontFeature.tabularFigures()])),
      ],
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final radius = BorderRadius.circular(WsRadius.r200);
    final duration = context.wsDuration(WsDuration.fast);

    // Read-only attribute: a tone chip whose text is read as is.
    if (w.onSelected == null && w.onRemove == null) {
      final t = wsToneColors(context, w.tone);
      final tag = Container(
        height: _chip,
        padding: const EdgeInsets.symmetric(horizontal: WsSpace.s300),
        decoration: BoxDecoration(color: t.background, borderRadius: radius),
        child: _label(t.foreground),
      );
      if (w.semanticLabel == null) return tag;
      return Semantics(container: true, label: w.count == null ? w.semanticLabel : '${w.semanticLabel}, ${w.count}', excludeSemantics: true, child: tag);
    }

    // Selected and unselected tags share the primary and secondary button fills and hovers.
    final colors = wsButtonColors(context, w.selected ? WsButtonKind.primary : WsButtonKind.secondary);
    final name = w.semanticLabel ?? w.label;
    final spoken = w.count == null ? name : '$name, ${w.count} results';
    final minSize = wsTapTargetSize(w.tapTargetSize);
    final hit = minSize.width;
    final removeGlyph = SizedBox(width: wsMinTapTarget, height: _chip, child: Icon(Icons.close_rounded, size: 16, color: colors.fg));
    Widget chip(bool active, Widget child, {EdgeInsetsGeometry padding = const EdgeInsets.symmetric(horizontal: WsSpace.s300)}) => AnimatedContainer(
          duration: duration,
          curve: WsEasing.standard,
          height: _chip,
          padding: padding,
          decoration: BoxDecoration(color: active ? colors.hover : colors.fill, borderRadius: radius),
          child: child,
        );

    // Removable only: the whole tag is one "Remove" button.
    if (w.onSelected == null) {
      return WsPressable(
        onPressed: w.onRemove,
        semanticLabel: 'Remove $spoken',
        excludeSemantics: true,
        borderRadius: radius,
        minSize: minSize,
        builder: (context, s) => chip(s.active, Row(mainAxisSize: MainAxisSize.min, children: [Flexible(child: _label(colors.fg)), removeGlyph]), padding: const EdgeInsetsDirectional.only(start: WsSpace.s300)),
      );
    }

    void toggle() => w.onSelected!(!w.selected);
    if (w.onRemove == null) {
      return WsPressable(
        onPressed: toggle,
        selected: w.selected,
        semanticLabel: spoken,
        excludeSemantics: true,
        borderRadius: radius,
        minSize: minSize,
        builder: (context, s) => chip(s.active, _label(colors.fg)),
      );
    }

    // Toggle plus remove: two controls, each with a 44px (or [WsTag.tapTargetSize]) hit area, over
    // one shared chip. A remove target wider than its 44px glyph extends past the chip's end edge,
    // so the chip itself keeps its size.
    final overhang = hit - wsMinTapTarget;
    return SizedBox(
      height: hit,
      child: Stack(alignment: AlignmentDirectional.centerStart, children: [
        PositionedDirectional(
          start: 0,
          end: overhang,
          top: (hit - _chip) / 2,
          bottom: (hit - _chip) / 2,
          child: chip(_hoverBody || _hoverRemove, const SizedBox.shrink(), padding: EdgeInsets.zero),
        ),
        Row(mainAxisSize: MainAxisSize.min, children: [
          Flexible(
            child: WsPressable(
              onPressed: toggle,
              selected: w.selected,
              semanticLabel: spoken,
              excludeSemantics: true,
              borderRadius: radius,
              minSize: minSize,
              onHoverChanged: (v) => _setHover(() => _hoverBody = v),
              builder: (context, s) => SizedBox(
                height: _chip,
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(start: WsSpace.s300),
                  child: Center(widthFactor: 1, child: _label(colors.fg)),
                ),
              ),
            ),
          ),
          WsPressable(
            onPressed: w.onRemove,
            semanticLabel: 'Remove $name',
            excludeSemantics: true,
            borderRadius: radius,
            minSize: minSize,
            onHoverChanged: (v) => _setHover(() => _hoverRemove = v),
            builder: (context, s) => overhang == 0
                ? removeGlyph
                : SizedBox(width: hit, height: _chip, child: Align(alignment: AlignmentDirectional.centerStart, child: removeGlyph)),
          ),
        ]),
      ]),
    );
  }
}

/// Explains why a space is empty and what to do next: an empty bag, no orders yet, no search
/// results, or offline.
class WsEmptyState extends StatelessWidget {
  /// Creates an empty state; [title] is announced as a header.
  const WsEmptyState({super.key, required this.icon, required this.title, this.message, this.primaryLabel, this.onPrimary, this.secondaryLabel, this.onSecondary}) : _announce = false;

  /// An unavailable view with a localized action to retry the failed request.
  const WsEmptyState.retry({
    super.key,
    required this.title,
    this.message,
    required String retryLabel,
    required VoidCallback onRetry,
    this.icon = Icons.cloud_off_rounded,
    this.secondaryLabel,
    this.onSecondary,
  }) : primaryLabel = retryLabel,
       onPrimary = onRetry,
       _announce = true;

  final bool _announce;

  /// Illustrative 32px icon in a 72px `background-tertiary` disc.
  final IconData icon;

  /// What is empty: "Your bag is empty".
  final String title;

  /// Why, and the way forward.
  final String? message;

  /// The main way forward: "Start shopping".
  final String? primaryLabel;

  /// Called by the primary button.
  final VoidCallback? onPrimary;

  /// A lighter alternative, shown as a tertiary button: "Browse new arrivals".
  final String? secondaryLabel;

  /// Called by the secondary button.
  final VoidCallback? onSecondary;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final message = wsNonBlank(this.message);
    final primaryLabel = wsNonBlank(this.primaryLabel);
    final secondaryLabel = wsNonBlank(this.secondaryLabel);
    return Padding(
      padding: const EdgeInsets.all(WsSpace.s600),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: _kEmptyMedallion,
          height: _kEmptyMedallion,
          decoration: BoxDecoration(color: c.backgroundTertiary, shape: BoxShape.circle),
          child: Icon(icon, size: _kEmptyIcon, color: c.contentSecondary),
        ),
        const SizedBox(height: WsSpace.s400),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _kEmptyTitleWidth),
          child: Semantics(
            header: true,
            liveRegion: _announce,
            child: Text(title, textAlign: TextAlign.center, style: WsType.headingMedium.copyWith(color: c.contentPrimary)),
          ),
        ),
        if (message != null) ...[
          const SizedBox(height: WsSpace.s200),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _kEmptyMessageWidth),
            child: Text(message, textAlign: TextAlign.center, style: WsType.paragraphMedium.copyWith(color: c.contentSecondary)),
          ),
        ],
        if (primaryLabel != null || secondaryLabel != null) const SizedBox(height: WsSpace.s600),
        if (primaryLabel != null) WsButton(label: primaryLabel, onPressed: onPrimary),
        if (secondaryLabel != null) ...[
          // Only a second button needs the gap below the first.
          if (primaryLabel != null) const SizedBox(height: WsSpace.s200),
          WsButton(label: secondaryLabel, onPressed: onSecondary, kind: WsButtonKind.tertiary),
        ],
      ]),
    );
  }
}
