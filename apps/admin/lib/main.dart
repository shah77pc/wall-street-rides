import 'package:flutter/material.dart';
import 'package:wall_street_design/wall_street_design.dart';
import 'api.dart';
import 'console.dart';
import 'ui.dart';

const demoMode = bool.fromEnvironment('DEMO_MODE');
void main() => runApp(const RideAdminApp());

class RideAdminApp extends StatefulWidget {
  const RideAdminApp({
    super.key,
    this.api,
    this.workspace = WorkspaceKind.operations,
  });
  final WorkspaceKind workspace;
  final AdminApi? api;
  @override
  State<RideAdminApp> createState() => _RideAdminAppState();
}

class _RideAdminAppState extends State<RideAdminApp> {
  late final AdminApi api;
  bool dark = true;
  @override
  void initState() {
    super.initState();
    api = widget.api ?? AdminApi(workspace: widget.workspace);
  }

  @override
  void dispose() {
    if (widget.api == null) api.close();
    super.dispose();
  }

  void signedOut() {
    api.resetSession();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Wall Street Rides | ${api.workspace.title}',
    debugShowCheckedModeBanner: false,
    theme: rideThemeData(Brightness.light),
    darkTheme: rideThemeData(Brightness.dark),
    themeMode: dark ? ThemeMode.dark : ThemeMode.light,
    home: !api.sessionAllowed
        ? LoginScreen(
            api: api,
            onSuccess: () => setState(() {}),
            onTheme: () => setState(() => dark = !dark),
          )
        : RideMotionEntrance(
            child: AdminConsole(
              api: api,
              onSignedOut: signedOut,
              onTheme: () => setState(() => dark = !dark),
            ),
          ),
  );
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.api,
    required this.onSuccess,
    required this.onTheme,
  });
  final AdminApi api;
  final VoidCallback onSuccess, onTheme;
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final email = TextEditingController();
  final password = TextEditingController();
  final form = GlobalKey<FormState>();
  bool busy = false;
  String? error;
  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> login() async {
    if (busy || !form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.api.login(email.text, password.text);
      if (mounted) widget.onSuccess();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> registerFleet() async {
    final result = await editFields(
      context,
      title: widget.api.workspace == WorkspaceKind.merchant
          ? 'Apply as a merchant'
          : 'Apply as a fleet owner',
      subtitle:
          'New merchant and fleet owner accounts need administrator approval before sign-in.',
      fields: const [
        FieldSpec('name', 'Full name'),
        FieldSpec('email', 'Email address'),
        FieldSpec('password', 'Password (at least 8 characters)', secret: true),
        FieldSpec('phone', 'Phone number', required: false),
      ],
      action: 'Create account',
      onSubmit: (body) async {
        body['role'] = widget.api.workspace == WorkspaceKind.merchant
            ? 'merchant'
            : 'fleet_owner';
        if (body['phone'] == '') body.remove('phone');
        await widget.api.request(
          'POST',
          '/auth/register',
          body: body,
          authenticated: false,
        );
      },
    );
    if (result != null && mounted) {
      email.text = result['email'] as String;
      password.clear();
      showWsSnackbar(
        context,
        message:
            'Application submitted. Await administrator approval before signing in.',
        icon: Icons.check_circle_outline,
      );
    }
  }

  Widget brand(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: context.ws.contentPrimary,
          borderRadius: BorderRadius.circular(13),
        ),
        child: Icon(
          Icons.route_rounded,
          color: context.ws.backgroundPrimary,
          size: 26,
        ),
      ),
      const SizedBox(width: 12),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Wall Street Rides',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(
            widget.api.workspace.title.toUpperCase(),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              letterSpacing: 2,
              color: context.ws.contentSecondary,
            ),
          ),
        ],
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.ws;
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 980;
            final loginPanel = Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(32),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!wide) ...[
                        brand(context),
                        const SizedBox(height: 36),
                      ],
                      Text('Welcome back', style: t.displaySmall),
                      const SizedBox(height: 10),
                      Text(
                        widget.api.workspace.subtitle,
                        style: t.bodyLarge?.copyWith(color: c.contentSecondary),
                      ),
                      const SizedBox(height: 28),
                      if (error != null) ...[
                        ErrorBanner(
                          error!,
                          onClose: () => setState(() => error = null),
                        ),
                        const SizedBox(height: 18),
                      ],
                      Form(
                        key: form,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            WsAdminTextFormField(
                              controller: email,
                              label: 'Email address',
                              enabled: !busy,
                              keyboardType: TextInputType.emailAddress,
                              prefixIcon: Icons.email_outlined,
                              autofillHints: const [AutofillHints.email],
                              validator: (v) => v == null || !v.contains('@')
                                  ? 'Enter a valid email address'
                                  : null,
                            ),
                            const SizedBox(height: WsSpace.s300),
                            WsAdminTextFormField(
                              controller: password,
                              label: 'Password',
                              enabled: !busy,
                              obscure: true,
                              prefixIcon: Icons.lock_outline,
                              onSubmitted: (_) => login(),
                              autofillHints: const [AutofillHints.password],
                              validator: (v) => v == null || v.isEmpty
                                  ? 'Enter your password'
                                  : null,
                            ),

                            const SizedBox(height: 24),
                            WsButton(
                              label: 'Sign in',
                              onPressed: busy ? null : login,
                              loading: busy,
                              fullWidth: true,
                              size: WsButtonSize.large,
                              trailingIcon: Icons.arrow_forward,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      if (widget.api.workspace != WorkspaceKind.finance)
                        WsAdminTextButton(
                          onPressed: busy ? null : registerFleet,
                          child: Text(
                            widget.api.workspace == WorkspaceKind.merchant
                                ? 'Apply as a merchant'
                                : 'Apply as a fleet owner',
                          ),
                        ),
                      const SizedBox(height: 8),
                      if (demoMode)
                        AdminPanel(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    Icons.science_outlined,
                                    size: 18,
                                    color: c.contentAccent,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Local development',
                                    style: t.titleSmall,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 7),
                              Text(
                                'Demo accounts are available only when the backend was started in demo mode. No real payments are processed.',
                                style: t.bodySmall,
                              ),
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  if (widget.api.workspace ==
                                      WorkspaceKind.operations)
                                    WsButton(
                                      label: 'Fill demo admin',
                                      kind: WsButtonKind.secondary,
                                      size: WsButtonSize.small,
                                      onPressed: busy
                                          ? null
                                          : () {
                                              email.text = 'admin@example.test';
                                              password.clear();
                                            },
                                    ),
                                  if (widget.api.workspace ==
                                          WorkspaceKind.operations ||
                                      widget.api.workspace ==
                                          WorkspaceKind.fleet)
                                    WsButton(
                                      label: 'Fill demo fleet',
                                      kind: WsButtonKind.secondary,
                                      size: WsButtonSize.small,
                                      onPressed: busy
                                          ? null
                                          : () {
                                              email.text = 'fleet@example.test';
                                              password.clear();
                                            },
                                    ),
                                  if (widget.api.workspace ==
                                      WorkspaceKind.finance)
                                    WsButton(
                                      label: 'Fill demo finance',
                                      kind: WsButtonKind.secondary,
                                      size: WsButtonSize.small,
                                      onPressed: busy
                                          ? null
                                          : () {
                                              email.text =
                                                  'finance@example.test';
                                              password.clear();
                                            },
                                    ),
                                  if (widget.api.workspace ==
                                      WorkspaceKind.merchant)
                                    WsButton(
                                      label: 'Fill demo merchant',
                                      kind: WsButtonKind.secondary,
                                      size: WsButtonSize.small,
                                      onPressed: busy
                                          ? null
                                          : () {
                                              email.text =
                                                  'merchant@example.test';
                                              password.clear();
                                            },
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 16),
                      Text('Server: ${widget.api.baseUrl}', style: t.bodySmall),
                    ],
                  ),
                ),
              ),
            );
            return Stack(
              children: [
                Row(
                  children: [
                    if (wide)
                      Expanded(
                        flex: 5,
                        child: Container(
                          color: c.backgroundSecondary,
                          padding: const EdgeInsets.all(40),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              RideMotionEntrance(child: brand(context)),
                              const Spacer(),
                              SizedBox(
                                height: 180,
                                child: TweenAnimationBuilder<double>(
                                  tween: Tween(begin: 0, end: 1),
                                  duration: context.wsDuration(WsDuration.slow),
                                  curve: WsEasing.standard,
                                  builder: (context, progress, _) =>
                                      CustomPaint(
                                        size: const Size(double.infinity, 180),
                                        painter: _NetworkPainter(
                                          c.contentAccent,
                                          c.borderOpaque,
                                          progress,
                                        ),
                                      ),
                                ),
                              ),
                              const SizedBox(height: 30),
                              Text(switch (widget.api.workspace) {
                                WorkspaceKind.operations =>
                                  'Move the city.\nManage the network.',
                                WorkspaceKind.fleet =>
                                  'Your fleet.\nYour command center.',
                                WorkspaceKind.finance =>
                                  'Account for every trip.\nReconcile every amount.',
                                WorkspaceKind.merchant =>
                                  'Run your kitchen.\nManage every order.',
                              }, style: t.displayMedium),
                              const SizedBox(height: 20),
                              Text(
                                switch (widget.api.workspace) {
                                  WorkspaceKind.operations =>
                                    'One place for dispatch, driver approval, fleet operations, financial oversight and rider safety.',
                                  WorkspaceKind.fleet =>
                                    'Manage driver enrollment, vehicle readiness, local trip operations and your scoped earnings and exports.',
                                  WorkspaceKind.finance =>
                                    'Read-only financial oversight with simulated payment accounting, reconciliation exceptions and estimated payouts.',
                                  WorkspaceKind.merchant =>
                                    'Manage your stores, catalog, incoming orders, fulfillment and order totals in one merchant workspace.',
                                },
                                style: t.bodyLarge?.copyWith(
                                  color: c.contentSecondary,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                'Mobility operations platform',
                                style: t.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ),
                    Expanded(
                      flex: 5,
                      child: RideMotionEntrance(index: 1, child: loginPanel),
                    ),
                  ],
                ),
                Positioned(
                  top: 14,
                  right: 14,
                  child: WsAdminIconButton(
                    tooltip: 'Switch theme',
                    onPressed: widget.onTheme,
                    icon: Icon(
                      Theme.of(context).brightness == Brightness.dark
                          ? Icons.light_mode_outlined
                          : Icons.dark_mode_outlined,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _NetworkPainter extends CustomPainter {
  _NetworkPainter(this.accent, this.lines, this.progress);
  final Color accent, lines;
  final double progress;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = lines
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;
    for (var i = 1; i < 7; i++) {
      final x = size.width * i / 7;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var i = 1; i < 5; i++) {
      final y = size.height * i / 5;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
    final path = Path()
      ..moveTo(size.width * .08, size.height * .72)
      ..lineTo(size.width * .28, size.height * .72)
      ..quadraticBezierTo(
        size.width * .31,
        size.height * .72,
        size.width * .31,
        size.height * .60,
      )
      ..lineTo(size.width * .31, size.height * .34)
      ..quadraticBezierTo(
        size.width * .31,
        size.height * .26,
        size.width * .36,
        size.height * .26,
      )
      ..lineTo(size.width * .66, size.height * .26)
      ..quadraticBezierTo(
        size.width * .72,
        size.height * .26,
        size.width * .72,
        size.height * .4,
      )
      ..lineTo(size.width * .72, size.height * .72)
      ..lineTo(size.width * .90, size.height * .72);
    canvas.drawPath(
      Path()..addPath(
        path.computeMetrics().first.extractPath(
          0,
          path.computeMetrics().first.length * progress,
        ),
        Offset.zero,
      ),
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round,
    );
    for (final point in [
      Offset(size.width * .08, size.height * .72),
      Offset(size.width * .31, size.height * .39),
      Offset(size.width * .72, size.height * .45),
      Offset(size.width * .90, size.height * .72),
    ]) {
      canvas.drawCircle(
        point,
        10,
        Paint()..color = accent.withValues(alpha: .18),
      );
      canvas.drawCircle(point, 5, Paint()..color = accent);
    }
  }

  @override
  bool shouldRepaint(covariant _NetworkPainter oldDelegate) =>
      oldDelegate.accent != accent ||
      oldDelegate.lines != lines ||
      oldDelegate.progress != progress;
}
