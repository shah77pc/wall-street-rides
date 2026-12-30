import 'dart:async';
import 'package:flutter/material.dart';
import 'package:wall_street_design/wall_street_design.dart';
import 'package:ride_maps/ride_maps.dart';
import 'api.dart';
import 'ui.dart';
import 'csv_export.dart';

part 'entities.dart';
part 'operations.dart';
part 'reports.dart';
part 'operators.dart';
part 'business_admin.dart';
part 'merchant.dart';

enum Section {
  overview(
    'Overview',
    Icons.space_dashboard_outlined,
    'Network health and live operations',
  ),
  rides(
    'Trips & dispatch',
    Icons.route_outlined,
    'Monitor the ride lifecycle and active fleet',
  ),
  drivers(
    'Drivers',
    Icons.badge_outlined,
    'Driver approval, availability and assignments',
  ),
  users('Accounts', Icons.people_outline, 'Rider and fleet-owner accounts'),
  fleets(
    'Fleets',
    Icons.business_outlined,
    'Fleet owners and operating status',
  ),
  vehicles(
    'Vehicles',
    Icons.directions_car_outlined,
    'Vehicle inventory and driver assignments',
  ),
  finance(
    'Payments & finance',
    Icons.account_balance_wallet_outlined,
    'Ride fares, payment accounting and earnings',
  ),
  pricing(
    'Fare settings',
    Icons.price_change_outlined,
    'Configure the server fare policy',
  ),
  support(
    'Support & safety',
    Icons.support_agent_outlined,
    'Review support and safety incidents',
  ),
  audit('Audit events', Icons.history, 'Review recorded operational activity'),
  reconciliation(
    'Reconciliation',
    Icons.fact_check_outlined,
    'Compare completed rides with simulated payment accounting',
  ),
  maintenance(
    'Maintenance',
    Icons.build_outlined,
    'Vehicle readiness and return-to-service queue',
  ),
  business(
    'Business accounts',
    Icons.corporate_fare_outlined,
    'Manage business organizations, budgets and members',
  ),
  staff(
    'Staff access',
    Icons.admin_panel_settings_outlined,
    'Manage internal operator roles and approval',
  ),
  payouts(
    'Payout estimates',
    Icons.payments_outlined,
    'Completed-trip earnings and unsettled payment accounting',
  ),

  commerceFinance(
    'Delivery & order accounting',
    Icons.account_balance_outlined,
    'Separate courier and food order financial ledgers',
  ),
  merchantOrders(
    'Incoming orders',
    Icons.receipt_long_outlined,
    'Merchant order queue and courier fulfillment',
  ),
  merchantStores(
    'Stores & catalog',
    Icons.storefront_outlined,
    'Store operations and menu inventory',
  ),
  merchantEarnings(
    'Order totals',
    Icons.payments_outlined,
    'Internal order totals, no payments settled',
  ),
  commerce(
    'Commerce oversight',
    Icons.local_mall_outlined,
    'Redacted marketplace-wide order and store operations',
  ),
  notifications(
    'Notifications',
    Icons.notifications_outlined,
    'Your role-scoped operational inbox',
  );

  const Section(this.label, this.icon, this.subtitle);
  final String label, subtitle;
  final IconData icon;
}

class AdminConsole extends StatefulWidget {
  const AdminConsole({
    super.key,
    required this.api,
    required this.onSignedOut,
    required this.onTheme,
  });
  final AdminApi api;
  final VoidCallback onSignedOut, onTheme;
  @override
  State<AdminConsole> createState() => _AdminConsoleState();
}

class _AdminConsoleState extends State<AdminConsole> {
  final search = TextEditingController();
  final Map<Section, List<Json>> cache = {};
  Json dashboard = {},
      pricing = {},
      reconciliationData = {},
      payoutData = {},
      commerceData = {},
      merchantEarningsData = {};
  List<Json> commerceStores = [];
  Json deliveryFinanceData = {}, merchantFinanceData = {};
  int unreadCount = 0;
  String? notificationCursor;
  List<Json> paymentRows = [], financeRides = [];
  Section selected = Section.overview;
  String status = 'All';
  String? error;
  bool loading = false, actionBusy = false;
  DateTime? lastUpdated;
  Timer? timer;
  int generation = 0;
  bool reverseSection = false;
  final Set<Section> loadedSections = {};
  AdminApi get api => widget.api;
  bool get admin => api.isAdmin;
  bool get financeOperator => api.isFinance;
  bool get merchant => api.isMerchant;
  String get scope => api.scope;
  List<Section> get sections => admin
      ? Section.values
            .where(
              (s) => ![
                Section.merchantOrders,
                Section.merchantStores,
                Section.merchantEarnings,
              ].contains(s),
            )
            .toList()
      : financeOperator
      ? [
          Section.finance,
          Section.reconciliation,
          Section.payouts,
          Section.commerceFinance,
          Section.notifications,
        ]
      : merchant
      ? [
          Section.merchantOrders,
          Section.merchantStores,
          Section.merchantEarnings,
          Section.notifications,
        ]
      : [
          Section.overview,
          Section.rides,
          Section.drivers,
          Section.fleets,
          Section.vehicles,
          Section.maintenance,
          Section.finance,
          Section.notifications,
        ];
  @override
  void initState() {
    super.initState();
    if (financeOperator) selected = Section.finance;
    if (merchant) selected = Section.merchantOrders;
    search.addListener(() => setState(() {}));
    load();
    refreshUnreadCount();
    timer = Timer.periodic(const Duration(seconds: 8), (_) {
      if (!loading &&
          !actionBusy &&
          (selected == Section.overview ||
              selected == Section.rides ||
              selected == Section.merchantOrders)) {
        load(silent: true);
      }
      refreshUnreadCount();
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    search.dispose();
    super.dispose();
  }

  Future<void> load({bool silent = false}) async {
    final gen = ++generation;
    final section = selected;
    if (!silent) {
      setState(() {
        loading = true;
        error = null;
      });
    }
    Json? freshDashboard,
        freshPricing,
        freshReconciliation,
        freshNotifications,
        freshPayout;
    List<Json>? rows, freshPayments, freshFinanceRides;
    try {
      switch (section) {
        case Section.overview:
          final result = await Future.wait<dynamic>([
            api.object('$scope/dashboard'),
            api.rows('$scope/rides'),
          ]);
          freshDashboard = result[0] as Json;
          rows = result[1] as List<Json>;
        case Section.rides:
          rows = await api.rows('$scope/rides');
        case Section.drivers:
          rows = await api.rows('$scope/drivers');
        case Section.users:
          rows = await api.rows('/admin/users');
        case Section.fleets:
          rows = await api.rows('$scope/fleets');
        case Section.vehicles:
          rows = await api.rows('$scope/vehicles');
        case Section.finance:
          if (admin) {
            final result = await Future.wait<dynamic>([
              api.rows('/payments/intents'),
              api.rows('/admin/rides'),
            ]);
            freshPayments = result[0] as List<Json>;
            freshFinanceRides = result[1] as List<Json>;
          } else if (financeOperator) {
            final result = await Future.wait<dynamic>([
              api.rows('/finance/payment-ledger'),
              api.rows('/finance/trips'),
              api.object('/finance/dashboard'),
            ]);
            freshPayments = result[0] as List<Json>;
            freshFinanceRides = result[1] as List<Json>;
            freshDashboard = result[2] as Json;
          } else {
            freshFinanceRides = await api.rows('/fleet/rides');
            freshDashboard = await api.object('/fleet/dashboard');
          }
        case Section.pricing:
          freshPricing = await api.object('/admin/pricing');
        case Section.support:
          rows = await api.rows('/admin/support');
        case Section.audit:
          rows = await api.rows('/admin/audit');
        case Section.reconciliation:
          freshReconciliation = await api.object(
            financeOperator
                ? '/finance/reconciliation'
                : '/payments/reconciliation',
          );
        case Section.business:
          rows = await api.rows('/business/admin/organizations');
        case Section.staff:
          rows = await api.rows('/admin/staff');
        case Section.maintenance:
          rows = await api.rows('/vehicles');
        case Section.payouts:
          freshPayout = await api.object('/finance/payout-ledger');
        case Section.commerceFinance:
          final result = await Future.wait<dynamic>([
            api.object('/finance/delivery-ledger'),
            api.object('/finance/merchant-ledger'),
          ]);
          if (!mounted || gen != generation) return;
          deliveryFinanceData = result[0] as Json;
          merchantFinanceData = result[1] as Json;
        case Section.merchantOrders:
          rows = await api.rows('/merchant/orders');
        case Section.merchantStores:
          rows = await api.rows('/merchant/stores');
        case Section.merchantEarnings:
          final result = await Future.wait<dynamic>([
            api.object('/merchant/earnings'),
            api.rows('/merchant/orders'),
          ]);
          if (!mounted || gen != generation) return;
          merchantEarningsData = result[0] as Json;
          rows = result[1] as List<Json>;
        case Section.commerce:
          final result = await Future.wait<dynamic>([
            api.object('/admin/commerce-dashboard'),
            api.rows('/admin/food-orders'),
            api.rows('/admin/merchant-stores'),
          ]);
          if (!mounted || gen != generation) return;
          commerceData = result[0] as Json;
          rows = result[1] as List<Json>;
          commerceStores = result[2] as List<Json>;
        case Section.notifications:
          freshNotifications = await api.object('/notifications?limit=100');
          rows = (freshNotifications['items'] as List)
              .map((r) => Map<String, dynamic>.from(r as Map))
              .toList();
      }
      if (!mounted || gen != generation) return;
      setState(() {
        if (rows != null) cache[section] = rows;
        if (freshDashboard != null) dashboard = freshDashboard;
        if (freshPayments != null) paymentRows = freshPayments;
        if (freshFinanceRides != null) financeRides = freshFinanceRides;
        if (freshPricing != null) pricing = freshPricing;
        if (freshPayout != null) payoutData = freshPayout;
        if (freshReconciliation != null) {
          reconciliationData = freshReconciliation;
        }
        if (freshNotifications != null) {
          unreadCount =
              (freshNotifications['unread_count'] as num?)?.toInt() ?? 0;
          notificationCursor = freshNotifications['next_before_id']?.toString();
        }
        loadedSections.add(section);
        lastUpdated = DateTime.now();
        error = null;
        loading = false;
      });
    } catch (e) {
      if (!mounted || gen != generation) return;
      if (e is ApiException && e.code == 401) {
        widget.onSignedOut();
        return;
      }
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  void select(Section s) {
    if (s == selected || !sections.contains(s)) return;
    setState(() {
      reverseSection = sections.indexOf(s) < sections.indexOf(selected);
      selected = s;
      status = 'All';
    });
    search.clear();
    load();
  }

  Future<void> mutate(
    String method,
    String path, {
    Json? body,
    String? key,
  }) async {
    if (actionBusy) throw const ApiException('Another change is in progress.');
    setState(() => actionBusy = true);
    try {
      await api.request(method, path, body: body, idempotencyKey: key);
      if (mounted) {
        showWsSnackbar(
          context,
          message: 'Changes saved.',
          icon: Icons.check_circle_outline,
        );
        await load(silent: true);
      }
    } finally {
      if (mounted) setState(() => actionBusy = false);
    }
  }

  Future<void> action(Future<void> Function() call) async {
    try {
      await call();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  Future<void> refreshUnreadCount() async {
    try {
      final object = await api.object('/notifications/unread-count');
      if (mounted) {
        setState(
          () => unreadCount = (object['unread_count'] as num?)?.toInt() ?? 0,
        );
      }
    } catch (_) {
      /* Inbox status does not block the operations dashboard. */
    }
  }

  Future<void> olderNotifications() async {
    final cursor = notificationCursor;
    if (cursor == null || loading) return;
    final gen = ++generation;
    setState(() => loading = true);
    try {
      final object = await api.object(
        '/notifications?limit=100&before_id=${Uri.encodeQueryComponent(cursor)}',
      );
      final incoming = (object['items'] as List)
          .map((r) => Map<String, dynamic>.from(r as Map))
          .toList();
      if (!mounted || gen != generation) return;
      final existing = cache[Section.notifications] ?? [];
      final ids = existing.map((r) => r['id']).toSet();
      setState(() {
        cache[Section.notifications] = [
          ...existing,
          ...incoming.where((r) => !ids.contains(r['id'])),
        ];
        notificationCursor = object['next_before_id']?.toString();
        unreadCount = (object['unread_count'] as num?)?.toInt() ?? 0;
        loading = false;
      });
    } catch (e) {
      if (mounted && gen == generation) {
        setState(() {
          loading = false;
          error = e.toString();
        });
      }
    }
  }

  Future<void> logout() async {
    try {
      await api.logout();
    } catch (_) {
      api.resetSession();
    }
    if (mounted) widget.onSignedOut();
  }

  List<Json> filtered(List<Json> source, {String Function(Json)? getStatus}) {
    final q = search.text.trim().toLowerCase();
    return source
        .where(
          (row) =>
              (q.isEmpty || row.toString().toLowerCase().contains(q)) &&
              (status == 'All' ||
                  getStatus == null ||
                  getStatus(row) == status),
        )
        .toList();
  }

  String state(Json row) => value(row['status']);
  String driverState(Json row) => row['approved'] != true
      ? 'pending'
      : row['online'] == true
      ? 'online'
      : 'offline';
  String userState(Json row) =>
      row['approved'] == true ? 'approved' : 'pending';
  bool active(Json r) => !['completed', 'cancelled'].contains(r['status']);
  String id(Json r) => value(r['id']);

  Widget brand() => Row(
    children: [
      Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: context.ws.contentPrimary,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(Icons.route_rounded, color: context.ws.backgroundPrimary),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Wall Street Rides',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            Text(
              admin
                  ? 'ADMIN CONSOLE'
                  : financeOperator
                  ? 'FINANCE WORKSPACE'
                  : merchant
                  ? 'MERCHANT HQ'
                  : 'FLEET HQ',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                letterSpacing: 1.3,
                color: context.ws.contentSecondary,
              ),
            ),
          ],
        ),
      ),
    ],
  );
  Widget nav({bool drawer = false}) => SizedBox(
    width: 248,
    child: ColoredBox(
      color: context.ws.backgroundPrimary,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(WsSpace.s400),
              child: brand(),
            ),
            const WsDivider(),
            Expanded(
              child: WsSideNavigation(
                sections: [
                  WsNavSection(
                    title: 'OPERATIONS',
                    items: [
                      for (final section in sections)
                        WsNavItem(
                          icon: section.icon,
                          label: section.label,
                          badgeCount: section == Section.notifications
                              ? unreadCount
                              : null,
                        ),
                    ],
                  ),
                ],
                selected: selected.label,
                onSelected: (label) {
                  if (drawer) Navigator.pop(context);
                  select(sections.firstWhere((s) => s.label == label));
                },
              ),
            ),
            const WsDivider(),
            Padding(
              padding: const EdgeInsets.all(WsSpace.s300),
              child: WsListItem(
                title: value(api.user?['name']),
                subtitle: admin
                    ? 'Administrator'
                    : financeOperator
                    ? 'Financial operator'
                    : merchant
                    ? 'Merchant'
                    : 'Fleet owner',
                leading: WsAvatar(name: value(api.user?['name'])),
                density: WsListDensity.dense,
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(WsSpace.s300),
              child: WsButton(
                label: 'Sign out',
                leadingIcon: Icons.logout_outlined,
                kind: WsButtonKind.secondary,
                fullWidth: true,
                onPressed: logout,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final t = Theme.of(context).textTheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 970;
        return Scaffold(
          drawer: wide
              ? null
              : Drawer(
                  width: 248,
                  backgroundColor: c.backgroundPrimary,
                  surfaceTintColor: Colors.transparent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(WsRadius.r300),
                  ),
                  child: nav(drawer: true),
                ),
          body: SafeArea(
            child: Row(
              children: [
                if (wide) ...[
                  nav(),
                  VerticalDivider(width: 1, color: c.borderOpaque),
                ],
                Expanded(
                  child: Column(
                    children: [
                      Container(
                        height: 70,
                        padding: EdgeInsets.symmetric(
                          horizontal: wide ? WsSpace.s400 : WsSpace.s100,
                        ),
                        decoration: BoxDecoration(
                          color: c.backgroundSecondary,
                          border: Border(
                            bottom: BorderSide(color: c.borderOpaque),
                          ),
                        ),
                        child: Row(
                          children: [
                            if (!wide)
                              Builder(
                                builder: (ctx) => WsAdminIconButton(
                                  tooltip: 'Open navigation',
                                  onPressed: () =>
                                      Scaffold.of(ctx).openDrawer(),
                                  icon: const Icon(Icons.menu),
                                ),
                              ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  WsSwitcher(
                                    switchKey: selected,
                                    kind: WsSwitchKind.fade,
                                    child: Text(
                                      selected.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: wide
                                          ? t.titleMedium
                                          : t.titleSmall,
                                    ),
                                  ),
                                  if (lastUpdated != null)
                                    Text(
                                      'Updated ${stamp(lastUpdated!.toIso8601String())}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: WsType.paragraphXsmall.copyWith(
                                        color: c.contentSecondary,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            if (wide) const StatusBadge('test payments'),
                            const SizedBox(width: 8),
                            WsAdminIconButton(
                              tooltip: 'Open notifications',
                              icon: const Icon(Icons.notifications_outlined),
                              badge: unreadCount > 0 ? unreadCount : null,
                              onPressed: () => select(Section.notifications),
                            ),

                            WsAdminIconButton(
                              tooltip: 'Refresh records',
                              onPressed: loading ? null : () => load(),
                              icon: const Icon(Icons.refresh),
                            ),
                            WsAdminIconButton(
                              tooltip: 'Switch theme',
                              onPressed: widget.onTheme,
                              icon: Icon(
                                Theme.of(context).brightness == Brightness.dark
                                    ? Icons.light_mode_outlined
                                    : Icons.dark_mode_outlined,
                              ),
                            ),
                          ],
                        ),
                      ),
                      AnimatedSize(
                        duration: context.wsDuration(WsDuration.fast),
                        curve: WsEasing.standard,
                        child: loading || actionBusy
                            ? const WsProgressBar(tone: WsTone.accent)
                            : const SizedBox(height: 1),
                      ),
                      Expanded(
                        child: RideMotionPage(
                          identity: selected,
                          reverse: reverseSection,
                          child: RefreshIndicator(
                            onRefresh: () => load(),
                            color: c.contentAccent,
                            backgroundColor: c.backgroundSecondary,
                            child: ListView(
                              key: PageStorageKey(selected),
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: EdgeInsets.all(
                                wide ? WsSpace.s500 : WsSpace.s300,
                              ),
                              children: [
                                RideMotionEntrance(
                                  index: 0,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        selected.label,
                                        style: t.headlineLarge,
                                      ),
                                      const SizedBox(height: WsSpace.s100),
                                      Text(
                                        selected.subtitle,
                                        style: t.bodyMedium?.copyWith(
                                          color: c.contentSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: WsSpace.s400),
                                if (error != null) ...[
                                  WsAppear(
                                    child: ErrorBanner(
                                      error!,
                                      onRetry: () => load(),
                                      onClose: () =>
                                          setState(() => error = null),
                                    ),
                                  ),
                                  const SizedBox(height: WsSpace.s300),
                                ],
                                WsSwitcher(
                                  switchKey:
                                      loading &&
                                          !loadedSections.contains(selected)
                                      ? 'loading'
                                      : 'records',
                                  kind: WsSwitchKind.fadeThrough,
                                  child:
                                      loading &&
                                          !loadedSections.contains(selected)
                                      ? const WsAdminLoadingSkeleton()
                                      : RideMotionEntrance(
                                          index: 1,
                                          child: page(),
                                        ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget page() => switch (selected) {
    Section.overview => overview(),
    Section.rides => rides(),
    Section.drivers => drivers(),
    Section.users => users(),
    Section.fleets => fleets(),
    Section.vehicles => vehicles(),
    Section.finance => financeOperator ? financeWorkspace() : finance(),
    Section.pricing => pricingPage(),
    Section.support => support(),
    Section.audit => audit(),
    Section.reconciliation => reconciliationPage(),
    Section.notifications => notificationsPage(),
    Section.staff => staffPage(),
    Section.business => businessPage(),
    Section.maintenance => maintenancePage(),
    Section.payouts => payoutPage(),
    Section.commerceFinance => commerceFinancePage(),
    Section.merchantOrders => merchantOrdersPage(),
    Section.merchantStores => merchantStoresPage(),
    Section.merchantEarnings => merchantEarningsPage(),
    Section.commerce => commercePage(),
  };
  Widget grid(List<Widget> widgets) => LayoutBuilder(
    builder: (context, constraints) {
      final cols = constraints.maxWidth >= 1020
          ? 4
          : constraints.maxWidth >= 710
          ? 3
          : constraints.maxWidth >= 480
          ? 2
          : 1;
      final width = (constraints.maxWidth - (cols - 1) * WsSpace.s300) / cols;
      return WsStagger(
        child: Wrap(
          spacing: WsSpace.s300,
          runSpacing: WsSpace.s300,
          children: [
            for (var i = 0; i < widgets.length; i++)
              WsStaggerItem(
                index: i,
                id: widgets[i] is MetricTile
                    ? (widgets[i] as MetricTile).label
                    : i,
                key: ValueKey(
                  widgets[i] is MetricTile
                      ? (widgets[i] as MetricTile).label
                      : i,
                ),
                child: SizedBox(width: width, child: widgets[i]),
              ),
          ],
        ),
      );
    },
  );

  Widget toolbar({
    required String hint,
    List<String> states = const [],
    Widget? action,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: WsSpace.s400),
    child: Wrap(
      spacing: WsSpace.s300,
      runSpacing: WsSpace.s300,
      crossAxisAlignment: WrapCrossAlignment.end,
      children: [
        SizedBox(
          width: 280,
          child: WsTextField(
            controller: search,
            placeholder: hint,
            prefixIcon: Icons.search,
            clearable: true,
          ),
        ),
        if (states.isNotEmpty)
          SizedBox(
            width: 200,
            child: WsSelect<String>(
              key: ValueKey(selected),
              value: status,
              options: [
                for (final s in ['All', ...states])
                  WsSelectOption(value: s, label: words(s)),
              ],
              onChanged: (s) => setState(() => status = s),
            ),
          ),
        ?action,
      ],
    ),
  );

  Widget detail(String label, String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 135,
          child: Text(label, style: Theme.of(context).textTheme.bodySmall),
        ),
        Expanded(child: Text(text)),
      ],
    ),
  );
}
