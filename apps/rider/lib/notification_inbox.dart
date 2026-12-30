part of 'main.dart';

class NotificationBell extends StatelessWidget {
  final RiderController controller;
  const NotificationBell({super.key, required this.controller});
  @override
  Widget build(BuildContext context) {
    final count = controller.unreadNotificationCount;
    final tooltip = count == null ? 'Notifications, unread count unavailable'
        : 'Notifications, $count unread${controller.notificationCountStale ? ', count may be stale' : ''}';
    return WsRiderIconButton(
      tooltip: tooltip,
      onPressed: () => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => NotificationInboxScreen(controller: controller),
      )),
      icon: WsRiderBadge(
        label: Text(count == null ? '' : count > 99 ? '99+' : '$count'),
        isLabelVisible: count != null && count > 0,
        child: Icon(count != null && count > 0 ? Icons.notifications : Icons.notifications_outlined),
      ),
    );
  }
}

class NotificationInboxScreen extends StatefulWidget {
  const NotificationInboxScreen({super.key, required this.controller});
  final RiderController controller;
  @override
  State<NotificationInboxScreen> createState() => _NotificationInboxScreenState();
}

class _NotificationInboxScreenState extends State<NotificationInboxScreen> {
  RiderController get c => widget.controller;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) c.openInbox();
    });
  }

  @override
  void dispose() {
    c.closeInbox();
    super.dispose();
  }

  Future<void> showNotice(RiderNotice notice) async {
    final read = notice.unread ? await c.markNotificationRead(notice) : true;
    if (!mounted || c.user == null) return;
    final result = await showWsRiderBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(noticeIcon(notice.type), color: ctx.ws.contentAccent, size: 36),
            const SizedBox(height: 12),
            Text(notice.title, style: Theme.of(ctx).textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(noticeDate(ctx, notice.created), style: Theme.of(ctx).textTheme.bodySmall),
            const SizedBox(height: 18),
            SelectableText(notice.message),
            if (!read) ...[
              const SizedBox(height: 12),
              const StatusBanner(message: 'This notification could not be marked read. You can retry from the inbox.', error: true),
            ],
            const SizedBox(height: 18),
            if (notice.rideId != null)
              WsRiderFilledButton.icon(
                onPressed: () => Navigator.pop(ctx, 'ride'),
                icon: const Icon(Icons.directions_car_outlined),
                label: const Text('View related trip'),
              ),
            if (notice.supportId != null)
              WsRiderOutlinedButton.icon(
                onPressed: () => Navigator.pop(ctx, 'support'),
                icon: const Icon(Icons.support_agent),
                label: const Text('View support requests'),
              ),
            Align(
              alignment: Alignment.centerRight,
              child: WsRiderTextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
            ),
          ],
        ),
      ),
    );
    if (!mounted || c.user == null) return;
    if (result == 'ride' && notice.rideId != null) {
      if(c.isBusinessUser){
        final portal=BusinessPortalState(c);
        try{
          final record=asJson(await c.api.request('GET','/business/rides/by-ride/${Uri.encodeComponent(notice.rideId!)}'));
          if(mounted&&c.user!=null)await Navigator.push(context,MaterialPageRoute(builder:(_)=>BusinessTripDetail(portal:portal,recordId:record['id'].toString(),initial:record)));
        }catch(e){if(mounted)showWsRiderToast(context,'Business trip unavailable. $e');}
        finally{portal.dispose();}
      }else{
        Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => NotificationRideDetails(controller: c, rideId: notice.rideId!),
        ));
      }
    } else if (result == 'support') {
      await c.loadAccountExtras();
      if (!mounted || c.user == null) return;
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => SupportTicketsScreen(controller: c),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: WsRiderAppBar(
        title: const Text('Notifications'),
        actions: [
          WsRiderIconButton(
            tooltip: 'Refresh notifications',
            onPressed: c.notificationLoading || c.notificationMarking ? null : () => c.refreshNotifications(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: c,
          builder: (context, _) {
            if (c.user == null) {
              return Center(child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text('Sign in to view your notifications.'),
                  const SizedBox(height: 12),
                  WsRiderFilledButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
                ]),
              ));
            }
            final count = c.unreadNotificationCount;
            final hasUnread = count != null && count > 0 || c.notifications.any((n) => n.unread);
            return contentWidth(WsRiderRefresh(
              onRefresh: () => c.refreshNotifications(),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                children: [
                  const WsRiderSectionHeader(eyebrow:'Rider / activity',title:'Your updates',subtitle:'Trip, account and support notifications.'),
                  const SizedBox(height: 5),
                  Semantics(liveRegion: true, child: Text(count == null
                      ? 'Unread count unavailable'
                      : '$count unread${c.notificationCountStale ? ' · last checked' : ''}')),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      WsRiderFilterChip(
                        label: const Text('Unread only'),
                        selected: c.unreadNotificationsOnly,
                        onSelected: c.notificationMarking ? null : (value) => c.refreshNotifications(unreadOnly: value),
                      ),
                      WsRiderOutlinedButton.icon(
                        onPressed: c.notificationMarking || !hasUnread ? null : c.markAllNotificationsRead,
                        icon: const Icon(Icons.done_all),
                        label: const Text('Mark all read'),
                      ),
                    ],
                  ),
                  if (c.notificationLoading || c.notificationMarking)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 10),
                      child: WsRiderLinearProgress(semanticsLabel: 'Loading notifications'),
                    ),
                  if (c.notificationError != null) ...[
                    const SizedBox(height: 12),
                    StatusBanner(message: c.notificationError!, error: true),
                    Align(
                      alignment: Alignment.centerRight,
                      child: WsRiderTextButton(
                        onPressed: c.notificationLoading || c.notificationMarking ? null : () => c.refreshNotifications(),
                        child: const Text('Retry'),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  if (!c.notificationsLoaded && !c.notificationLoading && c.notificationError == null)
                    const Center(child: WsRiderCircularProgress(semanticsLabel: 'Loading your inbox')),
                  if (c.notificationsLoaded && c.notifications.isEmpty)
                    EmptyPanel(
                      icon: c.unreadNotificationsOnly ? Icons.mark_email_read_outlined : Icons.notifications_none,
                      title: c.unreadNotificationsOnly ? 'All caught up' : 'No notifications yet',
                      subtitle: c.unreadNotificationsOnly ? 'There are no unread items in this view.'
                          : 'Ride updates, driver messages and support replies will appear here.',
                    ),
                  for (final notice in c.notifications)
                    NoticeCard(
                      notice: notice,
                      disabled: c.notificationMarking,
                      onOpen: () => showNotice(notice),
                      onRead: () => c.markNotificationRead(notice),
                    ),
                  if (c.nextNotificationCursor != null)
                    WsRiderTextButton.icon(
                      onPressed: c.notificationLoading || c.notificationMarking ? null : () => c.refreshNotifications(append: true),
                      icon: const Icon(Icons.expand_more),
                      label: const Text('Load older updates'),
                    ),
                  const SizedBox(height: 12),
                  Text('Updates are stored on the server and checked while the app is open. Device push notifications are not configured.',
                    style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ));
          },
        ),
      ),
    );
  }
}

class NoticeCard extends StatelessWidget {
  final RiderNotice notice;
  final bool disabled;
  final VoidCallback onOpen, onRead;
  const NoticeCard({super.key, required this.notice, required this.disabled, required this.onOpen, required this.onRead});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ws = context.ws;
    return WsRiderCard(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: disabled ? null : onOpen,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              WsRiderAvatar(
                backgroundColor: notice.unread ? ws.backgroundTertiary : ws.backgroundSecondary,
                foregroundColor: notice.unread ? ws.contentAccent : ws.contentSecondary,
                child: Icon(noticeIcon(notice.type)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(notice.title, style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: notice.unread ? FontWeight.w800 : FontWeight.w500,
                      )),
                      if (notice.unread)
                        Semantics(label: 'Unread notification', child: Text('Unread',
                          style: theme.textTheme.labelSmall?.copyWith(color: ws.contentAccent, fontWeight: FontWeight.bold))),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(notice.message, maxLines: 3, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 5),
                  Text(noticeDate(context, notice.created), style: theme.textTheme.labelSmall),
                  if (notice.unread)
                    WsRiderTextButton(
                      onPressed: disabled ? null : onRead,
                      child: const Text('Mark read'),
                    ),
                ]),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

IconData noticeIcon(String type) {
  if (type == 'ride_message') return Icons.chat_bubble_outline;
  if (type.startsWith('ride_')) return Icons.directions_car_outlined;
  if (type.startsWith('support_')) return Icons.support_agent;
  if (type.contains('payment')) return Icons.credit_card_outlined;
  if (type.contains('account')) return Icons.person_outline;
  return Icons.info_outline;
}

String noticeDate(BuildContext context, DateTime? timestamp) {
  if (timestamp == null) return 'Date unavailable';
  final value = timestamp.toLocal();
  final locale = MaterialLocalizations.of(context);
  return '${locale.formatMediumDate(value)} · ${locale.formatTimeOfDay(TimeOfDay.fromDateTime(value))}';
}

class NotificationRideDetails extends StatefulWidget {
  final RiderController controller;
  final String rideId;
  const NotificationRideDetails({super.key, required this.controller, required this.rideId});
  @override
  State<NotificationRideDetails> createState() => _NotificationRideDetailsState();
}
class _NotificationRideDetailsState extends State<NotificationRideDetails> {
  late Future<Ride> result = widget.controller.api.ride(widget.rideId);
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: WsRiderAppBar(title: const Text('Related trip')),
      body: FutureBuilder<Ride>(
        future: result,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: WsRiderCircularProgress(semanticsLabel: 'Loading related trip'));
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return Center(child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                StatusBanner(message: 'Trip details unavailable. ${snapshot.error ?? ''}', error: true),
                WsRiderTextButton(onPressed: () => setState(() => result = widget.controller.api.ride(widget.rideId)), child: const Text('Retry')),
              ]),
            ));
          }
          return ListenableBuilder(listenable: widget.controller, builder: (context, _) {
            final c = widget.controller;
            if (c.user == null) return const Center(child: Text('Please sign in to access this trip.'));
            final matching = c.rides.where((ride) => ride.id == widget.rideId);
            return ActiveRideScreen(
              controller: c,
              ride: matching.isNotEmpty ? matching.first : snapshot.data!,
              detailsOnly: true,
            );
          });
        },
      ),
    );
  }
}
