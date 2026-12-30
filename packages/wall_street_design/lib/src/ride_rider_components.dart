// Ride-platform adapters for UX controls not directly represented by a
// Wall Street design-system widget. These use Bazaar components and tokens;
// Material types are implementation primitives, not a separate visual system.
import 'package:flutter/material.dart';
import 'package:wall_street_design/wall_street_design.dart';

String _text(Widget? value) =>
    value is Text ? value.data ?? value.textSpan?.toPlainText() ?? '' : '';
IconData? _icon(Widget? value) => value is Icon ? value.icon : null;

class WsRiderSectionHeader extends StatelessWidget {
  final String eyebrow, title;
  final String? subtitle;
  final Widget? trailing;
  const WsRiderSectionHeader({super.key, required this.eyebrow,
    required this.title, this.subtitle, this.trailing});
  @override
  Widget build(BuildContext context) {
    final ws = context.ws;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Expanded(child: Text(eyebrow.toUpperCase(), style: WsType.labelSmall.copyWith(
            color: ws.contentAccent, letterSpacing: 1.1, fontWeight: FontWeight.w700,
          ))),
          ?trailing,
        ]),
        const SizedBox(height: WsSpace.s200),
        Text(title, style: WsType.headingMedium.copyWith(
          color: ws.contentPrimary, fontWeight: FontWeight.w800,
        )),
        if (subtitle != null) ...[
          const SizedBox(height: WsSpace.s100),
          Text(subtitle!, style: WsType.paragraphSmall.copyWith(color: ws.contentSecondary)),
        ],
      ],
    );
  }
}

class WsRiderBrandMark extends StatelessWidget {
  const WsRiderBrandMark({super.key});
  @override
  Widget build(BuildContext context) {
    final ws = context.ws;
    return Column(children: [
      Container(
        width: WsSpace.s1600,
        height: WsSpace.s1600,
        decoration: BoxDecoration(
          color: ws.backgroundTertiary,
          borderRadius: BorderRadius.circular(WsRadius.r400),
          border: Border.all(color: ws.accent),
        ),
        child: Icon(Icons.route_rounded, size: 34, color: ws.contentAccent),
      ),
      const SizedBox(height: WsSpace.s400),
      Text('WALL STREET', style: WsType.headingMedium.copyWith(
        color: ws.contentPrimary, fontWeight: FontWeight.w900, letterSpacing: 1.5,
      ), textAlign: TextAlign.center),
      const SizedBox(height: WsSpace.s100),
      Text('RIDES', style: WsType.labelMedium.copyWith(
        color: ws.contentAccent, letterSpacing: 6, fontWeight: FontWeight.w800,
      ), textAlign: TextAlign.center),
    ]);
  }
}

class WsRiderCard extends StatelessWidget {
  final Widget? child;
  final WsCardVariant variant;
  const WsRiderCard({super.key, this.child, this.variant=WsCardVariant.filled});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: WsSpace.s100),
    child: WsCard(variant: variant, child: child),
  );
}

class WsRiderListTile extends StatelessWidget {
  final Widget title;
  final Widget? subtitle, leading, trailing;
  final VoidCallback? onTap;
  final bool enabled;
  final EdgeInsetsGeometry? contentPadding;
  const WsRiderListTile({super.key, required this.title, this.subtitle,
    this.leading, this.trailing, this.onTap, this.enabled=true, this.contentPadding});
  @override
  Widget build(BuildContext context) => WsListItem(
    title: _text(title),
    subtitle: subtitle == null ? null : _text(subtitle),
    leading: leading,
    trailing: trailing,
    onPressed: enabled ? onTap : null,
    enabled: enabled,
  );
}

class WsRiderAction extends StatelessWidget {
  final VoidCallback? onPressed;
  final Widget child;
  final Widget? icon;
  final WsButtonKind kind;
  const WsRiderAction({super.key, required this.onPressed, required this.child,
    this.icon, required this.kind});
  String get labelText => _text(child);
  @override
  Widget build(BuildContext context) => WsButton(
    label: labelText,
    onPressed: onPressed,
    kind: kind,
    leadingIcon: _icon(icon),
  );
}

class WsRiderTextButton extends WsRiderAction {
  const WsRiderTextButton({super.key, required super.onPressed, required super.child})
    : super(kind: WsButtonKind.tertiary);
  const WsRiderTextButton.icon({super.key, required super.onPressed,
    required Widget icon, required Widget label})
    : super(child: label, icon: icon, kind: WsButtonKind.tertiary);
}
class WsRiderOutlinedButton extends WsRiderAction {
  const WsRiderOutlinedButton({super.key, required super.onPressed, required super.child})
    : super(kind: WsButtonKind.secondary);
  const WsRiderOutlinedButton.icon({super.key, required super.onPressed,
    required Widget icon, required Widget label})
    : super(child: label, icon: icon, kind: WsButtonKind.secondary);
}
class WsRiderFilledButton extends WsRiderAction {
  const WsRiderFilledButton({super.key, required super.onPressed, required super.child})
    : super(kind: WsButtonKind.primary);
  const WsRiderFilledButton.icon({super.key, required super.onPressed,
    required Widget icon, required Widget label})
    : super(child: label, icon: icon, kind: WsButtonKind.primary);
}

class WsRiderIconButton extends StatelessWidget {
  final Widget icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final bool filled;
  const WsRiderIconButton({super.key, required this.icon, required this.onPressed,
    this.tooltip}) : filled=false;
  const WsRiderIconButton.filled({super.key, required this.icon, required this.onPressed,
    this.tooltip}) : filled=true;
  @override
  Widget build(BuildContext context) {
    final label = tooltip ?? 'Action';
    final data = _icon(icon);
    if (data != null) {
      return WsIconButton(
        icon: data,
        semanticLabel: label,
        onPressed: onPressed,
        kind: filled ? WsIconButtonKind.primary : WsIconButtonKind.tertiary,
      );
    }
    // A badge-overlay action needs an arbitrary icon child; match the
    // design-system icon button dimensions, radii and semantic palette.
    final ws = context.ws;
    return Tooltip(message: label, child: Semantics(
      button: true,
      label: label,
      enabled: onPressed != null,
      child: Material(
        color: ws.backgroundSecondary,
        borderRadius: BorderRadius.circular(WsRadius.r300),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(WsRadius.r300),
          child: SizedBox(
            height: 48, width: 48,
            child: Center(child: IconTheme(
              data: IconThemeData(color: onPressed == null ? ws.contentTertiary : ws.contentPrimary),
              child: icon,
            )),
          ),
        ),
      ),
    ));
  }
}

class WsRiderTextField extends StatelessWidget {
  final TextEditingController controller;
  final InputDecoration decoration;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final ValueChanged<String>? onChanged, onSubmitted;
  final int? maxLines, maxLength;
  final bool obscureText, autofocus, enabled;
  const WsRiderTextField({super.key, required this.controller,
    this.decoration=const InputDecoration(), this.keyboardType,
    this.textInputAction, this.autofillHints, this.onChanged, this.onSubmitted,
    this.maxLines=1, this.maxLength, this.obscureText=false,
    this.autofocus=false, this.enabled=true});
  @override
  Widget build(BuildContext context) {
    final suffixAction = decoration.suffixIcon;
    final field = WsTextField(
      controller: controller,
      label: decoration.labelText,
      placeholder: decoration.hintText,
      hint: decoration.helperText,
      errorText: decoration.errorText,
      prefixIcon: _icon(decoration.prefixIcon),
      suffixIcon: _icon(suffixAction),
      obscure: obscureText,
      multiline: (maxLines ?? 2) > 1,
      enabled: enabled,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      autofillHints: autofillHints,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      maxLength: maxLength,
    );
    if (suffixAction == null || suffixAction is Icon) return field;
    // WsTextField suffix is an IconData. Keep an interactive password
    // visibility control as an adjacent design-system action.
    return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
      Expanded(child: field),
      const SizedBox(width: WsSpace.s100),
      suffixAction,
    ]);
  }
}

class WsRiderFormField extends FormField<String> {
  WsRiderFormField({super.key, required TextEditingController controller,
    InputDecoration decoration=const InputDecoration(),
    TextInputType? keyboardType, TextInputAction? textInputAction,
    Iterable<String>? autofillHints,
    ValueChanged<String>? onChanged, ValueChanged<String>? onFieldSubmitted,
    FormFieldValidator<String>? validator, int? maxLines=1, int? maxLength,
    bool obscureText=false, bool enabled=true})
    : super(
      initialValue: controller.text,
      validator: validator == null ? null : (_) => validator(controller.text),
      builder: (state) => WsRiderTextField(
        controller: controller,
        decoration: decoration.copyWith(errorText: state.errorText),
        keyboardType: keyboardType, textInputAction: textInputAction,
        autofillHints: autofillHints, maxLines: maxLines, maxLength: maxLength,
        obscureText: obscureText, enabled: enabled,
        onChanged: (value) { state.didChange(value); onChanged?.call(value); },
        onSubmitted: onFieldSubmitted,
      ),
    );
}

class WsRiderDialog extends StatelessWidget {
  final Widget? title, content;
  final List<Widget> actions;
  const WsRiderDialog({super.key, this.title, this.content, this.actions=const []});
  @override
  Widget build(BuildContext context) {
    final buttons=actions.whereType<WsRiderAction>().toList();
    final primary=buttons.isEmpty?null:buttons.last;
    final secondary=buttons.length<2?null:buttons.first;
    return WsDialog(
      title: _text(title),
      content: content,
      primaryLabel: primary?.labelText ?? 'Close',
      onPrimary: primary?.onPressed ?? () => Navigator.pop(context),
      secondaryLabel: secondary?.labelText,
      onSecondary: secondary?.onPressed,
    );
  }
}

Future<T?> showWsRiderBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled=false,
  bool useSafeArea=false,
  bool? showDragHandle,
}) => showModalBottomSheet<T>(
  context: context, builder: builder, isScrollControlled: isScrollControlled,
  useSafeArea: useSafeArea, showDragHandle: showDragHandle??true,
  backgroundColor: context.ws.backgroundSecondary,
  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(
    top: Radius.circular(WsRadius.r400),
  )),
);

class WsRiderDivider extends StatelessWidget {
  final double? height, indent, endIndent;
  const WsRiderDivider({super.key,this.height,this.indent,this.endIndent});
  @override
  Widget build(BuildContext context)=>Divider(
    height: height ?? WsSpace.s400, indent:indent, endIndent:endIndent,
    color: context.ws.borderOpaque, thickness: 1,
  );
}

class WsRiderChip extends StatelessWidget {
  final Widget label;
  const WsRiderChip({super.key,required this.label});
  @override
  Widget build(BuildContext context)=>WsBadge(
    label: _text(label), tone: _text(label)=='TEST'?WsTone.warning:WsTone.neutral,
  );
}

class WsRiderFilterChip extends StatelessWidget {
  final Widget label;
  final bool selected;
  final ValueChanged<bool>? onSelected;
  const WsRiderFilterChip({super.key,required this.label,required this.selected,
    required this.onSelected});
  @override
  Widget build(BuildContext context) {
    final ws = context.ws;
    return Semantics(
      selected: selected, button: true, enabled: onSelected!=null,
      child: Material(
        color: selected?ws.backgroundTertiary:ws.backgroundSecondary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(WsRadius.pill),
          side: BorderSide(color:selected?ws.accent:ws.borderOpaque),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(WsRadius.pill),
          onTap:onSelected==null?null:()=>onSelected!(!selected),
          child:Padding(
            padding:const EdgeInsets.symmetric(horizontal:WsSpace.s400,vertical:WsSpace.s300),
            child:Row(mainAxisSize:MainAxisSize.min,children:[
              if(selected)...[Icon(Icons.check,color:ws.contentAccent,size:16),const SizedBox(width:WsSpace.s100)],
              Flexible(child:Text(_text(label),style:WsType.labelMedium.copyWith(
                color:selected?ws.contentAccent:ws.contentPrimary,
              ))),
            ]),
          ),
        ),
      ),
    );
  }
}

class WsRiderBadge extends StatelessWidget {
  final Widget label, child;
  final bool isLabelVisible;
  const WsRiderBadge({super.key,required this.label,required this.child,
    this.isLabelVisible=true});
  @override
  Widget build(BuildContext context)=>Stack(clipBehavior:Clip.none,children:[
    child,
    if(isLabelVisible)Positioned(
      top:-8,right:-10,
      child:IgnorePointer(child:ExcludeSemantics(child:WsBadge(
        label:_text(label),tone:WsTone.accent,
      ))),
    ),
  ]);
}

class WsRiderAvatar extends StatelessWidget {
  final double radius;
  final Color? backgroundColor, foregroundColor;
  final Widget? child;
  const WsRiderAvatar({super.key,this.radius=20,this.backgroundColor,
    this.foregroundColor,this.child});
  @override
  Widget build(BuildContext context) {
    final ws=context.ws;
    return CircleAvatar(
      radius:radius,backgroundColor:backgroundColor??ws.backgroundTertiary,
      foregroundColor:foregroundColor??ws.contentAccent,child:child,
    );
  }
}

class WsRiderLinearProgress extends StatelessWidget {
  final String? semanticsLabel;
  const WsRiderLinearProgress({super.key,this.semanticsLabel});
  @override
  Widget build(BuildContext context)=>Semantics(
    label:semanticsLabel??'Loading',child:WsProgressBar(value:null,label:semanticsLabel),
  );
}
class WsRiderCircularProgress extends StatelessWidget {
  final String? semanticsLabel;
  const WsRiderCircularProgress({super.key,this.semanticsLabel});
  @override
  Widget build(BuildContext context)=>WsProgressCircle(
    value:null,size:48,semanticLabel:semanticsLabel??'Loading',
  );
}

class WsRiderAppBar extends StatelessWidget implements PreferredSizeWidget {
  final Widget? title;
  final List<Widget>? actions;
  const WsRiderAppBar({super.key,this.title,this.actions});
  @override
  Size get preferredSize=>const Size.fromHeight(WsSpace.s1600);
  @override
  Widget build(BuildContext context) {
    final ws=context.ws;
    return AppBar(
      toolbarHeight:WsSpace.s1600,title:title,actions:actions,
      titleTextStyle:WsType.headingSmall.copyWith(color:ws.contentPrimary,fontWeight:FontWeight.w700),
      backgroundColor:ws.backgroundPrimary,foregroundColor:ws.contentPrimary,
      centerTitle:false,elevation:0,scrolledUnderElevation:0,
      surfaceTintColor:Colors.transparent,
    );
  }
}

class WsRiderFloatingAction extends StatelessWidget {
  final VoidCallback? onPressed;
  final Widget icon,label;
  const WsRiderFloatingAction.extended({super.key,required this.onPressed,
    required this.icon,required this.label});
  @override
  Widget build(BuildContext context)=>WsButton(
    label:_text(label),onPressed:onPressed,kind:WsButtonKind.primary,leadingIcon:_icon(icon),
  );
}

class WsRiderExpansionTile extends StatelessWidget {
  final Widget title;
  final Widget? subtitle;
  final List<Widget> children;
  const WsRiderExpansionTile({super.key,required this.title,this.subtitle,
    this.children=const []});
  @override
  Widget build(BuildContext context){
    final ws=context.ws;
    return ExpansionTile(
      title:DefaultTextStyle(style:WsType.labelMedium.copyWith(color:ws.contentPrimary),child:title),
      subtitle:subtitle==null?null:DefaultTextStyle(style:WsType.paragraphSmall.copyWith(color:ws.contentSecondary),child:subtitle!),

      backgroundColor:ws.backgroundSecondary,collapsedBackgroundColor:ws.backgroundSecondary,
      iconColor:ws.contentAccent,collapsedIconColor:ws.contentSecondary,
      shape:const RoundedRectangleBorder(borderRadius:BorderRadius.all(Radius.circular(WsRadius.r300))),
      collapsedShape:const RoundedRectangleBorder(borderRadius:BorderRadius.all(Radius.circular(WsRadius.r300))),
      children:children,
    );
  }
}

class WsRiderFareTile extends StatelessWidget {
  final String label,description,price;
  final IconData icon;
  final bool selected;
  final VoidCallback? onPressed;
  const WsRiderFareTile({super.key,required this.label,required this.description,
    required this.price,required this.icon,required this.selected,this.onPressed});
  @override
  Widget build(BuildContext context){
    final ws=context.ws;
    final motion=WsMotion.expand.resolve(context);
    return Padding(
      padding:const EdgeInsets.symmetric(vertical:WsSpace.s100),
      child:Semantics(
        selected:selected,button:true,enabled:onPressed!=null,label:'$label, $description, $price',
        child:AnimatedContainer(
          duration:motion.duration,curve:motion.curve,
          decoration:BoxDecoration(
            color:selected?ws.backgroundTertiary:ws.backgroundSecondary,
            borderRadius:BorderRadius.circular(WsRadius.r300),
            border:Border.all(color:selected?ws.accent:ws.borderOpaque,width:selected?2:1),
          ),
          child:Material(
            type:MaterialType.transparency,
            child:InkWell(
              onTap:onPressed,
              borderRadius:BorderRadius.circular(WsRadius.r300),
              child:Padding(
                padding:const EdgeInsets.all(WsSpace.s300),
                child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
                  AnimatedContainer(
                    duration:motion.duration,curve:motion.curve,
                    padding:const EdgeInsets.all(WsSpace.s200),
                    decoration:BoxDecoration(
                      color:selected?ws.backgroundSecondary:ws.backgroundTertiary,
                      borderRadius:BorderRadius.circular(WsRadius.r300),
                    ),
                    child:Icon(icon,size:28,color:selected?ws.contentAccent:ws.contentPrimary),
                  ),
                  const SizedBox(width:WsSpace.s300),
                  Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                    Wrap(spacing:WsSpace.s200,runSpacing:WsSpace.s100,crossAxisAlignment:WrapCrossAlignment.center,children:[
                      Text(label,style:WsType.headingSmall.copyWith(color:ws.contentPrimary,fontWeight:FontWeight.w800)),
                      WsSwitcher(
                        switchKey:selected,kind:WsSwitchKind.fadeThrough,
                        child:selected?const WsBadge(label:'SELECTED',tone:WsTone.accent):const SizedBox.shrink(),
                      ),
                    ]),
                    const SizedBox(height:WsSpace.s100),
                    Text(description,style:WsType.paragraphSmall.copyWith(color:ws.contentSecondary)),
                    const SizedBox(height:WsSpace.s200),
                    WsNumberTicker(price,style:WsType.labelMedium.copyWith(color:selected?ws.contentAccent:ws.contentPrimary,fontWeight:FontWeight.w800),liveRegion:selected),
                  ])),
                  const SizedBox(width:WsSpace.s100),
                  WsSwitcher(
                    switchKey:selected,kind:WsSwitchKind.fadeThrough,
                    child:Icon(selected?Icons.check_circle_rounded:Icons.radio_button_unchecked,
                      color:selected?ws.contentAccent:ws.contentTertiary),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class WsRiderMapHero extends StatelessWidget {
  final Widget child;
  final String statusLabel;
  const WsRiderMapHero({super.key,required this.child,required this.statusLabel});
  @override
  Widget build(BuildContext context){
    final ws=context.ws;
    return Container(
      padding:const EdgeInsets.all(WsSpace.s100),
      decoration:BoxDecoration(
        color:ws.backgroundTertiary,border:Border.all(color:ws.borderOpaque),
        borderRadius:BorderRadius.circular(WsRadius.r400),
      ),
      child:ClipRRect(
        borderRadius:BorderRadius.circular(WsRadius.r400),
        child:Stack(children:[
          child,
          Positioned(
            left:WsSpace.s300,top:WsSpace.s300,
            child:IgnorePointer(child:WsBadge(label:statusLabel,tone:WsTone.neutral)),
          ),
        ]),
      ),
    );
  }
}

void showWsRiderToast(BuildContext context,String message){
  final ws=context.ws;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content:Text(message,style:WsType.paragraphMedium.copyWith(color:ws.contentPrimary)),
    backgroundColor:ws.backgroundTertiary,
    behavior:SnackBarBehavior.floating,
    shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(WsRadius.r300),
      side:BorderSide(color:ws.borderOpaque)),
  ));
}

class WsRiderRefresh extends StatelessWidget {
  final RefreshCallback onRefresh;
  final Widget child;
  const WsRiderRefresh({super.key,required this.onRefresh,required this.child});
  @override
  Widget build(BuildContext context)=>RefreshIndicator(
    onRefresh:onRefresh,
    color:context.ws.accent,backgroundColor:context.ws.backgroundSecondary,
    child:child,
  );
}


