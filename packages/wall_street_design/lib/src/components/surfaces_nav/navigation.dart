import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../foundation/interaction.dart';
import '../../foundation/theme.dart';
import '../../foundation/tokens.g.dart';
import '../action/buttons.dart';
import '../data_display/data_display_widgets.dart';
import '../feedback/messages.dart';

/// A destination in [WsBottomNavigation] or [WsSideNavigation].
@immutable
class WsNavItem {
  /// Creates a destination.
  const WsNavItem({required this.icon, required this.label, this.activeIcon, this.badgeCount, this.dot = false});

  /// The tab's solid icon (e.g. `Icons.home_rounded`).
  final IconData icon;

  /// Optional solid variant used instead of [icon] (kept for side navigation, where the selected
  /// item may switch glyphs). Bottom navigation always shows one glyph per tab.
  final IconData? activeIcon;

  /// One word: "Home", "Orders", "Bag".
  final String label;

  /// Number badge, e.g. unread notifications.
  final int? badgeCount;

  /// A dot instead of a number, e.g. a live order update.
  final bool dot;
}

/// The count or dot on a navigation icon: the shared accent [WsBadge], capped at "9+".
Widget? _navBadge(WsNavItem item) {
  if ((item.badgeCount ?? 0) > 0) return WsBadge(count: item.badgeCount, max: 9);
  if (item.dot) return const WsBadge(dot: true);
  return null;
}

/// A 24px navigation glyph with its badge anchored the same way as every other badge.
Widget _navIcon(WsNavItem item, IconData glyph, Color color) {
  final icon = Icon(glyph, size: 24, color: color);
  final badge = _navBadge(item);
  return badge == null ? icon : WsBadgeAnchor(badge: badge, child: icon);
}

/// Spoken name of a destination, including its badge.
String _navLabel(WsNavItem item) => [
      item.label,
      if ((item.badgeCount ?? 0) > 0) '${item.badgeCount} new',
      if (item.dot) 'new update',
    ].join(', ');

/// The app's primary navigation on phones: 3–5 equal tabs along the bottom. Every tab uses the
/// same solid icon; only color changes: the active tab's icon and label are `content-primary`
/// (label SemiBold), the rest `content-tertiary`. Badges show counts or a dot.
class WsBottomNavigation extends StatelessWidget {
  /// Creates the tab bar.
  const WsBottomNavigation({super.key, required this.items, required this.index, required this.onChanged});

  /// The tabs, 3 to 5.
  final List<WsNavItem> items;

  /// The active tab.
  final int index;

  /// Called with the tapped tab. Tapping the active tab should scroll its content to the top.
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    // The 56px bar grows once text scaling makes the label taller than its 16px line, so the
    // icon, gap and label never overflow the tab. At text scale 1.0 it stays 56.
    final labelLine = MediaQuery.textScalerOf(context).scale(WsType.labelSmall.fontSize!) * WsType.labelSmall.height!;
    final height = math.max(56.0, labelLine + 56 - 16);
    return DecoratedBox(
      decoration: BoxDecoration(color: c.backgroundPrimary, border: Border(top: BorderSide(color: c.borderOpaque))),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: height,
          child: Row(children: [
            for (var i = 0; i < items.length; i++)
              Expanded(
                child: WsPressable(
                  onPressed: () => onChanged(i),
                  selected: i == index,
                  semanticLabel: _navLabel(items[i]),
                  excludeSemantics: true,
                  borderRadius: BorderRadius.circular(WsRadius.r200),
                  builder: (context, s) {
                    final on = i == index;
                    final color = on ? c.contentPrimary : (s.active ? c.contentSecondary : c.contentTertiary);
                    return SizedBox(
                      height: height,
                      width: double.infinity,
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        // Same solid glyph in both states; the state is carried by color and label weight.
                        _navIcon(items[i], items[i].icon, color),
                        const SizedBox(height: WsSpace.s100),
                        // SemiBold marks the active tab, as the brand rules ask.
                        Text(
                          items[i].label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: WsType.labelSmall.copyWith(
                            color: color,
                            fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                            fontVariations: [FontVariation('wght', on ? 600 : 500)],
                          ),
                        ),
                      ]),
                    );
                  },
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

/// The Wall Street wordmark: Inter Tight ExtraBold (800, the documented display weight; see the
/// `display-*` usage notes in tokens.json), tracking -0.06em, in `content-primary`.
class WsWordmark extends StatelessWidget {
  /// Creates the wordmark at [size] logical pixels.
  const WsWordmark({super.key, this.size = 24});

  /// Font size; the tracking scales with it.
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        label: 'Wall Street',
        excludeSemantics: true,
        child: Text(
          'Wall Street',
          style: WsType.displayLarge.copyWith(
            fontSize: size,
            height: 1,
            letterSpacing: -0.06 * size,
            color: context.ws.contentPrimary,
          ),
        ),
      );
}

/// The desktop top bar: wordmark, category links, a search slot, account and bag with a count.
/// The active category is underlined with a 2px `content-primary` bar.
class WsTopNavigation extends StatelessWidget {
  /// Creates the desktop top bar.
  const WsTopNavigation({
    super.key,
    required this.links,
    this.activeLink,
    required this.onLink,
    this.search,
    this.bagCount = 0,
    this.onBag,
    this.onAccount,
    this.onHome,
    this.actions = const [],
    this.tapTargetSize,
  }) : assert(tapTargetSize == null || tapTargetSize >= wsMinTapTarget, 'tapTargetSize must be at least $wsMinTapTarget');

  /// Category names: Men, Women, Shoes, Accessories, Beauty, Home, Tech, Deals.
  final List<String> links;

  /// The category being browsed, underlined.
  final String? activeLink;

  /// Called with the chosen category.
  final ValueChanged<String> onLink;

  /// Usually a [WsSearchField].
  final Widget? search;

  /// Items in the bag; zero (or less) hides the badge.
  final int bagCount;

  /// Opens the bag.
  final VoidCallback? onBag;

  /// Opens the account.
  final VoidCallback? onAccount;

  /// Called by the wordmark.
  final VoidCallback? onHome;

  /// Extra destinations before account and bag, usually tertiary [WsIconButton]s, e.g. Orders
  /// with a `WsBadge(dot: true)` badge while an order is live.
  final List<Widget> actions;

  /// Minimum hit area, in each dimension, of the wordmark, the category links and the account and
  /// bag buttons; their visuals keep their size, centered. Null keeps the default 44px. Give
  /// [actions] their own `tapTargetSize`.
  final double? tapTargetSize;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final minSize = wsTapTargetSize(tapTargetSize);
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: WsSpace.s600),
      decoration: BoxDecoration(color: c.backgroundPrimary, border: Border(bottom: BorderSide(color: c.borderOpaque))),
      child: Row(children: [
        if (onHome == null)
          const WsWordmark(size: 22)
        else
          WsPressable(onPressed: onHome, link: true, semanticLabel: 'Wall Street, home', excludeSemantics: true, borderRadius: BorderRadius.circular(WsRadius.r100), minSize: minSize, builder: (context, _) => const WsWordmark(size: 22)),
        const SizedBox(width: WsSpace.s600),
        // Expanded, not Flexible: the strip fills the bar so search, actions, account and bag
        // stay pinned to the trailing edge whether or not a search slot is present.
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (final l in links)
                WsPressable(
                  onPressed: () => onLink(l),
                  link: true,
                  selected: l == activeLink,
                  semanticLabel: l,
                  excludeSemantics: true,
                  borderRadius: BorderRadius.circular(WsRadius.r100),
                  minSize: minSize,
                  builder: (context, s) => Container(
                    height: 64,
                    padding: const EdgeInsets.symmetric(horizontal: WsSpace.s300),
                    decoration: BoxDecoration(border: Border(bottom: BorderSide(color: l == activeLink ? c.contentPrimary : Colors.transparent, width: 2))),
                    alignment: Alignment.center,
                    child: Text(l, style: WsType.labelMedium.copyWith(color: l == activeLink || s.active ? c.contentPrimary : c.contentSecondary)),
                  ),
                ),
            ]),
          ),
        ),
        const SizedBox(width: WsSpace.s400),
        if (search != null) SizedBox(width: 320, child: search),
        const SizedBox(width: WsSpace.s200),
        ...actions,
        WsIconButton(icon: Icons.person_outline_rounded, semanticLabel: 'Account', kind: WsIconButtonKind.tertiary, onPressed: onAccount, tapTargetSize: tapTargetSize),
        WsIconButton(
          icon: Icons.shopping_bag_outlined,
          semanticLabel: bagCount <= 0 ? 'Bag, empty' : (bagCount == 1 ? 'Bag, 1 item' : 'Bag, $bagCount items'),
          kind: WsIconButtonKind.tertiary,
          onPressed: onBag,
          badge: bagCount <= 0 ? null : WsBadge(count: bagCount, max: 9),
          tapTargetSize: tapTargetSize,
        ),
      ]),
    );
  }
}

/// Variant of [WsNavigationHeader].
enum WsHeaderVariant {
  /// Back left, centered title, actions right, on `background-primary`.
  standard,

  /// The title sits large under the action row, for top-level pages.
  large,

  /// No background: round floating buttons over the map.
  transparent,
}

/// The in-app header for a page: back, title and subtitle, and up to two trailing actions.
class WsNavigationHeader extends StatelessWidget {
  /// Creates a page header.
  const WsNavigationHeader({super.key, this.title, this.subtitle, this.onBack, this.actions = const [], this.variant = WsHeaderVariant.standard});

  /// Page title: "Order #WS-10482", "Orders".
  final String? title;

  /// One line under the title: "Arriving Thursday".
  final String? subtitle;

  /// Shows a back arrow. Omit at the top level.
  final VoidCallback? onBack;

  /// Up to two [WsIconButton]s.
  final List<Widget> actions;

  /// Standard, large or transparent.
  final WsHeaderVariant variant;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final transparent = variant == WsHeaderVariant.transparent;
    final back = onBack == null
        ? null
        : WsIconButton(icon: Icons.arrow_back_rounded, semanticLabel: 'Back', onPressed: onBack, kind: transparent ? WsIconButtonKind.floating : WsIconButtonKind.tertiary);
    final actionRow = actions.isEmpty
        ? null
        : Row(mainAxisSize: MainAxisSize.min, children: [
            for (var i = 0; i < actions.length && i < 2; i++) ...[if (i > 0) const SizedBox(width: WsSpace.s200), actions[i]],
          ]);
    final centerTitle = variant == WsHeaderVariant.standard && title != null
        ? Column(mainAxisSize: MainAxisSize.min, children: [
            Semantics(header: true, child: Text(title!, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.headingSmall.copyWith(color: c.contentPrimary))),
            if (subtitle != null)
              Text(subtitle!, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.paragraphXsmall.copyWith(color: c.contentSecondary)),
          ])
        : null;
    // The 56px bar grows once text scaling makes the centered title and subtitle taller than it, so
    // they are never clipped. At text scale 1.0 it stays 56.
    final scaler = MediaQuery.textScalerOf(context);
    double line(TextStyle s) => scaler.scale(s.fontSize!) * s.height!;
    final middle = centerTitle == null ? 0.0 : line(WsType.headingSmall) + (subtitle != null ? line(WsType.paragraphXsmall) : 0);
    final barHeight = math.max(56.0, middle + 2 * WsSpace.s100);
    return Container(
      color: transparent ? Colors.transparent : c.backgroundPrimary,
      padding: const EdgeInsets.symmetric(horizontal: WsSpace.s200),
      child: SafeArea(
        bottom: false,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          // The toolbar centers the title on the bar itself, however wide the back and action
          // slots are, and shrinks it with an ellipsis before it can touch either side.
          SizedBox(
            height: barHeight,
            child: NavigationToolbar(leading: back, middle: centerTitle, trailing: actionRow, middleSpacing: WsSpace.s200),
          ),
          if (variant == WsHeaderVariant.large && title != null)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(WsSpace.s200, WsSpace.s0, WsSpace.s200, WsSpace.s300),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Semantics(header: true, child: Text(title!, maxLines: 2, overflow: TextOverflow.ellipsis, style: WsType.headingLarge.copyWith(color: c.contentPrimary))),
                if (subtitle != null) Text(subtitle!, maxLines: 2, overflow: TextOverflow.ellipsis, style: WsType.paragraphSmall.copyWith(color: c.contentSecondary)),
              ]),
            ),
        ]),
      ),
    );
  }
}

/// A group of destinations in [WsSideNavigation].
@immutable
class WsNavSection {
  /// Creates a section.
  const WsNavSection({this.title, required this.items});

  /// Caption above the items ("Shop"); a divider when the rail is collapsed.
  final String? title;

  /// The destinations.
  final List<WsNavItem> items;
}

/// The desktop side rail: sections of destinations; [expanded] shows labels, collapsed shows icons
/// with tooltips. The selected destination sits on a `background-tertiary` pill in
/// `content-primary`; the rest are `content-secondary`.
class WsSideNavigation extends StatelessWidget {
  /// Creates the side rail.
  const WsSideNavigation({super.key, required this.sections, required this.selected, required this.onSelected, this.expanded = true, this.onToggle});

  /// The destination groups, top to bottom.
  final List<WsNavSection> sections;

  /// Label of the selected destination.
  final String selected;

  /// Called with the chosen destination's label.
  final ValueChanged<String> onSelected;

  /// 248px with labels, or a 72px icon rail with tooltips.
  final bool expanded;

  /// Shows a collapse/expand button at the top.
  final VoidCallback? onToggle;

  // The narrowest rail that fits a labeled row: the list and row insets on both sides, the 24px
  // icon, the gap and 24px of label. While the rail widens from 72px the labels wait for this, so
  // the rows never overflow mid-animation.
  static const double _labelsMinWidth = 4 * WsSpace.s300 + 24 + WsSpace.s300 + 24;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    return AnimatedContainer(
      duration: context.wsDuration(WsDuration.moderate),
      curve: WsEasing.standard,
      width: expanded ? 248 : 72,
      // The rail sits on the start side, so its hairline is on the end edge in either direction.
      decoration: BoxDecoration(color: c.backgroundPrimary, border: BorderDirectional(end: BorderSide(color: c.borderOpaque))),
      child: ClipRect(
        child: LayoutBuilder(builder: (context, box) {
          final labels = expanded && box.maxWidth >= _labelsMinWidth;
          return ListView(padding: const EdgeInsets.all(WsSpace.s300), children: [
          if (onToggle != null)
            Align(
              alignment: expanded ? AlignmentDirectional.centerEnd : AlignmentDirectional.center,
              child: WsIconButton(
                icon: expanded ? Icons.first_page_rounded : Icons.last_page_rounded,
                semanticLabel: expanded ? 'Collapse navigation' : 'Expand navigation',
                kind: WsIconButtonKind.tertiary,
                size: WsButtonSize.small,
                onPressed: onToggle,
              ),
            ),
          for (final section in sections) ...[
            if (section.title != null && labels)
              Padding(padding: const EdgeInsetsDirectional.fromSTEB(WsSpace.s300, WsSpace.s400, 0, WsSpace.s200), child: WsCaption(section.title!))
            else if (section.title != null)
              const Padding(padding: EdgeInsets.symmetric(vertical: WsSpace.s300), child: WsDivider()),
            for (final item in section.items)
              Padding(
                padding: const EdgeInsets.only(bottom: WsSpace.s0),
                child: WsPressable(
                  onPressed: () => onSelected(item.label),
                  selected: item.label == selected,
                  semanticLabel: _navLabel(item),
                  excludeSemantics: true,
                  borderRadius: BorderRadius.circular(WsRadius.pill),
                  builder: (context, s) {
                    final on = item.label == selected;
                    final fg = on || s.active ? c.contentPrimary : c.contentSecondary;
                    final row = AnimatedContainer(
                      duration: context.wsDuration(WsDuration.fast),
                      curve: WsEasing.standard,
                      // A floor rather than a fixed height, so large text grows the row instead of overflowing it.
                      constraints: const BoxConstraints(minHeight: wsMinTapTarget),
                      padding: EdgeInsets.symmetric(horizontal: labels ? WsSpace.s300 : 0),
                      decoration: BoxDecoration(
                        color: on ? c.backgroundTertiary : (s.active ? c.backgroundTertiary.withValues(alpha: 0.6) : Colors.transparent),
                        borderRadius: BorderRadius.circular(WsRadius.pill),
                      ),
                      child: Row(mainAxisAlignment: labels ? MainAxisAlignment.start : MainAxisAlignment.center, children: [
                        _navIcon(item, on ? (item.activeIcon ?? item.icon) : item.icon, fg),
                        if (labels) ...[
                          const SizedBox(width: WsSpace.s300),
                          // Same size in both states, so selecting never reflows the label.
                          Expanded(child: Text(item.label, maxLines: 1, overflow: TextOverflow.ellipsis, softWrap: false, style: WsType.labelMedium.copyWith(color: fg))),
                        ],
                      ]),
                    );
                    // The label is already spoken by the pressable, so the tooltip is visual only.
                    return labels ? row : WsTooltip(message: item.label, excludeFromSemantics: true, preferBelow: false, child: row);
                  },
                ),
              ),
          ],
        ]);
        }),
      ),
    );
  }
}

/// One tab of [WsTabs].
@immutable
class WsTab {
  /// Creates a tab.
  const WsTab(this.label, {this.count});

  /// One or two words: "Active", "Past".
  final String label;

  /// Number shown after the label, e.g. orders in this state.
  final int? count;
}

/// Underline tabs that switch between views of the same page, e.g. Active and Past orders.
/// Arrow keys (and Home and End) move between tabs and focus follows, in on-screen order in
/// right-to-left layouts too; Tab leaves the row. The 2px `content-primary` indicator slides with
/// `duration-fast`. An out-of-range [index] selects no tab but keeps the nearest one in the Tab
/// order.
class WsTabs extends StatefulWidget {
  /// Creates a tab row.
  const WsTabs({super.key, required this.tabs, required this.index, required this.onChanged});

  /// The tabs, in order.
  final List<WsTab> tabs;

  /// The selected tab.
  final int index;

  /// Called with the tab to show.
  final ValueChanged<int> onChanged;

  @override
  State<WsTabs> createState() => _WsTabsState();
}

class _WsTabsState extends State<WsTabs> with WsRovingFocus<WsTabs> {
  late List<GlobalKey> _keys = List.generate(widget.tabs.length, (_) => GlobalKey());
  final _rowKey = GlobalKey();
  Rect? _indicator;
  int? _revealed;

  @override
  void didUpdateWidget(WsTabs old) {
    super.didUpdateWidget(old);
    if (old.tabs.length != widget.tabs.length) _keys = List.generate(widget.tabs.length, (_) => GlobalKey());
  }

  // Places the indicator under the selected tab, and scrolls that tab into view once per change.
  void _afterLayout() {
    if (!mounted) return;
    if (widget.index < 0 || widget.index >= _keys.length) {
      // An out-of-range index selects no tab, so drop the bar left under the previous one.
      _revealed = null;
      if (_indicator != null) setState(() => _indicator = null);
      return;
    }
    final row = _rowKey.currentContext?.findRenderObject() as RenderBox?;
    final tabContext = _keys[widget.index].currentContext;
    final tab = tabContext?.findRenderObject() as RenderBox?;
    if (row == null || tab == null || !row.hasSize || !tab.hasSize) return;
    final rect = tab.localToGlobal(Offset.zero, ancestor: row) & tab.size;
    if (rect != _indicator) setState(() => _indicator = rect);
    if (_revealed != widget.index) {
      _revealed = widget.index;
      Scrollable.ensureVisible(tabContext!, duration: context.wsDuration(WsDuration.fast), alignment: 0.5);
    }
  }

  // The tab that holds the Tab stop: the selected one, or the nearest when [WsTabs.index] is out
  // of range; -1 without tabs.
  int get _stop => widget.tabs.isEmpty ? -1 : widget.index.clamp(0, widget.tabs.length - 1);

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent || widget.tabs.isEmpty) return KeyEventResult.ignored;
    final i = _stop;
    // The row lays out right to left in RTL, so the arrows follow what is on screen.
    final step = Directionality.of(context) == TextDirection.rtl ? -1 : 1;
    final next = switch (e.logicalKey) {
      LogicalKeyboardKey.arrowRight => (i + step).clamp(0, widget.tabs.length - 1),
      LogicalKeyboardKey.arrowLeft => (i - step).clamp(0, widget.tabs.length - 1),
      LogicalKeyboardKey.home => 0,
      LogicalKeyboardKey.end => widget.tabs.length - 1,
      _ => null,
    };
    if (next == null) return KeyEventResult.ignored;
    if (next != widget.index) {
      focusNodes[next].requestFocus();
      widget.onChanged(next);
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    syncFocusNodes(widget.tabs.length);
    syncTabStop(_stop);
    WidgetsBinding.instance.addPostFrameCallback((_) => _afterLayout());
    return Semantics(
      container: true,
      child: Focus(
        skipTraversal: true,
        onKeyEvent: _onKey,
        child: DecoratedBox(
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.borderOpaque))),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Stack(key: _rowKey, children: [
              Row(children: [
                for (var i = 0; i < widget.tabs.length; i++)
                  KeyedSubtree(
                    key: _keys[i],
                    child: WsPressable(
                      focusNode: focusNodes[i],
                      onPressed: () => widget.onChanged(i),
                      selected: i == widget.index,
                      semanticLabel: widget.tabs[i].count == null ? widget.tabs[i].label : '${widget.tabs[i].label}, ${widget.tabs[i].count}',
                      excludeSemantics: true,
                      borderRadius: BorderRadius.circular(WsRadius.r100),
                      builder: (context, s) {
                        final on = i == widget.index;
                        final fg = on || s.active ? c.contentPrimary : c.contentSecondary;
                        return Container(
                          // A floor rather than a fixed height, so large text grows the tab instead of overflowing it.
                          constraints: const BoxConstraints(minHeight: 48),
                          padding: const EdgeInsets.symmetric(horizontal: WsSpace.s400),
                          // Centered but shrink-wrapped, so the tab keeps to its content's height.
                          child: Center(widthFactor: 1, heightFactor: 1, child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Text(widget.tabs[i].label, maxLines: 1, style: WsType.labelMedium.copyWith(color: fg)),
                            if (widget.tabs[i].count != null) ...[
                              const SizedBox(width: WsSpace.s200),
                              // The selected tab's count takes the selected fill (content-primary
                              // with background-primary text); the others stay neutral.
                              AnimatedContainer(
                                duration: context.wsDuration(WsDuration.fast),
                                curve: WsEasing.standard,
                                constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                                padding: const EdgeInsets.symmetric(horizontal: WsSpace.s200),
                                decoration: BoxDecoration(color: on ? c.contentPrimary : c.backgroundTertiary, borderRadius: BorderRadius.circular(WsRadius.pill)),
                                child: Center(
                                  widthFactor: 1,
                                  heightFactor: 1,
                                  child: Text(
                                    '${widget.tabs[i].count}',
                                    maxLines: 1,
                                    style: WsType.labelSmall.copyWith(color: on ? c.backgroundPrimary : c.contentPrimary, fontFeatures: const [FontFeature.tabularFigures()]),
                                  ),
                                ),
                              ),
                            ],
                          ])),
                        );
                      },
                    ),
                  ),
              ]),
              if (_indicator != null)
                AnimatedPositioned(
                  duration: context.wsDuration(WsDuration.fast),
                  curve: WsEasing.standard,
                  left: _indicator!.left,
                  width: _indicator!.width,
                  bottom: 0,
                  height: 2,
                  child: ColoredBox(color: c.contentPrimary),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}
