part of 'console.dart';

typedef CsvColumn = (String, Object? Function(Json));

CsvColumn csvColumn(String key, [String? label]) =>
    (label ?? key, (Json r) => r[key]);

List<CsvColumn> reportColumns(String report) => switch (report) {
  'trips' || 'earnings' => [
    csvColumn('id', 'ride_id'),
    csvColumn('status'),
    csvColumn('driver_id'),
    csvColumn('fleet_id'),
    csvColumn('vehicle_type'),
    csvColumn('distance_km'),
    csvColumn('duration_min'),
    csvColumn('fare_cents', 'gross_fare_minor_units'),
    csvColumn('currency'),
    csvColumn('created_at'),
    csvColumn('completed_at'),
    csvColumn('updated_at'),
  ],
  'drivers' => [
    csvColumn('id', 'driver_id'),
    csvColumn('name'),
    csvColumn('approved'),
    csvColumn('online'),
    (
      'fleet_id',
      (Json r) => r['fleet'] is Map ? r['fleet']['id'] : r['fleet_id'],
    ),
    (
      'vehicle_plate',
      (Json r) => r['vehicle'] is Map ? r['vehicle']['plate'] : r['plate'],
    ),
  ],
  'fleets' => [
    csvColumn('id', 'fleet_id'),
    csvColumn('name'),
    csvColumn('owner_id'),
    csvColumn('owner_name'),
    csvColumn('status'),
    csvColumn('vehicle_count'),
    csvColumn('driver_count'),
    csvColumn('created_at'),
  ],
  'vehicles' => [
    csvColumn('id', 'vehicle_id'),
    csvColumn('fleet_id'),
    csvColumn('fleet_name'),
    csvColumn('make'),
    csvColumn('model'),
    csvColumn('year'),
    csvColumn('plate'),
    csvColumn('color'),
    csvColumn('vehicle_type'),
    csvColumn('capacity'),
    csvColumn('status'),
    csvColumn('driver_id'),
  ],
  'payments' => [
    csvColumn('id', 'intent_id'),
    csvColumn('ride_id'),
    csvColumn('status'),
    csvColumn('currency'),
    csvColumn('amount_cents', 'amount_minor_units'),
    csvColumn('refunded_cents', 'refunded_minor_units'),
    csvColumn('provider'),
    csvColumn('created_at'),
    csvColumn('updated_at'),
  ],
  'audit' => [
    csvColumn('id', 'event_id'),
    csvColumn('actor_id'),
    csvColumn('action'),
    csvColumn('target_id'),
    csvColumn('created_at'),
  ],
  'support' => [
    csvColumn('id', 'ticket_id'),
    csvColumn('ride_id'),
    csvColumn('category'),
    csvColumn('status'),
    csvColumn('created_at'),
    csvColumn('updated_at'),
  ],
  'reconciliation-summary' => [
    csvColumn('currency'),
    csvColumn('completed_ride_count'),
    csvColumn('completed_fare_cents'),
    csvColumn('authorized_cents'),
    csvColumn('captured_cents'),
    csvColumn('refunded_cents'),
    csvColumn('net_captured_cents'),
    csvColumn('missing_capture_cents'),
    csvColumn('business_billed_count'),
    csvColumn('business_billed_cents'),
  ],
  'reconciliation-exceptions' => [
    csvColumn('code'),
    csvColumn('severity'),
    csvColumn('ride_id'),
    csvColumn('intent_id'),
    csvColumn('ride_status'),
    csvColumn('payment_status'),
    csvColumn('fare_cents'),
    csvColumn('payment_cents'),
    csvColumn('currency'),
    csvColumn('explanation'),
  ],
  'delivery-finance' => [
    csvColumn('delivery_id'),
    csvColumn('courier_id'),
    csvColumn('courier_name'),
    csvColumn('delivered_at'),
    csvColumn('currency'),
    csvColumn('fare_cents'),
    csvColumn('courier_earnings_cents'),
    csvColumn('platform_share_cents'),
    csvColumn('payment_status'),
    csvColumn('settled'),
  ],
  'merchant-finance' => [
    csvColumn('order_id'),
    csvColumn('store_id'),
    csvColumn('store_name'),
    csvColumn('delivered_at'),
    csvColumn('currency'),
    csvColumn('subtotal_cents'),
    csvColumn('delivery_fee_cents'),
    csvColumn('total_cents'),
    csvColumn('payment_status'),
    csvColumn('settled'),
  ],

  'merchant-stores' => [
    csvColumn('id'),
    csvColumn('name'),
    csvColumn('owner_id'),
    csvColumn('active'),
    csvColumn('open'),
    csvColumn('created_at'),
    csvColumn('updated_at'),
  ],
  'merchant-items' => [
    csvColumn('id'),
    csvColumn('store_id'),
    csvColumn('name'),
    csvColumn('category'),
    csvColumn('price_cents'),
    csvColumn('weight_kg'),
    csvColumn('available'),
    csvColumn('updated_at'),
  ],
  'merchant-orders' => [
    csvColumn('id'),
    csvColumn('store_id'),
    csvColumn('store_name'),
    csvColumn('status'),
    csvColumn('fulfillment_status'),
    csvColumn('delivery_id'),
    csvColumn('subtotal_cents'),
    csvColumn('delivery_fee_cents'),
    csvColumn('total_cents'),
    csvColumn('currency'),
    csvColumn('payment_status'),
    csvColumn('created_at'),
    csvColumn('updated_at'),
  ],

  'business-organizations' => [
    csvColumn('id'),
    csvColumn('name'),
    csvColumn('currency'),
    csvColumn('active'),
    csvColumn('period'),
    csvColumn('monthly_budget_cents'),
    csvColumn('active_member_count'),
    csvColumn('posted_cents'),
    csvColumn('reserved_cents'),
    csvColumn('used_cents'),
    csvColumn('remaining_cents'),
  ],
  'payouts' => [
    csvColumn('ride_id'),
    csvColumn('driver_id'),
    csvColumn('driver_name'),
    csvColumn('fleet_id'),
    csvColumn('fleet_name'),
    csvColumn('completed_at'),
    csvColumn('currency'),
    csvColumn('fare_cents'),
    csvColumn('driver_earnings_cents'),
    csvColumn('fleet_share_cents'),
    csvColumn('payment_status'),
    csvColumn('captured_cents'),
    csvColumn('refunded_cents'),
    csvColumn('net_captured_cents'),
    csvColumn('settled'),
  ],

  'fleet-earnings-summary' => [
    csvColumn('currency'),
    csvColumn('completed_rides'),
    csvColumn('gross_fare_cents'),
    csvColumn('driver_earnings_cents'),
    csvColumn('fleet_share_cents'),
    csvColumn('settled'),
  ],
  _ => throw ArgumentError.value(report, 'report', 'Unknown report type'),
};

extension _Reports on _AdminConsoleState {
  Widget exportButton(
    String report,
    List<Json> rows, {
    String label = 'Export CSV',
  }) => WsButton(
    label: label,
    kind: WsButtonKind.secondary,
    size: WsButtonSize.small,
    leadingIcon: Icons.download_outlined,
    onPressed: rows.isEmpty ? null : () => exportRecords(report, rows),
  );

  Future<void> exportRecords(String report, List<Json> rows) async {
    await action(() async {
      final columns = reportColumns(report);
      final result = await saveCsv(
        report,
        columns.map((c) => c.$1).toList(),
        rows.map((row) => columns.map((c) => c.$2(row)).toList()),
      );
      if (mounted && result != null) {
        showWsSnackbar(
          context,
          message: 'Exported ${rows.length} loaded records to $result.',
          icon: Icons.download_done_outlined,
        );
      }
    });
  }

  List<Json> records(dynamic data) => data is List
      ? data.whereType<Map>().map((r) => Map<String, dynamic>.from(r)).toList()
      : [];

  Widget reconciliationPage() {
    final totals = records(reconciliationData['currencies']);
    final exceptions = records(reconciliationData['discrepancies']);
    if (reconciliationData.isEmpty && loading) {
      return const AdminPanel(
        child: EmptyState(
          title: 'Loading reconciliation…',
          description: 'Comparing the local ride and payment ledgers.',
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminPanel(
          title: 'Internal reconciliation',
          subtitle: 'Snapshot: ${stamp(reconciliationData['generated_at'])}',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Simulated internal accounting only. No bank statement, merchant settlement or external payment network was accessed.',
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  const StatusBadge('test ledger'),
                  const StatusBadge('not settled'),
                  Text(
                    '${value(reconciliationData['ride_count'])} rides • ${value(reconciliationData['intent_count'])} intents',
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        AdminPanel(
          title: 'Per-currency reconciliation',
          subtitle:
              'Currency totals are never combined across different currencies.',
          trailing: exportButton('reconciliation-summary', totals),
          child: RecordTable(
            rows: totals,
            columns: [
              TableColumn('Currency', (r) => cellText(r['currency'])),
              TableColumn(
                'Completed fares',
                (r) =>
                    cellText(money(r['completed_fare_cents'], r['currency'])),
              ),
              TableColumn(
                'Uncaptured auth',
                (r) => cellText(money(r['authorized_cents'], r['currency'])),
              ),
              TableColumn(
                'Captured',
                (r) => cellText(money(r['captured_cents'], r['currency'])),
              ),
              TableColumn(
                'Refunded',
                (r) => cellText(money(r['refunded_cents'], r['currency'])),
              ),
              TableColumn(
                'Net captured',
                (r) => cellText(money(r['net_captured_cents'], r['currency'])),
              ),
              TableColumn(
                'Missing capture',
                (r) =>
                    cellText(money(r['missing_capture_cents'], r['currency'])),
              ),
              TableColumn(
                'Business internal billing',
                (r) =>
                    cellText(money(r['business_billed_cents'], r['currency'])),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        AdminPanel(
          title: 'Reconciliation exceptions',
          subtitle:
              '${value(reconciliationData['discrepancy_count'], fallback: '0')} issues. ${reconciliationData['truncated'] == true ? 'Showing the first 1,000. ' : ''}Review; no automatic correction or charge.',
          trailing: exportButton('reconciliation-exceptions', exceptions),
          child: RecordTable(
            rows: exceptions,
            emptyText:
                'No internal reconciliation exceptions found in this snapshot.',
            columns: [
              TableColumn('Severity', (r) => StatusBadge(value(r['severity']))),
              TableColumn('Issue', (r) => cellText(words(r['code']))),
              TableColumn('Ride', (r) => SelectableText(shortId(r['ride_id']))),
              TableColumn(
                'Intent',
                (r) => SelectableText(shortId(r['intent_id'])),
              ),
              TableColumn(
                'Ride status',
                (r) => StatusBadge(value(r['ride_status'])),
              ),
              TableColumn(
                'Payment status',
                (r) => StatusBadge(value(r['payment_status'])),
              ),
              TableColumn('Explanation', (r) => cellText(r['explanation'])),
            ],
          ),
        ),
      ],
    );
  }

  Widget notificationsPage() {
    final source = cache[Section.notifications] ?? [];
    String notificationState(Json row) =>
        row['read_at'] == null ? 'unread' : 'read';
    final rows = filtered(source, getStatus: notificationState);
    return AdminPanel(
      title: 'Your operational inbox',
      subtitle:
          '$unreadCount unread • ${rows.length} loaded matching records. In-app inbox only; no push or SMS.',
      trailing: WsButton(
        label: 'Mark all read',
        size: WsButtonSize.small,
        kind: WsButtonKind.secondary,
        onPressed: unreadCount == 0 || actionBusy
            ? null
            : () => action(() => mutate('POST', '/notifications/read-all')),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          toolbar(hint: 'Search notifications', states: ['unread', 'read']),
          RecordTable(
            rows: rows,
            emptyText: 'Notifications appear here as operational events occur.',
            columns: [
              TableColumn('Status', (r) => StatusBadge(notificationState(r))),
              TableColumn('Event', (r) => cellText(words(r['type']))),
              TableColumn(
                'Notification',
                (r) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    cellText(r['title']),
                    Text(
                      value(r['message']),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              TableColumn('Created', (r) => cellText(stamp(r['created_at']))),
              TableColumn('Ride', (r) => cellText(shortId(r['ride_id']))),
            ],
            actions: (r) => Wrap(
              spacing: 4,
              children: [
                WsAdminIconButton(
                  tooltip: 'View notification',
                  onPressed: () => notificationDetail(r),
                  icon: const Icon(Icons.open_in_new),
                ),
                if (r['read_at'] == null)
                  WsAdminIconButton(
                    tooltip: 'Mark read',
                    onPressed: actionBusy ? null : () => markRead(r),
                    icon: const Icon(Icons.mark_email_read_outlined),
                  ),
              ],
            ),
          ),
          if (notificationCursor != null) ...[
            const SizedBox(height: 14),
            WsButton(
              label: 'Load older notifications',
              onPressed: loading ? null : olderNotifications,
              kind: WsButtonKind.secondary,
            ),
          ],
        ],
      ),
    );
  }

  Future<void> markRead(Json r) =>
      action(() => mutate('POST', '/notifications/${id(r)}/read'));
  Future<void> notificationDetail(Json r) async {
    await showWsDialog<void>(
      context,
      builder: (ctx) => WsAdminDialog(
        title: Text(value(r['title'])),
        content: SizedBox(
          width: 430,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(value(r['message'])),
                const SizedBox(height: 16),
                detail('Type', words(r['type'])),
                detail('Created', stamp(r['created_at'])),
                if (r['ride_id'] != null)
                  detail('Ride ID', value(r['ride_id'])),
                if (r['support_id'] != null)
                  detail('Ticket ID', value(r['support_id'])),
              ],
            ),
          ),
        ),
        actions: [
          WsAdminTextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
          if (r['read_at'] == null)
            WsButton(
              label: 'Mark read',
              onPressed: () {
                Navigator.pop(ctx);
                markRead(r);
              },
            ),
        ],
      ),
    );
  }
}
