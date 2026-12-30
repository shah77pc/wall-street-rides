import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ride_rider/api.dart';
import 'package:ride_rider/main.dart';
import 'package:ride_maps/ride_maps.dart';
import 'package:wall_street_design/wall_street_design.dart';

void main(){
  for(final viewport in const [Size(360,800),Size(390,844),Size(430,932)]){
    testWidgets('phone map and booking sheet fit ${viewport.width.toInt()}×${viewport.height.toInt()}', (tester)async{
      final api=RiderApi(baseUrl:'https://local.test/api/v1',client:MockClient((req)async{
        final path=req.url.path.replaceFirst('/api/v1','');
        dynamic result=[];
        if(path=='/auth/login'){result={'access_token':'token','user':{'id':'r1','role':'rider','name':'Rider'}};}
        else if(path=='/notifications'){result={'items':[],'unread_count':0,'next_before_id':null};}
        else if(path=='/notifications/unread-count'){result={'unread_count':0};}
        return http.Response(jsonEncode(result),200,headers:{'content-type':'application/json'});
      }));
      tester.view.devicePixelRatio=1;
      tester.view.physicalSize=viewport;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(RiderApp(api:api));
      await tester.pumpAndSettle();
      final fields=find.byType(TextField);
      expect(fields,findsWidgets);
      await tester.enterText(fields.at(0),'rider@example.test');
      await tester.enterText(fields.at(1),'DemoPass123!');
      await tester.ensureVisible(find.text('Sign in'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('phone-booking-sheet')),findsOneWidget);
      final draggable=find.byType(DraggableScrollableSheet);
      expect(draggable,findsOneWidget);
      final sheet=tester.widget<DraggableScrollableSheet>(draggable).controller!;
      expect(sheet.size,closeTo(.20,.03));
      expect(find.byType(WsBottomNavigation),findsNothing);
      final mapSize=tester.getSize(find.byType(RideMap).first);
      expect(mapSize.height,greaterThanOrEqualTo(viewport.height*.86));
      await tester.drag(find.byKey(const ValueKey('phone-booking-sheet')),const Offset(0,-150));
      await tester.pumpAndSettle();
      expect(sheet.size,greaterThan(.20));
      expect(find.text('Pickup location'),findsWidgets);
      expect(find.text('Where to?'),findsWidgets);
      expect(tester.takeException(),isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
