import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ride_rider/api.dart';
import 'package:ride_rider/controller.dart';

void main() {
  test('rider lifecycle, payment receipt, profile, places, support, messages', () async {
    const userId='rider-1', rideId='ride-1', paymentId='payment-1';
    final user=<String,dynamic>{'id':userId,'name':'Rider','email':'rider@example.test','role':'rider'};
    final rides=<Map<String,dynamic>>[];
    final places=<Map<String,dynamic>>[];
    final tickets=<Map<String,dynamic>>[];
    final messages=<Map<String,dynamic>>[];
    final payments=<Map<String,dynamic>>[];
    Map<String,dynamic>? rating;
    http.Response json(dynamic value,[int code=200])=>http.Response(jsonEncode(value),code,headers:{'content-type':'application/json'});

    final api=RiderApi(baseUrl:'https://ride.example.test/api/v1',client:MockClient((req)async{
      final path=req.url.path.replaceFirst('/api/v1','');
      final body=req.body.isEmpty?<String,dynamic>{}:Map<String,dynamic>.from(jsonDecode(req.body));
      if(path=='/auth/login') return json({'access_token':'session','token_type':'bearer','user':user});
      expect(req.headers['authorization'],'Bearer session');
      if(path=='/rides/estimate') return json({'fare_cents':1200,'currency':'USD','distance_km':3.2,'duration_min':8});
      if(path=='/rides'&&req.method=='GET')return json(rides);
      if(path=='/rides'&&req.method=='POST'){
        rides.add({'id':rideId,'status':'requested','rider_id':userId,...body,'fare_cents':1200,'currency':'USD','distance_km':3.2,'duration_min':8});
        return json(rides.single,201);
      }
      if(path=='/payments/intents'&&req.method=='GET')return json(payments);
      if(path=='/payments/intents'&&req.method=='POST'){
        expect(body['ride_id'],rideId);
        expect(req.headers['idempotency-key'],'rider-authorize-$rideId');
        payments.add({'id':paymentId,'ride_id':rideId,'amount_cents':1200,'currency':'USD','status':'authorized','provider':'test'});
        return json(payments.single,201);
      }
      if(path=='/payments/intents/$paymentId/capture'){
        expect(rides.single['status'],'completed');
        expect(req.headers['idempotency-key'],'rider-capture-$paymentId');
        payments.single['status']='captured';
        return json(payments.single);
      }
      if(path=='/payments/intents/$paymentId/receipt'){
        return json({'ride_id':rideId,'receipt_id':'receipt-1','status':'captured','charged_cents':1200,'net_cents':1200,'currency':'USD','is_test':true});
      }
      if(path=='/rides/$rideId/rating'){rating=body;return json({'stars':body['stars']});}
      if(path=='/me'&&req.method=='PATCH'){user.addAll(body);return json(user);}
      if(path=='/places'&&req.method=='GET')return json(places);
      if(path=='/places'&&req.method=='POST'){places.add({'id':'place-1',...body});return json(places.single,201);}
      if(path=='/places/place-1'&&req.method=='DELETE'){places.clear();return http.Response('',204);}
      if(path=='/support'&&req.method=='GET')return json(tickets);
      if(path=='/support'&&req.method=='POST'){tickets.add({'id':'ticket-1','status':'open',...body});return json(tickets.single,201);}
      if(path=='/rides/$rideId/messages'&&req.method=='GET')return json(messages);
      if(path=='/rides/$rideId/messages'&&req.method=='POST'){messages.add({'id':'message-1','sender_id':userId,...body});return json(messages.single,201);}
      return json({'detail':'Unexpected route: $path'},404);
    }));
    final c=RiderController(api);
    addTearDown(c.dispose);
    expect(await c.signIn('rider@example.test','DemoPass123!'),true);
    const from=Place('Pickup',32.7,-117.1),to=Place('Destination',32.72,-117.11);
    final quote=await api.estimate(from,to,'standard');
    expect(quote.fareCents,1200);
    expect(await c.book(from,to,'standard'),true);
    expect(c.current?.status,'requested');
    expect(c.paymentFor(rideId)?.status,'authorized');
    for(final status in ['accepted','arrived','in_progress']){
      rides.single['status']=status;
      rides.single['driver_id']='driver-1';
      await c.refresh();
      expect(c.current?.status,status);
    }
    await api.sendMessage(rideId,'Waiting at the entrance');
    expect((await api.messages(rideId)).single['text'],'Waiting at the entrance');
    rides.single['status']='completed';
    await c.refresh();
    expect(c.current?.active,false);
    expect(await c.capture(c.paymentFor(rideId)!),true);
    expect(c.paymentFor(rideId)?.status,'captured');
    final receipt=await api.receipt(paymentId);
    expect(receipt['is_test'],true);
    expect(receipt['charged_cents'],1200);
    expect(await c.rate(c.current!,5,'Excellent ride'),true);
    expect(rating?['stars'],5);
    expect(await c.updateProfile('New Name','555-0100'),true);
    expect(c.user?['name'],'New Name');
    expect(await c.addPlace('Home',from),true);
    expect(c.savedPlaces.single['label'],'Home');
    expect(await c.removePlace('place-1'),true);
    expect(c.savedPlaces,isEmpty);
    expect(await c.support('trip','Ride question','Need help',rideId:rideId),true);
    expect(c.supportTickets.single['status'],'open');
    c.dismissCurrent();
    expect(c.current,isNull);
    c.signOut();
    expect(c.user,isNull);
    expect(c.rides,isEmpty);
    expect(api.token,isNull);
  });
}
