import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wall_street_design/ride_rider_motion.dart';
import 'package:wall_street_design/ride_rider_components.dart';
import 'package:wall_street_design/wall_street_design.dart';

class CounterPanel extends StatefulWidget{
  const CounterPanel({super.key});
  @override
  State<CounterPanel> createState()=>_CounterPanelState();
}
class _CounterPanelState extends State<CounterPanel>{
  int value=0;
  @override
  Widget build(BuildContext context)=>Center(child:Column(mainAxisSize:MainAxisSize.min,children:[
    Text('Counter $value'),
    FilledButton(onPressed:()=>setState(()=>value++),child:const Text('Increment')),
  ]));
}

void main(){
  for(final reduced in [false,true]){
    testWidgets('motion tabs preserve state; reduced motion=$reduced',(tester)async{
      var index=0;
      await tester.pumpWidget(MaterialApp(theme:rideThemeData(Brightness.dark),
        builder:(context,child)=>MediaQuery(data:MediaQuery.of(context).copyWith(disableAnimations:reduced),child:child!),
        home:StatefulBuilder(builder:(context,change)=>Scaffold(body:Column(children:[
          Row(children:[
            TextButton(onPressed:()=>change(()=>index=0),child:const Text('Tab one')),
            TextButton(onPressed:()=>change(()=>index=1),child:const Text('Tab two')),
          ]),
          const SizedBox(height:8),
          Expanded(child:WsRideMotionTabs(index:index,children:const [CounterPanel(),Center(child:Text('Second page'))])),
        ]))),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Increment'));await tester.pumpAndSettle();
      expect(find.text('Counter 1'),findsOneWidget);
      await tester.tap(find.text('Tab two'));await tester.pump();
      if(reduced){expect(find.text('Second page'),findsOneWidget);expect(find.text('Counter 1'),findsNothing);}
      await tester.pumpAndSettle();
      expect(find.text('Second page'),findsOneWidget);
      expect(find.text('Counter 1'),findsNothing);
      await tester.tap(find.text('Tab one'));await tester.pumpAndSettle();
      expect(find.text('Counter 1'),findsOneWidget);
      expect(tester.takeException(),isNull);
    });
  }
  testWidgets('selected fare cards show semantic selection after motion',(tester)async{
    bool selected=false;
    await tester.pumpWidget(MaterialApp(theme:rideThemeData(Brightness.dark),
      home:StatefulBuilder(builder:(context,change)=>Scaffold(body:Column(children:[
        WsRiderFareTile(label:'Standard',description:'Everyday ride',price:'USD 12.00',
          icon:Icons.directions_car,selected:selected,onPressed:()=>change(()=>selected=true)),
      ]))),
    ));
    await tester.pumpAndSettle();
    expect(find.text('SELECTED'),findsNothing);
    await tester.tap(find.text('Standard'));await tester.pump(const Duration(milliseconds:100));
    await tester.pumpAndSettle();
    expect(find.text('SELECTED'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });
}
