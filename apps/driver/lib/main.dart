import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:flutter/material.dart';
import 'package:ride_maps/ride_maps.dart';
import 'package:wall_street_design/wall_street_design.dart';
import 'package:wall_street_design/ride_driver_components.dart';

import 'api.dart';
import 'controller.dart';

void main() => runApp(const DriverApp());

class DriverApp extends StatefulWidget {
  const DriverApp({super.key, this.controller});
  final DriverController? controller;
  @override
  State<DriverApp> createState() => _DriverAppState();
}

class _DriverAppState extends State<DriverApp> {
  ThemeMode mode = ThemeMode.dark;
  late final DriverController c =
      widget.controller ?? DriverController(DriverApi());
  @override
  void dispose() {
    if (widget.controller == null) c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Ride Driver',
    debugShowCheckedModeBanner: false,
    theme: rideThemeData(Brightness.light),
    darkTheme: rideThemeData(Brightness.dark),
    themeMode: mode,
    home: AnimatedBuilder(
      animation: c,
      builder: (_, _) => c.signedIn
          ? DriverHome(
              c,
              onThemeChanged: (dark) => setState(
                () => mode = dark ? ThemeMode.dark : ThemeMode.light,
              ),
            )
          : SignInScreen(c),
    ),
  );
}

class SignInScreen extends StatefulWidget {
  const SignInScreen(this.c, {super.key});
  final DriverController c;
  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController(),
      email = TextEditingController(),
      phone = TextEditingController(),
      password = TextEditingController();
  bool register = false;
  @override
  void dispose() {
    name.dispose();
    email.dispose();
    phone.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (!form.currentState!.validate()) return;
    if (register) {
      await widget.c.register(
        name: name.text.trim(),
        email: email.text.trim(),
        password: password.text,
        phone: phone.text.trim(),
      );
    } else {
      await widget.c.signIn(email.text.trim(), password.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Form(
                key: form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Brand(),
                    const SizedBox(height: 36),
                    Text(
                      register ? 'Drive with us.' : 'Welcome back.',
                      style: Theme.of(context).textTheme.displaySmall,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      register
                          ? 'Create a driver account for approval and fleet assignment.'
                          : 'Your trips, earnings and vehicle. All in one place.',
                    ),
                    const SizedBox(height: 24),
                    if (demoMode)
                      const Notice(
                        'Local demo enabled. Location and payments are simulated.',
                      ),
                    if (c.error != null) Notice(c.error!, error: true),
                    if (register) ...[
                      field(
                        name,
                        'Full name',
                        validator: (v) => (v ?? '').trim().length < 2
                            ? 'Enter your name.'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      field(
                        phone,
                        'Phone (optional)',
                        keyboard: TextInputType.phone,
                      ),
                      const SizedBox(height: 12),
                    ],
                    field(
                      email,
                      'Email address',
                      keyboard: TextInputType.emailAddress,
                      validator: (v) => (v ?? '').contains('@')
                          ? null
                          : 'Enter a valid email.',
                    ),
                    const SizedBox(height: 12),
                    field(
                      password,
                      'Password',
                      obscure: true,
                      validator: (v) => (v ?? '').length < (register ? 8 : 1)
                          ? 'Enter your password (8+ characters for new accounts).'
                          : null,
                      onSubmitted: (_) {
                        if (!c.loading) unawaited(submit());
                      },
                    ),

                    const SizedBox(height: 22),
                    WsButton(
                      label: register ? 'Create driver account' : 'Sign in',
                      onPressed: c.loading ? null : submit,
                      fullWidth: true,
                      loading: c.loading,
                      size: WsButtonSize.large,
                      shape: WsButtonShape.rectangle,
                    ),
                    const SizedBox(height: 8),
                    WsButton(
                      label: register
                          ? 'Already have an account? Sign in'
                          : 'Create a driver account',
                      kind: WsButtonKind.tertiary,
                      fullWidth: true,
                      onPressed: c.loading
                          ? null
                          : () => setState(() => register = !register),
                    ),
                    if (demoMode)
                      WsButton(
                        label: 'Fill demo driver email',
                        kind: WsButtonKind.secondary,
                        fullWidth: true,
                        onPressed: c.loading
                            ? null
                            : () { email.text = 'driver@example.test'; password.clear(); },
                      ),
                    const SizedBox(height: 24),
                    Text(
                      'Server: $apiBase',
                      style: Theme.of(context).textTheme.bodySmall,
                      textAlign: TextAlign.center,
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
}

Widget field(
  TextEditingController c,
  String label, {
  String? Function(String?)? validator,
  TextInputType? keyboard,
  bool obscure = false,
  int maxLines = 1,
  ValueChanged<String>? onSubmitted,
}) => WsRideFormField(
  controller: c,
  label: label,
  validator: validator,
  keyboardType: keyboard,
  obscure: obscure,
  multiline: maxLines > 1,
  onSubmitted: onSubmitted,
);

class Brand extends StatelessWidget {
  const Brand({super.key});
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: context.ws.contentPrimary,
          borderRadius: BorderRadius.circular(WsRadius.r300),
        ),
        child: Icon(Icons.route, color: context.ws.backgroundPrimary, size: 24),
      ),
      const SizedBox(width: 10),
      Text(
        'RIDE / DRIVER',
        style: Theme.of(context).textTheme.titleMedium
            ?.copyWith(letterSpacing: 1.6),
      ),
    ],
  );
}

class DriverHome extends StatefulWidget {
  const DriverHome(this.c, {super.key, required this.onThemeChanged});
  final ValueChanged<bool> onThemeChanged;
  final DriverController c;
  @override
  State<DriverHome> createState() => _DriverHomeState();
}

class _DriverHomeState extends State<DriverHome> with WidgetsBindingObserver {
  int selected = 0;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.c.addListener(_dispatchAlert);
  }

  @override
  void dispose() {
    widget.c.removeListener(_dispatchAlert);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _foreground = true;
      unawaited(widget.c.setForeground(true));
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _foreground = false;
      unawaited(widget.c.setForeground(false));
    }
  }

  void _dispatchAlert() {
    final alert = widget.c.takeDispatchAlert();
    if (alert == null || !mounted || !_foreground) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_foreground) return;
      // On the phone map the durable notification count and real offer reveal
      // already announce dispatch; a duplicate floating toast blocks the action.
      if (selected == 0 &&
          MediaQuery.sizeOf(context).width < 900 &&
          alert.type == 'ride_requested' &&
          widget.c.tracking) {
        return;
      }
      showWsRideSnackbar(
        context,
        '${alert.title}: ${alert.message}',
        actionLabel: 'View rides',
        onAction: () {
          if (mounted) setState(() => selected = 0);
        },
      );
    });
  }

  static const labels = ['Drive', 'Earnings', 'Activity', 'Account'];
  static const icons = [
    Icons.navigation_outlined,
    Icons.wallet_outlined,
    Icons.history,
    Icons.person_outline,
  ];
  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final page = switch (selected) {
      1 => EarningsPage(c),
      2 => ActivityPage(c),
      3 => AccountPage(c, onThemeChanged: widget.onThemeChanged),
      _ => DrivePage(c),
    };
    final mobileCockpit = !wide && selected == 0;
    final headerActions = <Widget>[
      if (demoMode && !mobileCockpit) const BadgeLabel('DEMO'),
      WsIconButton(
        key: const Key('inboxButton'),
        semanticLabel: 'Notifications (${c.unreadNotifications} unread)',
        icon: Icons.notifications_outlined,
        badge: c.unreadNotifications > 0
            ? WsBadge(count: c.unreadNotifications)
            : null,
        onPressed: () {
          unawaited(c.refreshNotifications());
          showWsDialog<void>(context, builder: (_) => NotificationsDialog(c));
        },
      ),
      WsIconButton(
        semanticLabel: 'Refresh from server',
        icon: Icons.refresh,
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
              title: const Text('Driver workspace'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < labels.length; i++)
                    WsListItem(
                      title: labels[i],
                      leadingIcon: icons[i],
                      trailing: i == selected
                          ? Icon(Icons.check, color: context.ws.contentAccent)
                          : const Icon(Icons.chevron_right),
                      onPressed: () {
                        Navigator.pop(dialogContext);
                        setState(() => selected = i);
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
            ? DriverFullScreenCockpit(c, actions: headerActions)
            : Row(
                children: [
                  if (wide)
                    WsSideNavigation(
                      expanded: true,
                      selected: labels[selected],
                      sections: [
                        WsNavSection(
                          title: 'Driver operations',
                          items: [
                            for (var i = 0; i < labels.length; i++)
                              WsNavItem(icon: icons[i], label: labels[i]),
                          ],
                        ),
                      ],
                      onSelected: (value) =>
                          setState(() => selected = labels.indexOf(value)),
                    ),
                  Expanded(
                    child: WsRefresh(
                      onRefresh: c.refresh,
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 12,
                        ),
                        children: [
                          Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1100),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (c.error != null)
                                    Notice(c.error!, error: true),
                                  if (c.locationError != null && selected == 0)
                                    Notice(c.locationError!, error: true),
                                  RideMotionPage(
                                    identity: selected,
                                    child: page,
                                  ),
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

class Notice extends StatelessWidget {
  const Notice(this.message, {super.key, this.error = false});
  final String message;
  final bool error;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: WsSpace.s300),
    child: WsBanner(
      message: message,
      tone: error ? WsTone.negative : WsTone.info,
    ),
  );
}

class BadgeLabel extends StatelessWidget {
  const BadgeLabel(this.label, {super.key, this.positive = false});
  final String label;
  final bool positive;
  @override
  Widget build(BuildContext context) =>
      WsBadge(label: label, tone: positive ? WsTone.positive : WsTone.neutral);
}

class Heading extends StatelessWidget {
  const Heading(this.title, {super.key, this.subtitle});
  final String title;
  final String? subtitle;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: WsSpace.s600, bottom: WsSpace.s300),
    child: WsSectionHeading(title: title, subtitle: subtitle),
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState(this.icon, this.title, this.subtitle, {super.key});
  final IconData icon;
  final String title, subtitle;
  @override
  Widget build(BuildContext context) =>
      WsEmptyState(icon: icon, title: title, message: subtitle);
}

class DrivePage extends StatelessWidget {
  const DrivePage(this.c, {super.key});
  final DriverController c;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.sizeOf(context).width < 900) return DriverMobilePage(c);
    final driver = c.profile!;
    final ride = c.activeRide;
    final offer = c.offers.isEmpty ? null : c.offers.first;
    final mapPanel = DriverMap(c, ride ?? offer);
    final shift = DriverShiftPanel(c);
    final dispatch = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (ride != null) ...[
          const WsSectionHeading(
            title: 'Active trip',
            subtitle: 'Complete each checkpoint to update dispatch.',
          ),
          const SizedBox(height: WsSpace.s300),
          ActiveTrip(c, ride),
        ] else ...[
          Row(
            children: [
              Expanded(
                child: WsSectionHeading(
                  title: 'Dispatch queue',
                  subtitle: driver.online
                      ? 'Incoming rides · refreshed every 4 seconds'
                      : 'Go online to match with nearby riders.',
                ),
              ),
              WsBadge(
                count: c.offers.length,
                tone: c.offers.isNotEmpty ? WsTone.accent : WsTone.neutral,
              ),
            ],
          ),
          const SizedBox(height: WsSpace.s300),
          if (driver.online && c.offers.isEmpty)
            const WsRidePanel(
              child: WsEmptyState(
                icon: Icons.radar,
                title: 'Awaiting ride requests',
                message: 'Stay online and matching rides will appear.',
              ),
            ),
          if (!driver.online)
            const WsRidePanel(
              child: WsEmptyState(
                icon: Icons.navigation_outlined,
                title: 'Ready for your next shift',
                message: 'Your vehicle assignment and approval determine available rides.',
              ),
            ),
          if (driver.online)
            for (final request in c.offers) ...[
              OfferCard(c, request),
              const SizedBox(height: WsSpace.s300),
            ],
        ],
        const SizedBox(height: WsSpace.s600),
        DriverEarningsSummary(c.earnings),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            WsAvatar(name: driver.name, size: WsAvatarSize.large),
            const SizedBox(width: WsSpace.s300),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Hi, ${driver.name.split(' ').first}.',
                    style: Theme.of(context).textTheme.headlineLarge,
                  ),
                  Text(
                    driver.fleetName ?? 'Independent driver',
                    style: WsType.paragraphMedium.copyWith(
                      color: context.ws.contentSecondary,
                    ),
                  ),
                ],
              ),
            ),
            WsBadge(
              label: driver.online ? 'ONLINE' : 'OFFLINE',
              tone: driver.online ? WsTone.positive : WsTone.neutral,
              icon: driver.online ? Icons.sensors : Icons.sensors_off,
            ),
          ],
        ),
        const SizedBox(height: WsSpace.s600),
        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 760) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 6,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        shift,
                        const SizedBox(height: WsSpace.s400),
                        mapPanel,
                      ],
                    ),
                  ),
                  const SizedBox(width: WsSpace.s600),
                  Expanded(flex: 4, child: dispatch),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                shift,
                const SizedBox(height: WsSpace.s400),
                mapPanel,
                const SizedBox(height: WsSpace.s600),
                dispatch,
              ],
            );
          },
        ),
        const SizedBox(height: WsSpace.s600),
      ],
    );
  }
}

class DriverFullScreenCockpit extends StatelessWidget {
  const DriverFullScreenCockpit(this.c, {super.key, required this.actions});
  final DriverController c;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) {
    final p = c.profile!, ride = c.activeRide;
    final offer = p.online && c.tracking && c.offers.isNotEmpty
        ? c.offers.first
        : null;
    final primary = ride != null
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: WsSpace.s200,
                runSpacing: WsSpace.s100,
                children: [
                  const WsBadge(label: 'ACTIVE TRIP', tone: WsTone.positive),
                  WsSwitcher(
                    switchKey: c.tracking,
                    kind: WsSwitchKind.fade,
                    child: WsBadge(
                      label: c.tracking ? 'GPS live' : 'GPS paused',
                      tone: c.tracking ? WsTone.positive : WsTone.warning,
                      icon: Icons.gps_fixed,
                    ),
                  ),
                  if (p.online && !c.tracking)
                    WsButton(
                      label: 'Resume location',
                      kind: WsButtonKind.secondary,
                      size: WsButtonSize.small,
                      onPressed: c.loading
                          ? null
                          : () => confirmOnline(context, c),
                    ),
                ],
              ),
              const SizedBox(height: WsSpace.s200),
              Row(
                children: [
                  Expanded(
                    child: WsSwitcher(
                      switchKey: ride.status,
                      kind: WsSwitchKind.axisX,
                      child: Text(
                        ride.status.label,
                        style: WsType.headingLarge.copyWith(
                          color: context.ws.contentPrimary,
                        ),
                      ),
                    ),
                  ),
                  WsIconButton(
                    key: const Key('tripSheetButton'),
                    icon: Icons.expand_less,
                    semanticLabel: 'Expand trip details',
                    size: WsButtonSize.small,
                    onPressed: () => openDriverTripSheet(context, c),
                  ),
                ],
              ),
              const SizedBox(height: WsSpace.s200),
              RouteAddress(
                ride.status == RideStatus.inProgress
                    ? Icons.location_on_outlined
                    : Icons.radio_button_checked,
                ride.status == RideStatus.inProgress ? 'Drop-off' : 'Pickup',
                ride.status == RideStatus.inProgress
                    ? ride.dropoff.address
                    : ride.pickup.address,
              ),
              const SizedBox(height: WsSpace.s300),
              TripProgress(ride.status),
            ],
          )
        : offer != null
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                liveRegion: true,
                child: const WsBadge(label: 'NEW RIDE', tone: WsTone.accent),
              ),
              const SizedBox(height: WsSpace.s200),
              RouteAddresses(offer),
              Text(
                '${offer.distanceKm.toStringAsFixed(1)} km · ~${offer.durationMin.round()} min',
                style: WsType.paragraphSmall.copyWith(
                  color: context.ws.contentSecondary,
                ),
              ),
            ],
          )
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                p.online ? 'Finding nearby rides' : 'Ready for your shift',
                style: WsType.headingMedium.copyWith(
                  color: context.ws.contentPrimary,
                ),
              ),
              const SizedBox(height: WsSpace.s200),
              Text(
                p.vehicle?.label ?? 'Vehicle assignment pending',
                style: WsType.labelMedium.copyWith(
                  color: context.ws.contentPrimary,
                ),
              ),
              Text(
                p.fleetName ?? 'Independent driver',
                style: WsType.paragraphSmall.copyWith(
                  color: context.ws.contentSecondary,
                ),
              ),
              if (!p.approved)
                const WsBanner(
                  message: 'Driver approval pending.',
                  tone: WsTone.warning,
                )
              else if (p.vehicle == null)
                const WsBanner(
                  message: 'Ask your fleet manager to assign a vehicle.',
                  tone: WsTone.warning,
                ),
            ],
          );
    return WsRideCockpit(
      map: DriverMap(
        c,
        ride ?? offer,
        fullBleed: true,
        overlayBottom: ride != null
            ? 320
            : offer != null
            ? 278
            : 210,
      ),
      header: WsRideCockpitHeader(
        name: p.name,
        label: 'RIDE / DRIVER',
        actions: actions,
        status: WsBadge(
          label:
              "${demoMode ? 'DEMO · ' : ''}${c.tracking
                  ? 'GPS LIVE'
                  : p.online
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
            if (c.error != null) Notice(c.error!, error: true),
            if (c.locationError != null) Notice(c.locationError!, error: true),
            WsSwitcher(
              switchKey: driverDockIdentity(c),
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
            switchKey: driverDockIdentity(c),
            kind: WsSwitchKind.fadeThrough,
            alignment: Alignment.bottomCenter,
            child: DriverMobileDock(c),
          ),
        ),
      ),
      offerIdentity: offer?.id,
      onExpand: ride == null ? null : () => openDriverTripSheet(context, c),
    );
  }
}

class DriverMobilePage extends StatelessWidget {
  const DriverMobilePage(this.c, {super.key});
  final DriverController c;

  @override
  Widget build(BuildContext context) {
    final p = c.profile!, ride = c.activeRide;
    final offer = c.offers.isEmpty ? null : c.offers.first;
    final earnings = c.earnings;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (ride != null)
          WsRidePanel(
            padding: const EdgeInsets.all(WsSpace.s300),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: WsSpace.s200,
                  runSpacing: WsSpace.s100,
                  children: [
                    const WsBadge(label: 'ACTIVE TRIP', tone: WsTone.positive),
                    WsSwitcher(
                      switchKey: c.tracking,
                      kind: WsSwitchKind.fade,
                      child: WsBadge(
                        label: c.tracking ? 'GPS live' : 'GPS paused',
                        tone: c.tracking ? WsTone.positive : WsTone.warning,
                        icon: Icons.gps_fixed,
                      ),
                    ),
                    if (p.online && !c.tracking)
                      WsButton(
                        label: 'Resume location',
                        kind: WsButtonKind.secondary,
                        size: WsButtonSize.small,
                        onPressed: c.loading
                            ? null
                            : () => confirmOnline(context, c),
                      ),
                  ],
                ),
                const SizedBox(height: WsSpace.s200),
                Row(
                  children: [
                    Expanded(
                      child: WsSwitcher(
                        switchKey: ride.status,
                        kind: WsSwitchKind.axisX,
                        child: Text(
                          ride.status.label,
                          style: WsType.headingLarge.copyWith(
                            color: context.ws.contentPrimary,
                          ),
                        ),
                      ),
                    ),
                    WsIconButton(
                      key: const Key('tripSheetButton'),
                      icon: Icons.expand_less,
                      semanticLabel: 'Expand trip details',
                      size: WsButtonSize.small,
                      onPressed: () => openDriverTripSheet(context, c),
                    ),
                  ],
                ),
                const SizedBox(height: WsSpace.s200),
                RouteAddress(
                  ride.status == RideStatus.inProgress
                      ? Icons.location_on_outlined
                      : Icons.radio_button_checked,
                  ride.status == RideStatus.inProgress ? 'Drop-off' : 'Pickup',
                  ride.status == RideStatus.inProgress
                      ? ride.dropoff.address
                      : ride.pickup.address,
                ),
                const SizedBox(height: WsSpace.s300),
                TripProgress(ride.status),
              ],
            ),
          )
        else ...[
          Row(
            children: [
              WsAvatar(name: p.name, size: WsAvatarSize.medium),
              const SizedBox(width: WsSpace.s200),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Hi, ${p.name.split(' ').first}.',
                      style: WsType.headingMedium.copyWith(
                        color: context.ws.contentPrimary,
                      ),
                    ),
                    Text(
                      p.fleetName ?? 'Independent driver',
                      style: WsType.paragraphSmall.copyWith(
                        color: context.ws.contentSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              WsBadge(
                label: p.online ? 'ONLINE' : 'OFFLINE',
                tone: p.online ? WsTone.positive : WsTone.neutral,
              ),
            ],
          ),
          const SizedBox(height: WsSpace.s300),
          WsRidePanel(
            padding: const EdgeInsets.all(WsSpace.s300),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: WsSpace.s200,
                  runSpacing: WsSpace.s100,
                  children: [
                    WsBadge(
                      label: p.online ? 'Dispatch active' : 'Dispatch paused',
                      tone: p.online ? WsTone.positive : WsTone.neutral,
                    ),
                    WsBadge(
                      label: c.tracking ? 'GPS live' : 'GPS paused',
                      tone: c.tracking ? WsTone.positive : WsTone.neutral,
                    ),
                  ],
                ),
                const SizedBox(height: WsSpace.s200),
                Text(
                  p.vehicle?.label ?? 'Vehicle assignment pending',
                  style: WsType.headingSmall.copyWith(
                    color: context.ws.contentPrimary,
                  ),
                ),
                if (p.vehicle != null)
                  Text(
                    '${p.vehicle!.plate} · ${p.vehicle!.type.toUpperCase()}',
                    style: WsType.paragraphSmall.copyWith(
                      color: context.ws.contentSecondary,
                    ),
                  ),
                if (!p.approved)
                  const Padding(
                    padding: EdgeInsets.only(top: WsSpace.s200),
                    child: WsBanner(
                      message: 'Driver approval is pending.',
                      tone: WsTone.warning,
                    ),
                  )
                else if (p.vehicle == null)
                  const Padding(
                    padding: EdgeInsets.only(top: WsSpace.s200),
                    child: WsBanner(
                      message: 'Ask your fleet manager to assign a vehicle.',
                      tone: WsTone.warning,
                    ),
                  )
                else if (p.online && !c.tracking)
                  Padding(
                    padding: const EdgeInsets.only(top: WsSpace.s200),
                    child: Text(
                      'Resume location to receive accurate dispatch.',
                      style: WsType.paragraphSmall.copyWith(
                        color: context.ws.contentSecondary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: WsSpace.s300),
        if (offer != null && ride == null) ...[
          RideMotionEntrance(
            key: ValueKey(offer.id),
            child: OfferCard(c, offer, showActions: !c.tracking),
          ),
          const SizedBox(height: WsSpace.s300),
        ],
        DriverMap(
          c,
          ride ?? offer,
          key: const ValueKey('driver-mobile-map'),
          compact: true,
        ),
        const SizedBox(height: WsSpace.s300),
        if (ride != null)
          WsButton(
            label: 'View trip details',
            kind: WsButtonKind.secondary,
            leadingIcon: Icons.expand_less,
            fullWidth: true,
            onPressed: () => openDriverTripSheet(context, c),
          )
        else if (c.offers.length > 1) ...[
          WsSectionHeading(
            title: 'Other nearby requests',
            subtitle: '${c.offers.length - 1} additional offers',
          ),
          const SizedBox(height: WsSpace.s200),
          for (final request in c.offers.skip(1)) ...[
            OfferCard(c, request),
            const SizedBox(height: WsSpace.s200),
          ],
        ] else if (offer == null)
          WsRidePanel(
            padding: const EdgeInsets.all(WsSpace.s300),
            child: WsListItem(
              leadingIcon: p.online ? Icons.radar : Icons.navigation_outlined,
              title: p.online
                  ? 'Awaiting ride requests'
                  : 'Ready for your next shift',
              subtitle: p.online
                  ? 'Incoming requests update automatically.'
                  : 'Go online to receive matching rides.',
            ),
          ),
        const SizedBox(height: WsSpace.s300),
        WsRidePanel(
          padding: const EdgeInsets.all(WsSpace.s300),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const WsSectionHeading(
                title: 'Shift earnings',
                subtitle: 'Estimated · not settled payouts',
              ),
              const SizedBox(height: WsSpace.s200),
              Row(
                children: [
                  Expanded(
                    child: MobileEarningMetric(
                      'TODAY',
                      earnings == null
                          ? '—'
                          : money(earnings.todayCents, earnings.currency),
                    ),
                  ),
                  Expanded(
                    child: MobileEarningMetric(
                      'TRIPS',
                      earnings == null ? '—' : '${earnings.tripCount}',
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

class MobileEarningMetric extends StatelessWidget {
  const MobileEarningMetric(this.label, this.value, {super.key});
  final String label, value;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: WsType.labelSmall.copyWith(color: context.ws.contentSecondary),
      ),
      WsNumberTicker(
        value,
        style: WsType.headingMedium.copyWith(color: context.ws.contentPrimary),
      ),
    ],
  );
}

class DriverMobileDock extends StatelessWidget {
  const DriverMobileDock(this.c, {super.key});
  final DriverController c;
  @override
  Widget build(BuildContext context) {
    final ride = c.activeRide, p = c.profile!;
    final offer = c.offers.isEmpty ? null : c.offers.first;
    if (ride != null && ride.status.nextLabel != null) {
      return WsButtonDock(
        summaryLabel: 'Active trip · ${ride.status.label}',
        summaryValue: money(ride.fareCents, ride.currency),
        primary: WsButton(
          label: ride.status.nextLabel!,
          kind: WsButtonKind.accent,
          size: WsButtonSize.large,
          fullWidth: true,
          loading: c.loading,
          onPressed: c.loading
              ? null
              : () => driverMobileAction(
                  context,
                  c,
                  ride,
                  ride.status.nextAction!,
                ),
        ),
      );
    }
    if (p.online && c.tracking && offer != null) {
      return WsButtonDock(
        summaryLabel: 'New ride · ${offer.durationMin.round()} min',
        summaryValue: money(offer.fareCents, offer.currency),
        axis: Axis.horizontal,
        secondary: WsButton(
          label: 'Decline',
          kind: WsButtonKind.secondary,
          fullWidth: true,
          size: WsButtonSize.large,
          onPressed: c.loading
              ? null
              : () => driverMobileAction(context, c, offer, 'decline'),
        ),
        primary: WsButton(
          label: 'Accept ride',
          kind: WsButtonKind.accent,
          fullWidth: true,
          size: WsButtonSize.large,
          loading: c.loading,
          onPressed: c.loading
              ? null
              : () => driverMobileAction(context, c, offer, 'accept'),
        ),
      );
    }
    if (p.online && c.tracking) {
      return WsButtonDock(
        primary: WsButton(
          label: 'Go offline',
          kind: WsButtonKind.secondary,
          fullWidth: true,
          size: WsButtonSize.large,
          onPressed: c.loading ? null : c.goOffline,
        ),
      );
    }
    return WsButtonDock(
      secondary: p.online
          ? WsButton(
              label: 'Go offline',
              kind: WsButtonKind.secondary,
              fullWidth: true,
              onPressed: c.loading ? null : c.goOffline,
            )
          : null,
      axis: Axis.horizontal,
      primary: WsButton(
        label: p.online ? 'Resume location' : 'Go online',
        kind: WsButtonKind.accent,
        fullWidth: true,
        size: WsButtonSize.large,
        leadingIcon: Icons.power_settings_new,
        loading: c.loading,
        onPressed: c.loading || !p.approved || p.vehicle == null
            ? null
            : () => confirmOnline(context, c),
      ),
    );
  }
}

String driverDockIdentity(DriverController c) {
  final ride = c.activeRide;
  if (ride != null) return 'active:${ride.id}:${ride.status.name}';
  final offer = c.offers.isEmpty ? null : c.offers.first;
  if (c.profile?.online == true && c.tracking && offer != null) {
    return 'offer:${offer.id}';
  }
  return 'shift:${c.profile?.online}:${c.tracking}';
}

Future<void> driverMobileAction(
  BuildContext context,
  DriverController c,
  Ride ride,
  String action,
) async {
  if (action == 'decline') {
    await c.declineOffer(ride);
  } else {
    await c.perform(ride, action);
  }
  if (!context.mounted || c.error != null) return;
  if (!kIsWeb && !context.wsReduceMotion) {
    unawaited(HapticFeedback.lightImpact());
  }
  final message = switch (action) {
    'accept' => 'Ride accepted. Head to pickup.',
    'decline' => 'Offer declined.',
    'arrive' => 'Arrival confirmed.',
    'start' => 'Trip started.',
    'complete' => 'Trip completed. Earnings updated.',
    _ => 'Trip updated.',
  };
  if (MediaQuery.sizeOf(context).width >= 900 || action == 'complete') {
    showWsRideSnackbar(context, message);
  }
}

Future<void> openDriverTripSheet(
  BuildContext context,
  DriverController c,
) async {
  final ride = c.activeRide;
  if (ride == null) return;
  await showWsRideJobSheet(
    context,
    title: 'Trip details',
    description: 'Drag to expand or collapse',
    content: (_) => AnimatedBuilder(
      animation: c,
      builder: (context, _) {
        final current = c.activeRide;
        return current == null
            ? const WsEmptyState(
                icon: Icons.check_circle_outline,
                title: 'Trip state changed',
                message: 'Return to dispatch for the latest status.',
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ActiveTrip(c, current, compact: true, showPrimary: false),
                  if (c.route?.hasInstructions == true) ...[
                    const SizedBox(height: WsSpace.s300),
                    RideRouteInstructions(route: c.route!),
                  ],
                ],
              );
      },
    ),
  );
}

class DriverShiftPanel extends StatelessWidget {
  const DriverShiftPanel(this.c, {super.key});
  final DriverController c;
  @override
  Widget build(BuildContext context) {
    final driver = c.profile!;
    final ride = c.activeRide;
    return WsRidePanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: WsSpace.s200,
            runSpacing: WsSpace.s200,
            children: [
              WsBadge(
                label: driver.online ? 'Dispatch active' : 'Dispatch paused',
                tone: driver.online ? WsTone.positive : WsTone.neutral,
              ),

              WsBadge(
                label: c.tracking ? 'GPS live' : 'GPS paused',
                icon: Icons.gps_fixed,
                tone: c.tracking ? WsTone.positive : WsTone.neutral,
              ),
            ],
          ),
          const SizedBox(height: WsSpace.s300),
          Text(
            driver.vehicle?.label ?? 'Vehicle assignment pending',
            style: WsType.headingMedium.copyWith(
              color: context.ws.contentPrimary,
            ),
          ),
          if (driver.vehicle != null)
            Text(
              '${driver.vehicle!.plate} · ${driver.vehicle!.type.toUpperCase()}',
              style: WsType.paragraphSmall.copyWith(
                color: context.ws.contentSecondary,
              ),
            ),
          const SizedBox(height: WsSpace.s300),
          if (!driver.approved)
            const Notice(
              'Approval pending. An administrator must approve your account before you can drive.',
            )
          else if (driver.vehicle == null)
            const Notice(
              'No vehicle assigned. Contact your fleet manager or administrator.',
            )
          else if (driver.online && !c.tracking)
            const Notice(
              'Server status is online but GPS is paused. Resume location sharing.',
            ),
          if (driver.online && c.tracking)
            WsButton(
              label: ride == null ? 'Go offline' : 'Online during active ride',
              kind: WsButtonKind.secondary,
              fullWidth: true,
              size: WsButtonSize.large,
              leadingIcon: Icons.power_settings_new,
              onPressed: c.loading || ride != null ? null : c.goOffline,
            )
          else if (driver.online && !c.tracking)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                WsButton(
                  label: 'Resume location',
                  fullWidth: true,
                  size: WsButtonSize.large,
                  loading: c.loading,
                  leadingIcon: Icons.gps_fixed,
                  onPressed: c.loading ? null : () => confirmOnline(context, c),
                ),
                if (ride == null) ...[
                  const SizedBox(height: WsSpace.s200),
                  WsButton(
                    label: 'Go offline',
                    kind: WsButtonKind.secondary,
                    fullWidth: true,
                    onPressed: c.loading ? null : c.goOffline,
                  ),
                ],
              ],
            )
          else
            WsButton(
              label: 'Go online',
              size: WsButtonSize.large,
              fullWidth: true,
              kind: WsButtonKind.accent,
              leadingIcon: Icons.power_settings_new,
              loading: c.loading,
              onPressed: c.loading || !driver.approved || driver.vehicle == null
                  ? null
                  : () => confirmOnline(context, c),
            ),
        ],
      ),
    );
  }
}

class DriverEarningsSummary extends StatelessWidget {
  const DriverEarningsSummary(this.earnings, {super.key});
  final Earnings? earnings;
  @override
  Widget build(BuildContext context) {
    final value = earnings;
    return WsRidePanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const WsSectionHeading(
            title: 'Shift earnings',
            subtitle: 'Estimated share · not settled payouts',
          ),
          const SizedBox(height: WsSpace.s400),
          Row(
            children: [
              Icon(
                Icons.account_balance_wallet_outlined,
                color: context.ws.contentAccent,
                size: 24,
              ),
              const SizedBox(width: WsSpace.s200),
              Text(
                'TODAY',
                style: WsType.labelSmall.copyWith(
                  color: context.ws.contentSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: WsSpace.s200),
          Text(
            value == null ? '—' : money(value.todayCents, value.currency),
            style: WsType.displayMedium.copyWith(
              color: context.ws.contentPrimary,
            ),
          ),
          const SizedBox(height: WsSpace.s400),
          const WsDivider(),
          const SizedBox(height: WsSpace.s300),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'LIFETIME',
                      style: WsType.labelSmall.copyWith(
                        color: context.ws.contentSecondary,
                      ),
                    ),
                    Text(
                      value == null
                          ? '—'
                          : money(value.totalCents, value.currency),
                      style: WsType.headingSmall.copyWith(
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
                      'TRIPS',
                      style: WsType.labelSmall.copyWith(
                        color: context.ws.contentSecondary,
                      ),
                    ),
                    Text(
                      value == null ? '—' : '${value.tripCount}',
                      style: WsType.headingSmall.copyWith(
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
    );
  }
}

Future<void> confirmOnline(BuildContext context, DriverController c) async {
  final confirmed = await showWsDialog<bool>(
    context,
    builder: (ctx) => WsRideDialog(
      title: const Text('Share your location?'),
      content: Text(
        demoMode
            ? 'Demo mode sends simulated location updates to your local server while online.'
            : 'While online and the app is running, GPS is sent to the platform for nearby requests and shared with authorized trip participants and operations staff. Going offline stops app updates.',
      ),
      actions: [
        WsRideAction(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Not now'),
        ),
        WsRideAction.primary(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Continue'),
        ),
      ],
    ),
  );
  if (confirmed == true) await c.goOnline();
}

class DriverMap extends StatelessWidget {
  const DriverMap(
    this.c,
    this.ride, {
    super.key,
    this.compact = false,
    this.fullBleed = false,
    this.overlayBottom = 260,
  });
  final bool compact, fullBleed;
  final double overlayBottom;
  final DriverController c;
  final Ride? ride;
  @override
  Widget build(BuildContext context) {
    final stored = c.profile!.coordinates;
    final point =
        c.position ??
        (stored == null ? null : GeoPoint(stored.lat, stored.lng));
    final r = ride;
    final markers = [
      if (point != null)
        RideMarker(
          id: 'driver',
          point: point,
          label: c.tracking ? 'You' : 'Last known position',
          kind: RideMarkerKind.driver,
        ),
      if (r != null)
        RideMarker(
          id: 'pickup',
          point: placePoint(r.pickup),
          label: 'Pickup',
          kind: RideMarkerKind.pickup,
        ),
      if (r != null)
        RideMarker(
          id: 'dropoff',
          point: placePoint(r.dropoff),
          label: 'Drop-off',
          kind: RideMarkerKind.dropoff,
        ),
    ];
    if (fullBleed) {
      return RideMap(
        markers: markers,
        center: r == null ? point : null,
        focusId: r?.status == RideStatus.requested ? r!.id : null,
        focusPoint: r?.status == RideStatus.requested
            ? placePoint(r!.pickup)
            : null,
        initialZoom: 15,
        focusZoom: 15,
        route: c.route?.points ?? const [],
        simulatedRoute: c.route?.simulated ?? true,
        tileConfig: configuredTileConfig,
        contentPadding: EdgeInsets.fromLTRB(8, 82, 8, overlayBottom),
        controlsPadding: EdgeInsets.fromLTRB(0, 82, 0, overlayBottom),
      );
    }
    return WsRidePanel(
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(WsRadius.r300),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  const Icon(Icons.map_outlined),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Dispatch map',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  BadgeLabel(
                    c.tracking ? 'GPS active' : 'GPS paused',
                    positive: c.tracking,
                  ),
                ],
              ),
            ),
            SizedBox(
              height: compact
                  ? (MediaQuery.sizeOf(context).width * .58)
                        .clamp(205.0, 250.0)
                        .toDouble()
                  : 350,
              child: RideMap(
                markers: markers,
                center: point ?? (r == null ? null : placePoint(r.pickup)),
                route: c.route?.points ?? const [],
                simulatedRoute: c.route?.simulated ?? true,
                tileConfig: configuredTileConfig,
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                c.route == null
                    ? 'Route appears after accepting a ride. Not turn-by-turn guidance.'
                    : '${c.route!.simulated ? 'Estimated' : 'Provider'} route • ${(c.route!.distanceMeters / 1000).toStringAsFixed(1)} km',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            if (c.route?.hasInstructions == true)
              WsAccordion(
                items: [
                  WsAccordionItem(
                    title: c.route!.hasRealInstructions
                        ? 'Provider maneuver preview'
                        : 'Demo route preview',
                    subtitle: 'Review only while safely stopped; not live navigation.',
                    body: RideRouteInstructions(route: c.route!),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class OfferCard extends StatelessWidget {
  const OfferCard(this.c, this.ride, {super.key, this.showActions = true});
  final bool showActions;
  final DriverController c;
  final Ride ride;
  @override
  Widget build(BuildContext context) => WsRidePanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const BadgeLabel('NEW REQUEST', positive: true),
            const Spacer(),
            Text(
              money(ride.fareCents, ride.currency),
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ],
        ),
        const SizedBox(height: 14),
        RouteAddresses(ride),
        const SizedBox(height: 10),
        Text(
          '${ride.distanceKm.toStringAsFixed(1)} km • ~${ride.durationMin.round()} min • ${ride.vehicleType}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 14),
        if (showActions)
          Row(
            children: [
              Expanded(
                child: WsButton(
                  label: 'Decline',
                  kind: WsButtonKind.secondary,
                  fullWidth: true,
                  onPressed: c.loading ? null : () => c.declineOffer(ride),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: WsButton(
                  label: 'Accept ride',
                  fullWidth: true,
                  onPressed: c.loading || !c.tracking
                      ? null
                      : () => c.perform(ride, 'accept'),
                ),
              ),
            ],
          ),
      ],
    ),
  );
}

class RouteAddresses extends StatelessWidget {
  const RouteAddresses(this.ride, {super.key});
  final Ride ride;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      RouteAddress(Icons.radio_button_checked, 'Pickup', ride.pickup.address),
      Padding(
        padding: const EdgeInsets.only(left: 10, top: 3, bottom: 3),
        child: SizedBox(height: 15, child: WsDivider(axis: Axis.vertical)),
      ),
      RouteAddress(
        Icons.location_on_outlined,
        'Drop-off',
        ride.dropoff.address,
      ),
    ],
  );
}

class RouteAddress extends StatelessWidget {
  const RouteAddress(this.icon, this.label, this.address, {super.key});
  final IconData icon;
  final String label, address;
  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, color: context.ws.contentAccent, size: 22),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: Theme.of(context).textTheme.bodySmall),
            Text(address, style: Theme.of(context).textTheme.titleMedium),
          ],
        ),
      ),
    ],
  );
}

class ActiveTrip extends StatelessWidget {
  const ActiveTrip(
    this.c,
    this.ride, {
    super.key,
    this.compact = false,
    this.showPrimary = true,
  });
  final bool compact, showPrimary;
  final DriverController c;
  final Ride ride;
  @override
  Widget build(BuildContext context) => WsRidePanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!compact)
          Row(
            children: [
              Expanded(
                child: Text(
                  ride.status.label,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
              const BadgeLabel('ACTIVE', positive: true),
            ],
          ),
        SizedBox(height: compact ? WsSpace.s100 : 8),
        Text('Rider: ${ride.riderName ?? 'Passenger'}'),
        SizedBox(height: compact ? WsSpace.s200 : 16),
        if (!compact) TripProgress(ride.status),
        SizedBox(height: compact ? WsSpace.s200 : 18),
        RouteAddresses(ride),
        SizedBox(height: compact ? WsSpace.s200 : 16),
        Text(
          'Fare estimate: ${money(ride.fareCents, ride.currency)}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
        if (showPrimary && ride.status.nextLabel != null)
          WsButton(
            label: ride.status.nextLabel!,
            size: WsButtonSize.large,
            fullWidth: true,
            loading: c.loading,
            onPressed: c.loading
                ? null
                : () => c.perform(ride, ride.status.nextAction!),
          ),
        SizedBox(height: compact ? WsSpace.s100 : 8),
        Wrap(
          spacing: 10,
          runSpacing: 4,
          alignment: WrapAlignment.center,
          children: [
            WsRideAction.icon(
              onPressed: () => showWsDialog<void>(
                context,
                builder: (_) => MessagesDialog(c.api, ride),
              ),
              icon: const Icon(Icons.chat_bubble_outline),
              label: const Text('Message rider'),
            ),
            WsRideAction.icon(
              onPressed: () => reportSafety(context, c, ride),
              icon: const Icon(Icons.shield_outlined),
              label: const Text('Safety'),
            ),
            WsRideAction.icon(
              onPressed: c.loading ? null : () => cancelRide(context, c, ride),
              icon: Icon(Icons.close, color: context.ws.negative),
              label: Text(
                'Cancel trip',
                style: TextStyle(color: context.ws.negative),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

class TripProgress extends StatelessWidget {
  const TripProgress(this.status, {super.key});
  final RideStatus status;
  @override
  Widget build(BuildContext context) {
    final stage = switch (status) {
      RideStatus.accepted => 0,
      RideStatus.arrived => 1,
      RideStatus.inProgress => 2,
      RideStatus.completed => 3,
      _ => -1,
    };
    return WsProgressSteps(
      steps: const ['Accepted', 'Arrived', 'Started', 'Complete'],
      current: stage < 0 ? 0 : stage,
    );
  }
}

class DialogField {
  const DialogField(
    this.label, {
    this.initial = '',
    this.multiline = false,
    this.secret = false,
    this.required = true,
  });
  final String label, initial;
  final bool multiline, secret, required;
}

Future<List<String>?> inputDialog(
  BuildContext context, {
  required String title,
  required List<DialogField> fields,
  required String submitLabel,
  String? caption,
}) async {
  final form = GlobalKey<FormState>();
  final controllers = fields
      .map((f) => TextEditingController(text: f.initial))
      .toList();
  final result = await showDialog<List<String>>(
    context: context,
    builder: (ctx) => WsRideDialog(
      title: Text(title),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (caption != null) ...[
                  Text(caption),
                  const SizedBox(height: 16),
                ],
                for (var i = 0; i < fields.length; i++) ...[
                  field(
                    controllers[i],
                    fields[i].label,
                    obscure: fields[i].secret,
                    maxLines: fields[i].multiline ? 3 : 1,
                    validator: fields[i].required
                        ? (v) => (v ?? '').trim().isEmpty
                              ? 'Required field.'
                              : null
                        : null,
                  ),
                  const SizedBox(height: 12),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        WsRideAction(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Back'),
        ),
        WsRideAction.primary(
          onPressed: () {
            if (form.currentState!.validate()) {
              Navigator.pop(ctx, [
                for (var i = 0; i < fields.length; i++)
                  fields[i].secret
                      ? controllers[i].text
                      : controllers[i].text.trim(),
              ]);
            }
          },
          child: Text(submitLabel),
        ),
      ],
    ),
  );
  for (final controller in controllers) {
    controller.dispose();
  }
  return result;
}

Future<void> handleAction(
  BuildContext context,
  Future<void> Function() work,
  String success,
) async {
  try {
    await work();
    if (context.mounted) {
      showWsRideSnackbar(context, success);
    }
  } catch (e) {
    if (context.mounted) {
      showWsRideSnackbar(context, e.toString());
    }
  }
}

Future<void> cancelRide(
  BuildContext context,
  DriverController c,
  Ride ride,
) async {
  final result = await inputDialog(
    context,
    title: 'Cancel trip?',
    fields: const [DialogField('Reason for cancellation', multiline: true)],
    submitLabel: 'Cancel trip',
    caption:
        'The rider will see this trip cancelled. Only cancel when it is safe.',
  );
  if (result != null) await c.perform(ride, 'cancel', reason: result.first);
}

Future<void> reportSafety(
  BuildContext context,
  DriverController c,
  Ride ride,
) async {
  final result = await inputDialog(
    context,
    title: 'Report a safety issue',
    fields: const [DialogField('Describe what happened', multiline: true)],
    submitLabel: 'Send safety report',
    caption: 'For immediate danger, move to a safe place and contact local emergency services. This sends a support ticket, not an emergency dispatch.',
  );
  if (result == null || !context.mounted) return;
  await handleAction(
    context,
    () => c.api.safety(
      ride.id,
      result.first,
      location: c.tracking && c.position != null
          ? Coordinates(c.position!.latitude, c.position!.longitude)
          : null,
    ),
    'Safety support ticket submitted.',
  );
}

class EarningsPage extends StatelessWidget {
  const EarningsPage(this.c, {super.key});
  final DriverController c;
  @override
  Widget build(BuildContext context) {
    final earnings = c.earnings;
    final completed = c.rides.where((r) => r.status == RideStatus.completed);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Heading(
          'Earnings',
          subtitle: 'Track completed rides and estimated driver earnings.',
        ),
        DriverEarningsSummary(earnings),
        const SizedBox(height: 14),
        const Notice(
          'These are estimated earnings, not settled payouts. Payment capture and payout settlement require separate payment-provider configuration.',
        ),
        const Heading('Completed rides'),
        if (completed.isEmpty)
          const WsRidePanel(
            child: EmptyState(
              Icons.receipt_long,
              'No earnings yet',
              'Your completed rides will appear here.',
            ),
          ),
        for (final r in completed) ...[
          RideHistoryTile(c, r),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class ActivityPage extends StatefulWidget {
  const ActivityPage(this.c, {super.key});
  final DriverController c;
  @override
  State<ActivityPage> createState() => _ActivityPageState();
}

class _ActivityPageState extends State<ActivityPage> {
  String filter = 'all';
  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final rides = c.rides
        .where(
          (r) =>
              filter == 'all' ||
              (filter == 'active' ? r.status.active : r.status.name == filter),
        )
        .toList();
    rides.sort(
      (a, b) => (b.createdAt ?? DateTime(1970)).compareTo(
        a.createdAt ?? DateTime(1970),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Heading(
          'Trip activity',
          subtitle: 'Review your trip history, receipts and ratings.',
        ),
        Wrap(
          spacing: 8,
          children: [
            for (final item in ['all', 'active', 'completed', 'cancelled'])
              WsRideChoiceTag(
                label: Text(item[0].toUpperCase() + item.substring(1)),
                selected: filter == item,
                onSelected: (_) => setState(() => filter = item),
              ),
          ],
        ),
        const SizedBox(height: 14),
        if (rides.isEmpty)
          const WsRidePanel(
            child: EmptyState(
              Icons.history,
              'No trips here',
              'Your matching trip history will appear after you drive.',
            ),
          ),
        for (final ride in rides) ...[
          RideHistoryTile(c, ride),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

String dateLabel(DateTime? date) =>
    date == null ? '' : date.toLocal().toString().split('.').first;

class RideHistoryTile extends StatelessWidget {
  const RideHistoryTile(this.c, this.ride, {super.key});
  final DriverController c;
  final Ride ride;
  @override
  Widget build(BuildContext context) => WsRidePanel(
    padding: const EdgeInsets.all(12),
    child: WsRideListTile(
      leading: Icon(
        ride.status == RideStatus.completed
            ? Icons.check_circle_outline
            : ride.status == RideStatus.cancelled
            ? Icons.cancel_outlined
            : Icons.directions_car_outlined,
      ),
      title: Text(ride.dropoff.address),
      subtitle: Text('${ride.status.label} • ${dateLabel(ride.createdAt)}'),
      trailing: Text(
        money(ride.fareCents, ride.currency),
        style: Theme.of(context).textTheme.labelLarge,
      ),
      onTap: () => showWsDialog<void>(
        context,
        builder: (_) => RideDetailsDialog(c.api, ride),
      ),
    ),
  );
}

class RideDetailsDialog extends StatelessWidget {
  const RideDetailsDialog(this.api, this.ride, {super.key});
  final DriverApi api;
  final Ride ride;
  @override
  Widget build(BuildContext context) => WsRideDialog(
    title: Text('Trip • ${ride.status.label}'),
    content: SizedBox(
      width: 450,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            RouteAddresses(ride),
            const SizedBox(height: 12),
            Text(
              '${ride.distanceKm.toStringAsFixed(1)} km • ${ride.durationMin.round()} min',
            ),
            Text(
              'Fare: ${money(ride.fareCents, ride.currency)}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            Text(
              'Trip ID: ${ride.id}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            Text('Timeline', style: Theme.of(context).textTheme.titleMedium),
            FutureBuilder<List<Json>>(
              future: api.events(ride.id),
              builder: (context, s) {
                if (s.hasError) return Text(s.error.toString());
                if (!s.hasData) return const WsProgressBar();
                if (s.data!.isEmpty) return const Text('No events.');
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final event in s.data!)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Text(
                          '${event['status'] ?? event['event_type'] ?? event['action'] ?? 'Status changed'} • ${event['created_at'] ?? event['timestamp'] ?? ''}',
                        ),
                      ),
                  ],
                );
              },
            ),
            if (ride.status == RideStatus.completed) ...[
              const SizedBox(height: 12),
              Text('Receipt', style: Theme.of(context).textTheme.titleMedium),
              FutureBuilder<Json>(
                future: api.receipt(ride.id),
                builder: (context, s) {
                  if (s.hasError) return Text(s.error.toString());
                  if (!s.hasData) return const WsProgressBar();
                  final data = s.data!;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Ride fare: ${money((data['fare_cents'] as num?)?.round() ?? ride.fareCents, data['currency']?.toString() ?? ride.currency)}',
                      ),
                      Text(
                        'Payment: ${data['payment_status'] ?? 'Separate payment record'}',
                      ),
                    ],
                  );
                },
              ),
            ],
          ],
        ),
      ),
    ),
    actions: [
      if (ride.status == RideStatus.completed)
        WsRideAction(
          onPressed: () => showWsDialog<void>(
            context,
            builder: (_) => RatingDialog(api, ride),
          ),
          child: const Text('Rate rider'),
        ),
      WsRideAction(
        onPressed: () => Navigator.pop(context),
        child: const Text('Close'),
      ),
    ],
  );
}

class RatingDialog extends StatefulWidget {
  const RatingDialog(this.api, this.ride, {super.key});
  final DriverApi api;
  final Ride ride;
  @override
  State<RatingDialog> createState() => _RatingDialogState();
}

class _RatingDialogState extends State<RatingDialog> {
  int rating = 5;
  final text = TextEditingController();
  bool busy = false;
  String? error;
  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => WsRideDialog(
    title: const Text('Rate your rider'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (error != null) Notice(error!, error: true),
        WsStarRating(
          value: rating.toDouble(),
          onChanged: busy ? null : (value) => setState(() => rating = value),
        ),
        const SizedBox(height: WsSpace.s300),
        field(text, 'Optional comment', maxLines: 3),
      ],
    ),
    actions: [
      WsRideAction(
        onPressed: () => Navigator.pop(context),
        child: const Text('Back'),
      ),
      WsRideAction.primary(
        onPressed: busy
            ? null
            : () async {
                setState(() => busy = true);
                try {
                  await widget.api.rate(
                    widget.ride.id,
                    rating,
                    text.text.trim(),
                  );
                  if (context.mounted) Navigator.pop(context);
                } catch (e) {
                  if (mounted) setState(() => error = e.toString());
                } finally {
                  if (mounted) setState(() => busy = false);
                }
              },
        child: const Text('Submit rating'),
      ),
    ],
  );
}

class MessagesDialog extends StatefulWidget {
  const MessagesDialog(this.api, this.ride, {super.key});
  final DriverApi api;
  final Ride ride;
  @override
  State<MessagesDialog> createState() => _MessagesDialogState();
}

class _MessagesDialogState extends State<MessagesDialog> {
  final input = TextEditingController();
  List<Json> messages = [];
  String? error;
  Timer? timer;
  bool busy = false, loading = false;
  @override
  void initState() {
    super.initState();
    unawaited(refresh());
    timer = Timer.periodic(
      const Duration(seconds: 4),
      (_) => unawaited(refresh()),
    );
  }

  Future<void> refresh() async {
    if (loading) return;
    loading = true;
    try {
      final result = await widget.api.messages(widget.ride.id);
      if (mounted) {
        setState(() {
          messages = result;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      loading = false;
    }
  }

  Future<void> send() async {
    final value = input.text.trim();
    if (value.isEmpty || busy) return;
    setState(() => busy = true);
    try {
      await widget.api.sendMessage(widget.ride.id, value);
      input.clear();
      await refresh();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => WsRideDialog(
    title: const Text('Trip messages'),
    content: SizedBox(
      width: 440,
      height: 360,
      child: Column(
        children: [
          if (error != null) Notice(error!, error: true),
          Expanded(
            child: messages.isEmpty
                ? const Center(child: Text('No messages yet.'))
                : ListView(
                    children: [
                      for (final message in messages)
                        WsRideListTile(
                          title: Text(message['text']?.toString() ?? ''),
                          subtitle: Text(
                            '${message['sender_name'] ?? message['sender_role'] ?? 'Trip participant'} • ${message['created_at'] ?? ''}',
                          ),
                        ),
                    ],
                  ),
          ),
          Row(
            children: [
              Expanded(
                child: WsTextField(
                  controller: input,
                  enabled: !busy,
                  placeholder: 'Message rider',
                  onSubmitted: (_) => send(),
                ),
              ),
              WsRideIconAction(
                tooltip: 'Send message',
                onPressed: busy ? null : send,
                icon: const Icon(Icons.send),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text('Only send messages when safely stopped.'),
        ],
      ),
    ),
    actions: [
      WsRideAction(
        onPressed: () => Navigator.pop(context),
        child: const Text('Close'),
      ),
    ],
  );
}

class AccountPage extends StatelessWidget {
  const AccountPage(this.c, {super.key, required this.onThemeChanged});
  final ValueChanged<bool> onThemeChanged;
  final DriverController c;
  @override
  Widget build(BuildContext context) {
    final p = c.profile!, v = p.vehicle;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Heading(
          'Driver account',
          subtitle: 'Profile, vehicle, fleet enrollment and help.',
        ),
        WsRidePanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  WsAvatar(name: p.name, size: WsAvatarSize.large),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.name,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        Text(p.email),
                        if (p.phone != null && p.phone!.isNotEmpty)
                          Text(p.phone!),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              BadgeLabel(
                p.approved ? 'Approved driver' : 'Approval pending',
                positive: p.approved,
              ),
              const WsDivider(),
              WsRideListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('Edit profile'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => editProfile(context),
              ),
              WsRideListTile(
                leading: const Icon(Icons.lock_outline),
                title: const Text('Change password'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => changePassword(context),
              ),
            ],
          ),
        ),
        const Heading('Appearance'),
        WsRidePanel(
          child: WsSwitch(
            value: Theme.of(context).brightness == Brightness.dark,
            onChanged: onThemeChanged,
            label: 'Dark interface',
            description: 'Wall Street dark and light design modes.',
          ),
        ),
        const Heading('Vehicle & fleet'),
        WsRidePanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              WsRideListTile(
                leading: const Icon(Icons.directions_car_outlined),
                title: Text(v?.label ?? 'No vehicle assigned'),
                subtitle: Text(
                  v == null
                      ? 'Awaiting administrator or fleet assignment'
                      : '${v.plate} • ${v.type}',
                ),
              ),
              const WsDivider(),
              WsRideListTile(
                leading: const Icon(Icons.business_outlined),
                title: Text(p.fleetName ?? 'No fleet assigned'),
                subtitle: Text(
                  p.fleetId ?? 'Independent or pending assignment',
                ),
              ),
              WsButton(
                label: 'Consent to fleet enrollment',
                kind: WsButtonKind.secondary,
                fullWidth: true,
                onPressed: () => fleetConsent(context),
              ),
            ],
          ),
        ),
        const Heading('Support & safety'),
        WsRidePanel(
          child: Column(
            children: [
              WsRideListTile(
                leading: const Icon(Icons.support_agent),
                title: const Text('Contact support'),
                subtitle: const Text('Submit a support ticket'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => support(context),
              ),
              WsRideListTile(
                leading: const Icon(Icons.inbox_outlined),
                title: const Text('My support tickets'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showWsDialog<void>(
                  context,
                  builder: (_) => TicketsDialog(c.api),
                ),
              ),
              WsRideListTile(
                leading: const Icon(Icons.shield_outlined),
                title: const Text('Safety information'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showWsDialog<void>(
                  context,
                  builder: (ctx) => WsRideDialog(
                    title: const Text('Safety'),
                    content: const Text(
                      'Stop in a safe place if you need to interact with the app. In immediate danger, contact local emergency services. In-app safety reporting creates a prioritized support ticket, not emergency dispatch.',
                    ),
                    actions: [
                      WsRideAction(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Close'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        WsButton(
          label: 'Sign out',
          kind: WsButtonKind.secondary,
          fullWidth: true,
          onPressed: c.loading ? null : c.signOut,
        ),
        const SizedBox(height: 18),
      ],
    );
  }

  Future<void> editProfile(BuildContext context) async {
    final p = c.profile!;
    final result = await inputDialog(
      context,
      title: 'Edit driver profile',
      fields: [
        DialogField('Name', initial: p.name),
        DialogField('Phone', initial: p.phone ?? '', required: false),
      ],
      submitLabel: 'Save',
    );
    if (result == null || !context.mounted) return;
    await handleAction(context, () async {
      await c.api.editProfile(result[0], result[1]);
      await c.refresh();
    }, 'Profile updated.');
  }

  Future<void> changePassword(BuildContext context) async {
    final result = await inputDialog(
      context,
      title: 'Change password',
      fields: const [
        DialogField('Current password', secret: true),
        DialogField('New password', secret: true),
      ],
      submitLabel: 'Update password',
    );
    if (result == null || !context.mounted) return;
    if (result[1].length < 8) {
      showWsRideSnackbar(context, 'New password must be 8+ characters.');
      return;
    }
    await handleAction(
      context,
      () => c.api.changePassword(result[0], result[1]),
      'Password updated.',
    );
  }

  Future<void> fleetConsent(BuildContext context) async {
    final result = await inputDialog(
      context,
      title: 'Consent to fleet enrollment',
      caption: 'Enter the fleet ID given to you by your fleet manager. Consent allows that fleet to enroll your account. Only approve a fleet you trust.',
      fields: const [DialogField('Fleet ID')],
      submitLabel: 'Grant consent',
    );
    if (result == null || !context.mounted) return;
    await handleAction(context, () async {
      await c.api.fleetConsent(result.first);
      await c.refresh();
    }, 'Fleet consent recorded. Your manager can enroll you.');
  }

  Future<void> support(BuildContext context) async {
    final result = await inputDialog(
      context,
      title: 'Contact support',
      fields: const [
        DialogField('Subject'),
        DialogField('Describe your request', multiline: true),
      ],
      submitLabel: 'Submit ticket',
    );
    if (result == null || !context.mounted) return;
    await handleAction(
      context,
      () => c.api.support(
        subject: result[0],
        message: result[1],
        category: 'general',
        rideId: c.activeRide?.id,
      ),
      'Support ticket created.',
    );
  }
}

class TicketsDialog extends StatelessWidget {
  const TicketsDialog(this.api, {super.key});
  final DriverApi api;
  @override
  Widget build(BuildContext context) => WsRideDialog(
    title: const Text('My support tickets'),
    content: SizedBox(
      width: 440,
      height: 360,
      child: FutureBuilder<List<Json>>(
        future: api.tickets(),
        builder: (context, s) {
          if (s.hasError) return Center(child: Text(s.error.toString()));
          if (!s.hasData) {
            return const Center(child: WsProgressCircle());
          }
          if (s.data!.isEmpty) {
            return const Center(child: Text('No support tickets.'));
          }
          return ListView(
            children: [
              for (final ticket in s.data!)
                WsRideListTile(
                  title: Text(
                    ticket['subject']?.toString() ?? 'Support ticket',
                  ),
                  subtitle: Text(
                    '${ticket['message'] ?? ''}\nResponse: ${ticket['response'] ?? 'Awaiting support'}',
                  ),
                  trailing: BadgeLabel(ticket['status']?.toString() ?? 'open'),
                ),
            ],
          );
        },
      ),
    ),
    actions: [
      WsRideAction(
        onPressed: () => Navigator.pop(context),
        child: const Text('Close'),
      ),
    ],
  );
}

class NotificationsDialog extends StatefulWidget {
  const NotificationsDialog(this.c, {super.key});
  final DriverController c;
  @override
  State<NotificationsDialog> createState() => _NotificationsDialogState();
}

class _NotificationsDialogState extends State<NotificationsDialog> {
  bool unreadOnly = false;

  IconData iconFor(DriverNotification item) => switch (item.type) {
    'ride_requested' => Icons.local_taxi_outlined,
    'ride_message' => Icons.chat_bubble_outline,
    'support_received' || 'support_updated' => Icons.support_agent,
    'account_approval' => Icons.verified_user_outlined,
    'fleet_vehicle_assignment' => Icons.directions_car_outlined,
    'ride_cancelled' => Icons.cancel_outlined,
    'ride_completed' => Icons.check_circle_outline,
    _ => Icons.notifications_outlined,
  };

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.c,
    builder: (context, _) {
      final c = widget.c;
      final items = c.notifications
          .where((item) => !unreadOnly || item.unread)
          .toList();
      final busy = c.notificationsMutating || c.notificationsLoading;
      return WsRideDialog(
        title: Row(
          children: [
            const Expanded(child: Text('Notifications')),
            BadgeLabel(
              '${c.unreadNotifications} unread',
              positive: c.unreadNotifications > 0,
            ),
          ],
        ),
        content: SizedBox(
          width: 470,
          height: 440,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Dispatch and account updates are saved on the platform. New requests alert you while this app is open. OS push is not configured.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  WsRideChoiceTag(
                    label: const Text('All'),
                    selected: !unreadOnly,
                    onSelected: (_) => setState(() => unreadOnly = false),
                  ),
                  WsRideChoiceTag(
                    label: const Text('Unread'),
                    selected: unreadOnly,
                    onSelected: (_) => setState(() => unreadOnly = true),
                  ),
                  WsRideAction(
                    onPressed: busy || c.unreadNotifications == 0
                        ? null
                        : c.markAllNotificationsRead,
                    child: const Text('Mark all read'),
                  ),
                ],
              ),
              if (c.notificationError != null)
                Notice(c.notificationError!, error: true),
              if (c.notificationsLoading || c.notificationsMutating)
                const WsProgressBar(),
              Expanded(
                child: items.isEmpty
                    ? Center(
                        child: SingleChildScrollView(
                          child: EmptyState(
                            Icons.notifications_none,
                            unreadOnly
                                ? 'No unread updates here'
                                : 'No notifications',
                            'Trip, fleet and account updates will appear here.',
                          ),
                        ),
                      )
                    : ListView.separated(
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const WsDivider(),
                        itemBuilder: (context, index) {
                          final item = items[index];
                          return WsRideListTile(
                            leading: Icon(
                              iconFor(item),
                              color: item.unread
                                  ? context.ws.contentAccent
                                  : context.ws.contentSecondary,
                            ),
                            title: Text(
                              item.title,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(item.message),
                                  const SizedBox(height: 4),
                                  Text(
                                    dateLabel(item.createdAt),
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            trailing: item.unread
                                ? WsRideIconAction(
                                    tooltip: 'Mark this notification read',
                                    onPressed: busy
                                        ? null
                                        : () => c.markNotificationRead(item),
                                    icon: Icon(
                                      Icons.circle,
                                      size: 12,
                                      color: context.ws.contentAccent,
                                    ),
                                  )
                                : const Icon(Icons.done, size: 18),
                            onTap: busy || !item.unread
                                ? null
                                : () => c.markNotificationRead(item),
                          );
                        },
                      ),
              ),
              if (c.nextNotificationCursor != null)
                WsRideAction(
                  onPressed: busy
                      ? null
                      : () => c.refreshNotifications(older: true),
                  child: const Text('Load older notifications'),
                ),
            ],
          ),
        ),
        actions: [
          WsRideAction(
            onPressed: busy ? null : c.refreshNotifications,
            child: const Text('Refresh'),
          ),
          WsRideAction(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      );
    },
  );
}
