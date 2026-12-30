// Floating map chrome for the copied Wall Street design system. Surfaces
// use only WS semantic tokens; blur is bounded to small glass controls.
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:wall_street_design/wall_street_design.dart';

class WsRideMapGlass extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double opacity;
  const WsRideMapGlass({super.key,required this.child,
    this.padding=const EdgeInsets.all(WsSpace.s200),this.opacity=.93});
  @override
  Widget build(BuildContext context){
    final ws=context.ws;
    final radius=BorderRadius.circular(WsRadius.r400);
    return DecoratedBox(
      decoration:BoxDecoration(borderRadius:radius,boxShadow:context.wsShadows.s400),
      child:ClipRRect(
        borderRadius:radius,
        child:BackdropFilter(
          filter:ui.ImageFilter.blur(sigmaX:12,sigmaY:12),
          child:DecoratedBox(
            decoration:BoxDecoration(color:ws.backgroundSecondary.withValues(alpha:opacity),borderRadius:radius,border:Border.all(color:ws.borderOpaque)),
            child:Padding(padding:padding,child:child),
          ),
        ),
      ),
    );
  }
}

class WsRideMapSearchAction extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool primary;
  const WsRideMapSearchAction({super.key,required this.label,required this.icon,this.onPressed,this.primary=false});
  @override
  Widget build(BuildContext context){
    final ws=context.ws;
    return Semantics(button:true,enabled:onPressed!=null,label:label,child:Material(
      type:MaterialType.transparency,
      child:InkWell(
        borderRadius:BorderRadius.circular(WsRadius.r200),
        onTap:onPressed,
        child:ConstrainedBox(
          constraints:const BoxConstraints(minHeight:44),
          child:Row(children:[
            Icon(icon,size:primary?20:15,color:primary?ws.contentAccent:ws.contentSecondary),
            const SizedBox(width:WsSpace.s200),
            Expanded(child:Text(label,maxLines:1,overflow:TextOverflow.ellipsis,
              style:(primary?WsType.headingSmall:WsType.labelSmall).copyWith(
                color:primary?ws.contentPrimary:ws.contentSecondary,
                fontWeight:primary?FontWeight.w800:FontWeight.w500,
              ))),
          ]),
        ),
      ),
    ));
  }
}

class WsRideEdgeLine extends StatelessWidget{
  const WsRideEdgeLine({super.key});
  @override
  Widget build(BuildContext context){
    final motion=WsMotion.expand.resolve(context);
    return TweenAnimationBuilder<double>(
      tween:Tween(begin:motion.isReduced?1.0:0.0,end:1.0),
      duration:motion.isReduced?Duration.zero:motion.duration,
      curve:motion.curve,
      builder:(context,amount,_)=>Align(alignment:Alignment.centerLeft,child:FractionallySizedBox(
        widthFactor:amount.clamp(0.0,1.0).toDouble(),
        child:Container(height:2,color:context.ws.accent),
      )),
    );
  }
}

class WsRideServiceAction{
  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  const WsRideServiceAction({required this.label,required this.icon,required this.onPressed});
}
class WsRideServiceLauncher extends StatelessWidget{
  final List<WsRideServiceAction> actions;
  final String title;
  const WsRideServiceLauncher({super.key,required this.actions,this.title='Services'});
  @override
  Widget build(BuildContext context){
    final ws=context.ws;
    return WsRideMapGlass(
      padding:const EdgeInsets.all(WsSpace.s300),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisSize:MainAxisSize.min,children:[
        Text(title,style:WsType.headingSmall.copyWith(color:ws.contentPrimary,fontWeight:FontWeight.w800)),
        Text('Move, deliver, and manage your day',style:WsType.paragraphSmall.copyWith(color:ws.contentSecondary)),
        const SizedBox(height:WsSpace.s300),
        LayoutBuilder(builder:(context,bounds){
          final tileWidth=(bounds.maxWidth-WsSpace.s200)/2;
          return Wrap(spacing:WsSpace.s200,runSpacing:WsSpace.s200,children:[
            for(final action in actions)SizedBox(width:tileWidth,child:Semantics(button:true,label:action.label,
              child:Material(color:ws.backgroundTertiary,borderRadius:BorderRadius.circular(WsRadius.r300),
                child:InkWell(borderRadius:BorderRadius.circular(WsRadius.r300),onTap:action.onPressed,
                  child:ConstrainedBox(constraints:const BoxConstraints(minHeight:58),child:Padding(
                    padding:const EdgeInsets.all(WsSpace.s200),
                    child:Row(children:[
                      Container(
                        width:34,height:34,
                        decoration:BoxDecoration(color:ws.accent.withValues(alpha:.12),borderRadius:BorderRadius.circular(11)),
                        child:Icon(action.icon,color:ws.contentAccent,size:20),
                      ),
                      const SizedBox(width:WsSpace.s200),
                      Expanded(child:Text(action.label,maxLines:2,style:WsType.labelMedium.copyWith(color:ws.contentPrimary))),
                    ]),
                  )),
                ),
              ),
            )),
          ]);
        }),
      ]),
    );
  }
}
