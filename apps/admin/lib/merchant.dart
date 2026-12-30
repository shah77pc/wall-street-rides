part of 'console.dart';

extension _MerchantWorkspace on _AdminConsoleState {
  WsTone merchantTone(String status) => switch (status) {
    'open' || 'delivered' => WsTone.positive,
    'closed' || 'not_processed' => WsTone.neutral,
    'inactive' || 'cancelled' || 'delivery_cancelled' => WsTone.negative,
    _ => WsTone.accent,
  };
  Widget merchantStatusBadge(String status) =>
      StatusBadge(status, toneOverride: merchantTone(status));
  String merchantStoreStatus(Json r) => r['active'] == false || r['active'] == 0
      ? 'inactive'
      : r['open'] == true || r['open'] == 1
      ? 'open'
      : 'closed';
  String fulfillment(Json r) => value(r['fulfillment_status'] ?? r['status']);
  bool canCancelMerchant(Json r) =>
      [
        'placed',
        'accepted',
        'preparing',
        'ready',
        'courier_assigned',
      ].contains(fulfillment(r)) &&
      r['status'] != 'cancelled';

  Widget merchantStoresPage() {
    final rows = filtered(
      cache[Section.merchantStores] ?? [],
      getStatus: merchantStoreStatus,
    );
    return AdminPanel(
      title: 'Merchant stores',
      subtitle: 'Your authorized store locations and product catalogs',
      trailing: exportButton('merchant-stores', rows),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          toolbar(
            hint: 'Search store or pickup address',
            states: ['open', 'closed', 'inactive'],
            action: WsButton(
              label: 'Create store',
              leadingIcon: Icons.storefront_outlined,
              onPressed: actionBusy ? null : () => editMerchantStore(),
            ),
          ),
          RecordTable(
            rows: rows,
            columns: [
              TableColumn('Store', (r) => cellText(r['name'])),
              TableColumn('Pickup', (r) => cellText(location(r['pickup']))),
              TableColumn(
                'Operating status',
                (r) => merchantStatusBadge(merchantStoreStatus(r)),
              ),
              TableColumn('Updated', (r) => cellText(stamp(r['updated_at']))),
            ],
            actions: (r) => Wrap(
              spacing: WsSpace.s100,
              children: [
                WsAdminIconButton(
                  icon: const Icon(Icons.edit_outlined),
                  tooltip: 'Edit store',
                  onPressed: () => editMerchantStore(r),
                ),
                WsButton(
                  label: 'Menu & items',
                  kind: WsButtonKind.secondary,
                  size: WsButtonSize.small,
                  onPressed: () => merchantItems(r),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> editMerchantStore([Json? store]) async {
    final pickup = store?['pickup'] is Map
        ? store!['pickup'] as Map
        : <String, dynamic>{};
    await editFields(
      context,
      title: store == null ? 'Create merchant store' : 'Edit store',
      subtitle:
          'Set the actual pickup address and valid coordinates. Opening a store makes available products visible to authorized customers in the service zone.',
      fields: [
        FieldSpec(
          'name',
          'Store name',
          initial: value(store?['name'], fallback: ''),
        ),
        FieldSpec(
          'description',
          'Description',
          initial: value(store?['description'], fallback: ''),
          required: false,
          multiline: true,
        ),
        FieldSpec(
          'address',
          'Pickup address',
          initial: value(pickup['address'], fallback: ''),
        ),
        FieldSpec(
          'lat',
          'Pickup latitude',
          initial: value(pickup['lat'], fallback: ''),
          hint: 'Decimal degrees, -90 to 90',
        ),
        FieldSpec(
          'lng',
          'Pickup longitude',
          initial: value(pickup['lng'], fallback: ''),
          hint: 'Decimal degrees, -180 to 180',
        ),
        FieldSpec(
          'contact_phone',
          'Store phone (optional)',
          initial: value(store?['contact_phone'], fallback: ''),
          required: false,
        ),
        FieldSpec(
          'open',
          'Ordering status',
          initial: store?['open'] == false ? 'closed' : 'open',
          options: const {'open': 'Open for orders', 'closed': 'Closed'},
        ),
        if (store != null)
          FieldSpec(
            'active',
            'Store activation',
            initial: store['active'] == false ? 'inactive' : 'active',
            options: const {'active': 'Active', 'inactive': 'Inactive'},
          ),
      ],
      onSubmit: (d) {
        final lat = double.tryParse(d.remove('lat').toString());
        final lng = double.tryParse(d.remove('lng').toString());
        if (lat == null ||
            lng == null ||
            !lat.isFinite ||
            !lng.isFinite ||
            lat.abs() > 90 ||
            lng.abs() > 180) {
          throw const ApiException(
            'Enter valid pickup latitude and longitude.',
          );
        }
        d['pickup'] = {'address': d.remove('address'), 'lat': lat, 'lng': lng};
        d['open'] = d['open'] == 'open';
        if (store != null) d['active'] = d['active'] == 'active';
        for (final k in ['description', 'contact_phone']) {
          if (d[k] == '') d[k] = null;
        }
        return mutate(
          store == null ? 'POST' : 'PATCH',
          store == null ? '/merchant/stores' : '/merchant/stores/${id(store)}',
          body: d,
        );
      },
    );
  }

  Future<void> merchantItems(Json store) async {
    await action(() async {
      final items = await api.rows('/merchant/stores/${id(store)}/items');
      if (!mounted) return;
      await showWsDialog<void>(
        context,
        builder: (ctx) => WsAdminDialog(
          title: Text('${value(store['name'])} · Catalog'),
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${items.length} menu items · Price in configured currency',
                    ),
                  ),
                  exportButton('merchant-items', items),
                ],
              ),
              const SizedBox(height: WsSpace.s300),
              RecordTable(
                rows: items,
                columns: [
                  TableColumn('Item', (r) => cellText(r['name'])),
                  TableColumn('Category', (r) => cellText(r['category'])),
                  TableColumn(
                    'Price',
                    (r) => cellText('${value(r['price_cents'])} cents'),
                    numeric: true,
                  ),
                  TableColumn(
                    'Weight',
                    (r) => cellText('${value(r['weight_kg'])} kg'),
                  ),
                  TableColumn(
                    'Availability',
                    (r) => StatusBadge(
                      r['available'] == true ? 'active' : 'inactive',
                    ),
                  ),
                ],
                actions: (r) => WsAdminIconButton(
                  icon: const Icon(Icons.edit_outlined),
                  tooltip: 'Edit menu item',
                  onPressed: () {
                    Navigator.pop(ctx);
                    editMerchantItem(store, r);
                  },
                ),
              ),
            ],
          ),
          actions: [
            WsButton(
              label: 'Close',
              kind: WsButtonKind.secondary,
              onPressed: () => Navigator.pop(ctx),
            ),
            WsButton(
              label: 'Add menu item',
              onPressed: () {
                Navigator.pop(ctx);
                editMerchantItem(store);
              },
            ),
          ],
        ),
      );
    });
  }

  Future<void> editMerchantItem(Json store, [Json? item]) async {
    await editFields(
      context,
      title: item == null ? 'Add menu item' : 'Edit menu item',
      subtitle:
          'Price in minor currency units and weight in kg. Mark unavailable instead of deleting order history.',
      fields: [
        FieldSpec(
          'name',
          'Item name',
          initial: value(item?['name'], fallback: ''),
        ),
        FieldSpec(
          'description',
          'Description (optional)',
          initial: value(item?['description'], fallback: ''),
          required: false,
          multiline: true,
        ),
        FieldSpec(
          'category',
          'Category',
          initial: value(item?['category'], fallback: 'general'),
        ),
        FieldSpec(
          'price_cents',
          'Price (cents)',
          initial: value(item?['price_cents'], fallback: '1000'),
          number: true,
        ),
        FieldSpec(
          'weight_kg',
          'Package weight (kg)',
          initial: value(item?['weight_kg'], fallback: '0.5'),
        ),
        FieldSpec(
          'available',
          'Availability',
          initial: item?['available'] == false ? 'no' : 'yes',
          options: const {'yes': 'Available', 'no': 'Unavailable'},
        ),
      ],
      onSubmit: (d) {
        final weight = double.tryParse(d['weight_kg'].toString());
        if (weight == null || !weight.isFinite || weight <= 0 || weight > 50) {
          throw const ApiException('Enter a positive weight up to 50 kg.');
        }
        d['weight_kg'] = weight;
        d['available'] = d['available'] == 'yes';
        if (d['description'] == '') d['description'] = null;
        final path = '/merchant/stores/${id(store)}/items';
        return mutate(
          item == null ? 'POST' : 'PATCH',
          item == null ? path : '$path/${id(item)}',
          body: d,
        );
      },
    );
  }

  static const fulfillmentStages = [
    'placed',
    'accepted',
    'preparing',
    'ready',
    'courier_assigned',
    'picked_up',
    'in_transit',
    'delivered',
  ];
  int fulfillmentStage(Json order) =>
      fulfillmentStages.indexOf(fulfillment(order));
  Widget fulfillmentTrack(Json order) {
    final stage = fulfillmentStage(order);
    if (stage < 0) return merchantStatusBadge(fulfillment(order));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        merchantStatusBadge(fulfillment(order)),
        const SizedBox(height: WsSpace.s100),
        WsProgressBar(
          value: (stage + 1) / fulfillmentStages.length,
          tone: WsTone.accent,
          valueLabel: '${stage + 1}/${fulfillmentStages.length}',
        ),
      ],
    );
  }

  List<TableColumn> orderColumns() => [
    TableColumn('Order', (r) => cellText(shortId(r['id']))),
    TableColumn('Store', (r) => cellText(r['store_name'])),
    TableColumn(
      'Kitchen status',
      (r) => merchantStatusBadge(value(r['status'])),
    ),
    TableColumn('Fulfillment', (r) => fulfillmentTrack(r)),
    TableColumn(
      'Subtotal',
      (r) => cellText(money(r['subtotal_cents'], r['currency'])),
      numeric: true,
    ),
    TableColumn(
      'Delivery fee',
      (r) => cellText(money(r['delivery_fee_cents'], r['currency'])),
      numeric: true,
    ),
    TableColumn(
      'Total',
      (r) => cellText(money(r['total_cents'], r['currency'])),
      numeric: true,
    ),
    TableColumn(
      'Payment',
      (r) => merchantStatusBadge(value(r['payment_status'])),
    ),
    TableColumn('Created', (r) => cellText(stamp(r['created_at']))),
  ];
  Widget merchantOrdersPage() {
    final all = cache[Section.merchantOrders] ?? [];
    final rows = filtered(all, getStatus: fulfillment);
    final awaiting = all.where((r) => r['status'] == 'placed').length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WsAdminPulse(
          heading: 'Merchant operations',
          caption: 'Your actual incoming orders and fulfillment events',
          value: awaiting.toString(),
          valueLabel: 'New orders awaiting acceptance',
          statusLabel: 'MERCHANT HQ',
          metrics: [
            (
              'Preparing',
              all.where((r) => r['status'] == 'preparing').length.toString(),
            ),
            (
              'Courier in transit',
              all
                  .where((r) => fulfillment(r) == 'in_transit')
                  .length
                  .toString(),
            ),
            (
              'Delivered',
              all.where((r) => fulfillment(r) == 'delivered').length.toString(),
            ),
          ],
        ),
        const SizedBox(height: WsSpace.s400),
        const WsBanner(
          message:
              'Mark an order ready to create its linked courier delivery. Payments and payouts are not processed.',
          tone: WsTone.info,
        ),
        const SizedBox(height: WsSpace.s400),
        AdminPanel(
          title: 'Incoming order queue',
          subtitle: '${rows.length} matching orders',
          trailing: exportButton('merchant-orders', rows),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              toolbar(
                hint: 'Search store or order ID',
                states: [
                  'placed',
                  'accepted',
                  'preparing',
                  'ready',
                  'courier_assigned',
                  'picked_up',
                  'in_transit',
                  'delivered',
                  'delivery_cancelled',
                  'cancelled',
                ],
              ),
              RecordTable(
                rows: rows,
                columns: orderColumns(),
                actions: (r) => Wrap(
                  spacing: WsSpace.s100,
                  children: [
                    WsAdminIconButton(
                      icon: const Icon(Icons.open_in_new),
                      tooltip: 'Order details',
                      onPressed: () => merchantOrderDetail(r),
                    ),
                    if (merchantNextAction(r) != null)
                      WsButton(
                        label: words(merchantNextAction(r)),
                        kind: WsButtonKind.secondary,
                        size: WsButtonSize.small,
                        onPressed: actionBusy
                            ? null
                            : () =>
                                  merchantTransition(r, merchantNextAction(r)!),
                      ),
                    if (canCancelMerchant(r))
                      WsAdminIconButton(
                        icon: const Icon(Icons.cancel_outlined),
                        tooltip: 'Cancel order',
                        onPressed: () => cancelMerchantOrder(r),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String? merchantNextAction(Json r) => switch (r['status']) {
    'placed' => 'accept',
    'accepted' => 'prepare',
    'preparing' => 'ready',
    _ => null,
  };
  Future<void> merchantTransition(Json r, String transition) =>
      action(() => mutate('POST', '/merchant/orders/${id(r)}/$transition'));
  Future<void> cancelMerchantOrder(Json r) async {
    await editFields(
      context,
      title: 'Cancel this order?',
      subtitle:
          'Cancellation is only available before courier pickup. No payment or refund is processed.',
      fields: [
        const FieldSpec(
          'reason',
          'Cancellation reason',
          required: false,
          multiline: true,
        ),
      ],
      action: 'Cancel order',
      onSubmit: (d) {
        if (d['reason'] == '') d.remove('reason');
        return mutate('POST', '/merchant/orders/${id(r)}/cancel', body: d);
      },
    );
  }

  Future<void> merchantOrderDetail(Json order) async {
    await action(() async {
      final r = await api.object('/merchant/orders/${id(order)}');
      if (!mounted) return;
      final items = records(r['items']);
      await showWsDialog<void>(
        context,
        builder: (ctx) => WsAdminDialog(
          title: Text('Order ${shortId(r['id'])}'),
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              fulfillmentTrack(r),
              if (fulfillmentStage(r) >= 0) ...[
                const SizedBox(height: WsSpace.s300),
                WsProgressSteps(
                  steps: fulfillmentStages.map(words).toList(),
                  current: fulfillment(r) == 'delivered'
                      ? fulfillmentStages.length
                      : fulfillmentStage(r),
                  axis: Axis.vertical,
                ),
              ],
              const SizedBox(height: WsSpace.s300),
              detail('Store', value(r['store_name'])),
              detail('Kitchen status', words(r['status'])),
              detail('Delivery ID', value(r['delivery_id'])),
              detail('Payment', words(r['payment_status'])),
              detail(
                'Order subtotal',
                money(r['subtotal_cents'], r['currency']),
              ),
              detail(
                'Delivery fee',
                money(r['delivery_fee_cents'], r['currency']),
              ),
              detail('Total', money(r['total_cents'], r['currency'])),
              const SizedBox(height: WsSpace.s300),
              RecordTable(
                rows: items,
                columns: [
                  TableColumn('Item', (i) => cellText(i['name'])),
                  TableColumn(
                    'Quantity',
                    (i) => cellText(i['quantity']),
                    numeric: true,
                  ),
                  TableColumn(
                    'Unit price',
                    (i) =>
                        cellText(money(i['unit_price_cents'], r['currency'])),
                    numeric: true,
                  ),
                  TableColumn(
                    'Line total',
                    (i) =>
                        cellText(money(i['line_total_cents'], r['currency'])),
                    numeric: true,
                  ),
                ],
              ),
            ],
          ),
          actions: [
            WsButton(label: 'Close', onPressed: () => Navigator.pop(ctx)),
          ],
        ),
      );
    });
  }

  Widget merchantEarningsPage() {
    final rows = (cache[Section.merchantEarnings] ?? [])
        .where((r) => fulfillment(r) == 'delivered')
        .toList();
    final totals = merchantEarningsData;
    final currency = totals['currency'] ?? 'USD';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const WsBanner(
          title: 'Internal product order totals',
          message:
              'Delivered product subtotal is not a bank payout. No real payments, fees settlements or transfers occur in this local system.',
          tone: WsTone.warning,
        ),
        const SizedBox(height: WsSpace.s400),
        grid([
          MetricTile(
            label: 'Gross delivered subtotal',
            data: money(totals['gross_subtotal_cents'], currency),
            icon: Icons.receipt_long_outlined,
          ),
          MetricTile(
            label: 'Delivered orders',
            onPressed: () => select(Section.merchantOrders),
            data: value(totals['delivered_order_count']),
            icon: Icons.check_circle_outline,
          ),
          MetricTile(
            label: 'Payout status',
            data: words(totals['payout_status']),
            icon: Icons.account_balance_wallet_outlined,
          ),
        ]),
        const SizedBox(height: WsSpace.s400),
        AdminPanel(
          title: 'Delivered order records',
          subtitle: 'Loaded delivered orders, not settled payouts',
          trailing: exportButton('merchant-orders', rows),
          child: RecordTable(rows: rows, columns: orderColumns()),
        ),
      ],
    );
  }

  Widget commercePage() {
    final rows = filtered(cache[Section.commerce] ?? []);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const WsBanner(
          title: 'Marketplace-wide oversight',
          message:
              'Redacted administrative read-only view. Merchant order actions remain scoped to the store owner. No real payments are processed.',
          tone: WsTone.info,
        ),
        const SizedBox(height: WsSpace.s400),
        AdminPanel(
          title: 'Commerce dashboard',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final entry in commerceData.entries)
                detail(words(entry.key), value(entry.value)),
            ],
          ),
        ),
        const SizedBox(height: WsSpace.s400),
        AdminPanel(
          title: 'Merchant stores',
          trailing: exportButton('merchant-stores', commerceStores),
          child: RecordTable(
            rows: commerceStores,
            columns: [
              TableColumn('Store', (r) => cellText(r['name'])),
              TableColumn('Owner ID', (r) => cellText(shortId(r['owner_id']))),
              TableColumn(
                'Status',
                (r) => merchantStatusBadge(merchantStoreStatus(r)),
              ),
            ],
          ),
        ),
        const SizedBox(height: WsSpace.s400),
        AdminPanel(
          title: 'Food orders',
          trailing: exportButton('merchant-orders', rows),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              toolbar(hint: 'Search order or store'),
              RecordTable(rows: rows, columns: orderColumns()),
            ],
          ),
        ),
      ],
    );
  }
}
