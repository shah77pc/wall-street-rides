import 'package:flutter/material.dart';

import '../../foundation/gallery.dart';
import '../../foundation/interaction.dart';
import '../../foundation/tokens.g.dart';
import '../action/buttons.dart';
import 'messages.dart';
import 'progress.dart';

void _noop() {}

/// Gallery entries for the 'feedback' section, in display order.
final List<WsGalleryEntry> feedbackGallery = <WsGalleryEntry>[
  WsGalleryEntry(
    name: 'WsBanner',
    group: 'Feedback & status',
    summary: 'Inline message about the page or feature it sits in; stays until dismissed or resolved.',
    examples: [
      WsGalleryExample('Tones', (_) => const Column(children: [
            WsBanner(title: 'Carrier exception', message: 'UPS is rerouting your parcel after a missed scan in Phoenix. Your ETA may change.', tone: WsTone.warning, actionLabel: 'View tracking', onAction: _noop, onDismiss: _noop),
            SizedBox(height: WsSpace.s200),
            WsBanner(message: 'Free returns on this order until Dec 12.', tone: WsTone.info, onDismiss: _noop),
            SizedBox(height: WsSpace.s200),
            WsBanner(title: 'Refund issued', message: r'$84.99 is on its way to your card. It can take 5–10 business days.', tone: WsTone.positive),
            SizedBox(height: WsSpace.s200),
            WsBanner(title: "Payment didn't go through", message: 'Update your card on Shopify to keep this order.', tone: WsTone.negative, actionLabel: 'Update payment', onAction: _noop),
            SizedBox(height: WsSpace.s200),
            WsBanner(message: r'Gift wrap is free on orders over $100.', tone: WsTone.neutral, icon: Icons.redeem_rounded),
          ]), height: 500),
    ],
  ),
  WsGalleryEntry(
    name: 'WsSystemBanner',
    group: 'Feedback & status',
    summary: 'Full-width strip pinned to the top for global states such as the live connection.',
    examples: [
      WsGalleryExample('Live connection states', (_) => const Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _ConnectionStates(),
          ]), height: 300),
    ],
  ),
  WsGalleryEntry(
    name: 'WsSnackbar',
    group: 'Feedback & status',
    summary: 'Brief confirmation of an action with one optional action; floats at the top and leaves on its own.',
    examples: [
      WsGalleryExample('With action', (_) => const Align(alignment: Alignment.topLeft, child: WsSnackbar(message: 'Removed Linen shirt from your bag', actionLabel: 'Undo', onAction: _noop)), height: 60),
      WsGalleryExample('With icon', (_) => const Align(alignment: Alignment.topLeft, child: WsSnackbar(message: 'Tracking number copied', icon: Icons.check_circle_rounded)), height: 60),
      WsGalleryExample('tapTargetSize: 48 grows the action hit area', (_) => const Align(alignment: Alignment.topLeft, child: WsSnackbar(message: 'Saved Wrap dress to your wishlist', actionLabel: 'View', onAction: _noop, tapTargetSize: 48)), height: 64),
    ],
  ),
  WsGalleryEntry(
    name: 'WsToast',
    group: 'Feedback & status',
    summary: 'Solid notification card for web and tablet with title, body, action and close.',
    examples: [
      WsGalleryExample('Stack', (_) => const WsToastStack(toasts: [
            WsToast(title: 'Out for delivery', body: 'Order #WS-10482 arrives by 8 pm.', icon: Icons.local_shipping_rounded, actionLabel: 'Track order', onAction: _noop, onClose: _noop),
            WsToast(title: 'Delivered', body: 'Left at your front door at 2:14 pm.', tone: WsTone.positive, icon: Icons.check_circle_rounded, onClose: _noop),
            WsToast(title: 'Delivery delayed', body: 'Weather in Denver. New ETA Friday.', tone: WsTone.warning, icon: Icons.schedule_rounded, onClose: _noop),
            WsToast(title: "Couldn't load your orders", body: 'Check your connection and try again.', tone: WsTone.negative, actionLabel: 'Retry', onAction: _noop, onClose: _noop),
          ]), height: 470),
      WsGalleryExample('tapTargetSize: 48 grows the action and close hit areas', (_) => const Align(alignment: Alignment.topLeft, child: WsToast(title: 'Back in stock', body: 'Steel field watch is available again.', icon: Icons.notifications_rounded, actionLabel: 'View', onAction: _noop, onClose: _noop, tapTargetSize: 48)), height: 140),
    ],
  ),
  WsGalleryEntry(
    name: 'WsTooltip',
    group: 'Feedback & status',
    summary: 'Short black label for an icon or control on hover and keyboard focus.',
    examples: [
      WsGalleryExample('Shown on hover, long press or keyboard focus', (_) => const _TooltipShown(), height: 100),
    ],
  ),
  WsGalleryEntry(
    name: 'WsPopover',
    group: 'Feedback & status',
    summary: 'Anchored panel with a title, content and actions; opens from a trigger with WsPopoverAnchor.',
    examples: [
      WsGalleryExample('Panel', (_) => const Align(alignment: Alignment.topLeft, child: WsPopover(
            title: 'Why is this an estimate?',
            onClose: _noop,
            content: Text('Carriers report scans at checkpoints, not live GPS. Between scans we estimate where your parcel is from typical travel times.'),
            actions: [WsButton(label: 'Got it', onPressed: _noop, size: WsButtonSize.small)],
          )), height: 200),
    ],
  ),
  WsGalleryEntry(
    name: 'WsProgressBar',
    group: 'Feedback & status',
    summary: 'Progress toward a goal, or an indeterminate sweep while waiting.',
    examples: [
      WsGalleryExample('Determinate', (_) => const WsProgressBar(value: 0.66, label: 'Uploading photos', valueLabel: '2 of 3'), height: 50),
      WsGalleryExample('Free-shipping goal (accent)', (_) => const WsProgressBar(value: 0.8, label: r'$10 away from free shipping', tone: WsTone.accent), height: 50),
      WsGalleryExample('Failed', (_) => const WsProgressBar(value: 0.4, label: 'Upload failed at photo 2 of 5', valueLabel: '40%', tone: WsTone.negative), height: 50),
      WsGalleryExample('Indeterminate', (_) => const WsProgressBar(label: 'Loading your orders'), height: 50),
    ],
  ),
  WsGalleryEntry(
    name: 'WsProgressCircle',
    group: 'Feedback & status',
    summary: 'Circular progress with an optional center value, in three sizes.',
    examples: [
      WsGalleryExample('Sizes', (_) => const Wrap(spacing: WsSpace.s600, crossAxisAlignment: WrapCrossAlignment.center, children: [
            WsProgressCircle(value: 0.6, size: 24),
            WsProgressCircle(value: 0.6, center: '60%'),
            WsProgressCircle(value: 2 / 3, size: 72, center: '2/3'),
            WsProgressCircle(),
          ]), height: 80),
    ],
  ),
  WsGalleryEntry(
    name: 'WsProgressSteps',
    group: 'Feedback & status',
    summary: 'How far an order is through its delivery stages; horizontal bar or vertical list, with an overdue state.',
    examples: [
      WsGalleryExample('Horizontal, in transit', (_) => const WsProgressSteps(current: 3), height: 50),
      WsGalleryExample('Horizontal, overdue', (_) => const WsProgressSteps(current: 3, overdue: true), height: 50),
      WsGalleryExample('Horizontal, delivered', (_) => const WsProgressSteps(current: 6), height: 50),
      WsGalleryExample('Vertical with captions', (_) => const WsProgressSteps(axis: Axis.vertical, current: 4, captions: {0: 'Mon, 9:41 am', 1: 'Mon, 4:10 pm', 2: 'Tue, 8:02 am', 3: 'Wed, 6:55 pm', 4: 'Today, 7:12 am'}), height: 340),
    ],
  ),
  WsGalleryEntry(
    name: 'WsPagination',
    group: 'Navigation',
    summary: 'Numbered page navigation, a compact variant, and load-more for feeds.',
    examples: [
      WsGalleryExample('Numbered', (_) => WsPagination(page: 5, pageCount: 12, onChanged: (_) {}), height: 50),
      WsGalleryExample('Few pages', (_) => WsPagination(page: 1, pageCount: 4, onChanged: (_) {}), height: 50),
      WsGalleryExample('Compact', (_) => WsPagination(page: 2, pageCount: 12, onChanged: (_) {}, compact: true), height: 50),
      WsGalleryExample('Load more', (_) => const Center(child: WsLoadMore(shown: 24, total: 214, onPressed: _noop, noun: 'products')), height: 130),
      WsGalleryExample('Load more, all shown', (_) => const Center(child: WsLoadMore(shown: 18, total: 18, onPressed: _noop, noun: 'orders')), height: 50),
    ],
  ),
];

// Every live-connection state of WsSystemBanner, stacked, for the gallery.
class _ConnectionStates extends StatelessWidget {
  const _ConnectionStates();

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        WsSystemBanner.connection(state: WsConnectionState.connecting),
        const SizedBox(height: WsSpace.s200),
        WsSystemBanner.connection(state: WsConnectionState.reconnecting, retryInSeconds: 4, onRetry: _noop),
        const SizedBox(height: WsSpace.s200),
        WsSystemBanner.connection(state: WsConnectionState.offline, onRetry: _noop),
        const SizedBox(height: WsSpace.s200),
        WsSystemBanner.connection(state: WsConnectionState.restored),
        const SizedBox(height: WsSpace.s200),
        const WsSystemBanner(message: 'Holiday orders: order by Dec 18 for delivery by Dec 24', tone: WsTone.info, icon: Icons.redeem_rounded, onPressed: _noop),
      ]);
}

// The tooltip demo shows its bubble on first frame, so the gallery and its goldens show the
// label itself rather than only the trigger.
class _TooltipShown extends StatefulWidget {
  const _TooltipShown();

  @override
  State<_TooltipShown> createState() => _TooltipShownState();
}

class _TooltipShownState extends State<_TooltipShown> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      void visit(Element e) {
        if (e is StatefulElement && e.state is TooltipState) {
          (e.state as TooltipState).ensureTooltipVisible();
          return;
        }
        e.visitChildren(visit);
      }

      context.visitChildElements(visit);
    });
  }

  @override
  Widget build(BuildContext context) => const Align(
        alignment: Alignment.topLeft,
        child: WsTooltip(
          message: 'Recenter map',
          child: WsIconButton(icon: Icons.my_location_rounded, semanticLabel: 'Recenter map', onPressed: _noop, kind: WsIconButtonKind.floating),
        ),
      );
}
