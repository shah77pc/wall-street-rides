/// Reusable operations-console composites built exclusively from Wall Street
/// theme tokens and component primitives. No app-specific data dependencies.
library;

import 'package:flutter/material.dart';
import 'foundation/theme.dart';
import 'foundation/interaction.dart';
import 'foundation/tokens.g.dart';
import 'components/action/buttons.dart';
import 'components/input_controls/text_inputs.dart';
import 'components/data_display/data_display_widgets.dart';
import 'motion/primitives.dart';
import 'motion/number_ticker.dart';
import 'motion/motion_specs.dart';
import 'motion/transitions.dart';
import 'components/feedback/progress.dart';

class WsAdminPanel extends StatelessWidget {
  const WsAdminPanel({
    super.key,
    this.title,
    this.subtitle,
    this.trailing,
    required this.child,
    this.padding = const EdgeInsets.all(WsSpace.s400),
    this.onPressed,
    this.semanticLabel,
  });
  final String? title, subtitle, semanticLabel;
  final Widget? trailing;
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final radius = BorderRadius.circular(WsRadius.r300);
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null)
          Semantics(
            header: true,
            child: Text(
              title!,
              style: WsType.headingSmall.copyWith(color: c.contentPrimary),
            ),
          ),
        if (subtitle != null) ...[
          const SizedBox(height: WsSpace.s100),
          Text(
            subtitle!,
            style: WsType.paragraphSmall.copyWith(color: c.contentSecondary),
          ),
        ],
      ],
    );
    final contents = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (title != null)
          LayoutBuilder(
            builder: (context, box) {
              if (trailing == null) return heading;
              if (box.maxWidth < 365)
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    heading,
                    const SizedBox(height: WsSpace.s200),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: trailing!,
                    ),
                  ],
                );
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: heading),
                  const SizedBox(width: WsSpace.s300),
                  trailing!,
                ],
              );
            },
          ),
        if (title != null) const SizedBox(height: WsSpace.s400),
        child,
      ],
    );

    Widget panel(WsInteraction interaction) {
      final spec = WsMotion.fade.resolve(context);
      return AnimatedScale(
        duration: spec.duration,
        curve: spec.curve,
        scale: context.wsReduceMotion ? 1 : (interaction.pressed ? 0.985 : 1),
        child: AnimatedContainer(
          duration: spec.duration,
          curve: spec.curve,
          padding: padding,
          decoration: BoxDecoration(
            color: interaction.active
                ? c.backgroundTertiary
                : c.backgroundSecondary,
            border: Border.all(
              color: interaction.active ? c.contentAccent : c.borderOpaque,
            ),
            borderRadius: radius,
            boxShadow: interaction.active ? context.wsShadows.s500 : null,
          ),
          child: contents,
        ),
      );
    }

    if (onPressed == null) return panel(const WsInteraction());
    return WsPressable(
      onPressed: onPressed,
      semanticLabel: semanticLabel ?? title,
      borderRadius: radius,
      builder: (context, s) => panel(s),
    );
  }
}

/// A formatted actual value: roll from zero on first mount for numeric amounts,
/// then roll only when the server value changes. Non-numeric values cross-fade.
/// The semantics always announce the actual value, never transient digits.
class WsAdminAnimatedValue extends StatefulWidget {
  const WsAdminAnimatedValue(
    this.value, {
    super.key,
    this.style,
    this.animateOnMount = true,
  });
  final String value;
  final TextStyle? style;
  final bool animateOnMount;
  @override
  State<WsAdminAnimatedValue> createState() => _WsAdminAnimatedValueState();
}

class _WsAdminAnimatedValueState extends State<WsAdminAnimatedValue> {
  late String _display;
  bool _initialized = false;
  String _zeroLike(String text) {
    if (RegExp(r'^[-+]?\d[\d,.]*$').hasMatch(text))
      return text.contains('.') ? '0.00' : '0';
    final match = RegExp(r'^([A-Z]{3} )[-+]?\d[\d,.]*$').firstMatch(text);
    return match != null ? '${match.group(1)}0.00' : text;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    _display = widget.animateOnMount && !context.wsReduceMotion
        ? _zeroLike(widget.value)
        : widget.value;
    if (_display != widget.value)
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _display = widget.value);
      });
  }

  @override
  void didUpdateWidget(covariant WsAdminAnimatedValue oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) _display = widget.value;
  }

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: AlignmentDirectional.centerStart,
    child: WsNumberTicker(
      context.wsReduceMotion ? widget.value : _display,
      style: widget.style,
      semanticsLabel: widget.value,
      mode: RegExp(r'\d').hasMatch(widget.value)
          ? WsTickerMode.roll
          : WsTickerMode.fade,
    ),
  );
}

/// Skeleton hints at the layout without inventing counts or records.
class WsAdminLoadingSkeleton extends StatelessWidget {
  const WsAdminLoadingSkeleton({
    super.key,
    this.label = 'Loading operations records',
  });
  final String label;
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    label: label,
    child: WsAdminPanel(
      title: label,
      subtitle: 'Connecting to the operations service',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const WsProgressBar(tone: WsTone.accent),
          const SizedBox(height: WsSpace.s400),
          LayoutBuilder(
            builder: (context, box) {
              final count = box.maxWidth >= 620 ? 3 : 2;
              return Row(
                children: [
                  for (var i = 0; i < count; i++) ...[
                    if (i > 0) const SizedBox(width: WsSpace.s300),
                    Expanded(
                      child: WsAdminPanel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const WsSkeleton(height: 12, width: 64),
                            const SizedBox(height: WsSpace.s400),
                            const WsSkeleton(height: 28, width: 92),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: WsSpace.s400),
          for (var i = 0; i < 3; i++)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: WsSpace.s300),
              child: WsSkeleton(height: 18, width: double.infinity),
            ),
        ],
      ),
    ),
  );
}

/// FormField adapter for the existing Wall Street text input. Validation follows
/// Flutter's Form lifecycle, while rendering and focus/error states remain WsTextField.
class WsAdminTextFormField extends FormField<String> {
  WsAdminTextFormField({
    super.key,
    required TextEditingController controller,
    required String label,
    String? placeholder,
    String? hint,
    IconData? prefixIcon,
    bool obscure = false,
    bool multiline = false,
    bool enabled = true,
    TextInputType? keyboardType,
    Iterable<String>? autofillHints,
    ValueChanged<String>? onSubmitted,
    FormFieldValidator<String>? validator,
  }) : super(
         initialValue: controller.text,
         validator: validator == null
             ? null
             : (_) => validator(controller.text),
         builder: (field) => WsTextField(
           controller: controller,
           label: label,
           placeholder: placeholder,
           hint: hint,
           prefixIcon: prefixIcon,
           obscure: obscure,
           multiline: multiline,
           enabled: enabled,
           keyboardType: keyboardType,
           autofillHints: autofillHints,
           errorText: field.errorText,
           onChanged: field.didChange,
           onSubmitted: onSubmitted,
         ),
       );
}

/// Dense administration actions use the canonical Wall Street button appearance.
class WsAdminIconButton extends StatelessWidget {
  const WsAdminIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.badge,
  });
  final Icon icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final int? badge;

  @override
  Widget build(BuildContext context) => WsIconButton(
    icon: icon.icon ?? Icons.help_outline,
    semanticLabel: tooltip,
    kind: WsIconButtonKind.tertiary,
    size: WsButtonSize.small,
    badge: badge == null
        ? null
        : WsSwitcher(
            switchKey: badge!,
            kind: WsSwitchKind.fade,
            child: WsBadge(count: badge),
          ),
    onPressed: onPressed,
  );
}

class WsAdminTextButton extends StatelessWidget {
  const WsAdminTextButton({
    super.key,
    required this.child,
    required this.onPressed,
  });
  final Text child;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) => WsButton(
    label: child.data ?? '',
    kind: WsButtonKind.tertiary,
    size: WsButtonSize.small,
    onPressed: onPressed,
  );
}

/// Wider equivalent of WsDialog for dense forms and multi-column record details.
/// Dialog supplies route/focus semantics; all visible surface, spacing, typography
/// and actions use Wall Street tokens/components.
class WsAdminDialog extends StatelessWidget {
  const WsAdminDialog({
    super.key,
    required this.title,
    required this.content,
    this.actions = const [],
    this.shape,
  });
  final Widget title, content;
  final List<Widget> actions;
  final ShapeBorder? shape;
  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: title is Text ? (title as Text).data : 'Operations dialog',
      child: Container(
        constraints: const BoxConstraints(maxWidth: 640),
        padding: const EdgeInsets.all(WsSpace.s500),
        decoration: BoxDecoration(
          color: c.backgroundSecondary,
          border: Border.all(color: c.borderOpaque),
          borderRadius: BorderRadius.circular(WsRadius.r400),
          boxShadow: context.wsShadows.s700,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: DefaultTextStyle(
                style: WsType.headingMedium.copyWith(color: c.contentPrimary),
                child: title,
              ),
            ),
            const SizedBox(height: WsSpace.s400),
            Flexible(child: SingleChildScrollView(child: content)),
            if (actions.isNotEmpty) ...[
              const SizedBox(height: WsSpace.s500),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: WsSpace.s200,
                runSpacing: WsSpace.s200,
                children: actions,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Responsive executive status panel. Values are supplied by the application;
/// the decorative route trace is explicitly not a geographic map.
class WsAdminPulse extends StatelessWidget {
  const WsAdminPulse({
    super.key,
    required this.heading,
    required this.caption,
    required this.value,
    required this.valueLabel,
    required this.metrics,
    required this.statusLabel,
  });
  final String heading, caption, value, valueLabel, statusLabel;
  final List<(String, String)> metrics;
  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    return Container(
      decoration: BoxDecoration(
        color: c.backgroundSecondary,
        borderRadius: BorderRadius.circular(WsRadius.r400),
        border: Border.all(color: c.borderOpaque),
        boxShadow: context.wsShadows.s400,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(WsRadius.r400),
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: context.wsDuration(WsDuration.slow),
                  curve: WsEasing.standard,
                  builder: (context, progress, _) => CustomPaint(
                    painter: _PulseRoutePainter(
                      c.borderOpaque,
                      c.accentSubtle,
                      progress,
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(WsSpace.s500),
              child: LayoutBuilder(
                builder: (context, box) {
                  final wide = box.maxWidth > 680;
                  final primary = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      WsBadge(label: statusLabel, tone: WsTone.accent),
                      const SizedBox(height: WsSpace.s400),
                      Text(
                        heading,
                        style: WsType.headingMedium.copyWith(
                          color: c.contentPrimary,
                        ),
                      ),
                      const SizedBox(height: WsSpace.s100),
                      Text(
                        caption,
                        style: WsType.paragraphSmall.copyWith(
                          color: c.contentSecondary,
                        ),
                      ),
                      const SizedBox(height: WsSpace.s400),
                      WsAdminAnimatedValue(
                        value,
                        style: WsType.displayLarge.copyWith(
                          color: c.contentPrimary,
                        ),
                      ),
                      Text(
                        valueLabel,
                        style: WsType.labelLarge.copyWith(
                          color: c.contentAccent,
                        ),
                      ),
                    ],
                  );
                  final secondary = Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (metricLabel, metricValue) in metrics)
                        Padding(
                          padding: const EdgeInsets.only(bottom: WsSpace.s200),
                          child: Container(
                            padding: const EdgeInsets.all(WsSpace.s300),
                            decoration: BoxDecoration(
                              color: c.backgroundTertiary,
                              borderRadius: BorderRadius.circular(
                                WsRadius.r300,
                              ),
                              border: Border.all(color: c.borderOpaque),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    metricLabel,
                                    style: WsType.labelMedium.copyWith(
                                      color: c.contentSecondary,
                                    ),
                                  ),
                                ),
                                Flexible(
                                  child: WsAdminAnimatedValue(
                                    metricValue,
                                    style: WsType.headingSmall.copyWith(
                                      color: c.contentPrimary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  );
                  return wide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(flex: 3, child: primary),
                            const SizedBox(width: WsSpace.s500),
                            Expanded(flex: 2, child: secondary),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            primary,
                            const SizedBox(height: WsSpace.s500),
                            secondary,
                          ],
                        );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PulseRoutePainter extends CustomPainter {
  _PulseRoutePainter(this.grid, this.route, this.progress);
  final Color grid, route;
  final double progress;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = grid.withValues(alpha: .28)
      ..strokeWidth = 1;
    for (double x = size.width * .52; x < size.width; x += 32) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), p);
    }
    for (double y = 0; y < size.height; y += 32) {
      canvas.drawLine(Offset(size.width * .52, y), Offset(size.width, y), p);
    }
    final path = Path()
      ..moveTo(size.width * .53, size.height * .78)
      ..lineTo(size.width * .61, size.height * .78)
      ..quadraticBezierTo(
        size.width * .65,
        size.height * .78,
        size.width * .65,
        size.height * .60,
      )
      ..lineTo(size.width * .65, size.height * .22)
      ..lineTo(size.width * .86, size.height * .22)
      ..lineTo(size.width * .86, size.height * .58)
      ..lineTo(size.width, size.height * .58);
    canvas.drawPath(
      Path()..addPath(
        path.computeMetrics().first.extractPath(
          0,
          path.computeMetrics().first.length * progress,
        ),
        Offset.zero,
      ),
      Paint()
        ..color = route
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _PulseRoutePainter oldDelegate) =>
      grid != oldDelegate.grid ||
      route != oldDelegate.route ||
      progress != oldDelegate.progress;
}
