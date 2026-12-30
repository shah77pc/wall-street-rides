import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ride_rider/api.dart';
import 'package:ride_rider/controller.dart';

void main() {
  test('sign in and fare request use real contract and bearer header', () async {
    final client = MockClient((req) async {
      if (req.url.path.endsWith('/auth/login')) {
        expect(req.method, 'POST');
        expect(jsonDecode(req.body)['email'], 'rider@example.test');
        return http.Response(jsonEncode({'access_token':'token', 'user':{'role':'rider','name':'Rider'}}), 200);
      }
      if(req.url.path.endsWith('/rides/estimate')) {
        expect(req.headers['authorization'], 'Bearer token');
        final data=jsonDecode(req.body);
        expect(data['vehicle_type'],'xl');
        expect(data['pickup']['lat'],32.7);
        return http.Response('{"distance_km":5.2,"duration_min":12,"fare_cents":1250,"currency":"USD"}',200);
      }
      return http.Response('{}',404);
    });
    final api=RiderApi(baseUrl:'http://example.test/api/v1',client:client);
    final session=await api.login('rider@example.test','password');
    expect(session.token,'token');
    final fare=await api.estimate(const Place('A',32.7,-117),const Place('B',32.8,-117.1),'xl');
    expect(fare.fareCents,1250);
    expect(money(1250,'USD'),'USD 12.50');
    api.close();
  });
  test('rejects a non-rider session and surfaces API errors', () async {
    final api=RiderApi(baseUrl:'http://example.test/api/v1',client:MockClient((req)async=>http.Response('{"access_token":"token","user":{"role":"driver"}}',200)));
    await expectLater(api.login('driver@example.test','password'),throwsA(isA<ApiException>()));
    expect(api.token,isNull);
    api.close();
  });
  test('payment authorization uses stable test idempotency key',()async{
    final api=RiderApi(baseUrl:'http://example.test/api/v1',client:MockClient((req)async{
      expect(req.headers['idempotency-key'],'rider-authorize-42');
      expect(jsonDecode(req.body)['ride_id'],'42');
      return http.Response('{"id":"pi_1","ride_id":"42","amount_cents":1000,"currency":"USD","status":"authorized","provider":"test"}',200);
    }));
    final result=await api.authorize('42');
    expect(result.isTest,true);
    expect(result.status,'authorized');
    api.close();
  });
  test('booked ride survives a payment service failure',()async{
    final api=RiderApi(baseUrl:'http://example.test/api/v1',client:MockClient((req)async{
      if(req.url.path.endsWith('/rides'))return http.Response('{"id":"42","status":"requested","fare_cents":1000}',201);
      return http.Response('{"detail":"payment disabled"}',503);
    }));
    final c=RiderController(api);
    expect(await c.book(const Place('A',1,2),const Place('B',3,4),'standard'),true);
    expect(c.current?.id,'42');
    expect(c.paymentWarning,contains('Ride is booked'));
    c.dispose();
  });
}
