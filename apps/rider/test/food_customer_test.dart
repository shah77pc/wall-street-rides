import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ride_rider/api.dart';
import 'package:ride_rider/controller.dart';
import 'package:ride_rider/main.dart';
import 'package:wall_street_design/wall_street_design.dart';

void main(){
  testWidgets('merchant menu cart navigates to actual food checkout at phone size',(tester)async{
    final api=RiderApi(baseUrl:'https://local.test/api/v1',client:MockClient((req)async{
      final path=req.url.path.replaceFirst('/api/v1','');
      dynamic result=[];
      if(path=='/commerce/stores')result=[{'id':'s1','name':'Demo Kitchen','description':'Local test merchant','open':true,'currency':'USD','pickup':{'address':'Kitchen','lat':32.7,'lng':-117.1}}];
      if(path=='/commerce/stores/s1/menu')result=[{'id':'i1','name':'Test bowl','category':'Meals','description':'A demo item','available':true,'currency':'USD','price_cents':1200}];
      return http.Response(jsonEncode(result),200,headers:{'content-type':'application/json'});
    }));
    final controller=RiderController(api)..user={'id':'r1','role':'rider','name':'Rider'};
    addTearDown(controller.dispose);
    tester.view.devicePixelRatio=1;
    tester.view.physicalSize=const Size(390,844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(theme:rideThemeData(Brightness.dark),home:FoodCustomerPage(controller:controller)));
    await tester.pumpAndSettle();
    expect(find.text('Demo Kitchen'),findsOneWidget);
    await tester.ensureVisible(find.text('View menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('View menu'));
    await tester.pumpAndSettle();
    expect(find.text('Test bowl'),findsOneWidget);
    await tester.ensureVisible(find.byIcon(Icons.add).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.add).first);
    await tester.pumpAndSettle();
    expect(find.text('Review order'),findsOneWidget);
    await tester.tap(find.text('Review order'));
    await tester.pumpAndSettle();
    expect(find.text('Review food order'),findsOneWidget);
    expect(find.text('1 × Test bowl'),findsOneWidget);
    await tester.scrollUntilVisible(find.text('Get order quote'),200,scrollable:find.descendant(of:find.byType(ListView).first,matching:find.byType(Scrollable)).first);
    expect(find.text('Get order quote'),findsOneWidget);
    expect(tester.takeException(),isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  test('food lifecycle and checkout keys preserve cancellation/fulfillment distinctions',(){
    final ready=FoodOrder({'id':'f1','status':'ready','fulfillment_status':'courier_assigned','delivery_status':'accepted','delivery_id':'d1'});
    expect(foodStatus(ready),'Courier assigned');
    expect(ready.cancellable,true);
    final picked=FoodOrder({'id':'f1','status':'ready','fulfillment_status':'picked_up','delivery_status':'picked_up','delivery_id':'d1'});
    expect(picked.cancellable,false);
    final a=newCheckoutKey('food'), b=newCheckoutKey('food');
    expect(a,isNot(b));
    expect(a.length,lessThanOrEqualTo(128));
  });
}
