import 'package:flutter/material.dart';

import '../../foundation/gallery.dart';
import '../../foundation/interaction.dart';
import '../../foundation/theme.dart';
import '../../foundation/tokens.g.dart';
import 'data_display_widgets.dart';

void _noop() {}
void _set<T>(T _) {}

/// Gallery entries for the 'data_display' section, in display order.
final List<WsGalleryEntry> dataDisplayGallery = <WsGalleryEntry>[
  WsGalleryEntry(
    name: 'WsAccordion',
    group: 'Data display',
    summary: 'Stacked sections that expand to reveal detail; one or many open.',
    examples: [
      WsGalleryExample('Product details, one open', (_) => const WsAccordion(initiallyExpanded: {0}, items: [
            WsAccordionItem(title: 'Shipping', icon: Icons.local_shipping_rounded, subtitle: 'Free over \$50', body: Text('Ships from our Los Angeles warehouse in 1–2 business days. Delivery in 2–5 business days by USPS or UPS.')),
            WsAccordionItem(title: 'Returns', icon: Icons.replay_rounded, body: Text('Free returns within 30 days.')),
            WsAccordionItem(title: 'Materials and care', icon: Icons.dry_cleaning_rounded, body: Text('100% organic cotton.')),
            WsAccordionItem(title: 'Gift options', icon: Icons.redeem_rounded, subtitle: 'Not available for sale items', enabled: false, body: Text('Add a note and gift wrap for \$4.99.')),
          ]), height: 340),
      WsGalleryExample('Several open, no icons', (_) => const WsAccordion(multiple: true, initiallyExpanded: {0, 1}, items: [
            WsAccordionItem(title: 'Size and fit', body: Text('Relaxed fit. Our model is 6 ft 1 in and wears a size M.')),
            WsAccordionItem(title: 'Delivery to 1420 Sunset Blvd', body: Text('Arrives Thursday by 8 pm with UPS.')),
            WsAccordionItem(title: 'Reviews', subtitle: '4.8 from 312 reviews', body: Text('Customers love the weight of the fabric.')),
          ]), height: 300),
    ],
  ),
  WsGalleryEntry(
    name: 'WsAvatar',
    group: 'Data display',
    summary: 'Picture, initials or icon in a circle with an optional status dot; stacks with a counter.',
    examples: [
      WsGalleryExample('Sizes and fallbacks', (_) => const Wrap(spacing: WsSpace.s400, crossAxisAlignment: WrapCrossAlignment.center, children: [
            WsAvatar(name: 'Maya Chen', size: WsAvatarSize.xsmall),
            WsAvatar(name: 'Jordan Ellis', size: WsAvatarSize.small),
            WsAvatar(name: 'Priya Nair'),
            WsAvatar(icon: Icons.route_rounded, size: WsAvatarSize.large),
            WsAvatar(name: 'Leo Park', size: WsAvatarSize.xlarge),
          ]), height: 80),
      WsGalleryExample('Support team status', (_) => const Wrap(spacing: WsSpace.s400, children: [
            WsAvatar(name: 'Ana Silva', status: WsAvatarStatus.online),
            WsAvatar(name: 'Sam Rivera', status: WsAvatarStatus.away),
            WsAvatar(name: 'Maya Chen', status: WsAvatarStatus.offline),
            WsAvatar(icon: Icons.route_rounded, status: WsAvatarStatus.online),
          ]), height: 48),
      WsGalleryExample('Stack', (_) => const WsAvatarStack(names: ['Maya Chen', 'Jordan Ellis', 'Ana Silva', 'Leo Park', 'Priya Nair', 'Sam Rivera']), height: 40),
    ],
  ),
  WsGalleryEntry(
    name: 'WsBadge',
    group: 'Data display',
    summary: 'Small status label, count or dot in a tone; anchors to icons.',
    examples: [
      WsGalleryExample('Labels by tone', (_) => const Wrap(spacing: WsSpace.s200, runSpacing: WsSpace.s200, children: [
            WsBadge(label: 'New', tone: WsTone.accent),
            WsBadge(label: 'Delivered', tone: WsTone.positive, icon: Icons.check_circle_rounded),
            WsBadge(label: 'Low stock', tone: WsTone.warning),
            WsBadge(label: 'Overdue scan', tone: WsTone.negative, icon: Icons.error_rounded),
            WsBadge(label: 'Carrier handoff', tone: WsTone.info),
            WsBadge(label: 'Final sale', tone: WsTone.neutral),
          ]), height: 60),
      WsGalleryExample('Counts and dots on icons', (context) => Wrap(spacing: WsSpace.s800, children: [
            WsBadgeAnchor(badge: const WsBadge(count: 3, label: '3 items in your bag'), child: Icon(Icons.shopping_bag_rounded, size: 24, color: context.ws.contentPrimary)),
            WsBadgeAnchor(badge: const WsBadge(count: 128, label: '128 notifications'), child: Icon(Icons.notifications_rounded, size: 24, color: context.ws.contentPrimary)),
            WsBadgeAnchor(badge: const WsBadge(dot: true, label: 'Live update'), child: Icon(Icons.receipt_long_rounded, size: 24, color: context.ws.contentPrimary)),
          ]), height: 40),
    ],
  ),
  WsGalleryEntry(
    name: 'WsDivider',
    group: 'Data display',
    summary: 'Hairline separator: horizontal, vertical, inset or labeled.',
    examples: [
      WsGalleryExample('Horizontal, inset and labeled', (_) => const Column(children: [
            WsDivider(),
            SizedBox(height: WsSpace.s600),
            WsDivider(inset: 56),
            SizedBox(height: WsSpace.s600),
            WsDivider(label: 'or'),
          ]), height: 90),
      WsGalleryExample('Vertical', (context) => SizedBox(height: 32, child: Row(children: [
            Text('Women', style: WsType.labelMedium.copyWith(color: context.ws.contentPrimary)),
            const SizedBox(width: WsSpace.s300), const WsDivider(axis: Axis.vertical), const SizedBox(width: WsSpace.s300),
            Text('Men', style: WsType.labelMedium.copyWith(color: context.ws.contentPrimary)),
          ])), height: 40),
    ],
  ),
  WsGalleryEntry(
    name: 'WsDraggableList',
    group: 'Data display',
    summary: 'Reorderable list with drag handles, keyboard moves and announcements.',
    examples: [
      WsGalleryExample('Wishlist priority', (_) => WsDraggableList<String>(
            items: const ['Leather weekender bag', 'Wireless earbuds', 'Linen wrap dress'],
            labelOf: (s) => s,
            onReorder: (_, _) {},
            itemBuilder: (context, s) => WsListItem(title: s, subtitle: 'In stock', density: WsListDensity.dense),
          ), height: 200),
    ],
  ),
  WsGalleryEntry(
    name: 'WsListItem',
    group: 'Data display',
    summary: 'Standard row with leading visual, text lines and a trailing value, control or chevron.',
    examples: [
      WsGalleryExample('Variants', (_) => const Column(children: [
            WsListItem(title: 'Order #WS-10482', subtitle: 'Running shoes, Hoodie', meta: 'Arriving Thursday', leadingIcon: Icons.local_shipping_rounded, chevron: true, onPressed: _noop),
            WsListItem(title: 'Home', subtitle: '1420 Sunset Blvd, Los Angeles', leadingIcon: Icons.home_rounded, selected: true, onPressed: _noop),
            WsListItem(title: 'Ana Silva', subtitle: 'Support · Replied 4 min ago', leading: WsAvatar(name: 'Ana Silva', status: WsAvatarStatus.online), chevron: true, onPressed: _noop),
            WsListItem(title: 'Subtotal', trailingText: r'$184.97'),
            WsListItem(title: 'Gift card', subtitle: 'Not available for sale items', leadingIcon: Icons.card_giftcard_rounded, enabled: false, onPressed: _noop),
            WsListItem(title: 'Returns', subtitle: '2 items ready to drop off', leadingIcon: Icons.replay_rounded, density: WsListDensity.dense, chevron: true, onPressed: _noop),
          ]), height: 420),
    ],
  ),
  WsGalleryEntry(
    name: 'WsSkeleton',
    group: 'Data display',
    summary: 'Loading placeholders with a slow shimmer that stops under reduced motion.',
    examples: [
      WsGalleryExample('Card, text and avatar', (_) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            WsSkeleton.card(width: 150),
            const SizedBox(width: WsSpace.s600),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const WsSkeleton(width: 48, circle: true),
              const SizedBox(height: WsSpace.s400),
              WsSkeleton.text(lines: 4),
            ])),
          ]), height: 230),
      WsGalleryExample('List rows', (_) => Column(children: [WsSkeleton.listItem(), WsSkeleton.listItem()]), height: 140),
    ],
  ),
  WsGalleryEntry(
    name: 'WsSectionHeading',
    group: 'Data display',
    summary: 'Section or rail title with optional subtitle and a trailing link.',
    examples: [
      WsGalleryExample('Sizes', (_) => const Column(children: [
            WsSectionHeading(title: 'Trending near you', subtitle: 'Popular in Los Angeles this week', actionLabel: 'See all', onAction: _noop, size: WsHeadingSize.large),
            SizedBox(height: WsSpace.s500),
            WsSectionHeading(title: 'New in women’s sneakers', actionLabel: 'See all', onAction: _noop),
            SizedBox(height: WsSpace.s500),
            WsSectionHeading(title: 'Order summary', size: WsHeadingSize.small),
          ]), height: 190),
    ],
  ),
  WsGalleryEntry(
    name: 'WsTag',
    group: 'Data display',
    summary: 'Compact chip for filters and attributes; selectable or removable.',
    examples: [
      WsGalleryExample('Filters', (_) => const Wrap(spacing: WsSpace.s200, runSpacing: WsSpace.s200, children: [
            WsTag(label: 'Women', selected: true, onSelected: _set),
            WsTag(label: 'Men', onSelected: _set),
            WsTag(label: 'Under \$50', count: 214, onSelected: _set),
            WsTag(label: 'Free shipping', icon: Icons.local_shipping_rounded, onSelected: _set),
          ]), height: 50),
      WsGalleryExample('Applied filters (tap to remove)', (_) => const Wrap(spacing: WsSpace.s200, runSpacing: WsSpace.s200, children: [
            WsTag(label: 'Size M', onRemove: _noop),
            WsTag(label: 'Linen', onRemove: _noop),
            WsTag(label: 'In stock', icon: Icons.check_rounded, onRemove: _noop),
          ]), height: 50),
      WsGalleryExample('Toggle with a remove button', (_) => const Wrap(spacing: WsSpace.s200, children: [
            WsTag(label: 'Black', selected: true, onSelected: _set, onRemove: _noop),
            WsTag(label: 'Navy', onSelected: _set, onRemove: _noop),
          ]), height: 50),
      WsGalleryExample('Spoken label and tapTargetSize: 48', (_) => const Wrap(spacing: WsSpace.s200, runSpacing: WsSpace.s200, children: [
            WsTag(label: 'M', semanticLabel: 'Size medium', selected: true, onSelected: _set, tapTargetSize: 48),
            WsTag(label: 'L', semanticLabel: 'Size large', onSelected: _set, tapTargetSize: 48),
            WsTag(label: '4.5+', icon: Icons.star_rounded, semanticLabel: 'Rated 4.5 stars and up', onRemove: _noop, tapTargetSize: 48),
          ]), height: 56),
      WsGalleryExample('Attributes', (_) => const Wrap(spacing: WsSpace.s200, children: [
            WsTag(label: 'Organic cotton', tone: WsTone.positive),
            WsTag(label: 'Final sale', tone: WsTone.warning),
            WsTag(label: 'Bestseller', tone: WsTone.accent),
            WsTag(label: 'Unisex'),
          ]), height: 50),
    ],
  ),
  WsGalleryEntry(
    name: 'WsEmptyState',
    group: 'Data display',
    summary: 'Explains an empty or unavailable view and offers the next step.',
    examples: [
      WsGalleryExample('Empty bag', (_) => const WsEmptyState(
            icon: Icons.shopping_bag_rounded,
            title: 'Your bag is empty',
            message: 'Find something you love and it will show up here, ready for checkout.',
            primaryLabel: 'Start shopping',
            onPrimary: _noop,
          ), height: 300),
      WsGalleryExample('No results', (_) => const WsEmptyState(
            icon: Icons.search_off_rounded,
            title: 'No results for “linen blazer”',
            message: 'Try a broader term or remove a filter.',
            primaryLabel: 'Clear filters',
            onPrimary: _noop,
            secondaryLabel: 'Browse new arrivals',
            onSecondary: _noop,
          ), height: 340),
      WsGalleryExample('Retry after a failed request', (_) => const WsEmptyState.retry(
            title: "Couldn't load your orders",
            message: 'Check your connection and try again.',
            retryLabel: 'Retry',
            onRetry: _noop,
          ), height: 300),
      WsGalleryExample('Offline', (_) => const WsEmptyState(
            icon: Icons.cloud_off_rounded,
            title: "You're offline",
            message: 'Your orders will load when you reconnect.',
            primaryLabel: 'Try again',
            onPrimary: _noop,
          ), height: 280),
    ],
  ),
];
