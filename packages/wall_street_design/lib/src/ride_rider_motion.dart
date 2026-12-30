// State-preserving shared-axis tabs for the Wall Street ride applications.
// Existing WS motion catalog resolves all timings/curves, including reduced motion.
import 'package:flutter/material.dart';
import 'package:wall_street_design/wall_street_design.dart';

class WsRideMotionTabs extends StatefulWidget {
  final int index;
  final List<Widget> children;
  const WsRideMotionTabs({super.key,required this.index,required this.children});
  @override
  State<WsRideMotionTabs> createState()=>_WsRideMotionTabsState();
}
class _WsRideMotionTabsState extends State<WsRideMotionTabs> with SingleTickerProviderStateMixin{
  late final AnimationController animation=AnimationController(vsync:this,value:1)
    ..addStatusListener((status){
      if(status==AnimationStatus.completed&&previous!=null&&mounted)setState(()=>previous=null);
    });
  int? previous;
  double direction=1;
  Duration duration=Duration.zero;
  Curve curve=Curves.linear;
  @override
  void didChangeDependencies(){
    super.didChangeDependencies();
    final resolved=WsMotion.sharedAxis.resolve(context);
    duration=resolved.isReduced?Duration.zero:resolved.duration;
    curve=resolved.curve;
    if(duration==Duration.zero&&animation.isAnimating){previous=null;animation.stop();animation.value=1;}
  }
  @override
  void didUpdateWidget(covariant WsRideMotionTabs oldWidget){
    super.didUpdateWidget(oldWidget);
    if(oldWidget.index==widget.index)return;
    if(duration==Duration.zero){
      previous=null;animation.stop();animation.value=1;return;
    }
    previous=oldWidget.index;
    direction=widget.index>oldWidget.index?1:-1;
    animation.duration=duration;
    animation.forward(from:0);
  }
  @override
  Widget build(BuildContext context){
    final progress=animation.drive(CurveTween(curve:curve));
    return Stack(fit:StackFit.expand,children:[
      for(var i=0;i<widget.children.length;i++)
        KeyedSubtree(key:ValueKey(i),child:Offstage(
          offstage:i!=widget.index&&i!=previous,
          child:TickerMode(
            enabled:i==widget.index||i==previous,
            child:ExcludeSemantics(excluding:i!=widget.index,child:ExcludeFocus(
              excluding:i!=widget.index,
              child:IgnorePointer(
                ignoring:i!=widget.index,
                child:FadeTransition(
                  opacity:i==widget.index?progress:i==previous?ReverseAnimation(progress):const AlwaysStoppedAnimation(0.0),
                  child:SlideTransition(
                    position:i==widget.index?Tween<Offset>(begin:Offset(direction*.035,0),end:Offset.zero).animate(progress)
                      :const AlwaysStoppedAnimation(Offset.zero),
                    child:widget.children[i],
                  ),
                ),
              ),
            )),
          ),
        )),
    ]);
  }
  @override
  void dispose(){animation.dispose();super.dispose();}
}

class WsRideFareSkeleton extends StatelessWidget {
  const WsRideFareSkeleton({super.key});
  @override
  Widget build(BuildContext context){
    final ws=context.ws;
    return Semantics(label:'Calculating current fare estimates',liveRegion:true,child:ExcludeSemantics(
      child:WsAppear(spec:WsMotion.enter,animateOnMount:true,child:Column(children:[
        for(var i=0;i<2;i++)
          Container(
            margin:const EdgeInsets.symmetric(vertical:WsSpace.s100),
            padding:const EdgeInsets.all(WsSpace.s300),
            decoration:BoxDecoration(color:ws.backgroundSecondary,border:Border.all(color:ws.borderOpaque),borderRadius:BorderRadius.circular(WsRadius.r300)),
            child:Row(children:[
              Container(width:WsSpace.s1000,height:WsSpace.s1000,decoration:BoxDecoration(color:ws.backgroundTertiary,borderRadius:BorderRadius.circular(WsRadius.r300))),
              const SizedBox(width:WsSpace.s300),
              Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                Container(height:WsSpace.s300,width:100,decoration:BoxDecoration(color:ws.backgroundTertiary,borderRadius:BorderRadius.circular(WsRadius.r100))),
                const SizedBox(height:WsSpace.s200),
                Container(height:WsSpace.s200,width:160,decoration:BoxDecoration(color:ws.backgroundTertiary,borderRadius:BorderRadius.circular(WsRadius.r100))),
              ])),
            ]),
          ),
      ])),
    ));
  }
}
