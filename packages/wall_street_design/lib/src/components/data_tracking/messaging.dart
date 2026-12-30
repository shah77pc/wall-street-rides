import 'package:flutter/material.dart';

import '../../foundation/interaction.dart';
import '../../foundation/theme.dart';
import '../../foundation/tokens.g.dart';
import '../data_display/data_display_widgets.dart';
import '../data_display/display_helpers.dart';

/// Who sent a [WsMessageBubble].
enum WsSender {
  /// The shopper; right-aligned, solid `content-primary`.
  customer,

  /// A human support agent; left-aligned with their avatar.
  agent,

  /// The Wall Street Assistant, which answers order questions from tracking data before handing
  /// off to a person.
  assistant,
}

/// Delivery state of the customer's own message.
enum WsReceipt {
  /// On its way: a clock.
  sending,

  /// Delivered to support: one check.
  sent,

  /// Seen by support: two checks in `content-primary`.
  read,

  /// Not delivered: "Not sent." with a retry.
  failed,
}

/// A support chat message. The customer's messages sit right on solid `content-primary`; agents and
/// the assistant sit left on `background-tertiary` with an avatar and name. Bubbles use
/// `radius-300` with a small tail corner toward the sender. Shows time, receipts, an optional
/// attachment (such as an order card) and a retry when sending failed.
class WsMessageBubble extends StatelessWidget {
  /// Creates a message.
  const WsMessageBubble({super.key, required this.from, required this.text, this.time, this.name, this.receipt, this.onRetry, this.attachment, this.showAvatar = true});

  /// Customer, agent or assistant.
  final WsSender from;

  /// The message, in `paragraph-medium`.
  final String text;

  /// "2:14 pm".
  final String? time;

  /// Sender name for agents: "Maya". The assistant is named automatically.
  final String? name;

  /// Customer messages only.
  final WsReceipt? receipt;

  /// Called from the failed state's "Retry".
  final VoidCallback? onRetry;

  /// Shown under the text, e.g. a [WsOrderAttachment].
  final Widget? attachment;

  /// Hide for consecutive messages from the same sender.
  final bool showAvatar;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final mine = from == WsSender.customer;
    final failed = receipt == WsReceipt.failed;
    // A blank agent name reads and renders as no name.
    final who = from == WsSender.assistant ? 'Wall Street Assistant' : wsNonBlank(name);
    final bubble = Container(
      constraints: const BoxConstraints(maxWidth: 300),
      padding: const EdgeInsets.symmetric(horizontal: WsSpace.s300, vertical: WsSpace.s200),
      decoration: BoxDecoration(
        color: mine ? (failed ? c.backgroundTertiary : c.contentPrimary) : c.backgroundTertiary,
        border: failed ? Border.all(color: c.negative) : null,
        // Directional, so the tail corner follows the sender's side in right-to-left layouts too.
        borderRadius: BorderRadiusDirectional.only(
          topStart: const Radius.circular(WsRadius.r300),
          topEnd: const Radius.circular(WsRadius.r300),
          bottomStart: Radius.circular(mine ? WsRadius.r300 : WsRadius.r100),
          bottomEnd: Radius.circular(mine ? WsRadius.r100 : WsRadius.r300),
        ),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        // Name and text are read in the message's own label; the attachment keeps its semantics so it
        // stays reachable and tappable with a screen reader.
        if (!mine && who != null && showAvatar) ...[
          ExcludeSemantics(child: Text(who, style: WsType.labelSmall.copyWith(color: c.contentSecondary))),
          const SizedBox(height: WsSpace.s0),
        ],
        ExcludeSemantics(child: Text(text, style: WsType.paragraphMedium.copyWith(color: mine && !failed ? c.backgroundPrimary : c.contentPrimary))),
        if (attachment != null) ...[const SizedBox(height: WsSpace.s200), attachment!],
      ]),
    );
    final meta = Row(mainAxisSize: MainAxisSize.min, children: [
      if (failed) ...[
        Icon(Icons.error_rounded, size: 14, color: c.negative),
        const SizedBox(width: WsSpace.s100),
        // Flexible so large text wraps instead of overflowing; "not sent" is already in the label.
        Flexible(child: ExcludeSemantics(child: Text('Not sent.', style: WsType.paragraphXsmall.copyWith(color: c.negative)))),
        // An underlined SemiBold action with a full 44px target.
        if (onRetry != null)
          WsPressable(
            onPressed: onRetry,
            semanticLabel: 'Retry sending',
            excludeSemantics: true,
            borderRadius: BorderRadius.circular(WsRadius.r100),
            builder: (context, s) {
              final fg = s.active ? c.contentSecondary : c.contentPrimary;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: WsSpace.s100),
                child: Text(
                  'Retry',
                  style: WsType.paragraphXsmall.copyWith(
                    color: fg,
                    fontWeight: FontWeight.w600,
                    fontVariations: const [FontVariation('wght', 600)],
                    decoration: TextDecoration.underline,
                    decorationColor: fg,
                  ),
                ),
              );
            },
          ),
      ] else ...[
        // A blank time shows nothing, as it reads nothing in the label.
        if (wsNonBlank(time) != null) Flexible(child: Text(time!, style: WsType.paragraphXsmall.copyWith(color: c.contentSecondary))),
        if (mine && receipt != null) ...[
          const SizedBox(width: WsSpace.s100),
          Icon(
            switch (receipt!) { WsReceipt.sending => Icons.schedule_rounded, WsReceipt.sent => Icons.done_rounded, WsReceipt.read => Icons.done_all_rounded, WsReceipt.failed => Icons.error_rounded },
            size: 14,
            color: receipt == WsReceipt.read ? c.contentPrimary : c.contentSecondary,
          ),
        ],
      ],
    ]);
    final receiptWord = switch (receipt) { WsReceipt.sending => 'sending', WsReceipt.sent => 'sent', WsReceipt.read => 'read', WsReceipt.failed => 'not sent', null => null };
    return Semantics(
      container: true,
      liveRegion: !mine,
      label: wsJoinLabel([mine ? 'You' : (who ?? 'Support'), text, time, receiptWord]),
      child: Padding(
        padding: const EdgeInsets.only(bottom: WsSpace.s200),
        child: Row(
          mainAxisAlignment: mine ? MainAxisAlignment.end : MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (!mine) ...[
              // The sender is already named in the message's label.
              ExcludeSemantics(
                child: SizedBox(
                  width: 32,
                  child: showAvatar
                      ? (from == WsSender.assistant ? const WsAvatar(icon: Icons.route_rounded, size: WsAvatarSize.small) : WsAvatar(name: who, size: WsAvatarSize.small, status: WsAvatarStatus.online))
                      : null,
                ),
              ),
              const SizedBox(width: WsSpace.s200),
            ],
            Flexible(
              child: Column(crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                bubble,
                const SizedBox(height: WsSpace.s100),
                // Only the failed state's Retry stays reachable; time and receipt are already in the label.
                ExcludeSemantics(excluding: !(failed && onRetry != null), child: meta),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}

/// A compact order card for chat: the product's color, the order number and its live status.
class WsOrderAttachment extends StatelessWidget {
  /// Creates an order card for chat.
  const WsOrderAttachment({super.key, required this.orderNumber, required this.title, required this.status, required this.designColor, this.onPressed});

  /// "#WS-10482".
  final String orderNumber;

  /// "Trail runner 2 and 1 more".
  final String title;

  /// "Out for delivery · Arrives by 8 pm".
  final String status;

  /// The first item's design color, shown as its thumbnail.
  final Color designColor;

  /// Opens the order; adds a chevron.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    return WsPressable(
      onPressed: onPressed,
      // Blank fields drop out instead of leaving stray commas.
      semanticLabel: wsJoinLabel([if (wsNonBlank(orderNumber) != null) 'Order $orderNumber' else 'Order', title, status]),
      // Without onPressed it's a plain card, not a disabled button.
      button: onPressed != null,
      excludeSemantics: true,
      borderRadius: BorderRadius.circular(WsRadius.r300),
      builder: (context, s) => AnimatedContainer(
        duration: context.wsDuration(WsDuration.fast),
        curve: WsEasing.standard,
        padding: const EdgeInsets.all(WsSpace.s200),
        decoration: BoxDecoration(color: c.backgroundPrimary, borderRadius: BorderRadius.circular(WsRadius.r300), border: Border.all(color: s.active ? c.borderInput : c.borderOpaque)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 40, height: 40, decoration: BoxDecoration(color: designColor, borderRadius: BorderRadius.circular(WsRadius.r200))),
          const SizedBox(width: WsSpace.s300),
          Flexible(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(wsNonBlank(orderNumber) != null ? 'Order $orderNumber' : 'Order', maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.labelSmall.copyWith(color: c.contentPrimary)),
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.paragraphXsmall.copyWith(color: c.contentSecondary)),
              Text(status, maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.paragraphXsmall.copyWith(color: c.contentPrimary)),
            ]),
          ),
          if (onPressed != null) ...[const SizedBox(width: WsSpace.s200), Icon(Icons.chevron_right_rounded, size: 20, color: c.contentSecondary)],
        ]),
      ),
    );
  }
}

/// Three dots that rise in turn while someone types, with "Maya is typing" beside them. Static
/// under reduced motion.
class WsTypingIndicator extends StatefulWidget {
  /// Creates a typing indicator for [name].
  const WsTypingIndicator({super.key, this.name = 'Support'});

  /// Who is typing: "Maya". Blank reads "Support".
  final String name;

  @override
  State<WsTypingIndicator> createState() => _WsTypingIndicatorState();
}

class _WsTypingIndicatorState extends State<WsTypingIndicator> with SingleTickerProviderStateMixin {
  // One 1200ms cycle: each of the three dots rises for a third of it.
  late final AnimationController _t = AnimationController(vsync: this, duration: WsDuration.moderate * 4);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.wsReduceMotion) {
      // Back to rest, so dots don't freeze mid-rise when reduce motion turns on while typing.
      _t.value = 0;
    } else if (!_t.isAnimating) {
      _t.repeat();
    }
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final typing = '${wsNonBlank(widget.name) ?? 'Support'} is typing';
    return Semantics(
      container: true,
      liveRegion: true,
      label: typing,
      excludeSemantics: true,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          // 38px tall, the height of a one-line message bubble, so the reply lands where it waited.
          padding: const EdgeInsets.symmetric(horizontal: WsSpace.s300, vertical: WsSpace.s400),
          decoration: BoxDecoration(color: c.backgroundTertiary, borderRadius: BorderRadius.circular(WsRadius.r300)),
          child: AnimatedBuilder(
            animation: _t,
            builder: (context, _) => Row(mainAxisSize: MainAxisSize.min, children: [
              for (var i = 0; i < 3; i++) ...[
                if (i > 0) const SizedBox(width: WsSpace.s100),
                Transform.translate(
                  offset: Offset(0, -3 * _bump(_t.value, i)),
                  child: Container(width: 6, height: 6, decoration: BoxDecoration(color: c.contentSecondary.withValues(alpha: 0.5 + 0.5 * _bump(_t.value, i)), shape: BoxShape.circle)),
                ),
              ],
            ]),
          ),
        ),
        const SizedBox(width: WsSpace.s200),
        // Flexible so a long name or large text wraps instead of overflowing.
        Flexible(child: Text(typing, style: WsType.paragraphXsmall.copyWith(color: c.contentSecondary))),
      ]),
    );
  }

  // Each dot rises for a third of the cycle, one after another.
  double _bump(double t, int i) {
    final phase = (t * 3 - i).clamp(0.0, 1.0);
    return phase < 0.5 ? phase * 2 : (1 - phase) * 2;
  }
}
