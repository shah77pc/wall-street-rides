part of 'console.dart';

extension _OperatorWorkspaces on _AdminConsoleState {
  Widget financeWorkspace() {
    final rows = filtered(paymentRows, getStatus: state);
    final currency = dashboard['currency'] ?? 'USD';
    final count = dashboard['completed_ride_count'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WsAdminPulse(
          heading: 'Financial operations',
          caption: 'Authorized read-only internal accounting workspace',
          value: value(count),
          valueLabel: 'Completed rides',
          statusLabel: 'TEST FUNDS · NOT SETTLED',
          metrics: [
            ('Gross ride fares', money(dashboard['fare_cents'], currency)),
            (
              'Net test capture',
              money(dashboard['net_captured_cents'], currency),
            ),
            (
              'Estimated driver earnings',
              money(dashboard['driver_earnings_cents'], currency),
            ),
          ],
        ),
        const SizedBox(height: WsSpace.s400),
        const WsBanner(
          title: 'Read-only financial access',
          message:
              'Review test charges, reconciliation and estimated payouts. This role cannot refund, transfer funds or manage customer accounts.',
          tone: WsTone.info,
        ),
        const SizedBox(height: WsSpace.s400),
        grid([
          MetricTile(
            label: 'Captured test value',
            onPressed: () => select(Section.reconciliation),
            data: money(dashboard['captured_cents'], currency),
            icon: Icons.credit_card_outlined,
          ),
          MetricTile(
            label: 'Refunded test value',
            onPressed: () => select(Section.reconciliation),
            data: money(dashboard['refunded_cents'], currency),
            icon: Icons.undo,
          ),
          MetricTile(
            label: 'Estimated fleet share',
            onPressed: () => select(Section.payouts),
            data: money(dashboard['fleet_share_cents'], currency),
            icon: Icons.business_outlined,
          ),
        ]),
        const SizedBox(height: WsSpace.s400),
        AdminPanel(
          title: 'Payment ledger',
          subtitle:
              'Financial operator view • read only • ${rows.length} loaded records',
          trailing: exportButton('payments', rows),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              toolbar(
                hint: 'Search intent or trip reference',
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
                  TableColumn('Intent', (r) => cellText(shortId(r['id']))),
                  TableColumn('Ride', (r) => cellText(shortId(r['ride_id']))),
                  TableColumn('Status', (r) => StatusBadge(state(r))),
                  TableColumn(
                    'Amount',
                    (r) => cellText(money(r['amount_cents'], r['currency'])),
                    numeric: true,
                  ),
                  TableColumn(
                    'Refunded',
                    (r) => cellText(money(r['refunded_cents'], r['currency'])),
                    numeric: true,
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
              ),
            ],
          ),
        ),
        const SizedBox(height: WsSpace.s400),
        AdminPanel(
          title: 'Completed ride financial records',
          subtitle: 'Only finance-safe data fields',
          trailing: exportButton('payouts', financeRides),
          child: RecordTable(rows: financeRides, columns: payoutColumns()),
        ),
      ],
    );
  }

  List<TableColumn> payoutColumns() => [
    TableColumn('Ride', (r) => cellText(shortId(r['ride_id']))),
    TableColumn(
      'Driver',
      (r) => cellText(r['driver_name'] ?? shortId(r['driver_id'])),
    ),
    TableColumn(
      'Fleet',
      (r) => cellText(r['fleet_name'] ?? shortId(r['fleet_id'])),
    ),
    TableColumn(
      'Gross fare',
      (r) => cellText(money(r['fare_cents'], r['currency'])),
      numeric: true,
    ),
    TableColumn(
      'Driver estimate',
      (r) => cellText(money(r['driver_earnings_cents'], r['currency'])),
      numeric: true,
    ),
    TableColumn(
      'Fleet estimate',
      (r) => cellText(money(r['fleet_share_cents'], r['currency'])),
      numeric: true,
    ),
    TableColumn(
      'Net captured test',
      (r) => cellText(money(r['net_captured_cents'], r['currency'])),
      numeric: true,
    ),
    TableColumn(
      'Payment status',
      (r) => StatusBadge(value(r['payment_status'])),
    ),
    constTable(
      'Settlement',
      (r) => StatusBadge(r['settled'] == true ? 'settled' : 'not settled'),
    ),
    TableColumn('Completed', (r) => cellText(stamp(r['completed_at']))),
  ];
  TableColumn constTable(String label, Widget Function(Json) cell) =>
      TableColumn(label, cell);

  Widget payoutPage() {
    final all = records(payoutData['items']);
    final rows = filtered(all, getStatus: (r) => value(r['payment_status']));
    final rawTotals = payoutData['totals'];
    final totals = rawTotals is Map
        ? Map<String, dynamic>.from(rawTotals)
        : <String, dynamic>{};
    final currency = payoutData['currency'] ?? 'USD';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const WsBanner(
          title: 'Estimated earnings, not a payout system',
          message:
              'All figures are derived from completed trips and test payment records. No bank account, settlement or transfer is connected.',
          tone: WsTone.warning,
        ),
        const SizedBox(height: WsSpace.s400),
        grid([
          MetricTile(
            label: 'Gross fares',
            data: money(totals['fare_cents'], currency),
            icon: Icons.receipt_long_outlined,
          ),
          MetricTile(
            label: 'Driver earnings estimate',
            data: money(totals['driver_earnings_cents'], currency),
            icon: Icons.badge_outlined,
          ),
          MetricTile(
            label: 'Fleet share estimate',
            data: money(totals['fleet_share_cents'], currency),
            icon: Icons.business_outlined,
          ),
          MetricTile(
            label: 'Net test captured',
            data: money(totals['net_captured_cents'], currency),
            icon: Icons.account_balance_wallet_outlined,
          ),
        ]),
        const SizedBox(height: WsSpace.s400),
        AdminPanel(
          title: 'Unsettled payout ledger',
          subtitle:
              '${rows.length} loaded matching trips · Snapshot ${stamp(payoutData['generated_at'])}',
          trailing: exportButton('payouts', rows),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              toolbar(
                hint: 'Search driver, fleet or trip',
                states: [
                  'authorized',
                  'captured',
                  'partially_refunded',
                  'refunded',
                  'missing',
                ],
              ),
              RecordTable(rows: rows, columns: payoutColumns()),
            ],
          ),
        ),
      ],
    );
  }

  Widget maintenancePage() {
    final all = cache[Section.maintenance] ?? [];
    final rows = filtered(all, getStatus: state);
    final maintenance = all.where((v) => v['status'] == 'maintenance').length;
    final inactive = all.where((v) => v['status'] == 'inactive').length;
    final activeCount = all.where((v) => v['status'] == 'active').length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WsAdminPulse(
          heading: 'Fleet readiness',
          caption:
              'Track vehicle availability and maintenance status from your authorized inventory.',
          value: activeCount.toString(),
          valueLabel: 'Vehicles in active service',
          statusLabel: 'READINESS WORKSPACE',
          metrics: [
            ('Maintenance', maintenance.toString()),
            ('Inactive', inactive.toString()),
            ('Total vehicles', all.length.toString()),
          ],
        ),
        const SizedBox(height: WsSpace.s400),
        AdminPanel(
          title: 'Readiness queue',
          subtitle:
              'Mark vehicles for maintenance, out of service, or return to service. Dispatch eligibility is enforced on the backend.',
          trailing: exportButton('vehicles', rows),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              toolbar(
                hint: 'Search plate, make or fleet',
                states: ['active', 'maintenance', 'inactive'],
              ),
              RecordTable(
                rows: rows,
                columns: [
                  TableColumn(
                    'Vehicle',
                    (r) => cellText('${value(r['make'])} ${value(r['model'])}'),
                  ),
                  TableColumn('Plate', (r) => cellText(r['plate'])),
                  TableColumn('Fleet', (r) => cellText(r['fleet_name'])),
                  TableColumn('Driver', (r) => cellText(r['driver_name'])),
                  TableColumn('Readiness', (r) => StatusBadge(state(r))),
                ],
                actions: (r) => WsButton(
                  label: 'Change status',
                  kind: WsButtonKind.secondary,
                  size: WsButtonSize.small,
                  onPressed: actionBusy ? null : () => editMaintenance(r),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> editMaintenance(Json vehicle) async {
    await editFields(
      context,
      title: 'Vehicle readiness',
      subtitle:
          '${value(vehicle['make'])} ${value(vehicle['model'])} · ${value(vehicle['plate'])}. Use maintenance or inactive to remove from service.',
      fields: [
        FieldSpec(
          'status',
          'Readiness status',
          initial: value(vehicle['status'], fallback: 'active'),
          options: const {
            'active': 'Return to active service',
            'maintenance': 'Maintenance required',
            'inactive': 'Out of service',
          },
        ),
      ],
      onSubmit: (body) =>
          mutate('PATCH', '$scope/vehicles/${id(vehicle)}', body: body),
    );
  }

  Widget staffPage() {
    final rows = filtered(cache[Section.staff] ?? [], getStatus: userState);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const WsBanner(
          title: 'Privileged staff access',
          message:
              'Internal operator accounts use restricted roles. Role changes and suspension revoke affected sessions. No external invitations are sent by this form.',
          tone: WsTone.info,
        ),
        const SizedBox(height: WsSpace.s400),
        AdminPanel(
          title: 'Internal staff directory',
          subtitle: '${rows.length} loaded matching operators',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              toolbar(
                hint: 'Search staff name, role or email',
                states: ['approved', 'pending'],
                action: WsButton(
                  label: 'Create staff account',
                  leadingIcon: Icons.person_add_alt,
                  onPressed: actionBusy ? null : () => editStaff(),
                ),
              ),
              RecordTable(
                rows: rows,
                columns: [
                  TableColumn('Name', (r) => cellText(r['name'])),
                  TableColumn('Email', (r) => cellText(r['email'])),
                  TableColumn('Role', (r) => cellText(words(r['role']))),
                  TableColumn('Approval', (r) => StatusBadge(userState(r))),
                  TableColumn('Phone', (r) => cellText(r['phone'])),
                ],
                actions: (r) => WsButton(
                  label: 'Edit access',
                  kind: WsButtonKind.secondary,
                  size: WsButtonSize.small,
                  onPressed: () => editStaff(r),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> editStaff([Json? r]) async {
    final create = r == null;
    await editFields(
      context,
      title: create ? 'Create internal operator' : 'Manage internal operator',
      subtitle: create
          ? 'Choose the minimum required staff role. Set a strong temporary password of at least 14 characters, shared through an approved private channel.'
          : 'Changing or removing role approval revokes the existing sessions.',
      fields: [
        FieldSpec(
          'name',
          'Full name',
          initial: value(r?['name'], fallback: ''),
        ),
        if (create) const FieldSpec('email', 'Work email'),
        if (create)
          const FieldSpec(
            'password',
            'Temporary password (14+ characters)',
            secret: true,
          ),
        FieldSpec(
          'phone',
          'Phone (optional)',
          initial: value(r?['phone'], fallback: ''),
          required: false,
        ),
        FieldSpec(
          'role',
          'Access role',
          initial: value(r?['role'], fallback: 'dispatcher'),
          options: const {
            'dispatcher': 'Dispatcher',
            'support_agent': 'Support agent',
            'financial_operator': 'Financial operator (read only)',
          },
        ),
        if (!create)
          FieldSpec(
            'approved',
            'Account access',
            initial: r['approved'] == true ? 'approved' : 'suspended',
            options: const {'approved': 'Approved', 'suspended': 'Suspended'},
          ),
      ],
      onSubmit: (body) {
        if (create && (body['password'] as String).length < 14) {
          throw const ApiException(
            'Choose a temporary password with at least 14 characters.',
          );
        }
        if (body['phone'] == '') body['phone'] = null;
        if (!create) body['approved'] = body['approved'] == 'approved';
        return mutate(
          create ? 'POST' : 'PATCH',
          create ? '/admin/staff' : '/admin/staff/${id(r)}',
          body: body,
        );
      },
    );
  }

  Widget commerceFinancePage() {
    final deliveries = records(deliveryFinanceData['items']);
    final merchantRows = records(merchantFinanceData['items']);
    final dTotals = deliveryFinanceData['totals'] is Map
        ? Map<String, dynamic>.from(deliveryFinanceData['totals'] as Map)
        : <String, dynamic>{};
    final mTotals = merchantFinanceData['totals'] is Map
        ? Map<String, dynamic>.from(merchantFinanceData['totals'] as Map)
        : <String, dynamic>{};
    final dCurrency = deliveryFinanceData['currency'] ?? 'USD';
    final mCurrency = merchantFinanceData['currency'] ?? 'USD';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const WsBanner(
          title: 'Separate, unsettled commerce ledgers',
          message:
              'Delivered food order fees already appear in the delivery ledger. Do not add the two gross totals together. All figures are internal estimates, never bank settlement.',
          tone: WsTone.warning,
        ),
        const SizedBox(height: WsSpace.s400),
        AdminPanel(
          title: 'Courier delivery accounting',
          subtitle: 'Actual delivered local records',
          trailing: exportButton('delivery-finance', deliveries),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              grid([
                MetricTile(
                  label: 'Delivery fare',
                  data: money(dTotals['fare_cents'], dCurrency),
                  icon: Icons.local_shipping_outlined,
                ),
                MetricTile(
                  label: 'Courier earnings estimate',
                  data: money(dTotals['courier_earnings_cents'], dCurrency),
                  icon: Icons.payments_outlined,
                ),
                MetricTile(
                  label: 'Platform share estimate',
                  data: money(dTotals['platform_share_cents'], dCurrency),
                  icon: Icons.account_balance_wallet_outlined,
                ),
              ]),
              const SizedBox(height: WsSpace.s400),
              RecordTable(
                rows: deliveries,
                columns: [
                  TableColumn(
                    'Delivery',
                    (r) => cellText(shortId(r['delivery_id'])),
                  ),
                  TableColumn('Courier', (r) => cellText(r['courier_name'])),
                  TableColumn(
                    'Fare',
                    (r) => cellText(money(r['fare_cents'], r['currency'])),
                  ),
                  TableColumn(
                    'Courier estimate',
                    (r) => cellText(
                      money(r['courier_earnings_cents'], r['currency']),
                    ),
                  ),
                  TableColumn(
                    'Platform share',
                    (r) => cellText(
                      money(r['platform_share_cents'], r['currency']),
                    ),
                  ),
                  TableColumn(
                    'Payment',
                    (r) => StatusBadge(value(r['payment_status'])),
                  ),
                  TableColumn(
                    'Delivered',
                    (r) => cellText(stamp(r['delivered_at'])),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: WsSpace.s400),
        AdminPanel(
          title: 'Merchant order accounting',
          subtitle: 'Product subtotal is not a settled merchant payout',
          trailing: exportButton('merchant-finance', merchantRows),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              grid([
                MetricTile(
                  label: 'Product subtotal',
                  data: money(mTotals['subtotal_cents'], mCurrency),
                  icon: Icons.storefront_outlined,
                ),
                MetricTile(
                  label: 'Delivery fee (already counted above)',
                  data: money(mTotals['delivery_fee_cents'], mCurrency),
                  icon: Icons.local_shipping_outlined,
                ),
                MetricTile(
                  label: 'Order total',
                  data: money(mTotals['total_cents'], mCurrency),
                  icon: Icons.receipt_long_outlined,
                ),
              ]),
              const SizedBox(height: WsSpace.s400),
              RecordTable(
                rows: merchantRows,
                columns: [
                  TableColumn('Order', (r) => cellText(shortId(r['order_id']))),
                  TableColumn('Store', (r) => cellText(r['store_name'])),
                  TableColumn(
                    'Subtotal',
                    (r) => cellText(money(r['subtotal_cents'], r['currency'])),
                  ),
                  TableColumn(
                    'Delivery fee',
                    (r) =>
                        cellText(money(r['delivery_fee_cents'], r['currency'])),
                  ),
                  TableColumn(
                    'Total',
                    (r) => cellText(money(r['total_cents'], r['currency'])),
                  ),
                  TableColumn(
                    'Payment',
                    (r) => StatusBadge(value(r['payment_status'])),
                  ),
                  TableColumn(
                    'Delivered',
                    (r) => cellText(stamp(r['delivered_at'])),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
