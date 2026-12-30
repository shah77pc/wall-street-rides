import 'dart:async';

import 'package:flutter/material.dart';
import 'package:ride_maps/ride_maps.dart';
import 'package:wall_street_design/wall_street_design.dart';
import 'package:wall_street_design/ride_driver_components.dart';

import 'api.dart';
import 'controller.dart';

void main() => runApp(const OperationsApp());

class OperationsApp extends StatefulWidget {
  const OperationsApp({super.key, this.controller});
  final OpsController? controller;
  @override
  State<OperationsApp> createState() => _OperationsAppState();
}

class _OperationsAppState extends State<OperationsApp> {
  late final OpsController c = widget.controller ?? OpsController(OpsApi());
  ThemeMode mode = ThemeMode.dark;
  @override
  void dispose() {
    if (widget.controller == null) c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Ride Operations',
    debugShowCheckedModeBanner: false,
    theme: rideThemeData(Brightness.light),
    darkTheme: rideThemeData(Brightness.dark),
    themeMode: mode,
    home: AnimatedBuilder(
      animation: c,
      builder: (_, _) => c.session == null
          ? LoginPage(c)
          : OpsHome(
              c,
              onTheme: (value) => setState(
                () => mode = value ? ThemeMode.dark : ThemeMode.light,
              ),
            ),
    ),
  );
}

class OpsBrand extends StatelessWidget {
  const OpsBrand({super.key});
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: context.ws.contentPrimary,
          borderRadius: BorderRadius.circular(WsRadius.r300),
        ),
        child: Icon(Icons.hub_outlined, color: context.ws.backgroundPrimary),
      ),
      const SizedBox(width: WsSpace.s300),
      Text(
        'RIDE / OPERATIONS',
        style: WsType.labelLarge.copyWith(
          color: context.ws.contentPrimary,
          letterSpacing: 1.4,
        ),
      ),
    ],
  );
}

class LoginPage extends StatefulWidget {
  const LoginPage(this.c, {super.key});
  final OpsController c;
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final email = TextEditingController(), password = TextEditingController();
  final form = GlobalKey<FormState>();
  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> login() async {
    if (form.currentState!.validate()) {
      await widget.c.login(email.text.trim(), password.text);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(WsSpace.s600),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Form(
              key: form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const OpsBrand(),
                  const SizedBox(height: WsSpace.s800),
                  Text(
                    'Operations command.',
                    style: Theme.of(context).textTheme.displaySmall,
                  ),
                  const SizedBox(height: WsSpace.s200),
                  Text(
                    'Staff-only dispatch and support workspace. Access is scoped to your assigned role.',
                    style: WsType.paragraphLarge.copyWith(
                      color: context.ws.contentSecondary,
                    ),
                  ),
                  const SizedBox(height: WsSpace.s600),
                  if (demoMode)
                    const WsBanner(
                      message: 'Local demo staff accounts. No live external dispatch or payments.',
                      tone: WsTone.info,
                    ),
                  if (widget.c.loginError != null)
                    WsBanner(
                      message: widget.c.loginError!,
                      tone: WsTone.negative,
                    ),
                  const SizedBox(height: WsSpace.s400),
                  WsRideFormField(
                    controller: email,
                    label: 'Staff email',
                    keyboardType: TextInputType.emailAddress,
                    validator: (value) => (value ?? '').contains('@')
                        ? null
                        : 'Enter your staff email.',
                  ),
                  const SizedBox(height: WsSpace.s400),
                  WsRideFormField(
                    controller: password,
                    label: 'Password',
                    obscure: true,
                    validator: (value) =>
                        (value ?? '').isEmpty ? 'Enter your password.' : null,
                    onSubmitted: (_) => login(),
                  ),
                  const SizedBox(height: WsSpace.s600),
                  WsButton(
                    label: 'Sign in',
                    fullWidth: true,
                    size: WsButtonSize.large,
                    shape: WsButtonShape.rectangle,
                    loading: widget.c.busy,
                    onPressed: widget.c.busy ? null : login,
                  ),
                  if (demoMode) ...[
                    const SizedBox(height: WsSpace.s400),
                    for (final role in ['dispatcher', 'support', 'admin']) ...[
                      WsButton(
                        label: 'Fill demo $role email',
                        kind: WsButtonKind.secondary,
                        fullWidth: true,
                        onPressed: widget.c.busy
                            ? null
                            : () { email.text = '$role@example.test'; password.clear(); },
                      ),
                      const SizedBox(height: WsSpace.s200),
                    ],
                  ],
                  const SizedBox(height: WsSpace.s600),
                  Text(
                    'Server: $apiBase',
                    style: WsType.paragraphSmall.copyWith(
                      color: context.ws.contentSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class OpsHome extends StatefulWidget {
  const OpsHome(this.c, {super.key, required this.onTheme});
  final OpsController c;
  final ValueChanged<bool> onTheme;
  @override
  State<OpsHome> createState() => _OpsHomeState();
}

class _OpsHomeState extends State<OpsHome> {
  String selected = 'Overview';
  @override
  Widget build(BuildContext context) {
    final c = widget.c, s = c.session!;
    final tabs = [
      const WsNavItem(icon: Icons.dashboard_outlined, label: 'Overview'),
      if (s.dispatch)
        const WsNavItem(icon: Icons.local_taxi_outlined, label: 'Dispatch'),
      if (s.support)
        const WsNavItem(icon: Icons.support_agent, label: 'Support'),
      WsNavItem(
        icon: Icons.notifications_outlined,
        label: 'Inbox',
        badgeCount: c.unread,
      ),
      const WsNavItem(icon: Icons.person_outline, label: 'Account'),
    ];
    if (!tabs.any((tab) => tab.label == selected)) selected = 'Overview';
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final page = switch (selected) {
      'Dispatch' => DispatchPage(c),
      'Support' => SupportPage(c),
      'Inbox' => InboxPage(c),
      'Account' => AccountPage(c, onTheme: widget.onTheme),
      _ => OverviewPage(
        c,
        onNavigate: (value) => setState(() => selected = value),
      ),
    };
    return Scaffold(
      appBar: WsRideHeader(
        title: const OpsBrand(),
        actions: [
          if (wide) WsBadge(label: s.roleLabel, tone: WsTone.accent),
          if (demoMode) const WsBadge(label: 'DEMO', tone: WsTone.warning),
          WsIconButton(
            icon: Icons.notifications_outlined,
            semanticLabel: 'Notifications (${c.unread} unread)',
            badge: c.unread > 0 ? WsBadge(count: c.unread) : null,
            onPressed: () => setState(() => selected = 'Inbox'),
          ),
          WsIconButton(
            icon: Icons.refresh,
            semanticLabel: 'Refresh operations',
            loading: c.refreshing,
            onPressed: c.refreshing ? null : c.refresh,
          ),
        ],
      ),
      bottomNavigationBar: wide
          ? null
          : WsBottomNavigation(
              items: tabs,
              index: tabs.indexWhere((tab) => tab.label == selected),
              onChanged: (i) => setState(() => selected = tabs[i].label),
            ),
      body: SafeArea(
        child: Row(
          children: [
            if (wide)
              WsSideNavigation(
                sections: [WsNavSection(title: 'Staff workspace', items: tabs)],
                selected: selected,
                onSelected: (value) => setState(() => selected = value),
              ),
            Expanded(
              child: WsRefresh(
                onRefresh: c.refresh,
                child: ListView(
                  padding: EdgeInsets.all(wide ? WsSpace.s600 : WsSpace.s400),
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1440),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (c.actionError != null) ...[
                              WsBanner(
                                message: c.actionError!,
                                tone: WsTone.negative,
                              ),
                              const SizedBox(height: WsSpace.s300),
                            ],
                            RideMotionPage(identity: selected, child: page),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class Metric extends StatelessWidget {
  const Metric(
    this.label,
    this.value,
    this.icon, {
    super.key,
    this.tone = WsTone.neutral,
  });
  final String label, value;
  final IconData icon;
  final WsTone tone;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final compact = bounds.maxWidth < 230;
      return WsRidePanel(
        padding: EdgeInsets.all(compact ? WsSpace.s300 : WsSpace.s400),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  icon,
                  color: context.ws.contentAccent,
                  size: compact ? 18 : 24,
                ),
                const SizedBox(width: WsSpace.s200),
                Expanded(
                  child: Text(
                    label,
                    style: (compact ? WsType.labelSmall : WsType.labelMedium)
                        .copyWith(color: context.ws.contentSecondary),
                  ),
                ),
              ],
            ),
            SizedBox(height: compact ? WsSpace.s200 : WsSpace.s400),
            Text(
              value,
              style: (compact ? WsType.headingXlarge : WsType.displayMedium)
                  .copyWith(color: context.ws.contentPrimary),
            ),
            if (!compact) ...[
              const SizedBox(height: WsSpace.s100),
              WsBadge(label: 'SERVER', tone: tone),
            ],
          ],
        ),
      );
    },
  );
}

Widget metricGrid(BuildContext context, List<Widget> children) => LayoutBuilder(
  builder: (context, bounds) {
    final columns = bounds.maxWidth >= 1000
        ? 4
        : bounds.maxWidth >= 290
        ? 2
        : 1;
    final width = (bounds.maxWidth - (columns - 1) * WsSpace.s300) / columns;
    return Wrap(
      spacing: WsSpace.s300,
      runSpacing: WsSpace.s300,
      children: [
        for (final child in children) SizedBox(width: width, child: child),
      ],
    );
  },
);

class OverviewPage extends StatelessWidget {
  const OverviewPage(this.c, {super.key, required this.onNavigate});
  final OpsController c;
  final ValueChanged<String> onNavigate;
  @override
  Widget build(BuildContext context) {
    final s = c.session!, m = c.dashboard;
    final open = c.cases.where((item) => str(item, 'status') == 'open').length;
    String metric(String key) => m == null ? '—' : str(m, key, '—');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WsSectionHeading(
          title: 'Operations overview',
          subtitle: '${s.name} · ${s.roleLabel} · role-scoped operational data',
          size: WsHeadingSize.large,
        ),
        const SizedBox(height: WsSpace.s600),
        if (s.dispatch) ...[
          if (c.dispatchError != null)
            WsBanner(
              message: 'Dispatch data unavailable: ${c.dispatchError}',
              tone: WsTone.negative,
            ),
          const WsSectionHeading(
            title: 'Dispatch snapshot',
            subtitle: 'Live request and driver availability counters',
          ),
          const SizedBox(height: WsSpace.s300),
          metricGrid(context, [
            Metric(
              'Waiting requests',
              metric('requested_count'),
              Icons.pending_actions,
              tone: WsTone.warning,
            ),
            Metric('Active rides', metric('active_ride_count'), Icons.route),
            Metric(
              'Online drivers',
              metric('online_drivers'),
              Icons.sensors,
              tone: WsTone.positive,
            ),
            Metric(
              'Available drivers',
              metric('available_drivers'),
              Icons.local_taxi_outlined,
              tone: WsTone.positive,
            ),
          ]),
          const SizedBox(height: WsSpace.s300),
          WsButton(
            label: 'Open dispatch console',
            kind: WsButtonKind.accent,
            leadingIcon: Icons.arrow_forward,
            onPressed: () => onNavigate('Dispatch'),
          ),
          const SizedBox(height: WsSpace.s600),
        ],
        if (s.support) ...[
          if (c.supportError != null)
            WsBanner(
              message: 'Support data unavailable: ${c.supportError}',
              tone: WsTone.negative,
            ),
          const WsSectionHeading(
            title: 'Support snapshot',
            subtitle: 'Counts derived from your authorized case list',
          ),
          const SizedBox(height: WsSpace.s300),
          metricGrid(context, [
            Metric(
              'Open cases',
              c.supportError == null ? '$open' : '—',
              Icons.mark_email_unread_outlined,
              tone: WsTone.warning,
            ),
            Metric(
              'Safety cases',
              c.supportError == null
                  ? '${c.cases.where((r) => str(r, 'category') == 'safety' && str(r, 'status') == 'open').length}'
                  : '—',
              Icons.shield_outlined,
              tone: WsTone.negative,
            ),
            Metric(
              'Resolved cases',
              c.supportError == null
                  ? '${c.cases.where((r) => str(r, 'status') == 'resolved').length}'
                  : '—',
              Icons.task_alt,
              tone: WsTone.positive,
            ),
          ]),
          const SizedBox(height: WsSpace.s300),
          WsButton(
            label: 'Open support desk',
            kind: WsButtonKind.accent,
            leadingIcon: Icons.arrow_forward,
            onPressed: () => onNavigate('Support'),
          ),
        ],
        const SizedBox(height: WsSpace.s600),
        const WsBanner(
          message: 'Safety cases are platform support tickets, not emergency-service dispatch. Staff actions are authorized and validated by the server.',
          tone: WsTone.info,
        ),
      ],
    );
  }
}

String rideStatus(Json ride) => str(ride, 'status').replaceAll('_', ' ');
String address(Json ride, String key) =>
    str(map(ride[key]), 'address', 'Unknown address');
GeoPoint? geo(dynamic value) {
  final data = map(value);
  final lat = double.tryParse(str(data, 'lat')),
      lng = double.tryParse(str(data, 'lng'));
  if (lat == null ||
      lng == null ||
      !lat.isFinite ||
      !lng.isFinite ||
      lat.abs() > 90 ||
      lng.abs() > 180) {
    return null;
  }
  return GeoPoint(lat, lng);
}

String vehicle(Json driver) {
  final v = map(driver['vehicle']);
  return [
    str(v, 'make'),
    str(v, 'model'),
    str(v, 'plate'),
  ].where((s) => s.isNotEmpty).join(' · ');
}

class DispatchPage extends StatefulWidget {
  const DispatchPage(this.c, {super.key});
  final OpsController c;
  @override
  State<DispatchPage> createState() => _DispatchPageState();
}

class _DispatchPageState extends State<DispatchPage> {
  String filter = 'Waiting';
  bool phoneDetail = false;
  String? selectedId;
  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final all = [...c.queue, ...c.active];
    final filtered = filter == 'Waiting'
        ? c.queue
        : filter == 'Active'
        ? c.active
        : all;
    Json? selected;
    for (final r in all) {
      if (str(r, 'id') == selectedId) selected = r;
    }
    selected ??= filtered.isEmpty ? null : filtered.first;
    final left = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WsRidePanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const WsSectionHeading(
                title: 'Ride queue',
                subtitle: 'Requested and active assignments',
              ),
              const SizedBox(height: WsSpace.s300),
              WsSegmentedControl<String>(
                segments: [
                  for (final name in ['Waiting', 'Active', 'All'])
                    WsSegment(value: name, label: name),
                ],
                value: filter,
                onChanged: (value) => setState(() => filter = value),
              ),
              const SizedBox(height: WsSpace.s300),
              if (filtered.isEmpty)
                const WsEmptyState(
                  icon: Icons.inbox_outlined,
                  title: 'No matching rides',
                  message:
                      'New rides will appear after the next server refresh.',
                ),
              for (final ride in filtered) ...[
                WsListItem(
                  leadingIcon: Icons.local_taxi_outlined,
                  title: address(ride, 'dropoff'),
                  subtitle:
                      '${str(ride, 'rider_name', 'Rider')} · ${address(ride, 'pickup')}',
                  meta: timestamp(ride['created_at']),
                  trailing: WsBadge(
                    label: rideStatus(ride),
                    tone: str(ride, 'status') == 'requested'
                        ? WsTone.warning
                        : WsTone.positive,
                  ),
                  selected:
                      selected != null &&
                      str(selected, 'id') == str(ride, 'id'),
                  onPressed: () => setState(() {
                    selectedId = str(ride, 'id');
                    phoneDetail = true;
                  }),
                ),
                const WsDivider(),
              ],
            ],
          ),
        ),
        const SizedBox(height: WsSpace.s400),
        WsRidePanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              WsSectionHeading(
                title: 'Driver roster',
                subtitle:
                    '${c.drivers.where((d) => d['available_for_dispatch'] == true).length} available for dispatch',
              ),
              const SizedBox(height: WsSpace.s200),
              if (c.drivers.isEmpty) const Text('No driver records.'),
              for (final d in c.drivers) ...[
                WsListItem(
                  leadingIcon: Icons.person_outline,
                  title: str(d, 'name', 'Driver'),
                  subtitle: vehicle(d),
                  trailing: WsBadge(
                    label: d['available_for_dispatch'] == true
                        ? 'Available'
                        : d['online'] == true
                        ? 'Busy'
                        : 'Offline',
                    tone: d['available_for_dispatch'] == true
                        ? WsTone.positive
                        : WsTone.neutral,
                  ),
                ),
                const WsDivider(),
              ],
            ],
          ),
        ),
      ],
    );
    final right = selected == null
        ? const WsRidePanel(
            child: WsEmptyState(
              icon: Icons.map_outlined,
              title: 'Select a ride',
              message: 'See trip details and authorized driver candidates.',
            ),
          )
        : RideDispatchDetail(c, selected);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const WsSectionHeading(
          title: 'Dispatch command',
          subtitle: 'Review waiting rides, assigned trips and available drivers. Assignments are validated atomically by the backend.',
          size: WsHeadingSize.large,
        ),
        const SizedBox(height: WsSpace.s600),
        if (c.dispatchError != null) ...[
          WsBanner(message: c.dispatchError!, tone: WsTone.negative),
          const SizedBox(height: WsSpace.s300),
        ],
        LayoutBuilder(
          builder: (context, bounds) => bounds.maxWidth >= 760
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 4, child: left),
                    const SizedBox(width: WsSpace.s600),
                    Expanded(flex: 6, child: right),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    WsSegmentedControl<bool>(
                      segments: const [
                        WsSegment(value: false, label: 'Queue & drivers'),
                        WsSegment(value: true, label: 'Ride details'),
                      ],
                      value: phoneDetail,
                      onChanged: (value) => setState(() => phoneDetail = value),
                    ),
                    const SizedBox(height: WsSpace.s300),
                    RideMotionPage(
                      identity: phoneDetail,
                      child: phoneDetail ? right : left,
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

class RideDispatchDetail extends StatelessWidget {
  const RideDispatchDetail(this.c, this.ride, {super.key});
  final OpsController c;
  final Json ride;
  @override
  Widget build(BuildContext context) {
    final status = str(ride, 'status'),
        id = str(ride, 'id'),
        pickup = geo(ride['pickup']),
        drop = geo(ride['dropoff']);
    final candidates = c.drivers
        .where(
          (d) =>
              d['available_for_dispatch'] == true &&
              str(map(d['vehicle']), 'vehicle_type') ==
                  str(ride, 'vehicle_type'),
        )
        .toList();
    final markers = [
      if (pickup != null)
        RideMarker(
          id: 'pickup',
          point: pickup,
          label: 'Pickup',
          kind: RideMarkerKind.pickup,
        ),
      if (drop != null)
        RideMarker(
          id: 'dropoff',
          point: drop,
          label: 'Drop-off',
          kind: RideMarkerKind.dropoff,
        ),
      for (final d in c.drivers)
        if (geo(d['location']) != null)
          RideMarker(
            id: str(d, 'id'),
            point: geo(d['location'])!,
            label: str(d, 'name'),
            kind: RideMarkerKind.driver,
          ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WsRidePanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: WsSectionHeading(
                      title: str(ride, 'rider_name', 'Ride'),
                      subtitle: 'ID $id',
                    ),
                  ),
                  WsBadge(
                    label: rideStatus(ride),
                    tone: status == 'requested'
                        ? WsTone.warning
                        : WsTone.positive,
                  ),
                ],
              ),
              const SizedBox(height: WsSpace.s400),
              Text(
                money(
                  integer(ride, 'fare_cents'),
                  str(ride, 'currency', 'USD'),
                ),
                style: Theme.of(context).textTheme.displaySmall,
              ),
              Text(
                '${str(ride, 'distance_km', '—')} km · ${str(ride, 'duration_min', '—')} min · ${str(ride, 'vehicle_type', '—')}',
                style: WsType.paragraphSmall.copyWith(
                  color: context.ws.contentSecondary,
                ),
              ),
              const SizedBox(height: WsSpace.s400),
              WsListItem(
                leadingIcon: Icons.radio_button_checked,
                title: 'Pickup',
                subtitle: address(ride, 'pickup'),
              ),
              const WsDivider(),
              WsListItem(
                leadingIcon: Icons.location_on_outlined,
                title: 'Drop-off',
                subtitle: address(ride, 'dropoff'),
              ),
              if (ride['driver_id'] != null)
                WsListItem(
                  leadingIcon: Icons.person_outline,
                  title: 'Assigned driver',
                  subtitle: str(ride, 'driver_name', str(ride, 'driver_id')),
                ),
            ],
          ),
        ),
        const SizedBox(height: WsSpace.s400),
        WsRidePanel(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.all(WsSpace.s400),
                child: WsSectionHeading(
                  title: 'Dispatch geography',
                  subtitle: 'Authorized driver positions · schematic map',
                ),
              ),
              SizedBox(
                height: 330,
                child: RideMap(
                  markers: markers,
                  center: pickup ?? drop,
                  route: pickup != null && drop != null
                      ? [pickup, drop]
                      : const [],
                  simulatedRoute: true,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: WsSpace.s400),
        if (status == 'requested')
          WsRidePanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const WsSectionHeading(
                  title: 'Manual assignment',
                  subtitle: 'Online, available drivers with a matching vehicle. Server performs final eligibility checks.',
                ),
                const SizedBox(height: WsSpace.s300),
                if (candidates.isEmpty)
                  const WsEmptyState(
                    icon: Icons.person_search_outlined,
                    title: 'No candidate drivers',
                    message:
                        'Refresh when more eligible drivers become available.',
                  ),
                for (final d in candidates) ...[
                  WsListItem(
                    leadingIcon: Icons.person_outline,
                    title: str(d, 'name'),
                    subtitle: vehicle(d),
                    trailing: WsButton(
                      label: 'Assign',
                      kind: WsButtonKind.accent,
                      size: WsButtonSize.small,
                      onPressed: c.busy
                          ? null
                          : () => confirmAssign(context, d),
                    ),
                  ),
                  const WsDivider(),
                ],
              ],
            ),
          ),
        if (status == 'requested' ||
            status == 'accepted' ||
            status == 'arrived') ...[
          const SizedBox(height: WsSpace.s300),
          WsButton(
            label: 'Cancel pre-trip ride',
            kind: WsButtonKind.danger,
            onPressed: c.busy ? null : () => cancelRide(context),
          ),
        ],
      ],
    );
  }

  Future<void> confirmAssign(BuildContext context, Json driver) async {
    final confirmed = await showWsDialog<bool>(
      context,
      builder: (ctx) => WsDialog(
        title: 'Assign this driver?',
        body:
            'Assign ${str(driver, 'name')} to ride ${str(ride, 'id')} from ${address(ride, 'pickup')} to ${address(ride, 'dropoff')}.',
        primaryLabel: 'Confirm assignment',
        onPrimary: () => Navigator.pop(ctx, true),
        secondaryLabel: 'Keep waiting',
        onSecondary: () => Navigator.pop(ctx, false),
      ),
    );
    if (confirmed == true) await c.assign(str(ride, 'id'), str(driver, 'id'));
  }

  Future<void> cancelRide(BuildContext context) async {
    final value = await inputDialog(
      context,
      title: 'Cancel pre-trip ride?',
      label: 'Cancellation reason',
      primary: 'Confirm cancellation',
      caption: 'This cancels the ride for its participants. Only rides that have not started may be canceled.',
      destructive: true,
    );
    if (value != null) await c.cancel(str(ride, 'id'), value);
  }
}

Future<String?> inputDialog(
  BuildContext context, {
  required String title,
  required String label,
  required String primary,
  String? caption,
  String initial = '',
  bool destructive = false,
}) async {
  final controller = TextEditingController(text: initial),
      form = GlobalKey<FormState>();
  final result = await showWsDialog<String>(
    context,
    builder: (ctx) => WsDialog(
      title: title,
      body: caption,
      destructive: destructive,
      primaryAutofocus: false,
      content: Form(
        key: form,
        child: WsRideFormField(
          controller: controller,
          label: label,
          multiline: true,
          validator: (value) =>
              (value ?? '').trim().isEmpty ? 'Enter a value.' : null,
        ),
      ),
      primaryLabel: primary,
      onPrimary: () {
        if (form.currentState!.validate()) {
          Navigator.pop(ctx, controller.text.trim());
        }
      },
      secondaryLabel: 'Back',
      onSecondary: () => Navigator.pop(ctx),
    ),
  );
  controller.dispose();
  return result;
}

class SupportPage extends StatefulWidget {
  const SupportPage(this.c, {super.key});
  final OpsController c;
  @override
  State<SupportPage> createState() => _SupportPageState();
}

class _SupportPageState extends State<SupportPage> {
  String filter = 'Open';
  bool phoneDetail = false;
  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final tickets = c.cases
        .where(
          (t) =>
              filter == 'All' ||
              (filter == 'Safety'
                  ? str(t, 'category') == 'safety' && str(t, 'status') == 'open'
                  : str(t, 'status') == filter.toLowerCase()),
        )
        .toList();
    final left = WsRidePanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const WsSectionHeading(
            title: 'Case queue',
            subtitle: 'Safety cases are prioritized; choose a ticket to inspect its history.',
          ),
          const SizedBox(height: WsSpace.s300),
          Wrap(
            spacing: WsSpace.s200,
            runSpacing: WsSpace.s200,
            children: [
              for (final name in ['Open', 'Safety', 'Resolved', 'All'])
                WsTag(
                  label: name,
                  selected: filter == name,
                  onSelected: (_) => setState(() => filter = name),
                ),
            ],
          ),
          const SizedBox(height: WsSpace.s300),
          if (tickets.isEmpty)
            const WsEmptyState(
              icon: Icons.inbox_outlined,
              title: 'No matching cases',
              message: 'Choose another filter or refresh.',
            ),
          for (final ticket in tickets) ...[
            WsListItem(
              leadingIcon: str(ticket, 'category') == 'safety'
                  ? Icons.shield_outlined
                  : Icons.support_agent,
              title: str(ticket, 'subject', 'Support case'),
              subtitle:
                  '${str(ticket, 'user_name', 'Platform user')} · ${str(ticket, 'category')} · ${integer(ticket, 'note_count')} notes',
              meta: timestamp(ticket['created_at']),
              selected: str(c.selectedCase ?? {}, 'id') == str(ticket, 'id'),
              trailing: WsBadge(
                label: str(ticket, 'status'),
                tone: str(ticket, 'category') == 'safety'
                    ? WsTone.negative
                    : str(ticket, 'status') == 'open'
                    ? WsTone.warning
                    : WsTone.positive,
              ),
              onPressed: c.loadingCase
                  ? null
                  : () {
                      setState(() => phoneDetail = true);
                      unawaited(c.chooseCase(str(ticket, 'id')));
                    },
            ),
            const WsDivider(),
          ],
        ],
      ),
    );
    final right = c.loadingCase
        ? const WsRidePanel(
            child: WsProgressCircle(semanticLabel: 'Loading support case'),
          )
        : c.selectedCase == null
        ? const WsRidePanel(
            child: WsEmptyState(
              icon: Icons.support_agent,
              title: 'Select a case',
              message: 'Inspect the user message, response and internal staff notes.',
            ),
          )
        : CaseDetail(c, c.selectedCase!);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const WsSectionHeading(
          title: 'Support operations',
          subtitle: 'Triage support requests, maintain internal notes, and communicate a status through each case.',
          size: WsHeadingSize.large,
        ),
        const SizedBox(height: WsSpace.s400),
        const WsBanner(
          message: 'If someone is in immediate danger, emergency services must be contacted separately. This console handles support cases only.',
          tone: WsTone.info,
        ),
        const SizedBox(height: WsSpace.s400),
        if (c.supportError != null) ...[
          WsBanner(message: c.supportError!, tone: WsTone.negative),
          const SizedBox(height: WsSpace.s300),
        ],
        LayoutBuilder(
          builder: (context, bounds) => bounds.maxWidth >= 760
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 4, child: left),
                    const SizedBox(width: WsSpace.s600),
                    Expanded(flex: 6, child: right),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    WsSegmentedControl<bool>(
                      segments: const [
                        WsSegment(value: false, label: 'Case queue'),
                        WsSegment(value: true, label: 'Case details'),
                      ],
                      value: phoneDetail,
                      onChanged: (value) => setState(() => phoneDetail = value),
                    ),
                    const SizedBox(height: WsSpace.s300),
                    RideMotionPage(
                      identity: phoneDetail,
                      child: phoneDetail ? right : left,
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

class CaseDetail extends StatelessWidget {
  const CaseDetail(this.c, this.ticket, {super.key});
  final OpsController c;
  final Json ticket;
  @override
  Widget build(BuildContext context) {
    final id = str(ticket, 'id'),
        status = str(ticket, 'status'),
        safety = str(ticket, 'category') == 'safety';
    final notes = rows(ticket['notes']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WsRidePanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: WsSectionHeading(
                      title: str(ticket, 'subject', 'Support case'),
                      subtitle: 'Case $id',
                    ),
                  ),
                  WsBadge(
                    label: status,
                    tone: status == 'open' ? WsTone.warning : WsTone.positive,
                  ),
                ],
              ),
              const SizedBox(height: WsSpace.s300),
              if (safety) ...[
                const WsBanner(
                  message: 'Safety priority. Follow your platform safety escalation process; this is not emergency dispatch.',
                  tone: WsTone.negative,
                ),
                const SizedBox(height: WsSpace.s300),
              ],
              WsListItem(
                leadingIcon: Icons.person_outline,
                title: str(ticket, 'user_name', 'Platform user'),
                subtitle:
                    'Category: ${str(ticket, 'category')} · Created ${timestamp(ticket['created_at'])}',
              ),
              if (ticket['ride_id'] != null)
                WsListItem(
                  leadingIcon: Icons.route,
                  title: 'Related ride',
                  subtitle: str(ticket, 'ride_id'),
                ),
              const WsDivider(),
              const SizedBox(height: WsSpace.s300),
              const WsSectionHeading(title: 'Reported issue'),
              const SizedBox(height: WsSpace.s200),
              Text(str(ticket, 'message', 'No message')),
              const SizedBox(height: WsSpace.s400),
              const WsSectionHeading(title: 'Latest response'),
              const SizedBox(height: WsSpace.s200),
              Text(str(ticket, 'response', 'No response recorded.')),
              const SizedBox(height: WsSpace.s400),
              Wrap(
                spacing: WsSpace.s200,
                runSpacing: WsSpace.s200,
                children: [
                  WsButton(
                    label: 'Update response',
                    kind: WsButtonKind.accent,
                    onPressed: c.busy
                        ? null
                        : () => updateResponse(context, id, status),
                  ),
                  WsButton(
                    label: status == 'open' ? 'Resolve case' : 'Reopen case',
                    kind: WsButtonKind.secondary,
                    onPressed: c.busy
                        ? null
                        : () => changeStatus(context, id, status),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: WsSpace.s400),
        WsRidePanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              WsSectionHeading(
                title: 'Internal case history',
                subtitle:
                    '${notes.length} staff notes · not shown to the requesting user',
              ),
              const SizedBox(height: WsSpace.s300),
              if (notes.isEmpty) const Text('No internal notes.'),
              for (final note in notes) ...[
                WsListItem(
                  leadingIcon: Icons.sticky_note_2_outlined,
                  title: str(note, 'author_name', 'Staff member'),
                  subtitle: str(note, 'text'),
                  meta: timestamp(note['created_at']),
                ),
                const WsDivider(),
              ],
              const SizedBox(height: WsSpace.s300),
              WsButton(
                label: 'Add internal note',
                fullWidth: true,
                kind: WsButtonKind.secondary,
                leadingIcon: Icons.note_add_outlined,
                onPressed: c.busy ? null : () => addNote(context, id),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> updateResponse(
    BuildContext context,
    String id,
    String status,
  ) async {
    final response = await inputDialog(
      context,
      title: 'Update case response',
      label: 'Response to requester',
      primary: 'Save response',
      caption: 'This response is recorded on the support case and may be read by the requesting user.',
      initial: str(ticket, 'response'),
    );
    if (response != null) await c.updateCase(id, status, response);
  }

  Future<void> changeStatus(
    BuildContext context,
    String id,
    String status,
  ) async {
    final next = status == 'open' ? 'resolved' : 'open';
    final result = await showWsDialog<bool>(
      context,
      builder: (ctx) => WsDialog(
        title: next == 'resolved' ? 'Resolve this case?' : 'Reopen this case?',
        body: 'This changes the server-side case status and keeps its notes.',
        primaryLabel: next == 'resolved' ? 'Confirm resolve' : 'Confirm reopen',
        onPrimary: () => Navigator.pop(ctx, true),
        secondaryLabel: 'Keep status',
        onSecondary: () => Navigator.pop(ctx, false),
      ),
    );
    if (result == true) await c.updateCase(id, next, null);
  }

  Future<void> addNote(BuildContext context, String id) async {
    final note = await inputDialog(
      context,
      title: 'Add internal note',
      label: 'Staff note',
      primary: 'Save internal note',
      caption: 'Internal staff record, not a response to the customer.',
    );
    if (note != null) await c.addNote(id, note);
  }
}

class InboxPage extends StatefulWidget {
  const InboxPage(this.c, {super.key});
  final OpsController c;
  @override
  State<InboxPage> createState() => _InboxPageState();
}

class _InboxPageState extends State<InboxPage> {
  bool unreadOnly = false;
  @override
  Widget build(BuildContext context) {
    final c = widget.c,
        items = c.notifications
            .where((n) => !unreadOnly || n['read_at'] == null)
            .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WsSectionHeading(
          title: 'Staff inbox',
          subtitle: 'Role-scoped persistent notifications · ${c.unread} unread',
          size: WsHeadingSize.large,
        ),
        const SizedBox(height: WsSpace.s600),
        if (c.inboxError != null)
          WsBanner(message: c.inboxError!, tone: WsTone.negative),
        WsRidePanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: WsSpace.s200,
                runSpacing: WsSpace.s200,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  WsTag(
                    label: 'All',
                    selected: !unreadOnly,
                    onSelected: (_) => setState(() => unreadOnly = false),
                  ),
                  WsTag(
                    label: 'Unread',
                    selected: unreadOnly,
                    onSelected: (_) => setState(() => unreadOnly = true),
                  ),
                  WsButton(
                    label: 'Mark all read',
                    kind: WsButtonKind.secondary,
                    onPressed: c.busy || c.unread == 0 ? null : c.markAll,
                  ),
                ],
              ),
              const SizedBox(height: WsSpace.s300),
              if (items.isEmpty)
                const WsEmptyState(
                  icon: Icons.notifications_none,
                  title: 'No matching notifications',
                  message: 'New staff notifications appear when available from the platform.',
                ),
              for (final item in items) ...[
                WsListItem(
                  leadingIcon: Icons.notifications_outlined,
                  title: str(item, 'title', 'Notification'),
                  subtitle: str(item, 'message'),
                  meta: timestamp(item['created_at']),
                  trailing: item['read_at'] == null
                      ? WsIconButton(
                          icon: Icons.circle,
                          semanticLabel: 'Mark notification read',
                          onPressed: c.busy ? null : () => c.markRead(item),
                          size: WsButtonSize.small,
                        )
                      : const Icon(Icons.done),
                  onPressed: item['read_at'] == null && !c.busy
                      ? () => c.markRead(item)
                      : null,
                ),
                const WsDivider(),
              ],
              if (c.nextNotification != null)
                WsButton(
                  label: 'Load older notifications',
                  kind: WsButtonKind.tertiary,
                  fullWidth: true,
                  onPressed: c.busy ? null : c.loadOlder,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class AccountPage extends StatelessWidget {
  const AccountPage(this.c, {super.key, required this.onTheme});
  final OpsController c;
  final ValueChanged<bool> onTheme;
  @override
  Widget build(BuildContext context) {
    final s = c.session!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const WsSectionHeading(
          title: 'Staff account',
          subtitle: 'Role permissions and appearance',
          size: WsHeadingSize.large,
        ),
        const SizedBox(height: WsSpace.s600),
        WsRidePanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              WsListItem(
                leading: WsAvatar(name: s.name, size: WsAvatarSize.large),
                title: s.name,
                subtitle: str(s.user, 'email'),
                trailing: WsBadge(label: s.roleLabel, tone: WsTone.accent),
              ),
              const WsDivider(),
              WsListItem(
                leadingIcon: Icons.local_taxi_outlined,
                title: 'Dispatch permission',
                trailing: WsBadge(
                  label: s.dispatch ? 'Allowed' : 'Restricted',
                  tone: s.dispatch ? WsTone.positive : WsTone.neutral,
                ),
              ),
              WsListItem(
                leadingIcon: Icons.support_agent,
                title: 'Support permission',
                trailing: WsBadge(
                  label: s.support ? 'Allowed' : 'Restricted',
                  tone: s.support ? WsTone.positive : WsTone.neutral,
                ),
              ),
              const WsDivider(),
              const SizedBox(height: WsSpace.s300),
              WsSwitch(
                value: Theme.of(context).brightness == Brightness.dark,
                onChanged: onTheme,
                label: 'Dark interface',
                description: 'Wall Street dark and light modes',
              ),
            ],
          ),
        ),
        const SizedBox(height: WsSpace.s400),
        WsButton(
          label: 'Sign out',
          kind: WsButtonKind.secondary,
          fullWidth: true,
          loading: c.busy,
          onPressed: c.busy ? null : c.signOut,
        ),
      ],
    );
  }
}
