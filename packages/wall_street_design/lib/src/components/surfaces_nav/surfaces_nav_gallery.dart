import 'package:flutter/material.dart';

import '../../foundation/gallery.dart';
import '../../foundation/theme.dart';
import '../../foundation/tokens.g.dart';
import '../action/action_extras.dart';
import '../action/buttons.dart';
import '../data_display/data_display_widgets.dart';
import '../input_controls/text_inputs.dart';
import 'map_preview.dart';
import 'navigation.dart';
import 'route_overlay.dart';
import 'surfaces.dart';

void _noop() {}
void _set<T>(T _) {}

// A phone-sized frame for sheet examples. The sheet, its dock and the gallery page all share
// background-primary, so the frame draws its own border-opaque outline in front of the content;
// otherwise its sides and bottom vanish in dark mode and the dock looks detached from the sheet.
class _PhoneFrame extends StatelessWidget {
  const _PhoneFrame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(WsRadius.r300);
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(borderRadius: radius, border: Border.all(color: context.ws.borderOpaque)),
      child: ClipRRect(borderRadius: radius, child: child),
    );
  }
}

const _tabs = [
  WsNavItem(icon: Icons.home_rounded, label: 'Home'),
  WsNavItem(icon: Icons.search_rounded, label: 'Search'),
  WsNavItem(icon: Icons.receipt_long_rounded, label: 'Orders', dot: true),
  WsNavItem(icon: Icons.shopping_bag_rounded, label: 'Bag', badgeCount: 2),
  WsNavItem(icon: Icons.person_rounded, label: 'Account'),
];

Widget _deliveryOptions() => const Column(children: [
      WsListItem(title: 'Standard', subtitle: 'Thu, Nov 13 · USPS Ground', trailingText: 'Free', leadingIcon: Icons.local_shipping_rounded, onPressed: _noop),
      WsListItem(title: 'Express', subtitle: 'Tomorrow by 8 pm · UPS', trailingText: r'$9.99', leadingIcon: Icons.bolt_rounded, selected: true, onPressed: _noop),
      WsListItem(title: 'Same day', subtitle: 'Not available for this address', trailingText: r'$14.99', leadingIcon: Icons.schedule_rounded, enabled: false, onPressed: _noop),
    ]);

/// Gallery entries for the 'surfaces_nav' section, in display order.
final List<WsGalleryEntry> surfacesNavGallery = <WsGalleryEntry>[
  WsGalleryEntry(
    name: 'WsCard',
    group: 'Surfaces',
    summary: 'A contained unit about one topic with optional media, title, body and actions.',
    examples: [
      WsGalleryExample('Elevated, outlined and filled', (_) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: WsCard(
                // A product design color as data: the stand-in for a photo.
                media: const SizedBox(height: 96, child: ColoredBox(color: Color(0xFF1F7A4D))),
                title: 'Free returns, 30 days',
                body: 'Change your mind on any order.',
                actions: const [WsButton(label: 'Learn more', onPressed: _noop, kind: WsButtonKind.secondary, size: WsButtonSize.small)],
              ),
            ),
            const SizedBox(width: WsSpace.s300),
            const Expanded(child: WsCard(variant: WsCardVariant.outlined, title: 'Order #WS-10482', body: 'Arriving Thursday · 2 items', onPressed: _noop)),
            const SizedBox(width: WsSpace.s300),
            const Expanded(child: WsCard(variant: WsCardVariant.filled, title: 'Gift card', body: r'$25.00 balance')),
          ]), height: 300, width: 620),
    ],
  ),
  WsGalleryEntry(
    name: 'WsDialog',
    group: 'Surfaces',
    summary: 'A blocking single-step decision with stacked full-width actions.',
    examples: [
      WsGalleryExample('Destructive', (_) => const Center(
            child: WsDialog(
              icon: Icons.cancel_rounded,
              title: 'Cancel this order?',
              body: "We'll refund \$84.99 to your card. Items that already shipped can be returned for free.",
              primaryLabel: 'Cancel order',
              onPrimary: _noop,
              secondaryLabel: 'Keep order',
              onSecondary: _noop,
              destructive: true,
            ),
          ), height: 380),
      WsGalleryExample('Decision', (_) => const Center(
            child: WsDialog(
              title: 'Get delivery updates?',
              body: "We'll tell you when your order ships, when it's out for delivery and when it arrives.",
              primaryLabel: 'Turn on updates',
              onPrimary: _noop,
              secondaryLabel: 'Not now',
              onSecondary: _noop,
            ),
          ), height: 320),
    ],
  ),
  WsGalleryEntry(
    name: 'WsFullScreenModal',
    group: 'Surfaces',
    summary: 'A full-screen task with its own header, scrolling body and footer.',
    examples: [
      WsGalleryExample('Size guide', (_) => const ClipRRect(
            borderRadius: BorderRadius.all(Radius.circular(WsRadius.r300)),
            child: WsFullScreenModal(
              title: 'Size guide',
              onClose: _noop,
              body: Text('Measure around the fullest part of your chest, keeping the tape level. If you are between sizes, size up for a relaxed fit.'),
              footer: WsButtonDock(primary: WsButton(label: 'Done', onPressed: _noop, fullWidth: true, size: WsButtonSize.large)),
            ),
          ), height: 360),
      WsGalleryExample('A step in a flow, with a trailing link', (_) => const ClipRRect(
            borderRadius: BorderRadius.all(Radius.circular(WsRadius.r300)),
            child: WsFullScreenModal(
              title: 'New address',
              back: true,
              onClose: _noop,
              trailing: WsLink(label: 'Reset', onPressed: _noop),
              body: Text('Add the address where you want your orders delivered. We use it to estimate delivery times.'),
            ),
          ), height: 200),
    ],
  ),
  WsGalleryEntry(
    name: 'WsSheetHeader',
    group: 'Surfaces',
    summary: 'Sheet header with grabber, centered title, round back and close, and an optional progress bar or divider.',
    examples: [
      WsGalleryExample('Title, description and actions', (context) => ColoredBox(
            color: context.ws.backgroundPrimary,
            child: const WsSheetHeader(title: 'Choose delivery', description: 'To 1420 Sunset Blvd', onBack: _noop, onClose: _noop),
          ), height: 100, width: 390),
      WsGalleryExample('Step 2 of 4, with progress', (context) => ColoredBox(
            color: context.ws.backgroundPrimary,
            child: const WsSheetHeader(title: 'Payment', onBack: _noop, onClose: _noop, progress: 0.5),
          ), height: 90, width: 390),
      WsGalleryExample('Scrolled, with divider', (context) => ColoredBox(
            color: context.ws.backgroundPrimary,
            child: const WsSheetHeader(title: 'Your bag', onClose: _noop, divider: true, grabber: false),
          ), height: 70, width: 390),
    ],
  ),
  WsGalleryEntry(
    name: 'WsBottomSheet',
    group: 'Surfaces',
    summary: 'The draggable sheet over the map with peek, half and full snap points; docks left on desktop.',
    examples: [
      WsGalleryExample('Phone, half height over the map', (_) => _PhoneFrame(
            child: WsMapPreview(
              child: WsBottomSheet(
                header: const WsSheetHeader(title: 'Choose delivery', description: 'To 1420 Sunset Blvd', onBack: _noop, onClose: _noop),
                builder: (context, scroll) => ListView(controller: scroll, padding: EdgeInsets.zero, children: [_deliveryOptions()]),
                dock: const WsButtonDock(primary: WsButton(label: 'Choose Express', onPressed: _noop, fullWidth: true, size: WsButtonSize.large)),
              ),
            ),
          ), height: 760, width: 390),
      WsGalleryExample('Phone, peek: the dock stays below until there is room', (_) => _PhoneFrame(
            child: WsMapPreview(
              child: WsBottomSheet(
                initialSnap: 0,
                header: const WsSheetHeader(title: 'Arriving Thursday', description: 'Order #WS-10482 · 2 items'),
                builder: (context, scroll) => ListView(controller: scroll, padding: EdgeInsets.zero, children: [_deliveryOptions()]),
                dock: const WsButtonDock(primary: WsButton(label: 'Track order', onPressed: _noop, fullWidth: true, size: WsButtonSize.large)),
              ),
            ),
          ), height: 520, width: 390),
      WsGalleryExample('Desktop, docked left', (_) => ClipRRect(
            borderRadius: BorderRadius.circular(WsRadius.r300),
            child: WsMapPreview(
              child: WsBottomSheet(
                header: const WsSheetHeader(title: 'Choose delivery', description: 'Step 2 of 4', onClose: _noop, progress: 0.5),
                builder: (context, scroll) => ListView(controller: scroll, padding: EdgeInsets.zero, children: [_deliveryOptions()]),
              ),
            ),
          ), height: 420, width: 1080),
    ],
  ),
  WsGalleryEntry(
    name: 'WsDrawer',
    group: 'Surfaces',
    summary: 'A side panel for filters or menus over a scrim.',
    examples: [
      WsGalleryExample('Filters', (context) => Align(
            alignment: Alignment.centerRight,
            child: WsDrawer(
              title: 'Filters',
              onClose: _noop,
              width: 340,
              footer: const WsButtonDock(
                axis: Axis.horizontal,
                primary: WsButton(label: 'Show 214', onPressed: _noop, fullWidth: true),
                secondary: WsButton(label: 'Clear all', onPressed: _noop, kind: WsButtonKind.secondary, fullWidth: true),
              ),
              child: const Wrap(spacing: WsSpace.s200, runSpacing: WsSpace.s200, children: [
                WsTag(label: 'Women', selected: true, onSelected: _set),
                WsTag(label: 'Men', onSelected: _set),
                WsTag(label: 'Under \$50', count: 214, onSelected: _set),
                WsTag(label: 'Free shipping', onSelected: _set),
              ]),
            ),
          ), height: 360, width: 440),
    ],
  ),
  WsGalleryEntry(
    name: 'WsBottomNavigation',
    group: 'Navigation',
    summary: 'Primary phone navigation: 3–5 tabs, active tab in content-primary, count and dot badges.',
    examples: [
      WsGalleryExample('Orders active', (_) => const Align(alignment: Alignment.bottomCenter, child: WsBottomNavigation(items: _tabs, index: 2, onChanged: _set)), height: 70, width: 390),
      WsGalleryExample('Home active', (_) => const Align(alignment: Alignment.bottomCenter, child: WsBottomNavigation(items: _tabs, index: 0, onChanged: _set)), height: 70, width: 390),
    ],
  ),
  WsGalleryEntry(
    name: 'WsWordmark',
    group: 'Navigation',
    summary: 'The Wall Street wordmark in Inter Tight Black: the one place that weight appears.',
    examples: [
      WsGalleryExample('Sizes', (_) => const Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            WsWordmark(size: 40),
            SizedBox(width: WsSpace.s800),
            WsWordmark(),
            SizedBox(width: WsSpace.s800),
            WsWordmark(size: 16),
          ]), height: 60),
    ],
  ),
  WsGalleryEntry(
    name: 'WsTopNavigation',
    group: 'Navigation',
    summary: 'Desktop top bar with wordmark, category links, search, account and bag.',
    examples: [
      WsGalleryExample('Desktop', (_) => const WsTopNavigation(
            links: ['Women', 'Men', 'Shoes', 'Accessories', 'Beauty', 'Home', 'Tech', 'Deals'],
            activeLink: 'Women',
            onLink: _set,
            bagCount: 3,
            onBag: _noop,
            onAccount: _noop,
            onHome: _noop,
            search: WsSearchField(),
          ), height: 70, width: 1180),
      WsGalleryExample('With an Orders action and a live order', (_) => const WsTopNavigation(
            links: ['Women', 'Men', 'Shoes', 'Accessories', 'Beauty', 'Home'],
            activeLink: 'Men',
            onLink: _set,
            bagCount: 1,
            onBag: _noop,
            onAccount: _noop,
            onHome: _noop,
            actions: [
              WsIconButton(icon: Icons.receipt_long_outlined, semanticLabel: 'Orders, live update', onPressed: _noop, kind: WsIconButtonKind.tertiary, badge: WsBadge(dot: true)),
            ],
          ), height: 70, width: 1180),
      WsGalleryExample('tapTargetSize: 48 for the wordmark, links, account and bag', (_) => const WsTopNavigation(
            links: ['Women', 'Men', 'Shoes', 'Beauty', 'Home'],
            activeLink: 'Shoes',
            onLink: _set,
            onBag: _noop,
            onAccount: _noop,
            onHome: _noop,
            tapTargetSize: 48,
            actions: [
              WsIconButton(icon: Icons.receipt_long_outlined, semanticLabel: 'Orders', onPressed: _noop, kind: WsIconButtonKind.tertiary, tapTargetSize: 48),
            ],
          ), height: 70, width: 1180),
    ],
  ),
  WsGalleryEntry(
    name: 'WsNavigationHeader',
    group: 'Navigation',
    summary: 'In-app header with back, title and up to two actions; large and transparent variants.',
    examples: [
      WsGalleryExample('Standard', (_) => const WsNavigationHeader(
            title: 'Order #WS-10482',
            subtitle: 'Arriving Thursday',
            onBack: _noop,
            actions: [
              WsIconButton(icon: Icons.support_agent_rounded, semanticLabel: 'Message support', onPressed: _noop, kind: WsIconButtonKind.tertiary),
              WsIconButton(icon: Icons.more_horiz_rounded, semanticLabel: 'More', onPressed: _noop, kind: WsIconButtonKind.tertiary),
            ],
          ), height: 60),
      WsGalleryExample('Large title', (_) => const WsNavigationHeader(title: 'Orders', subtitle: '2 on the way', variant: WsHeaderVariant.large, actions: [WsIconButton(icon: Icons.tune_rounded, semanticLabel: 'Filter', onPressed: _noop, kind: WsIconButtonKind.tertiary)]), height: 130),
      WsGalleryExample('Transparent over the map', (_) => const WsMapPreview(child: Align(alignment: Alignment.topCenter, child: WsNavigationHeader(onBack: _noop, variant: WsHeaderVariant.transparent, actions: [WsIconButton(icon: Icons.ios_share_rounded, semanticLabel: 'Share tracking link', onPressed: _noop, kind: WsIconButtonKind.floating)]))), height: 120),
    ],
  ),
  WsGalleryEntry(
    name: 'WsSideNavigation',
    group: 'Navigation',
    summary: 'Desktop side rail with sections; expanded with labels or collapsed to icons.',
    examples: [
      WsGalleryExample('Expanded and collapsed', (_) => const Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            WsSideNavigation(selected: 'Orders', onSelected: _set, onToggle: _noop, sections: _railSections),
            SizedBox(width: WsSpace.s600),
            WsSideNavigation(selected: 'Orders', onSelected: _set, onToggle: _noop, expanded: false, sections: _railSections),
          ]), height: 400, width: 380),
    ],
  ),
  WsGalleryEntry(
    name: 'WsTabs',
    group: 'Navigation',
    summary: 'Underline tabs with counts, overflow scrolling and arrow-key navigation.',
    examples: [
      WsGalleryExample('With counts', (_) => const WsTabs(tabs: [WsTab('Active', count: 2), WsTab('Past', count: 14), WsTab('Returns')], index: 0, onChanged: _set), height: 60),
      WsGalleryExample('Many tabs scroll', (_) => const SizedBox(
            width: 320,
            child: WsTabs(tabs: [WsTab('Women'), WsTab('Men'), WsTab('Shoes'), WsTab('Accessories'), WsTab('Beauty'), WsTab('Home')], index: 1, onChanged: _set),
          ), height: 60),
    ],
  ),
  WsGalleryEntry(
    name: 'WsMapPreview',
    group: 'Surfaces',
    summary: 'A painted, offline stand-in for the map in the theme’s map colors.',
    examples: [
      WsGalleryExample('Map ground, streets, park and water', (_) => const ClipRRect(borderRadius: BorderRadius.all(Radius.circular(WsRadius.r300)), child: WsMapPreview()), height: 200),
    ],
  ),
  WsGalleryEntry(
    name: 'WsStraightRoute',
    group: 'Surfaces',
    summary: 'A straight-line route over a map: a dashed line from an origin dot to a destination pin, with a distance pill.',
    examples: [
      WsGalleryExample('From your location to the destination', (_) => const ClipRRect(
            borderRadius: BorderRadius.all(Radius.circular(WsRadius.r300)),
            child: WsMapPreview(
              child: WsStraightRoute(
                origin: Alignment(-0.6, 0.72),
                destination: Alignment(0.55, -0.55),
                label: '2.4 km',
                semanticLabel: 'Route from your location to the destination, 2.4 km',
              ),
            ),
          ), height: 220),
    ],
  ),
];

const _railSections = [
  WsNavSection(items: [
    WsNavItem(icon: Icons.home_outlined, activeIcon: Icons.home_rounded, label: 'Home'),
    WsNavItem(icon: Icons.receipt_long_outlined, activeIcon: Icons.receipt_long_rounded, label: 'Orders', dot: true),
    WsNavItem(icon: Icons.favorite_border_rounded, activeIcon: Icons.favorite_rounded, label: 'Wishlist'),
  ]),
  WsNavSection(title: 'Help', items: [
    WsNavItem(icon: Icons.support_agent_rounded, label: 'Support', badgeCount: 1),
    WsNavItem(icon: Icons.replay_rounded, label: 'Returns'),
  ]),
];
