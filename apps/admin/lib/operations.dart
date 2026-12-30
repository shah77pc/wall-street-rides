part of 'console.dart';

extension _Operations on _AdminConsoleState {
  Widget overview() {
    final rows = cache[Section.overview] ?? [];
    final activeRows = rows.where(active).toList();
    final completed = rows.where((r) => r['status'] == 'completed').toList();
    final revenue = dashboard['revenue_cents'] ?? dashboard['gross_fare_cents'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WsAdminPulse(
          heading: admin ? 'Network operations' : 'Fleet operations',
          caption:
              'Wall Street Rides · live operations snapshot from the local API',
          value: value(dashboard['active_rides'] ?? activeRows.length),
          valueLabel: 'Active trips',
          statusLabel: admin ? 'ADMIN WORKSPACE' : 'FLEET WORKSPACE',
          metrics: [
            ('Drivers online', value(dashboard['online_drivers'])),
            (
              'Completed trips',
              value(dashboard['completed_rides'] ?? completed.length),
            ),
            (
              'Gross ride fares',
              money(revenue, dashboard['currency'] ?? 'USD'),
            ),
          ],
        ),
        const SizedBox(height: WsSpace.s400),
        AdminPanel(
          title: 'Network resources',
          subtitle: 'Registered fleet assets and work queues',
          child: grid([
            if (admin)
              MetricTile(
                label: 'Rider accounts',
                onPressed: () => select(Section.users),
                data: value(dashboard['rider_count']),
                icon: Icons.people_outline,
              ),
            MetricTile(
              label: 'Drivers',
              onPressed: () => select(Section.drivers),
              data: value(dashboard['driver_count']),
              icon: Icons.badge_outlined,
            ),
            MetricTile(
              label: 'Fleet vehicles',
              onPressed: () => select(Section.vehicles),
              data: value(dashboard['vehicle_count']),
              icon: Icons.directions_car_outlined,
            ),
            MetricTile(
              label: 'Fleets',
              onPressed: () => select(Section.fleets),
              data: value(dashboard['fleet_count']),
              icon: Icons.business_outlined,
            ),
            if (admin)
              MetricTile(
                label: 'Open tickets',
                onPressed: () => select(Section.support),
                data: value(dashboard['open_tickets']),
                icon: Icons.support_agent_outlined,
              ),
          ]),
        ),
        const SizedBox(height: WsSpace.s400),
        LayoutBuilder(
          builder: (context, constraints) {
            final map = AdminPanel(
              title: 'Dispatch positions',
              subtitle:
                  'Actual available trip coordinates · offline schematic, not street navigation',
              child: ClipRRect(
                borderRadius: BorderRadius.circular(WsRadius.r300),
                child: Stack(
                  children: [
                    RideMap(
                      key: ValueKey(activeRows.map((r) => r['id']).join('|')),
                      markers: activeMarkers(activeRows),
                      height: 268,
                      interactive: false,
                      simulatedRoute: true,
                    ),
                    if (activeRows.isEmpty)
                      Positioned.fill(
                        child: Center(
                          child: WsCard(
                            variant: WsCardVariant.filled,
                            child: Text(
                              'No active trips',
                              style: WsType.labelMedium.copyWith(
                                color: context.ws.contentSecondary,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
            final statuses = AdminPanel(
              title: 'Trip status',
              subtitle: 'Distribution of actual ride records',
              child: Column(
                children: [
                  for (final s in [
                    'requested',
                    'accepted',
                    'arrived',
                    'in_progress',
                    'completed',
                    'cancelled',
                  ])
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: WsSpace.s100,
                      ),
                      child: WsProgressBar(
                        label: words(s),
                        valueLabel: rows
                            .where((r) => r['status'] == s)
                            .length
                            .toString(),
                        value: rows.isEmpty
                            ? 0
                            : rows.where((r) => r['status'] == s).length /
                                  rows.length,
                        tone: s == 'completed'
                            ? WsTone.positive
                            : s == 'cancelled'
                            ? WsTone.negative
                            : s == 'requested'
                            ? WsTone.warning
                            : WsTone.accent,
                      ),
                    ),
                ],
              ),
            );
            return constraints.maxWidth >= 760
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 3, child: map),
                      const SizedBox(width: WsSpace.s400),
                      Expanded(flex: 2, child: statuses),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      map,
                      const SizedBox(height: WsSpace.s400),
                      statuses,
                    ],
                  );
          },
        ),
        const SizedBox(height: WsSpace.s400),

        AdminPanel(
          title: 'Active trips',
          subtitle: 'Live operational records',
          trailing: WsButton(
            label: 'View dispatch',
            kind: WsButtonKind.secondary,
            size: WsButtonSize.small,
            onPressed: () => select(Section.rides),
          ),
          child: RecordTable(
            rows: activeRows.take(6).toList(),
            columns: rideColumns(),
            emptyText: 'There are no active rides right now.',
          ),
        ),
      ],
    );
  }

  List<RideMarker> activeMarkers(List<Json> rows) {
    final markers = <RideMarker>[];
    for (final ride in rows) {
      for (final (key, kind, label) in [
        ('pickup', RideMarkerKind.pickup, 'Pickup'),
        ('dropoff', RideMarkerKind.dropoff, 'Drop-off'),
        ('driver_location', RideMarkerKind.driver, 'Driver'),
      ]) {
        final raw = ride[key];
        if (raw is Map) {
          try {
            final point = GeoPoint.fromJson(Map<String, dynamic>.from(raw));
            markers.add(
              RideMarker(
                id: '${id(ride)}-$key',
                point: point,
                label: '$label ${shortId(ride['id'])}',
                kind: kind,
              ),
            );
          } on FormatException {
            /* Missing coordinates are not fabricated. */
          }
        }
      }
    }
    return markers;
  }

  List<TableColumn> rideColumns() => [
    TableColumn('Trip', (r) => cellText(shortId(r['id']))),
    TableColumn(
      'Route',
      (r) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(location(r['pickup']), overflow: TextOverflow.ellipsis),
          Text(
            '→ ${location(r['dropoff'])}',
            style: Theme.of(context).textTheme.bodySmall,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    ),
    TableColumn(
      'Rider',
      (r) => cellText(r['rider_name'] ?? shortId(r['rider_id'])),
    ),
    TableColumn(
      'Driver',
      (r) => cellText(r['driver_name'] ?? shortId(r['driver_id'])),
    ),
    TableColumn('Status', (r) => StatusBadge(state(r))),
    TableColumn(
      'Fare',
      (r) => cellText(money(r['fare_cents'], r['currency'])),
      numeric: true,
    ),
    TableColumn(
      'Updated',
      (r) => cellText(stamp(r['updated_at']), secondary: true),
    ),
  ];
  Widget rides() {
    final rows = filtered(cache[Section.rides] ?? [], getStatus: state);
    return AdminPanel(
      title: 'All trips',
      trailing: exportButton('trips', rows),
      subtitle: '${rows.length} matching records',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          toolbar(
            hint: 'Search trip, rider or address',
            states: [
              'requested',
              'accepted',
              'arrived',
              'in_progress',
              'completed',
              'cancelled',
            ],
          ),
          RecordTable(
            rows: rows,
            columns: rideColumns(),
            actions: (r) => Wrap(
              spacing: 5,
              children: [
                WsAdminIconButton(
                  tooltip: 'Open trip details',
                  onPressed: () => rideDetail(r),
                  icon: const Icon(Icons.open_in_new, size: 20),
                ),
                if (admin && active(r))
                  WsAdminIconButton(
                    tooltip: 'Cancel trip',
                    onPressed: actionBusy ? null : () => cancelRide(r),
                    icon: Icon(
                      Icons.cancel_outlined,
                      size: 20,
                      color: context.ws.negative,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  double rideProgress(String status) => switch (status) {
    'requested' => .2,
    'accepted' => .4,
    'arrived' => .6,
    'in_progress' => .8,
    'completed' => 1,
    _ => 0,
  };
  Future<void> rideDetail(Json ride) async {
    List<Json>? events;
    String? issue;
    try {
      events = await api.rows('/rides/${id(ride)}/events');
    } catch (e) {
      issue = e.toString();
    }
    if (!mounted) return;
    final pos = ride['driver_location'];
    await showWsDialog<void>(
      context,
      builder: (context) => WsAdminDialog(
        title: Text('Trip ${shortId(ride['id'])}'),
        content: SizedBox(
          width: 580,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                StatusBadge(state(ride)),
                const SizedBox(height: WsSpace.s200),
                if (ride['status'] != 'cancelled')
                  WsProgressBar(
                    label: words(ride['status']),
                    value: rideProgress(value(ride['status'])),
                    tone: WsTone.accent,
                  ),
                const SizedBox(height: 16),
                detail('Pickup', location(ride['pickup'])),
                detail('Drop-off', location(ride['dropoff'])),
                detail('Rider', value(ride['rider_name'])),
                detail('Driver', value(ride['driver_name'])),
                detail('Vehicle class', words(ride['vehicle_type'])),
                detail('Fare', money(ride['fare_cents'], ride['currency'])),
                detail(
                  'Estimated distance',
                  '${value(ride['distance_km'])} km',
                ),
                detail(
                  'Driver position',
                  pos is Map ? '${pos['lat']}, ${pos['lng']}' : 'Not available',
                ),
                const SizedBox(height: 14),
                Text(
                  'Lifecycle events',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                if (issue != null) Text('Event log unavailable: $issue'),
                if (events != null)
                  ...events.map(
                    (e) => WsListItem(
                      leadingIcon: Icons.radio_button_checked,
                      title: words(
                        e['status'] ??
                            e['event'] ??
                            e['action'] ??
                            e['to_status'],
                      ),
                      subtitle: stamp(e['created_at'] ?? e['timestamp']),
                    ),
                  ),
                if (events != null && events.isEmpty)
                  const Text('No recorded events.'),
              ],
            ),
          ),
        ),
        actions: [
          WsAdminTextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> cancelRide(Json r) async {
    await editFields(
      context,
      title: 'Cancel this trip?',
      subtitle:
          'The rider and driver will see the trip status change. This cannot be undone.',
      fields: [const FieldSpec('reason', 'Operational reason')],
      action: 'Cancel trip',
      onSubmit: (body) => mutate('POST', '/rides/${id(r)}/cancel', body: body),
    );
  }

  Widget finance() {
    final completed = financeRides
        .where((r) => r['status'] == 'completed')
        .toList();
    final fares = completed.fold<num>(
      0,
      (sum, r) => sum + (r['fare_cents'] as num? ?? 0),
    );
    final captured = paymentRows
        .where(
          (r) => [
            'captured',
            'partially_refunded',
            'refunded',
          ].contains(r['status']),
        )
        .toList();
    final gross = captured.fold<num>(
      0,
      (sum, r) => sum + (r['amount_cents'] as num? ?? 0),
    );
    final refunds = captured.fold<num>(
      0,
      (sum, r) => sum + (r['refunded_cents'] as num? ?? 0),
    );
    final currency = completed.isNotEmpty
        ? completed.first['currency']
        : captured.isNotEmpty
        ? captured.first['currency']
        : dashboard['currency'] ?? 'USD';
    final multipleCurrencies =
        {
          ...completed.map((r) => r['currency']),
          ...captured.map((r) => r['currency']),
        }.length >
        1;
    String summaryMoney(num n) =>
        multipleCurrencies ? 'Mixed currency' : money(n, currency);
    final rows = filtered(paymentRows, getStatus: state);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminPanel(
          child: Row(
            children: [
              Icon(Icons.info_outline, color: context.ws.contentAccent),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Test-mode accounting. Gross fares are service estimates. No bank payouts or real card charges are executed.',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        grid([
          MetricTile(
            label: 'Completed gross fares',
            data: summaryMoney(fares),
            icon: Icons.receipt_long_outlined,
            footnote: 'Actual completed ride records',
          ),
          if (admin) ...[
            MetricTile(
              label: 'Captured test payments',
              data: summaryMoney(gross),
              icon: Icons.credit_card_outlined,
              footnote: 'Simulated payment capture',
            ),
            MetricTile(
              label: 'Refunded test value',
              data: summaryMoney(refunds),
              icon: Icons.undo,
              footnote: 'Simulated refunds',
            ),
            MetricTile(
              label: 'Net captured test value',
              data: summaryMoney(gross - refunds),
              icon: Icons.account_balance_wallet_outlined,
              footnote: 'Captured minus refunded',
            ),
          ] else ...[
            MetricTile(
              label: 'Estimated driver earnings',
              data: money(dashboard['driver_earnings_cents'], currency),
              icon: Icons.payments_outlined,
              footnote: 'Not a settled payout',
            ),
            MetricTile(
              label: 'Estimated fleet share',
              data: money(dashboard['fleet_share_cents'], currency),
              icon: Icons.account_balance_outlined,
              footnote: 'Not a settled payout',
            ),
          ],
        ]),
        if (admin) ...[
          const SizedBox(height: 18),
          AdminPanel(
            title: 'Payment ledger',
            trailing: exportButton('payments', rows),
            subtitle:
                'Authorized, captured and refunded test-mode transactions',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                toolbar(
                  hint: 'Search payment or ride ID',
                  states: [
                    'authorized',
                    'captured',
                    'partially_refunded',
                    'refunded',
                  ],
                ),
                RecordTable(
                  rows: rows,
                  columns: [
                    TableColumn('Payment', (r) => cellText(shortId(r['id']))),
                    TableColumn('Trip', (r) => cellText(shortId(r['ride_id']))),
                    TableColumn('Status', (r) => StatusBadge(state(r))),
                    TableColumn(
                      'Amount',
                      (r) => cellText(money(r['amount_cents'], r['currency'])),
                    ),
                    TableColumn(
                      'Refunded',
                      (r) =>
                          cellText(money(r['refunded_cents'], r['currency'])),
                    ),
                    TableColumn(
                      'Provider',
                      (r) => cellText(words(r['provider'])),
                    ),
                    TableColumn(
                      'Updated',
                      (r) => cellText(stamp(r['updated_at'])),
                    ),
                  ],
                  actions: (r) => Wrap(
                    spacing: 4,
                    children: [
                      if (r['status'] == 'authorized')
                        WsAdminIconButton(
                          tooltip: 'Capture test payment',
                          onPressed: () => capture(r),
                          icon: const Icon(Icons.check_circle_outline),
                        ),
                      if (r['status'] != 'authorized')
                        WsAdminIconButton(
                          tooltip: 'View receipt',
                          onPressed: () => receipt(r),
                          icon: const Icon(Icons.receipt_long_outlined),
                        ),
                      if ([
                        'captured',
                        'partially_refunded',
                      ].contains(r['status']))
                        WsAdminIconButton(
                          tooltip: 'Refund test payment',
                          onPressed: () => refund(r),
                          icon: const Icon(Icons.undo),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 18),
        if (!admin)
          AdminPanel(
            title: 'Fleet earnings report',
            subtitle:
                'Export scoped gross fare and estimated fleet/driver earnings—not a settlement.',
            trailing: exportButton(
              'fleet-earnings-summary',
              dashboard.isEmpty ? [] : [dashboard],
            ),
            child: const Text('Amounts are estimates from completed trips.'),
          ),
        if (!admin) const SizedBox(height: 18),

        AdminPanel(
          title: 'Completed ride earnings',
          trailing: exportButton('earnings', completed),
          subtitle:
              'Gross fare by trip, before any actual payout or settlement',
          child: RecordTable(rows: completed, columns: rideColumns()),
        ),
      ],
    );
  }

  Future<void> capture(Json r) async {
    if (!await confirmAction(
      context,
      'Capture test payment?',
      'The ride must be complete. This updates the simulated ledger only.',
      'Capture',
    )) {
      return;
    }
    if (!mounted) return;
    final key = secureActionKey('capture', id(r));
    await action(
      () => mutate('POST', '/payments/intents/${id(r)}/capture', key: key),
    );
  }

  Future<void> receipt(Json r) async {
    await action(() async {
      final rec = await api.object('/payments/intents/${id(r)}/receipt');
      if (!mounted) return;
      await showWsDialog<void>(
        context,
        builder: (context) => WsAdminDialog(
          title: const Text('Test payment receipt'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                detail('Receipt', value(rec['receipt_id'])),
                detail('Trip', value(rec['ride_id'])),
                detail('Charged', money(rec['charged_cents'], rec['currency'])),
                detail(
                  'Refunded',
                  money(rec['refunded_cents'], rec['currency']),
                ),
                detail('Net', money(rec['net_cents'], rec['currency'])),
                detail('Provider', value(rec['provider'])),
                const SizedBox(height: 12),
                const Text('This is not proof of a real payment.'),
              ],
            ),
          ),
          actions: [
            WsAdminTextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    });
  }

  Future<void> refund(Json r) async {
    final available =
        (r['amount_cents'] as num? ?? 0) - (r['refunded_cents'] as num? ?? 0);
    final key = secureActionKey('refund', id(r));
    await editFields(
      context,
      title: 'Refund test payment',
      subtitle:
          'Available: ${money(available, r['currency'])}. Enter the amount in cents. No actual funds will move.',
      fields: [
        FieldSpec(
          'amount_cents',
          'Refund amount (cents)',
          initial: available.toInt().toString(),
          number: true,
        ),
      ],
      action: 'Issue test refund',
      onSubmit: (body) => mutate(
        'POST',
        '/payments/intents/${id(r)}/refund',
        body: body,
        key: key,
      ),
    );
  }

  Widget pricingPage() => AdminPanel(
    title: 'Fare configuration',
    subtitle: 'Published server policy; changes affect future estimates only.',
    trailing: pricing.isEmpty
        ? null
        : WsButton(
            label: 'Edit fare policy',
            onPressed: editPricing,
            leadingIcon: Icons.edit_outlined,
          ),
    child: pricing.isEmpty
        ? const EmptyState(
            title: 'Fare configuration unavailable',
            description:
                'Refresh when the backend fare settings are available.',
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final entry in pricing.entries)
                detail(words(entry.key), value(entry.value)),
            ],
          ),
  );
  Future<void> editPricing() async {
    final integerKeys = [
      'base_cents',
      'per_km_cents',
      'per_min_cents',
      'minimum_cents',
    ];
    final decimalKeys = ['xl_multiplier', 'premium_multiplier'];
    await editFields(
      context,
      title: 'Edit fare policy',
      subtitle:
          'Enter prices in cents and class multipliers as decimal numbers. Future ride estimates use the new policy.',
      fields: [
        for (final k in integerKeys)
          FieldSpec(
            k,
            words(k),
            number: true,
            allowZero: k != 'minimum_cents',
            initial: value(pricing[k], fallback: '0'),
          ),
        for (final k in decimalKeys)
          FieldSpec(k, words(k), initial: value(pricing[k], fallback: '1.0')),
      ],
      onSubmit: (body) {
        for (final k in decimalKeys) {
          final v = double.tryParse(body[k].toString());
          if (v == null || !v.isFinite || v <= 0) {
            throw const ApiException('Enter positive decimal multipliers.');
          }
          body[k] = v;
        }
        return mutate('PATCH', '/admin/pricing', body: body);
      },
    );
  }

  Widget support() {
    final rows = filtered(cache[Section.support] ?? [], getStatus: state);
    return AdminPanel(
      title: 'Support ticket queue',
      trailing: exportButton('support', rows),
      subtitle:
          '${rows.length} matching records · Safety tickets are not emergency dispatch.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          toolbar(
            hint: 'Search ticket, category or trip',
            states: ['open', 'resolved'],
          ),
          RecordTable(
            rows: rows,
            columns: [
              TableColumn('Ticket', (r) => cellText(shortId(r['id']))),
              TableColumn('Subject', (r) => cellText(r['subject'])),
              TableColumn('Category', (r) => StatusBadge(value(r['category']))),
              TableColumn('Status', (r) => StatusBadge(state(r))),
              TableColumn('Ride', (r) => cellText(shortId(r['ride_id']))),
              TableColumn('Created', (r) => cellText(stamp(r['created_at']))),
            ],
            actions: (r) => WsButton(
              label: 'Review',
              size: WsButtonSize.small,
              kind: WsButtonKind.secondary,
              onPressed: () => editTicket(r),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> editTicket(Json r) async {
    await editFields(
      context,
      title: value(r['subject']),
      subtitle: '${words(r['category'])} ticket\n\n${value(r['message'])}',
      fields: [
        FieldSpec(
          'response',
          'Response to customer',
          initial: value(r['response'], fallback: ''),
          multiline: true,
          required: false,
        ),
        FieldSpec(
          'status',
          'Ticket status',
          initial: value(r['status'], fallback: 'open'),
          options: const {'open': 'Open', 'resolved': 'Resolved'},
        ),
      ],
      onSubmit: (body) =>
          mutate('PATCH', '/admin/support/${id(r)}', body: body),
    );
  }

  Widget audit() {
    final rows = filtered(cache[Section.audit] ?? []);
    return AdminPanel(
      title: 'Operational audit trail',
      trailing: exportButton('audit', rows),
      subtitle: 'Server-recorded operational events',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          toolbar(hint: 'Search action, actor or record'),
          RecordTable(
            rows: rows,
            columns: [
              TableColumn(
                'When',
                (r) => cellText(stamp(r['created_at'] ?? r['timestamp'])),
              ),
              TableColumn(
                'Action',
                (r) => cellText(words(r['action'] ?? r['event'])),
              ),
              TableColumn(
                'Actor',
                (r) => cellText(r['actor_name'] ?? r['actor_id']),
              ),
              TableColumn(
                'Record',
                (r) => cellText(shortId(r['target_id'] ?? r['entity_id'])),
              ),
              TableColumn(
                'Detail',
                (r) => cellText(r['detail'] ?? r['metadata']),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
