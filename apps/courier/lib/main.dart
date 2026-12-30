import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:flutter/material.dart';
import 'package:ride_maps/ride_maps.dart';
import 'package:wall_street_design/wall_street_design.dart';
import 'package:wall_street_design/ride_driver_components.dart';

import 'api.dart';
import 'controller.dart';

void main() => runApp(const CourierApp());

class CourierApp extends StatefulWidget {
  const CourierApp({super.key, this.controller});
  final CourierController? controller;
  @override
  State<CourierApp> createState() => _CourierAppState();
}

class _CourierAppState extends State<CourierApp> {
  late final CourierController c =
      widget.controller ?? CourierController(CourierApi());
  ThemeMode mode = ThemeMode.dark;
  @override
  void dispose() {
    if (widget.controller == null) c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Ride Courier',
    debugShowCheckedModeBanner: false,
    theme: rideThemeData(Brightness.light),
    darkTheme: rideThemeData(Brightness.dark),
    themeMode: mode,
    home: AnimatedBuilder(
      animation: c,
      builder: (_, _) => c.signedIn
          ? CourierHome(
              c,
              onTheme: (dark) => setState(
                () => mode = dark ? ThemeMode.dark : ThemeMode.light,
              ),
            )
          : CourierLogin(c),
    ),
  );
}

class Brand extends StatelessWidget {
  const Brand({super.key});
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
        child: Icon(
          Icons.inventory_2_outlined,
          color: context.ws.backgroundPrimary,
        ),
      ),
      const SizedBox(width: WsSpace.s300),
      Text(
        'RIDE / COURIER',
        style: WsType.labelLarge.copyWith(
          color: context.ws.contentPrimary,
          letterSpacing: 1.5,
        ),
      ),
    ],
  );
}

class CourierLogin extends StatefulWidget {
  const CourierLogin(this.c, {super.key});
  final CourierController c;
  @override
  State<CourierLogin> createState() => _CourierLoginState();
}

class _CourierLoginState extends State<CourierLogin> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController(),
      email = TextEditingController(),
      password = TextEditingController();
  bool register = false;
  @override
  void dispose() {
    name.dispose();
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (form.currentState!.validate()) {
      await widget.c.login(
        email.text.trim(),
        password.text,
        name: register ? name.text.trim() : null,
      );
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
                  const Brand(),
                  const SizedBox(height: WsSpace.s800),
                  Text(
                    register ? 'Deliver with us.' : 'Your next delivery.',
                    style: Theme.of(context).textTheme.displaySmall,
                  ),
                  const SizedBox(height: WsSpace.s200),
                  Text(
                    'Manage parcel requests, pickups, delivery confirmation and earnings.',
                    style: WsType.paragraphLarge.copyWith(
                      color: context.ws.contentSecondary,
                    ),
                  ),
                  const SizedBox(height: WsSpace.s600),
                  if (demoMode)
                    const WsBanner(
                      message: 'Local demo. GPS, parcel payments and earnings settlement are simulated.',
                      tone: WsTone.info,
                    ),
                  if (widget.c.error != null)
                    WsBanner(message: widget.c.error!, tone: WsTone.negative),
                  const SizedBox(height: WsSpace.s300),
                  if (register) ...[
                    WsRideFormField(
                      controller: name,
                      label: 'Full name',
                      validator: (v) => (v ?? '').trim().length < 2
                          ? 'Enter your name.'
                          : null,
                    ),
                    const SizedBox(height: WsSpace.s300),
                  ],
                  WsRideFormField(
                    controller: email,
                    label: 'Courier email',
                    keyboardType: TextInputType.emailAddress,
                    validator: (v) =>
                        (v ?? '').contains('@') ? null : 'Enter a valid email.',
                  ),
                  const SizedBox(height: WsSpace.s300),
                  WsRideFormField(
                    controller: password,
                    label: 'Password',
                    obscure: true,
                    validator: (v) => (v ?? '').length < (register ? 8 : 1)
                        ? 'Enter your password.'
                        : null,
                    onSubmitted: (_) => submit(),
                  ),
                  const SizedBox(height: WsSpace.s600),
                  WsButton(
                    label: register ? 'Create courier account' : 'Sign in',
                    size: WsButtonSize.large,
                    fullWidth: true,
                    loading: widget.c.busy,
                    onPressed: widget.c.busy ? null : submit,
                  ),
                  WsButton(
                    label: register
                        ? 'Already registered? Sign in'
                        : 'Register as a courier',
                    kind: WsButtonKind.tertiary,
                    fullWidth: true,
                    onPressed: widget.c.busy
                        ? null
                        : () => setState(() => register = !register),
                  ),
                  if (demoMode)
                    WsButton(
                      label: 'Fill demo courier email',
                      kind: WsButtonKind.secondary,
                      fullWidth: true,
                      onPressed: widget.c.busy
                          ? null
                          : () { email.text = 'courier@example.test'; password.clear(); },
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

class CourierHome extends StatefulWidget {
  const CourierHome(this.c, {super.key, required this.onTheme});
  final CourierController c;
  final ValueChanged<bool> onTheme;
  @override
  State<CourierHome> createState() => _CourierHomeState();
}

class _CourierHomeState extends State<CourierHome> with WidgetsBindingObserver {
  int index = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(widget.c.lifecycle(true));
    } else if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      unawaited(widget.c.lifecycle(false));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c, wide = MediaQuery.sizeOf(context).width >= 900;
    final items = [
      const WsNavItem(icon: Icons.route, label: 'Deliver'),
      const WsNavItem(
        icon: Icons.account_balance_wallet_outlined,
        label: 'Earnings',
      ),
      const WsNavItem(icon: Icons.history, label: 'History'),
      WsNavItem(
        icon: Icons.notifications_outlined,
        label: 'Inbox',
        badgeCount: c.unread,
      ),
      const WsNavItem(icon: Icons.person_outline, label: 'Account'),
    ];
    final page = switch (index) {
      1 => EarningsPage(c),
      2 => HistoryPage(c),
      3 => InboxPage(c),
      4 => AccountPage(c, onTheme: widget.onTheme),
      _ => DeliverPage(c),
    };
    final mobileCockpit = !wide && index == 0;
    final headerActions = <Widget>[
      if (demoMode && !mobileCockpit)
        const WsBadge(label: 'DEMO', tone: WsTone.warning),
      WsIconButton(
        icon: Icons.notifications_outlined,
        semanticLabel: 'Notifications (${c.unread})',
        badge: c.unread > 0 ? WsBadge(count: c.unread) : null,
        onPressed: () => setState(() => index = 3),
      ),
      WsIconButton(
        icon: Icons.refresh,
        semanticLabel: 'Refresh deliveries',
        loading: c.refreshing,
        onPressed: c.refreshing ? null : c.refresh,
      ),

      if (!wide)
        WsIconButton(
          semanticLabel: 'Open workspace menu',
          icon: Icons.menu,
          onPressed: () => showWsDialog<void>(
            context,
            builder: (dialogContext) => WsRideDialog(
              title: const Text('Courier workspace'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < items.length; i++)
                    WsListItem(
                      title: items[i].label,
                      leadingIcon: items[i].icon,
                      trailing: i == index
                          ? Icon(Icons.check, color: context.ws.contentAccent)
                          : const Icon(Icons.chevron_right),
                      onPressed: () {
                        Navigator.pop(dialogContext);
                        setState(() => index = i);
                      },
                    ),
                ],
              ),
            ),
          ),
        ),
    ];
    return Scaffold(
      appBar: mobileCockpit
          ? null
          : WsRideHeader(title: const Brand(), actions: headerActions),
      body: SafeArea(
        child: mobileCockpit
            ? CourierFullScreenCockpit(c, actions: headerActions)
            : Row(
                children: [
                  if (wide)
                    WsSideNavigation(
                      sections: [
                        WsNavSection(title: 'Courier workspace', items: items),
                      ],
                      selected: items[index].label,
                      onSelected: (label) => setState(
                        () => index = items.indexWhere(
                          (item) => item.label == label,
                        ),
                      ),
                    ),
                  Expanded(
                    child: WsRefresh(
                      onRefresh: c.refresh,
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(WsSpace.s400),
                        children: [
                          Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1200),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (c.error != null) ...[
                                    WsBanner(
                                      message: c.error!,
                                      tone: WsTone.negative,
                                    ),
                                    const SizedBox(height: WsSpace.s300),
                                  ],
                                  if (c.gpsError != null && index == 0) ...[
                                    WsBanner(
                                      message: c.gpsError!,
                                      tone: WsTone.warning,
                                    ),
                                    const SizedBox(height: WsSpace.s300),
                                  ],
                                  RideMotionPage(identity: index, child: page),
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

String status(Json d) => str(d, 'status').replaceAll('_', ' ');
String place(Json d, String key) => str(
  map(d[key]),
  'address',
  key == 'pickup' ? 'Approximate pickup area' : 'Approximate drop-off area',
);
String amount(Json d) =>
    cash(number(d, 'courier_earnings_cents'), str(d, 'currency', 'USD'));

class DeliverPage extends StatelessWidget {
  const DeliverPage(this.c, {super.key});
  final CourierController c;
  @override
  Widget build(BuildContext context) {
    if (MediaQuery.sizeOf(context).width < 900) return CourierMobilePage(c);
    final p = c.profile!,
        active = c.active,
        preview = active ?? (c.requests.isEmpty ? null : c.requests.first);
    final dashboard = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ShiftPanel(c),
        const SizedBox(height: WsSpace.s400),
        CourierMap(c, preview),
      ],
    );
    final work = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (active != null) ...[
          const WsSectionHeading(
            title: 'Active delivery',
            subtitle: 'Complete each authenticated delivery checkpoint.',
          ),
          const SizedBox(height: WsSpace.s300),
          DeliveryCard(c, active, offer: false),
        ] else ...[
          WsSectionHeading(
            title: 'Nearby parcel requests',
            subtitle: p['online'] == true
                ? 'Incoming deliveries · refreshed every 4 seconds'
                : 'Go online to receive matching parcel requests.',
          ),
          const SizedBox(height: WsSpace.s300),
          if (c.requests.isEmpty)
            const WsRidePanel(
              child: WsEmptyState(
                icon: Icons.inventory_2_outlined,
                title: 'No new parcels',
                message: 'Available requests will appear here.',
              ),
            ),
          for (final offer in c.requests) ...[
            DeliveryCard(c, offer, offer: true),
            const SizedBox(height: WsSpace.s300),
          ],
        ],
        const SizedBox(height: WsSpace.s600),
        EarningsPanel(c.earnings),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            WsAvatar(name: str(p, 'name', 'Courier'), size: WsAvatarSize.large),
            const SizedBox(width: WsSpace.s300),
            Expanded(
              child: WsSectionHeading(
                title: 'Hi, ${str(p, 'name', 'Courier').split(' ').first}.',
                subtitle: 'Parcel delivery operations',
                size: WsHeadingSize.large,
              ),
            ),
            WsBadge(
              label: p['online'] == true ? 'ONLINE' : 'OFFLINE',
              tone: p['online'] == true ? WsTone.positive : WsTone.neutral,
            ),
          ],
        ),
        const SizedBox(height: WsSpace.s600),
        LayoutBuilder(
          builder: (context, bounds) => bounds.maxWidth >= 760
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 6, child: dashboard),
                    const SizedBox(width: WsSpace.s600),
                    Expanded(flex: 4, child: work),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    dashboard,
                    const SizedBox(height: WsSpace.s600),
                    work,
                  ],
                ),
        ),
      ],
    );
  }
}

class CourierFullScreenCockpit extends StatelessWidget {
  const CourierFullScreenCockpit(this.c, {super.key, required this.actions});
  final CourierController c;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) {
    final p = c.profile!, active = c.active;
    final online = p['online'] == true;
    final offer = online && c.tracking && c.requests.isNotEmpty
        ? c.requests.first
        : null;
    final primary = active != null
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: WsSpace.s200,
                runSpacing: WsSpace.s100,
                children: [
                  const WsBadge(
                    label: 'ACTIVE DELIVERY',
                    tone: WsTone.positive,
                  ),
                  WsSwitcher(
                    switchKey: c.tracking,
                    kind: WsSwitchKind.fade,
                    child: WsBadge(
                      label: c.tracking ? 'GPS live' : 'GPS paused',
                      tone: c.tracking ? WsTone.positive : WsTone.warning,
                      icon: Icons.gps_fixed,
                    ),
                  ),
                  if (p['online'] == true && !c.tracking)
                    WsButton(
                      label: 'Resume location',
                      kind: WsButtonKind.secondary,
                      size: WsButtonSize.small,
                      onPressed: c.busy
                          ? null
                          : () => confirmCourierOnline(
                              context,
                              c,
                              c.transportMode,
                            ),
                    ),
                ],
              ),
              const SizedBox(height: WsSpace.s200),
              Row(
                children: [
                  Expanded(
                    child: WsSwitcher(
                      switchKey: str(active, 'status'),
                      kind: WsSwitchKind.axisX,
                      child: Text(
                        deliveryStage(active),
                        style: WsType.headingLarge.copyWith(
                          color: context.ws.contentPrimary,
                        ),
                      ),
                    ),
                  ),
                  WsIconButton(
                    key: const Key('parcelSheetButton'),
                    icon: Icons.expand_less,
                    semanticLabel: 'Expand parcel details',
                    size: WsButtonSize.small,
                    onPressed: () => openCourierJobSheet(context, c),
                  ),
                ],
              ),
              const SizedBox(height: WsSpace.s200),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    str(active, 'status') == 'accepted'
                        ? Icons.radio_button_checked
                        : Icons.location_on_outlined,
                    color: context.ws.contentAccent,
                  ),
                  const SizedBox(width: WsSpace.s200),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          str(active, 'status') == 'accepted'
                              ? 'Pickup'
                              : 'Drop-off',
                          style: WsType.labelSmall.copyWith(
                            color: context.ws.contentSecondary,
                          ),
                        ),
                        Text(
                          place(
                            active,
                            str(active, 'status') == 'accepted'
                                ? 'pickup'
                                : 'dropoff',
                          ),
                          style: WsType.headingSmall.copyWith(
                            color: context.ws.contentPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  WsIconButton(
                    icon: Icons.support_agent,
                    semanticLabel: 'Report issue',
                    onPressed: c.busy
                        ? null
                        : () => showWsDialog<void>(
                            context,
                            builder: (_) => IssueDialog(c, active),
                          ),
                    kind: WsIconButtonKind.secondary,
                  ),
                ],
              ),
              const SizedBox(height: WsSpace.s200),
              WsProgressSteps(
                steps: const [
                  'Accepted',
                  'Picked up',
                  'In transit',
                  'Delivered',
                ],
                current: deliveryStep(active),
              ),
            ],
          )
        : offer != null
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                liveRegion: true,
                child: const WsBadge(
                  label: 'NEW DELIVERY',
                  tone: WsTone.accent,
                ),
              ),
              const SizedBox(height: WsSpace.s200),
              Text(
                place(offer, 'pickup'),
                style: WsType.headingSmall.copyWith(
                  color: context.ws.contentPrimary,
                ),
              ),
              Text(
                'To ${place(offer, 'dropoff')}',
                style: WsType.paragraphMedium.copyWith(
                  color: context.ws.contentSecondary,
                ),
              ),
              Text(
                '${str(offer, 'package_size', 'parcel')} · ${str(offer, 'distance_km', '-')} km',
                style: WsType.paragraphSmall.copyWith(
                  color: context.ws.contentSecondary,
                ),
              ),
            ],
          )
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                online ? 'Finding nearby deliveries' : 'Ready for your shift',
                style: WsType.headingMedium.copyWith(
                  color: context.ws.contentPrimary,
                ),
              ),
              const SizedBox(height: WsSpace.s200),
              const WsSectionHeading(title: 'Transport mode'),
              const SizedBox(height: WsSpace.s200),
              WsSegmentedControl<String>(
                segments: const [
                  WsSegment(
                    value: 'bike',
                    label: 'Bike',
                    icon: Icons.pedal_bike,
                  ),
                  WsSegment(
                    value: 'car',
                    label: 'Car',
                    icon: Icons.directions_car_outlined,
                  ),
                  WsSegment(
                    value: 'van',
                    label: 'Van',
                    icon: Icons.local_shipping_outlined,
                  ),
                ],
                value: c.transportMode,
                onChanged: online ? null : c.selectTransport,
              ),
              if (p['approved'] != true)
                const WsBanner(
                  message: 'Courier approval pending.',
                  tone: WsTone.warning,
                ),
            ],
          );
    return WsRideCockpit(
      map: CourierMap(
        c,
        active ?? offer,
        fullBleed: true,
        overlayBottom: active != null
            ? 320
            : offer != null
            ? 278
            : 210,
      ),
      header: WsRideCockpitHeader(
        name: str(p, 'name', 'Courier'),
        label: 'RIDE / COURIER',
        actions: actions,
        status: WsBadge(
          label:
              "${demoMode ? 'DEMO · ' : ''}${c.tracking
                  ? 'GPS LIVE'
                  : online
                  ? 'GPS PAUSED'
                  : 'OFFLINE'}",
          tone: c.tracking ? WsTone.positive : WsTone.neutral,
        ),
      ),
      panel: RideMotionPanel(
        alignment: Alignment.bottomCenter,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (c.error != null)
              WsBanner(message: c.error!, tone: WsTone.negative),
            if (c.gpsError != null)
              WsBanner(message: c.gpsError!, tone: WsTone.warning),
            WsSwitcher(
              switchKey: courierDockIdentity(c),
              kind: WsSwitchKind.fadeThrough,
              alignment: Alignment.bottomCenter,
              child: primary,
            ),
          ],
        ),
      ),
      action: MediaQuery.removePadding(
        context: context,
        removeBottom: true,
        child: RideMotionPanel(
          alignment: Alignment.bottomCenter,
          child: WsSwitcher(
            switchKey: courierDockIdentity(c),
            kind: WsSwitchKind.fadeThrough,
            alignment: Alignment.bottomCenter,
            child: CourierMobileDock(c),
          ),
        ),
      ),
      offerIdentity: offer == null ? null : str(offer, 'id'),
      onExpand: active == null ? null : () => openCourierJobSheet(context, c),
    );
  }
}

class CourierMobilePage extends StatelessWidget {
  const CourierMobilePage(this.c, {super.key});
  final CourierController c;
  @override
  Widget build(BuildContext context) {
    final p = c.profile!,
        active = c.active,
        offer = c.requests.isEmpty ? null : c.requests.first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (active != null)
          WsRidePanel(
            padding: const EdgeInsets.all(WsSpace.s300),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: WsSpace.s200,
                  runSpacing: WsSpace.s100,
                  children: [
                    const WsBadge(
                      label: 'ACTIVE DELIVERY',
                      tone: WsTone.positive,
                    ),
                    WsSwitcher(
                      switchKey: c.tracking,
                      kind: WsSwitchKind.fade,
                      child: WsBadge(
                        label: c.tracking ? 'GPS live' : 'GPS paused',
                        tone: c.tracking ? WsTone.positive : WsTone.warning,
                        icon: Icons.gps_fixed,
                      ),
                    ),
                    if (p['online'] == true && !c.tracking)
                      WsButton(
                        label: 'Resume location',
                        kind: WsButtonKind.secondary,
                        size: WsButtonSize.small,
                        onPressed: c.busy
                            ? null
                            : () => confirmCourierOnline(
                                context,
                                c,
                                c.transportMode,
                              ),
                      ),
                  ],
                ),
                const SizedBox(height: WsSpace.s200),
                Row(
                  children: [
                    Expanded(
                      child: WsSwitcher(
                        switchKey: str(active, 'status'),
                        kind: WsSwitchKind.axisX,
                        child: Text(
                          deliveryStage(active),
                          style: WsType.headingLarge.copyWith(
                            color: context.ws.contentPrimary,
                          ),
                        ),
                      ),
                    ),
                    WsIconButton(
                      key: const Key('parcelSheetButton'),
                      icon: Icons.expand_less,
                      semanticLabel: 'Expand parcel details',
                      size: WsButtonSize.small,
                      onPressed: () => openCourierJobSheet(context, c),
                    ),
                  ],
                ),
                const SizedBox(height: WsSpace.s200),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      str(active, 'status') == 'accepted'
                          ? Icons.radio_button_checked
                          : Icons.location_on_outlined,
                      color: context.ws.contentAccent,
                    ),
                    const SizedBox(width: WsSpace.s200),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            str(active, 'status') == 'accepted'
                                ? 'Pickup'
                                : 'Drop-off',
                            style: WsType.labelSmall.copyWith(
                              color: context.ws.contentSecondary,
                            ),
                          ),
                          Text(
                            place(
                              active,
                              str(active, 'status') == 'accepted'
                                  ? 'pickup'
                                  : 'dropoff',
                            ),
                            style: WsType.headingSmall.copyWith(
                              color: context.ws.contentPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    WsIconButton(
                      icon: Icons.support_agent,
                      semanticLabel: 'Report issue',
                      onPressed: c.busy
                          ? null
                          : () => showWsDialog<void>(
                              context,
                              builder: (_) => IssueDialog(c, active),
                            ),
                      kind: WsIconButtonKind.secondary,
                    ),
                  ],
                ),
                const SizedBox(height: WsSpace.s200),
                WsProgressSteps(
                  steps: const [
                    'Accepted',
                    'Picked up',
                    'In transit',
                    'Delivered',
                  ],
                  current: deliveryStep(active),
                ),
              ],
            ),
          )
        else ...[
          Row(
            children: [
              WsAvatar(
                name: str(p, 'name', 'Courier'),
                size: WsAvatarSize.medium,
              ),
              const SizedBox(width: WsSpace.s200),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Hi, ${str(p, 'name', 'Courier').split(' ').first}.',
                      style: WsType.headingMedium.copyWith(
                        color: context.ws.contentPrimary,
                      ),
                    ),
                    Text(
                      'Parcel deliveries',
                      style: WsType.paragraphSmall.copyWith(
                        color: context.ws.contentSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              WsBadge(
                label: p['online'] == true ? 'ONLINE' : 'OFFLINE',
                tone: p['online'] == true ? WsTone.positive : WsTone.neutral,
              ),
            ],
          ),
          const SizedBox(height: WsSpace.s300),
          ShiftPanel(c, showPrimary: false),
        ],
        const SizedBox(height: WsSpace.s300),
        if (active == null && offer != null) ...[
          RideMotionEntrance(
            key: ValueKey(str(offer, 'id')),
            child: DeliveryCard(
              c,
              offer,
              offer: true,
              showPrimary: !c.tracking,
            ),
          ),
          const SizedBox(height: WsSpace.s300),
        ],
        CourierMap(
          c,
          active ?? offer,
          key: const ValueKey('courier-mobile-map'),
          compact: true,
        ),
        const SizedBox(height: WsSpace.s300),
        if (active != null)
          WsButton(
            label: 'View parcel details',
            kind: WsButtonKind.secondary,
            leadingIcon: Icons.expand_less,
            fullWidth: true,
            onPressed: () => openCourierJobSheet(context, c),
          )
        else if (c.requests.length > 1) ...[
          const WsSectionHeading(title: 'Other parcel requests'),
          const SizedBox(height: WsSpace.s200),
          for (final request in c.requests.skip(1)) ...[
            DeliveryCard(c, request, offer: true),
            const SizedBox(height: WsSpace.s200),
          ],
        ] else if (offer == null)
          WsRidePanel(
            padding: const EdgeInsets.all(WsSpace.s300),
            child: WsListItem(
              leadingIcon: Icons.inventory_2_outlined,
              title: p['online'] == true
                  ? 'Awaiting parcel requests'
                  : 'Ready for your shift',
              subtitle: p['online'] == true
                  ? 'Nearby deliveries update automatically.'
                  : 'Select your transport mode and go online.',
            ),
          ),
        const SizedBox(height: WsSpace.s300),
        WsRidePanel(
          padding: const EdgeInsets.all(WsSpace.s300),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const WsSectionHeading(
                title: 'Courier earnings',
                subtitle: 'Estimated, not settled payouts',
              ),
              const SizedBox(height: WsSpace.s200),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'TODAY',
                          style: WsType.labelSmall.copyWith(
                            color: context.ws.contentSecondary,
                          ),
                        ),
                        WsNumberTicker(
                          c.earnings == null
                              ? '—'
                              : cash(
                                  number(c.earnings!, 'today_cents'),
                                  str(c.earnings!, 'currency', 'USD'),
                                ),
                          style: WsType.headingMedium.copyWith(
                            color: context.ws.contentPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'DELIVERIES',
                          style: WsType.labelSmall.copyWith(
                            color: context.ws.contentSecondary,
                          ),
                        ),
                        WsNumberTicker(
                          c.earnings == null
                              ? '—'
                              : str(c.earnings!, 'delivery_count', '—'),
                          style: WsType.headingMedium.copyWith(
                            color: context.ws.contentPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: WsSpace.s300),
      ],
    );
  }
}

int deliveryStep(Json d) => switch (str(d, 'status')) {
  'accepted' => 0,
  'picked_up' => 1,
  'in_transit' => 2,
  _ => 4,
};
String deliveryStage(Json d) => switch (str(d, 'status')) {
  'accepted' => 'Head to pickup',
  'picked_up' => 'Parcel collected',
  'in_transit' => 'In transit',
  _ => status(d),
};

class CourierMobileDock extends StatelessWidget {
  const CourierMobileDock(this.c, {super.key});
  final CourierController c;
  @override
  Widget build(BuildContext context) {
    final p = c.profile!,
        active = c.active,
        offer = c.requests.isEmpty ? null : c.requests.first,
        online = p['online'] == true;
    if (active != null) {
      final stage = str(active, 'status');
      final label = switch (stage) {
        'accepted' => 'Confirm pickup',
        'picked_up' => 'Start delivery',
        'in_transit' => 'Confirm delivery',
        _ => 'Review delivery',
      };
      return WsButtonDock(
        summaryLabel:
            'Active parcel · ${str(active, 'package_size', 'parcel')}',
        summaryValue: amount(active),
        primary: WsButton(
          label: label,
          kind: WsButtonKind.accent,
          fullWidth: true,
          size: WsButtonSize.large,
          loading: c.busy,
          onPressed: c.busy
              ? null
              : () {
                  if (stage == 'in_transit') {
                    showWsDialog<void>(
                      context,
                      builder: (_) => ProofDialog(c, active),
                    );
                  } else if (stage == 'accepted') {
                    unawaited(
                      courierMobileAction(context, c, active, 'pickup'),
                    );
                  } else if (stage == 'picked_up') {
                    unawaited(
                      courierMobileAction(context, c, active, 'in-transit'),
                    );
                  }
                },
        ),
      );
    }
    if (online && c.tracking && offer != null) {
      return WsButtonDock(
        summaryLabel: 'New parcel · ${str(offer, 'package_size', 'parcel')}',
        summaryValue: amount(offer),
        axis: Axis.horizontal,
        secondary: WsButton(
          label: 'Decline',
          kind: WsButtonKind.secondary,
          fullWidth: true,
          size: WsButtonSize.large,
          onPressed: c.busy
              ? null
              : () => courierMobileAction(context, c, offer, 'decline'),
        ),
        primary: WsButton(
          label: 'Accept delivery',
          kind: WsButtonKind.accent,
          fullWidth: true,
          size: WsButtonSize.large,
          loading: c.busy,
          onPressed: c.busy
              ? null
              : () => courierMobileAction(context, c, offer, 'accept'),
        ),
      );
    }
    if (online && c.tracking) {
      return WsButtonDock(
        primary: WsButton(
          label: 'Go offline',
          kind: WsButtonKind.secondary,
          fullWidth: true,
          size: WsButtonSize.large,
          onPressed: c.busy ? null : c.offline,
        ),
      );
    }
    return WsButtonDock(
      axis: Axis.horizontal,
      secondary: online
          ? WsButton(
              label: 'Go offline',
              kind: WsButtonKind.secondary,
              fullWidth: true,
              onPressed: c.busy ? null : c.offline,
            )
          : null,
      primary: WsButton(
        label: online ? 'Resume location' : 'Go online',
        kind: WsButtonKind.accent,
        fullWidth: true,
        size: WsButtonSize.large,
        loading: c.busy,
        onPressed: c.busy || p['approved'] != true
            ? null
            : () => confirmCourierOnline(context, c, c.transportMode),
      ),
    );
  }
}

Future<void> confirmCourierOnline(
  BuildContext context,
  CourierController c,
  String mode,
) async {
  final result = await showWsDialog<bool>(
    context,
    builder: (ctx) => WsDialog(
      title: 'Share foreground location?',
      body: demoMode
          ? 'Demo mode will send simulated GPS to the local platform.'
          : 'Your foreground device location is used by authorized delivery participants and matching operations while online.',
      primaryLabel: 'Continue',
      onPrimary: () => Navigator.pop(ctx, true),
      secondaryLabel: 'Not now',
      onSecondary: () => Navigator.pop(ctx, false),
    ),
  );
  if (result == true) await c.goOnline(mode);
}

String courierDockIdentity(CourierController c) {
  final active = c.active;
  if (active != null) {
    return 'active:${str(active, 'id')}:${str(active, 'status')}';
  }
  final offer = c.requests.isEmpty ? null : c.requests.first;
  if (c.profile?['online'] == true && c.tracking && offer != null) {
    return 'offer:${str(offer, 'id')}';
  }
  return 'shift:${c.profile?['online']}:${c.tracking}';
}

Future<void> courierMobileAction(
  BuildContext context,
  CourierController c,
  Json d,
  String action,
) async {
  await c.transition(d, action);
  if (!context.mounted || c.error != null) return;
  if (!kIsWeb && !context.wsReduceMotion) {
    unawaited(HapticFeedback.lightImpact());
  }
  final message = switch (action) {
    'accept' => 'Delivery accepted. Head to pickup.',
    'decline' => 'Offer declined.',
    'pickup' => 'Pickup confirmed.',
    'in-transit' => 'Delivery is in transit.',
    _ => 'Delivery updated.',
  };
  if (MediaQuery.sizeOf(context).width >= 900) {
    showWsRideSnackbar(context, message);
  }
}

Future<void> openCourierJobSheet(
  BuildContext context,
  CourierController c,
) async {
  if (c.active == null) return;
  await showWsRideJobSheet(
    context,
    title: 'Parcel details',
    description: 'Drag to expand or collapse',
    content: (_) => AnimatedBuilder(
      animation: c,
      builder: (_, _) {
        final current = c.active;
        return current == null
            ? const WsEmptyState(
                icon: Icons.check_circle_outline,
                title: 'Delivery state changed',
                message: 'Return to dispatch for the latest status.',
              )
            : DeliveryCard(
                c,
                current,
                offer: false,
                compact: true,
                showPrimary: false,
              );
      },
    ),
  );
}

class ShiftPanel extends StatefulWidget {
  const ShiftPanel(this.c, {super.key, this.showPrimary = true});
  final bool showPrimary;
  final CourierController c;
  @override
  State<ShiftPanel> createState() => _ShiftPanelState();
}

class _ShiftPanelState extends State<ShiftPanel> {
  @override
  Widget build(BuildContext context) {
    final c = widget.c,
        p = c.profile!,
        online = p['online'] == true,
        mode = c.transportMode;
    return WsRidePanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: WsSpace.s200,
            runSpacing: WsSpace.s200,
            children: [
              WsBadge(
                label: online ? 'Dispatch active' : 'Dispatch paused',
                tone: online ? WsTone.positive : WsTone.neutral,
              ),
              WsBadge(
                label: c.tracking ? 'GPS live' : 'GPS paused',
                tone: c.tracking ? WsTone.positive : WsTone.neutral,
                icon: Icons.gps_fixed,
              ),
            ],
          ),
          const SizedBox(height: WsSpace.s300),
          const WsSectionHeading(title: 'Transport mode'),
          const SizedBox(height: WsSpace.s300),
          WsSegmentedControl<String>(
            segments: const [
              WsSegment(value: 'bike', label: 'Bike', icon: Icons.pedal_bike),
              WsSegment(
                value: 'car',
                label: 'Car',
                icon: Icons.directions_car_outlined,
              ),
              WsSegment(
                value: 'van',
                label: 'Van',
                icon: Icons.local_shipping_outlined,
              ),
            ],
            value: mode,
            onChanged: online ? null : c.selectTransport,
          ),
          const SizedBox(height: WsSpace.s300),
          if (p['approved'] != true) ...[
            const WsBanner(
              message: 'Courier approval pending. An administrator must approve your account.',
              tone: WsTone.warning,
            ),
            const SizedBox(height: WsSpace.s300),
          ],
          if (widget.showPrimary && online && c.tracking)
            WsButton(
              label: c.active == null ? 'Go offline' : 'Online during delivery',
              fullWidth: true,
              kind: WsButtonKind.secondary,
              onPressed: c.active != null || c.busy ? null : c.offline,
            )
          else if (widget.showPrimary)
            WsButton(
              label: online ? 'Resume location' : 'Go online',
              kind: WsButtonKind.accent,
              fullWidth: true,
              loading: c.busy,
              size: WsButtonSize.large,
              onPressed: p['approved'] != true || c.busy
                  ? null
                  : () => confirmCourierOnline(context, c, mode),
            ),
        ],
      ),
    );
  }
}

TileConfig? get tileConfig => mapboxEnabled
    ? TileConfig.mapbox(
        publicToken: mapboxToken,
        styleId: const String.fromEnvironment(
          'MAPBOX_STYLE_ID',
          defaultValue: 'dark-v11',
        ),
      )
    : null;

class CourierMap extends StatelessWidget {
  const CourierMap(
    this.c,
    this.delivery, {
    super.key,
    this.compact = false,
    this.fullBleed = false,
    this.overlayBottom = 260,
  });
  final bool compact, fullBleed;
  final double overlayBottom;
  final CourierController c;
  final Json? delivery;
  @override
  Widget build(BuildContext context) {
    final d = delivery ?? {},
        pickup = geo(d['pickup']),
        drop = geo(d['dropoff']),
        position = c.position ?? geo(c.profile?['location']);
    final current =
        c.active != null &&
        delivery != null &&
        str(c.active!, 'id') == str(delivery!, 'id');
    final origin = current ? (position ?? pickup) : pickup;
    final destination = current && str(d, 'status') == 'accepted'
        ? pickup
        : drop;
    if (fullBleed) {
      return RideMap(
        markers: [
          if (position != null)
            RideMarker(
              id: 'courier',
              point: position,
              label: 'Courier',
              kind: RideMarkerKind.driver,
            ),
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
        ],
        center: delivery == null ? position : null,
        focusPoint: str(d, 'status') == 'requested' ? pickup : null,
        focusId: str(d, 'status') == 'requested' ? str(d, 'id') : null,
        initialZoom: 15,
        focusZoom: 15,
        route:
            c.route?.points ??
            (origin != null && destination != null
                ? [origin, destination]
                : const []),
        simulatedRoute: c.route?.simulated ?? true,
        tileConfig: tileConfig,
        contentPadding: EdgeInsets.fromLTRB(8, 82, 8, overlayBottom),
        controlsPadding: EdgeInsets.fromLTRB(0, 82, 0, overlayBottom),
      );
    }
    return WsRidePanel(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.all(WsSpace.s400),
            child: WsSectionHeading(
              title: 'Parcel dispatch map',
              subtitle: 'Pickup/drop-off and authorized GPS position',
            ),
          ),
          SizedBox(
            height: compact
                ? (MediaQuery.sizeOf(context).width * .58)
                      .clamp(205.0, 250.0)
                      .toDouble()
                : 350,
            child: RideMap(
              markers: [
                if (position != null)
                  RideMarker(
                    id: 'courier',
                    point: position,
                    label: 'Courier',
                    kind: RideMarkerKind.driver,
                  ),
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
              ],
              center: position ?? pickup ?? drop,
              route:
                  c.route?.points ??
                  (origin != null && destination != null
                      ? [origin, destination]
                      : const []),
              simulatedRoute: c.route?.simulated ?? true,
              tileConfig: tileConfig,
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(WsSpace.s300),
            child: Text(
              c.route?.simulated == false
                  ? 'Provider route preview, not live navigation.'
                  : 'Schematic route preview, not turn-by-turn guidance.',
              style: WsType.paragraphSmall.copyWith(
                color: context.ws.contentSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class DeliveryCard extends StatelessWidget {
  const DeliveryCard(
    this.c,
    this.d, {
    super.key,
    required this.offer,
    this.compact = false,
    this.showPrimary = true,
  });
  final bool compact, showPrimary;
  final CourierController c;
  final Json d;
  final bool offer;
  @override
  Widget build(BuildContext context) {
    final state = str(d, 'status');
    return WsRidePanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!compact)
            Row(
              children: [
                Expanded(
                  child: WsSectionHeading(
                    title: offer ? 'New parcel' : 'Delivery',
                    subtitle:
                        '${str(d, 'package_size', 'Parcel')} · ${str(d, 'weight_kg', '—')} kg',
                  ),
                ),
                WsBadge(
                  label: status(d),
                  tone: offer ? WsTone.warning : WsTone.positive,
                ),
              ],
            ),
          const SizedBox(height: WsSpace.s300),
          if (!compact)
            Text(amount(d), style: Theme.of(context).textTheme.headlineLarge),
          if (!compact)
            Text(
              'Estimated courier earnings · ${str(d, 'distance_km', '—')} km · ${str(d, 'duration_min', '—')} min',
              style: WsType.paragraphSmall.copyWith(
                color: context.ws.contentSecondary,
              ),
            ),
          const SizedBox(height: WsSpace.s300),
          WsListItem(
            leadingIcon: Icons.radio_button_checked,
            title: 'Pickup',
            subtitle: place(d, 'pickup'),
          ),
          const WsDivider(),
          WsListItem(
            leadingIcon: Icons.location_on_outlined,
            title: 'Drop-off',
            subtitle: place(d, 'dropoff'),
          ),
          if (!offer) ...[
            const WsDivider(),
            if (!compact)
              WsProgressSteps(
                steps: const [
                  'Accepted',
                  'Picked up',
                  'In transit',
                  'Delivered',
                ],
                current: switch (state) {
                  'accepted' => 0,
                  'picked_up' => 1,
                  'in_transit' => 2,
                  _ => 4,
                },
              ),
            const SizedBox(height: WsSpace.s300),
            if (d['recipient_name'] != null)
              WsListItem(
                leadingIcon: Icons.person_outline,
                title: 'Recipient',
                subtitle: str(d, 'recipient_name'),
              ),
            if (d['recipient_phone'] != null)
              WsListItem(
                leadingIcon: Icons.phone_outlined,
                title: 'Recipient contact',
                subtitle: str(d, 'recipient_phone'),
              ),
            if (d['sender_phone'] != null)
              WsListItem(
                leadingIcon: Icons.phone_outlined,
                title: 'Sender contact',
                subtitle: str(d, 'sender_phone'),
              ),
            if (str(d, 'package_note').isNotEmpty)
              WsListItem(
                leadingIcon: Icons.description_outlined,
                title: 'Package notes',
                subtitle: str(d, 'package_note'),
              ),
          ],
          const SizedBox(height: WsSpace.s400),
          if (offer && showPrimary)
            if (!compact)
              Row(
                children: [
                  Expanded(
                    child: WsButton(
                      label: 'Decline',
                      kind: WsButtonKind.secondary,
                      fullWidth: true,
                      onPressed: c.busy
                          ? null
                          : () => c.transition(d, 'decline'),
                    ),
                  ),
                  const SizedBox(width: WsSpace.s200),
                  Expanded(
                    child: WsButton(
                      label: 'Accept delivery',
                      kind: WsButtonKind.accent,
                      fullWidth: true,
                      onPressed: c.busy || !c.tracking
                          ? null
                          : () => c.transition(d, 'accept'),
                    ),
                  ),
                ],
              )
            else if (!offer) ...[
              if (showPrimary && state == 'accepted')
                WsButton(
                  label: 'Confirm pickup',
                  kind: WsButtonKind.accent,
                  fullWidth: true,
                  size: WsButtonSize.large,
                  onPressed: c.busy ? null : () => c.transition(d, 'pickup'),
                ),
              if (showPrimary && state == 'picked_up')
                WsButton(
                  label: 'Start delivery',
                  kind: WsButtonKind.accent,
                  fullWidth: true,
                  size: WsButtonSize.large,
                  onPressed: c.busy
                      ? null
                      : () => c.transition(d, 'in-transit'),
                ),
              if (showPrimary && state == 'in_transit')
                WsButton(
                  label: 'Confirm delivery',
                  kind: WsButtonKind.accent,
                  fullWidth: true,
                  size: WsButtonSize.large,
                  onPressed: c.busy
                      ? null
                      : () => showWsDialog<void>(
                          context,
                          builder: (_) => ProofDialog(c, d),
                        ),
                ),
              const SizedBox(height: WsSpace.s200),
              Wrap(
                spacing: WsSpace.s200,
                runSpacing: WsSpace.s200,
                children: [
                  WsButton(
                    label: 'Report issue',
                    kind: WsButtonKind.secondary,
                    leadingIcon: Icons.support_agent,
                    onPressed: c.busy
                        ? null
                        : () => showWsDialog<void>(
                            context,
                            builder: (_) => IssueDialog(c, d),
                          ),
                  ),
                  if (state == 'accepted')
                    WsButton(
                      label: 'Cancel before pickup',
                      kind: WsButtonKind.danger,
                      onPressed: c.busy ? null : () => cancel(context),
                    ),
                ],
              ),
            ],
        ],
      ),
    );
  }

  Future<void> cancel(BuildContext context) async {
    final input = TextEditingController();
    final result = await showWsDialog<String>(
      context,
      builder: (ctx) => WsDialog(
        title: 'Cancel delivery before pickup?',
        body: 'This cancels the delivery. Do not cancel after collecting the parcel.',
        destructive: true,
        primaryAutofocus: false,
        content: WsTextField(
          controller: input,
          label: 'Optional reason',
          multiline: true,
          maxLength: 500,
        ),
        primaryLabel: 'Confirm cancellation',
        onPrimary: () => Navigator.pop(ctx, input.text.trim()),
        secondaryLabel: 'Keep delivery',
        onSecondary: () => Navigator.pop(ctx),
      ),
    );
    input.dispose();
    if (result != null) {
      await c.transition(d, 'cancel', data: {'reason': result});
    }
  }
}

class ProofDialog extends StatefulWidget {
  const ProofDialog(this.c, this.d, {super.key});
  final CourierController c;
  final Json d;
  @override
  State<ProofDialog> createState() => _ProofDialogState();
}

class _ProofDialogState extends State<ProofDialog> {
  final form = GlobalKey<FormState>(), pin = TextEditingController();
  bool contactless = false, busy = false;
  String? error;
  @override
  void dispose() {
    pin.clear();
    pin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final permitted = widget.d['contactless'] == true;
    return WsDialog(
      title: 'Confirm delivery proof',
      body: contactless
          ? 'Confirm that you left the parcel according to the sender’s contactless instructions.'
          : 'Request the six-digit delivery PIN from the recipient. Do not guess or retain it.',
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (error != null) WsBanner(message: error!, tone: WsTone.negative),
          if (permitted)
            WsSegmentedControl<bool>(
              segments: const [
                WsSegment(value: false, label: 'Recipient PIN'),
                WsSegment(value: true, label: 'Contactless'),
              ],
              value: contactless,
              onChanged: busy
                  ? null
                  : (value) => setState(() => contactless = value),
            ),
          const SizedBox(height: WsSpace.s300),
          if (!contactless)
            Form(
              key: form,
              child: WsRideFormField(
                controller: pin,
                label: 'Six-digit recipient PIN',
                keyboardType: TextInputType.number,
                obscure: true,
                validator: (v) => RegExp(r'^[0-9]{6}$').hasMatch(v ?? '')
                    ? null
                    : 'Enter exactly six digits.',
              ),
            ),
        ],
      ),
      primaryLabel: 'Complete delivery',
      primaryLoading: busy,
      primaryAutofocus: false,
      onPrimary: busy ? null : submit,
      secondaryLabel: 'Back',
      onSecondary: busy ? null : () => Navigator.pop(context),
    );
  }

  Future<void> submit() async {
    if (!contactless && !form.currentState!.validate()) return;
    setState(() => busy = true);
    final body = <String, dynamic>{
      'proof_method': contactless ? 'contactless' : 'pin',
      if (!contactless) 'pin': pin.text,
    };
    await widget.c.transition(widget.d, 'deliver', data: body);
    pin.clear();
    if (!mounted) return;
    if (widget.c.error == null) {
      if (!kIsWeb && !context.wsReduceMotion) {
        unawaited(HapticFeedback.lightImpact());
      }
      showWsRideSnackbar(context, 'Delivery confirmed. Earnings updated.');
      Navigator.pop(context);
    } else {
      setState(() {
        error = widget.c.error;
        busy = false;
      });
    }
  }
}

class IssueDialog extends StatefulWidget {
  const IssueDialog(this.c, this.d, {super.key});
  final CourierController c;
  final Json d;
  @override
  State<IssueDialog> createState() => _IssueDialogState();
}

class _IssueDialogState extends State<IssueDialog> {
  String category = 'recipient_unavailable';
  final note = TextEditingController();
  bool busy = false;
  String? error;
  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => WsDialog(
    title: 'Report delivery issue',
    body: 'For immediate danger, contact local emergency services. This creates a platform issue record, not emergency dispatch.',
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (error != null) WsBanner(message: error!, tone: WsTone.negative),
        Wrap(
          spacing: WsSpace.s200,
          runSpacing: WsSpace.s200,
          children: [
            for (final item in [
              'recipient_unavailable',
              'package_damaged',
              'address_problem',
              'safety',
              'other',
            ])
              WsTag(
                label: item.replaceAll('_', ' '),
                selected: item == category,
                onSelected: busy
                    ? null
                    : (_) => setState(() => category = item),
              ),
          ],
        ),
        const SizedBox(height: WsSpace.s300),
        WsTextField(
          controller: note,
          label: 'Issue details (optional)',
          multiline: true,
          maxLength: 500,
        ),
      ],
    ),
    primaryLabel: 'Submit issue',
    primaryLoading: busy,
    onPrimary: busy ? null : submit,
    secondaryLabel: 'Back',
    onSecondary: busy ? null : () => Navigator.pop(context),
  );
  Future<void> submit() async {
    setState(() => busy = true);
    try {
      await widget.c.api.action(
        str(widget.d, 'id'),
        'issues',
        data: {'category': category, 'note': note.text.trim()},
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = e.toString();
        });
      }
    }
  }
}

class EarningsPanel extends StatelessWidget {
  const EarningsPanel(this.earnings, {super.key});
  final Json? earnings;
  @override
  Widget build(BuildContext context) {
    final data = earnings;
    return WsRidePanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const WsSectionHeading(
            title: 'Courier earnings',
            subtitle: 'Estimated earnings; not settled payouts',
          ),
          const SizedBox(height: WsSpace.s300),
          Text(
            'TODAY',
            style: WsType.labelSmall.copyWith(
              color: context.ws.contentSecondary,
            ),
          ),
          Text(
            data == null
                ? '—'
                : cash(
                    number(data, 'today_cents'),
                    str(data, 'currency', 'USD'),
                  ),
            style: WsType.displayMedium.copyWith(
              color: context.ws.contentPrimary,
            ),
          ),
          const SizedBox(height: WsSpace.s300),
          const WsDivider(),
          const SizedBox(height: WsSpace.s300),
          WsListItem(
            leadingIcon: Icons.account_balance_wallet_outlined,
            title: 'Lifetime',
            trailingText: data == null
                ? '—'
                : cash(
                    number(data, 'total_cents'),
                    str(data, 'currency', 'USD'),
                  ),
          ),
          WsListItem(
            leadingIcon: Icons.inventory_2_outlined,
            title: 'Completed deliveries',
            trailingText: data == null ? '—' : str(data, 'delivery_count', '—'),
          ),
        ],
      ),
    );
  }
}

class EarningsPage extends StatelessWidget {
  const EarningsPage(this.c, {super.key});
  final CourierController c;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const WsSectionHeading(
        title: 'Earnings report',
        size: WsHeadingSize.large,
      ),
      const SizedBox(height: WsSpace.s600),
      EarningsPanel(c.earnings),
      const SizedBox(height: WsSpace.s300),
      const WsBanner(
        message: 'The platform records estimated courier earnings. Settlement and real payouts require a configured provider.',
        tone: WsTone.info,
      ),
      const SizedBox(height: WsSpace.s600),
      const WsSectionHeading(title: 'Completed parcels'),
      for (final d in c.deliveries.where(
        (d) => str(d, 'status') == 'delivered',
      ))
        WsRidePanel(child: HistoryRow(c, d)),
    ],
  );
}

class HistoryPage extends StatelessWidget {
  const HistoryPage(this.c, {super.key});
  final CourierController c;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const WsSectionHeading(
        title: 'Delivery history',
        subtitle: 'Review your own courier jobs and event history',
        size: WsHeadingSize.large,
      ),
      const SizedBox(height: WsSpace.s600),
      WsRidePanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (c.deliveries.isEmpty)
              const WsEmptyState(
                icon: Icons.history,
                title: 'No deliveries yet',
                message: 'Accepted and completed jobs appear here.',
              ),
            for (final d in c.deliveries) ...[
              HistoryRow(c, d),
              const WsDivider(),
            ],
          ],
        ),
      ),
    ],
  );
}

class HistoryRow extends StatelessWidget {
  const HistoryRow(this.c, this.d, {super.key});
  final CourierController c;
  final Json d;
  @override
  Widget build(BuildContext context) => WsListItem(
    leadingIcon: Icons.inventory_2_outlined,
    title: place(d, 'dropoff'),
    subtitle: '${status(d)} · ${amount(d)}',
    meta: str(d, 'created_at'),
    chevron: true,
    onPressed: () => showWsDialog<void>(
      context,
      builder: (ctx) => WsDialog(
        title: 'Delivery events',
        body: str(d, 'id'),
        content: FutureBuilder<List<Json>>(
          future: c.api.events(str(d, 'id')),
          builder: (context, s) {
            if (s.hasError) {
              return WsBanner(
                message: s.error.toString(),
                tone: WsTone.negative,
              );
            }
            if (!s.hasData) return const WsProgressCircle();
            return Column(
              children: [
                for (final event in s.data!)
                  WsListItem(
                    title: str(
                      event,
                      'event_type',
                      str(event, 'status', str(event, 'action', 'Updated')),
                    ),
                    subtitle: str(event, 'created_at'),
                  ),
              ],
            );
          },
        ),
        primaryLabel: 'Close',
        onPrimary: () => Navigator.pop(ctx),
      ),
    ),
  );
}

class InboxPage extends StatelessWidget {
  const InboxPage(this.c, {super.key});
  final CourierController c;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      WsSectionHeading(
        title: 'Courier inbox',
        subtitle: '${c.unread} unread server notifications',
        size: WsHeadingSize.large,
      ),
      const SizedBox(height: WsSpace.s600),
      if (c.inboxError != null)
        WsBanner(message: c.inboxError!, tone: WsTone.negative),
      WsRidePanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            WsButton(
              label: 'Mark all read',
              kind: WsButtonKind.secondary,
              onPressed: c.unread == 0 || c.busy ? null : c.readAll,
            ),
            if (c.notifications.isEmpty)
              const WsEmptyState(
                icon: Icons.notifications_none,
                title: 'No notifications',
                message: 'Delivery updates appear when available.',
              ),
            for (final n in c.notifications) ...[
              WsListItem(
                title: str(n, 'title', 'Notification'),
                subtitle: str(n, 'message'),
                meta: str(n, 'created_at'),
                trailing: WsBadge(
                  label: n['read_at'] == null ? 'Unread' : 'Read',
                  tone: n['read_at'] == null ? WsTone.accent : WsTone.neutral,
                ),
                onPressed: n['read_at'] == null && !c.busy
                    ? () => c.read(n)
                    : null,
              ),
              const WsDivider(),
            ],
          ],
        ),
      ),
    ],
  );
}

class AccountPage extends StatelessWidget {
  const AccountPage(this.c, {super.key, required this.onTheme});
  final CourierController c;
  final ValueChanged<bool> onTheme;
  @override
  Widget build(BuildContext context) {
    final p = c.profile!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const WsSectionHeading(
          title: 'Courier account',
          size: WsHeadingSize.large,
        ),
        const SizedBox(height: WsSpace.s600),
        WsRidePanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              WsListItem(
                leading: WsAvatar(
                  name: str(p, 'name'),
                  size: WsAvatarSize.large,
                ),
                title: str(p, 'name'),
                subtitle: str(p, 'email'),
                trailing: WsBadge(
                  label: p['approved'] == true ? 'Approved' : 'Pending',
                  tone: p['approved'] == true
                      ? WsTone.positive
                      : WsTone.warning,
                ),
              ),
              const WsDivider(),
              WsListItem(
                leadingIcon: Icons.local_shipping_outlined,
                title: 'Transport',
                subtitle: str(p, 'vehicle_mode', 'car'),
              ),
              const WsDivider(),
              WsSwitch(
                value: Theme.of(context).brightness == Brightness.dark,
                onChanged: onTheme,
                label: 'Dark interface',
                description: 'Wall Street dark and light themes',
              ),
            ],
          ),
        ),
        const SizedBox(height: WsSpace.s400),
        WsButton(
          label: 'Sign out',
          fullWidth: true,
          kind: WsButtonKind.secondary,
          onPressed: c.busy ? null : c.logout,
          loading: c.busy,
        ),
      ],
    );
  }
}
