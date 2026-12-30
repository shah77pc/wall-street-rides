import 'package:flutter/material.dart';
import 'foundation/theme.dart';
import 'foundation/tokens.g.dart';
import 'foundation/interaction.dart';
import 'components/action/buttons.dart';
import 'components/input_controls/text_inputs.dart';
import 'components/data_display/data_display_widgets.dart';
import 'components/feedback/messages.dart';
import 'components/surfaces_nav/surfaces.dart';
import 'motion/motion_specs.dart';

/// A form-compatible adapter around the Wall Street input, preserving validation,
/// password reveal, keyboard support and text scaling.
class WsRideFormField extends FormField<String> {
  WsRideFormField({
    super.key,
    required TextEditingController controller,
    required String label,
    FormFieldValidator<String>? validator,
    TextInputType? keyboardType,
    bool obscure = false,
    bool multiline = false,
    super.enabled = true,
    ValueChanged<String>? onSubmitted,
  }) : super(
         initialValue: controller.text,
         validator: validator == null
             ? null
             : (_) => validator(controller.text),

         builder: (state) => WsTextField(
           controller: controller,
           label: label,
           keyboardType: keyboardType,
           obscure: obscure,
           multiline: multiline,
           enabled: enabled,
           errorText: state.errorText,
           onChanged: state.didChange,
           onSubmitted: onSubmitted,
         ),
       );
}

/// Outlined Wall Street surface for app-specific panels and edge-to-edge maps.
class WsRidePanel extends StatelessWidget {
  const WsRidePanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(WsSpace.s400),
  });
  final Widget child;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: context.ws.backgroundSecondary,
      borderRadius: BorderRadius.circular(WsRadius.r300),
      border: Border.all(color: context.ws.borderOpaque),
    ),
    child: child,
  );
}

/// Responsive operational header with shared Wall Street chrome.
class WsRideHeader extends StatelessWidget implements PreferredSizeWidget {
  const WsRideHeader({super.key, required this.title, this.actions = const []});
  final Widget title;
  final List<Widget> actions;
  @override
  Size get preferredSize => const Size.fromHeight(64);
  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: Container(
      height: preferredSize.height,
      padding: const EdgeInsets.symmetric(horizontal: WsSpace.s400),
      decoration: BoxDecoration(
        color: context.ws.backgroundPrimary,
        border: Border(bottom: BorderSide(color: context.ws.borderOpaque)),
      ),
      child: Row(
        children: [
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: title,
            ),
          ),
          const SizedBox(width: WsSpace.s200),
          ...actions,
        ],
      ),
    ),
  );
}

/// Complex operational modal. For simple decisions, use WsDialog. Render this
/// via showWsDialog to retain the Wall Street modal presentation and focus.
class WsRideDialog extends StatelessWidget {
  const WsRideDialog({
    super.key,
    required this.title,
    required this.content,
    this.actions = const [],
  });
  final Widget title;
  final Widget content;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(maxWidth: 540),
    decoration: BoxDecoration(
      color: context.ws.backgroundPrimary,
      borderRadius: BorderRadius.circular(WsRadius.r400),
      border: Border.all(color: context.ws.borderOpaque),
      boxShadow: context.wsShadows.s700,
    ),
    child: SingleChildScrollView(
      primary: false,
      padding: const EdgeInsets.all(WsSpace.s600),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          DefaultTextStyle.merge(
            style: WsType.headingMedium.copyWith(
              color: context.ws.contentPrimary,
            ),
            child: Semantics(header: true, child: title),
          ),
          const SizedBox(height: WsSpace.s400),
          content,
          if (actions.isNotEmpty) ...[
            const SizedBox(height: WsSpace.s600),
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

/// Adapt custom row content to the canonical WsListItem where possible, and
/// retain its tokens, spacing, focus and press behavior for rich subtitles.
class WsRideListTile extends StatelessWidget {
  const WsRideListTile({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.dense = false,
  });
  final Widget title;
  final Widget? subtitle, leading, trailing;
  final VoidCallback? onTap;
  final bool dense;
  @override
  Widget build(BuildContext context) {
    final titleText = title is Text ? (title as Text).data : null;
    final subText = subtitle is Text ? (subtitle as Text).data : null;
    if (titleText != null && (subtitle == null || subText != null)) {
      return WsListItem(
        title: titleText,
        subtitle: subText,
        leading: leading,
        trailing: trailing,
        onPressed: onTap,
        density: dense ? WsListDensity.dense : WsListDensity.comfortable,
      );
    }
    final c = context.ws;
    final radius = BorderRadius.circular(WsRadius.r200);
    Widget row(WsInteraction state) => Container(
      decoration: BoxDecoration(
        color: state.active ? c.backgroundTertiary : c.backgroundSecondary,
        borderRadius: radius,
      ),
      padding: EdgeInsets.symmetric(
        horizontal: WsSpace.s300,
        vertical: dense ? WsSpace.s200 : WsSpace.s300,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (leading != null) ...[
            leading!,
            const SizedBox(width: WsSpace.s300),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DefaultTextStyle.merge(
                  style: WsType.labelLarge.copyWith(color: c.contentPrimary),
                  child: title,
                ),
                if (subtitle != null)
                  DefaultTextStyle.merge(
                    style: WsType.paragraphSmall.copyWith(
                      color: c.contentSecondary,
                    ),
                    child: subtitle!,
                  ),
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: WsSpace.s300),
            trailing!,
          ],
        ],
      ),
    );
    return onTap == null
        ? row(const WsInteraction())
        : WsPressable(
            onPressed: onTap,
            borderRadius: radius,
            builder: (_, state) => row(state),
          );
  }
}

/// A transient app notification rendered with the Wall Street snackbar. The
/// ScaffoldMessenger merely supplies presentation lifetime and positioning.
void showWsRideSnackbar(
  BuildContext context,
  String message, {
  String? actionLabel,
  VoidCallback? onAction,
}) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      backgroundColor: Colors.transparent,
      elevation: 0,
      padding: EdgeInsets.zero,
      behavior: SnackBarBehavior.floating,
      content: WsSnackbar(
        message: message,
        actionLabel: actionLabel,
        onAction: onAction,
      ),
    ),
  );
}

/// Semantic operational action adapters; all visual treatment comes from WsButton.
class WsRideAction extends StatelessWidget {
  const WsRideAction({super.key, required this.child, required this.onPressed})
    : kind = WsButtonKind.tertiary,
      leading = null;
  const WsRideAction.primary({
    super.key,
    required this.child,
    required this.onPressed,
  }) : kind = WsButtonKind.primary,
       leading = null;
  const WsRideAction.icon({
    super.key,
    required Widget label,
    required Widget icon,
    required this.onPressed,
    this.kind = WsButtonKind.tertiary,
  }) : child = label,
       leading = icon;
  final Widget child;
  final Widget? leading;
  final VoidCallback? onPressed;
  final WsButtonKind kind;
  @override
  Widget build(BuildContext context) => WsButton(
    label: child is Text ? (child as Text).data ?? '' : 'Action',
    leadingIcon: leading is Icon ? (leading as Icon).icon : null,
    kind: kind,
    onPressed: onPressed,
    size: WsButtonSize.medium,
  );
}

class WsRideIconAction extends StatelessWidget {
  const WsRideIconAction({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });
  final String tooltip;
  final Widget icon;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) => WsIconButton(
    icon: icon is Icon
        ? (icon as Icon).icon ?? Icons.circle_outlined
        : Icons.circle_outlined,
    semanticLabel: tooltip,
    onPressed: onPressed,
    kind: WsIconButtonKind.secondary,
  );
}

class WsRideChoiceTag extends StatelessWidget {
  const WsRideChoiceTag({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
  });
  final Widget label;
  final bool selected;
  final ValueChanged<bool>? onSelected;
  @override
  Widget build(BuildContext context) => WsTag(
    label: label is Text ? (label as Text).data ?? '' : 'Filter',
    selected: selected,
    onSelected: onSelected,
  );
}

/// Motion-aware, draggable Wall Street job details sheet, shown over the
/// current map. The existing WS sheet owns drag snaps, accessible handle,
/// keyboard navigation and reduced-motion behavior.
Future<void> showWsRideJobSheet(
  BuildContext context, {
  required String title,
  required String description,
  required WidgetBuilder content,
}) async {
  final spec = WsMotion.sheet.resolve(context);
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close $title',
    barrierColor: context.ws.backgroundOverlay,
    transitionDuration: spec.duration,
    pageBuilder: (sheetContext, _, _) => SafeArea(
      bottom: false,
      child: Material(
        type: MaterialType.transparency,
        child: WsBottomSheet(
          initialSnap: 1,
          snaps: const WsSheetSnaps(peek: .32, half: .59, full: .92),
          header: WsSheetHeader(
            title: title,
            description: description,
            grabber: false,
            onClose: () => Navigator.pop(sheetContext),
          ),
          builder: (context, scroll) => ListView(
            controller: scroll,
            padding: const EdgeInsets.all(WsSpace.s400),
            children: [content(context)],
          ),
          dock: WsButtonDock(
            primary: WsButton(
              label: 'Close details',
              kind: WsButtonKind.secondary,
              fullWidth: true,
              onPressed: () => Navigator.pop(sheetContext),
            ),
          ),
        ),
      ),
    ),
    transitionBuilder: (context, animation, _, child) {
      final curved = CurvedAnimation(parent: animation, curve: spec.curve);
      return FadeTransition(
        opacity: curved,
        child: spec.isReduced
            ? child
            : SlideTransition(
                position: Tween(
                  begin: const Offset(0, .07),
                  end: Offset.zero,
                ).animate(curved),
                child: child,
              ),
      );
    },
  );
}

/// Edge-to-edge map workspace; only the floating overlays intercept gestures.
class WsRideCockpit extends StatelessWidget {
  const WsRideCockpit({
    super.key,
    required this.map,
    required this.header,
    required this.panel,
    required this.action,
    this.onExpand,
    this.offerIdentity,
  });
  final Widget map, header, panel, action;
  final VoidCallback? onExpand;
  final String? offerIdentity;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      map,
      Positioned(
        left: WsSpace.s300,
        right: WsSpace.s300,
        top: WsSpace.s300,
        child: _CockpitSurface(child: header),
      ),
      Positioned(
        left: WsSpace.s200,
        right: WsSpace.s200,
        bottom: WsSpace.s200,
        child: _CockpitOfferReveal(
          offerIdentity: offerIdentity,
          child: _CockpitSurface(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (onExpand != null)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onExpand,
                    onVerticalDragEnd: (d) {
                      if ((d.primaryVelocity ?? 0) < -40) onExpand!();
                    },
                    child: Center(
                      child: Container(
                        margin: const EdgeInsets.only(
                          top: WsSpace.s200,
                          bottom: WsSpace.s100,
                        ),
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: context.ws.contentTertiary,
                          borderRadius: BorderRadius.circular(WsRadius.r200),
                        ),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    WsSpace.s400,
                    WsSpace.s200,
                    WsSpace.s400,
                    WsSpace.s300,
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(context).height * .31,
                    ),
                    child: SingleChildScrollView(child: panel),
                  ),
                ),
                action,
              ],
            ),
          ),
        ),
      ),
    ],
  );
}

/// Once per dispatch offer ID, an amber line rises and reveals the sheet.
class _CockpitOfferReveal extends StatelessWidget {
  const _CockpitOfferReveal({required this.offerIdentity, required this.child});
  final String? offerIdentity;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final id = offerIdentity;
    if (id == null || context.wsReduceMotion) return child;
    final spec = WsMotion.sheetRise.resolve(context);
    return TweenAnimationBuilder<double>(
      key: ValueKey('offer-reveal:$id'),
      tween: Tween(begin: 0, end: 1),
      duration: spec.duration,
      curve: spec.curve,
      child: child,
      builder: (context, value, content) {
        final v = value.clamp(0.0, 1.0).toDouble();
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (v < .995)
              Container(
                key: const Key('rideOfferRisingLine'),
                height: 3,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: context.ws.contentAccent,
                  borderRadius: BorderRadius.circular(WsRadius.r200),
                ),
              ),
            ClipRect(
              child: Align(
                alignment: Alignment.bottomCenter,
                heightFactor: v,
                child: IgnorePointer(
                  ignoring: v < .995,
                  child: ExcludeSemantics(excluding: v < .995, child: content!),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _CockpitSurface extends StatelessWidget {
  const _CockpitSurface({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: context.ws.backgroundPrimary,
      borderRadius: BorderRadius.circular(WsRadius.r400),
      border: Border.all(color: context.ws.borderOpaque),
      boxShadow: context.wsShadows.s700,
    ),
    child: child,
  );
}

/// Floating profile and utility controls; the workspace switcher opens on demand.
class WsRideCockpitHeader extends StatelessWidget {
  const WsRideCockpitHeader({
    super.key,
    required this.name,
    required this.label,
    required this.status,
    required this.actions,
  });
  final String name, label;
  final Widget status;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: WsSpace.s200,
      vertical: WsSpace.s200,
    ),
    child: Row(
      children: [
        WsAvatar(name: name, size: WsAvatarSize.medium),
        const SizedBox(width: WsSpace.s200),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: WsType.labelMedium.copyWith(
                  color: context.ws.contentPrimary,
                ),
              ),
              const SizedBox(height: WsSpace.s100),
              status,
            ],
          ),
        ),
        ...actions,
      ],
    ),
  );
}
