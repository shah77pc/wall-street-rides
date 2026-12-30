import 'package:flutter/material.dart';

import '../../foundation/gallery.dart';
import '../../foundation/theme.dart';
import '../../foundation/tokens.g.dart';
import '../data_display/data_display_widgets.dart';
import 'action_extras.dart';
import 'buttons.dart';

void _noop() {}

Widget _wrap(List<Widget> children) => Wrap(spacing: WsSpace.s300, runSpacing: WsSpace.s300, crossAxisAlignment: WrapCrossAlignment.center, children: children);

/// Gallery entries for the 'action' section, in display order.
final List<WsGalleryEntry> actionGallery = <WsGalleryEntry>[
  WsGalleryEntry(
    name: 'WsButton',
    group: 'Action',
    summary: 'Labeled action in five kinds and four sizes, with icons, loading and full width.',
    examples: [
      WsGalleryExample('Kinds', (_) => _wrap(const [
            WsButton(label: 'Track order', onPressed: _noop),
            WsButton(label: 'Save for later', onPressed: _noop, kind: WsButtonKind.secondary),
            WsButton(label: 'View details', onPressed: _noop, kind: WsButtonKind.tertiary),
            WsButton(label: 'Cancel order', onPressed: _noop, kind: WsButtonKind.danger),
          ]), height: 60, width: 560),
      WsGalleryExample('Accent: takes the product color inside a product scope', (_) => _wrap(const [
            WsButton(label: 'Add to bag', onPressed: _noop, kind: WsButtonKind.accent, leadingIcon: Icons.shopping_bag_rounded),
            WsMorphScope(color: Color(0xFF1F7A4D), child: WsButton(label: 'Add to bag', onPressed: _noop, kind: WsButtonKind.accent, leadingIcon: Icons.shopping_bag_rounded)),
            WsMorphScope(color: Color(0xFFE2557A), child: WsButton(label: 'Add to bag', onPressed: _noop, kind: WsButtonKind.accent, leadingIcon: Icons.shopping_bag_rounded)),
          ]), height: 60, width: 560),
      WsGalleryExample('Sizes', (_) => _wrap(const [
            WsButton(label: 'Extra small', onPressed: _noop, size: WsButtonSize.xsmall),
            WsButton(label: 'Small', onPressed: _noop, size: WsButtonSize.small),
            WsButton(label: 'Medium', onPressed: _noop),
            WsButton(label: 'Large', onPressed: _noop, size: WsButtonSize.large, trailingIcon: Icons.arrow_forward_rounded),
          ]), height: 60, width: 560),
      WsGalleryExample('States', (_) => _wrap(const [
            WsButton(label: 'Placing order', onPressed: _noop, loading: true),
            WsButton(label: 'Sold out', onPressed: null),
            WsButton(label: 'Sold out', onPressed: null, kind: WsButtonKind.secondary),
          ]), height: 60, width: 560),
      WsGalleryExample('Full width, rectangle', (_) => const WsButton(label: 'Checkout on Shopify', onPressed: _noop, size: WsButtonSize.large, shape: WsButtonShape.rectangle, fullWidth: true, trailingIcon: Icons.north_east_rounded), height: 60, width: 560),
      WsGalleryExample('tapTargetSize: 48 grows the hit area, not the button', (_) => _wrap(const [
            WsButton(label: 'Size guide', onPressed: _noop, size: WsButtonSize.xsmall, tapTargetSize: 48),
            WsButton(label: 'Save for later', onPressed: _noop, size: WsButtonSize.small, kind: WsButtonKind.secondary, tapTargetSize: 48),
            WsButton(label: 'Track order', onPressed: _noop, tapTargetSize: 48),
          ]), height: 60, width: 560),
    ],
  ),
  WsGalleryEntry(
    name: 'WsIconButton',
    group: 'Action',
    summary: 'Icon-only circular button with a required spoken label; toggle and floating variants.',
    examples: [
      WsGalleryExample('Kinds and sizes', (_) => _wrap(const [
            WsIconButton(icon: Icons.add_rounded, semanticLabel: 'Add', onPressed: _noop, kind: WsIconButtonKind.primary),
            WsIconButton(icon: Icons.share_rounded, semanticLabel: 'Share', onPressed: _noop),
            WsIconButton(icon: Icons.close_rounded, semanticLabel: 'Close', onPressed: _noop, kind: WsIconButtonKind.tertiary),
            WsIconButton(icon: Icons.my_location_rounded, semanticLabel: 'Recenter map', onPressed: _noop, kind: WsIconButtonKind.floating),
            WsIconButton(icon: Icons.close_rounded, semanticLabel: 'Clear', onPressed: _noop, size: WsButtonSize.xsmall),
            WsIconButton(icon: Icons.tune_rounded, semanticLabel: 'Filters', onPressed: _noop, size: WsButtonSize.small),
            WsIconButton(icon: Icons.chat_bubble_rounded, semanticLabel: 'Message support', onPressed: _noop, size: WsButtonSize.large),
          ]), height: 64),
      WsGalleryExample('Toggle, badge, disabled and loading', (_) => _wrap(const [
            WsIconButton(icon: Icons.favorite_border_rounded, selectedIcon: Icons.favorite_rounded, semanticLabel: 'Save Linen shirt', selected: false, onPressed: _noop),
            WsIconButton(icon: Icons.favorite_border_rounded, selectedIcon: Icons.favorite_rounded, semanticLabel: 'Save Wrap dress', selected: true, onPressed: _noop),
            WsIconButton(icon: Icons.shopping_bag_outlined, semanticLabel: 'Bag, 3 items', onPressed: _noop, kind: WsIconButtonKind.tertiary, badge: WsBadge(count: 3)),
            WsIconButton(icon: Icons.delete_rounded, semanticLabel: 'Remove', onPressed: null),
            WsIconButton(icon: Icons.refresh_rounded, semanticLabel: 'Refresh tracking', onPressed: _noop, loading: true),
            WsIconButton(icon: Icons.add_rounded, semanticLabel: 'Add', onPressed: _noop, kind: WsIconButtonKind.primary, loading: true),
          ]), height: 56),
      WsGalleryExample('tapTargetSize: 48 grows the hit area, not the icon', (_) => _wrap(const [
            WsIconButton(icon: Icons.close_rounded, semanticLabel: 'Clear search', onPressed: _noop, size: WsButtonSize.xsmall, tapTargetSize: 48),
            WsIconButton(icon: Icons.tune_rounded, semanticLabel: 'Filters', onPressed: _noop, size: WsButtonSize.small, tapTargetSize: 48),
            WsIconButton(icon: Icons.share_rounded, semanticLabel: 'Share', onPressed: _noop, kind: WsIconButtonKind.tertiary, tapTargetSize: 48),
          ]), height: 56),
    ],
  ),
  WsGalleryEntry(
    name: 'WsButtonGroup',
    group: 'Action',
    summary: 'Related buttons side by side at equal widths, or stacked.',
    examples: [
      WsGalleryExample('Horizontal', (_) => const WsButtonGroup(children: [
            WsButton(label: 'Size guide', onPressed: _noop, kind: WsButtonKind.secondary),
            WsButton(label: 'Add to bag', onPressed: _noop),
          ]), height: 56),
      WsGalleryExample('Vertical', (_) => const WsButtonGroup(axis: Axis.vertical, children: [
            WsButton(label: 'Track order', onPressed: _noop),
            WsButton(label: 'Keep shopping', onPressed: _noop, kind: WsButtonKind.tertiary),
          ]), height: 112),
    ],
  ),
  WsGalleryEntry(
    name: 'WsButtonDock',
    group: 'Action',
    summary: 'Actions pinned to the bottom of a sheet with a summary line and safe-area padding.',
    examples: [
      WsGalleryExample('Bag checkout', (_) => const Align(
            alignment: Alignment.bottomCenter,
            child: WsButtonDock(
              summaryLabel: 'Total (3 items)',
              summaryValue: r'$184.97',
              primary: WsButton(label: 'Checkout on Shopify', onPressed: _noop, size: WsButtonSize.large, fullWidth: true, trailingIcon: Icons.north_east_rounded),
              helper: "You'll finish paying securely on Shopify.",
            ),
          ), height: 170),
      WsGalleryExample('Two actions', (_) => const Align(
            alignment: Alignment.bottomCenter,
            child: WsButtonDock(
              axis: Axis.horizontal,
              primary: WsButton(label: 'Apply filters', onPressed: _noop, fullWidth: true),
              secondary: WsButton(label: 'Clear all', onPressed: _noop, kind: WsButtonKind.secondary, fullWidth: true),
            ),
          ), height: 90),
    ],
  ),
  WsGalleryEntry(
    name: 'WsLink',
    group: 'Action',
    summary: 'Text link for navigation, standalone or inline in a sentence.',
    examples: [
      WsGalleryExample('Standalone', (_) => _wrap(const [
            WsLink(label: 'View order details', onPressed: _noop),
            WsLink(label: 'Carrier website', onPressed: _noop, external: true),
            WsLink(label: 'Unavailable', onPressed: null),
          ]), height: 50),
      WsGalleryExample('Inline', (context) => Text.rich(TextSpan(
            style: Theme.of(context).textTheme.bodyMedium,
            children: const [
              TextSpan(text: 'Free returns within 30 days. Read the '),
              WidgetSpan(alignment: PlaceholderAlignment.baseline, baseline: TextBaseline.alphabetic, child: WsLink(label: 'return policy', onPressed: _noop, inline: true)),
              TextSpan(text: ' for exceptions.'),
            ],
          )), height: 50),
    ],
  ),
  WsGalleryEntry(
    name: 'WsSlidingButton',
    group: 'Action',
    summary: 'Slide-to-confirm for irreversible actions, with a keyboard alternative.',
    examples: [
      WsGalleryExample('Ready', (_) => WsSlidingButton(label: 'Slide to place order', confirmedLabel: 'Order placed', onConfirmed: _noop), height: 60),
      WsGalleryExample('Disabled', (_) => WsSlidingButton(label: 'Slide to place order', onConfirmed: _noop, enabled: false), height: 60),
    ],
  ),
  WsGalleryEntry(
    name: 'WsTile',
    group: 'Action',
    summary: 'Card-shaped option for selections, actions or navigation, laid out in a grid.',
    examples: [
      WsGalleryExample('Single selection (radio): delivery speed', (_) => const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: WsTile(label: 'Standard', paragraph: 'Thu, Nov 13', paragraph2: 'Free', icon: Icons.local_shipping_rounded, control: WsTileControl.radio, onPressed: _noop)),
            SizedBox(width: WsSpace.s200),
            Expanded(child: WsTile(label: 'Express', paragraph: 'Tomorrow by 8 pm', paragraph2: r'$9.99', icon: Icons.bolt_rounded, control: WsTileControl.radio, selected: true, onPressed: _noop)),
            SizedBox(width: WsSpace.s200),
            Expanded(child: WsTile(label: 'Same day', paragraph: 'Unavailable here', paragraph2: r'$14.99', icon: Icons.schedule_rounded, control: WsTileControl.radio, onPressed: null)),
          ]), height: 130, width: 520),
      WsGalleryExample('Multi-selection (check): add-ons', (_) => const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: WsTile(label: 'Gift wrap', paragraph: r'+$4.99', icon: Icons.redeem_rounded, control: WsTileControl.check, selected: true, onPressed: _noop)),
            SizedBox(width: WsSpace.s200),
            Expanded(child: WsTile(label: 'Gift note', paragraph: 'Free', icon: Icons.edit_note_rounded, control: WsTileControl.check, onPressed: _noop)),
            SizedBox(width: WsSpace.s200),
            Expanded(child: WsTile(label: 'Signature', paragraph: r'+$2.99', icon: Icons.draw_rounded, control: WsTileControl.check, onPressed: _noop)),
          ]), height: 110, width: 520),
      WsGalleryExample('Action and navigation tiles', (_) => const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: WsTile(label: 'Track', icon: Icons.location_on_rounded, onPressed: _noop)),
            SizedBox(width: WsSpace.s200),
            Expanded(child: WsTile(label: 'Return', icon: Icons.replay_rounded, onPressed: _noop)),
            SizedBox(width: WsSpace.s200),
            Expanded(child: WsTile(label: 'Support', icon: Icons.support_agent_rounded, control: WsTileControl.chevron, onPressed: _noop)),
          ]), height: 90, width: 520),
    ],
  ),
  WsGalleryEntry(
    name: 'WsTimedButton',
    group: 'Action',
    summary: 'Primary button that runs itself after a countdown that pauses on hover and focus.',
    examples: [
      WsGalleryExample('Counting down', (_) => const SizedBox(width: 240, child: WsTimedButton(label: 'Track order', onPressed: _noop)), height: 56),
      WsGalleryExample('Paused', (_) => const SizedBox(width: 240, child: WsTimedButton(label: 'Track order', onPressed: _noop, paused: true)), height: 56),
    ],
  ),
  WsGalleryEntry(
    name: 'WsBreadcrumbs',
    group: 'Navigation',
    summary: 'Where a page sits in the catalog, with links back up.',
    examples: [
      WsGalleryExample('Catalog path', (_) => const WsBreadcrumbs(items: [
            WsBreadcrumb('Home', onPressed: _noop),
            WsBreadcrumb('Men', onPressed: _noop),
            WsBreadcrumb('Shoes', onPressed: _noop),
            WsBreadcrumb('Running'),
          ]), height: 50),
      WsGalleryExample('Long path wraps', (_) => const WsBreadcrumbs(items: [
            WsBreadcrumb('Home', onPressed: _noop),
            WsBreadcrumb('Women', onPressed: _noop),
            WsBreadcrumb('Clothing', onPressed: _noop),
            WsBreadcrumb('Dresses', onPressed: _noop),
            WsBreadcrumb('Linen and cotton', onPressed: _noop),
            WsBreadcrumb('Linen wrap dress in sand'),
          ]), height: 92, width: 360),
    ],
  ),
  WsGalleryEntry(
    name: 'WsPageControls',
    group: 'Navigation',
    summary: 'Dots with previous and next arrows for carousels.',
    examples: [
      WsGalleryExample('First page', (_) => WsPageControls(count: 5, index: 0, onChanged: (_) {}), height: 50),
      WsGalleryExample('Middle, dots only', (_) => WsPageControls(count: 5, index: 2, onChanged: (_) {}, showArrows: false), height: 50),
    ],
  ),
];
