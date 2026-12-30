import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ride_rider/api.dart';
import 'package:ride_rider/controller.dart';
import 'package:ride_rider/main.dart';

void main(){
  http.Response json(dynamic value,[int status=200])=>http.Response(jsonEncode(value),status,headers:{'content-type':'application/json'});
  test('approved business account signs in without consumer payment access',()async{
    final seen=<String>[];
    final api=RiderApi(baseUrl:'https://local.test/api/v1',client:MockClient((req)async{
      final path=req.url.path.replaceFirst('/api/v1','');
      seen.add(path);
      if(path=='/auth/login')return json({'access_token':'token','user':{'id':'manager-1','role':'business_manager','name':'Manager'}});
      if(path=='/notifications')return json({'items':[],'unread_count':0,'next_before_id':null});
      if(path=='/places'||path=='/support')return json([]);
      return json({'detail':'unexpected consumer endpoint'},403);
    }));
    final controller=RiderController(api);
    addTearDown(controller.dispose);
    expect(await controller.signIn('business@example.test','DemoPass123!'),true);
    expect(controller.isBusinessUser,true);
    expect(seen, isNot(contains('/payments/intents')));
    expect(seen, isNot(contains('/rides')));
    controller.signOut();
    expect(controller.isBusinessUser,false);
  });
  test('business portal uses scoped organization and internal ledger endpoints',()async{
    var booked=false;
    final api=RiderApi(baseUrl:'https://local.test/api/v1',client:MockClient((req)async{
      final path=req.url.path.replaceFirst('/api/v1','');
      if(path=='/business/organization')return json({'organization':{'id':'org-1','name':'Company','currency':'USD'},'membership':{'user_id':'manager-1'},'is_manager':true,'spend':{'bookable_remaining_cents':booked?8800:10000}});
      if(path=='/business/members')return json([{'user_id':'manager-1','name':'Manager','active':true}]);
      if(path=='/business/rides'&&req.method=='POST'){booked=true;return json({'id':'record-1','billing_mode':'internal_test_ledger','fare_cents':1200},201);}
      if(path=='/business/rides')return json({'items':booked?[{'id':'record-1','billing_status':'reserved'}]:[],'next_before_id':null});
      return json({'detail':'unexpected endpoint'},404);
    }));
    final controller=RiderController(api)..user={'id':'manager-1','role':'business_manager'};
    final portal=BusinessPortalState(controller);
    addTearDown(()=>{portal.dispose(),controller.dispose()});
    await portal.refresh();
    expect(portal.manager,true);
    expect(portal.spend['bookable_remaining_cents'],10000);
    final result=await portal.action('POST','/business/rides',body:{'vehicle_type':'standard'});
    expect(result?['billing_mode'],'internal_test_ledger');
    expect(portal.trips.single['billing_status'],'reserved');
    expect(portal.spend['bookable_remaining_cents'],8800);
  });
  test('currency cap parsing and delivery status are explicit',(){
    expect(parseBusinessCap('10.05'),1005);
    expect(parseBusinessCap(''),isNull);
    expect(()=>parseBusinessCap('-1'),throwsA(isA<ApiException>()));
    final delivery=DeliveryOrder({'id':'d1','status':'requested','fare_cents':1200,'currency':'USD'});
    expect(delivery.active,true);
    expect(delivery.cancellable,true);
    expect(deliveryStatus(delivery.status),'Finding a courier');
  });
}
