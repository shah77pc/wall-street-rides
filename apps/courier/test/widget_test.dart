import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ride_courier/api.dart';
import 'package:ride_courier/controller.dart';
import 'package:ride_courier/main.dart';
import 'package:ride_maps/ride_maps.dart';

http.Response response(dynamic data, [int status = 200]) => http.Response(
  jsonEncode(data),
  status,
  headers: {'content-type': 'application/json'},
);

class Server {
  bool online = false, declined = false, contactless = false;
  String state = 'requested', role = 'courier', mode = 'car';
  int locations = 0;
  Json get profile => {
    'id': 'c1',
    'name': 'Demo Courier',
    'email': 'courier@example.test',
    'role': 'courier',
    'approved': true,
    'online': online,
    'vehicle_mode': mode,
    'location': {'lat': 32.7157, 'lng': -117.1611},
  };
  Json get parcel => {
    'id': 'p1',
    'status': state,
    'pickup': {'address': 'Pickup Downtown', 'lat': 32.7157, 'lng': -117.1611},
    'dropoff': {'address': 'Drop-off Balboa', 'lat': 32.73, 'lng': -117.15},
    'package_size': 'small',
    'weight_kg': 2,
    'courier_earnings_cents': 1050,
    'currency': 'USD',
    'distance_km': 4,
    'duration_min': 12,
    'contactless': contactless,
    'recipient_name': 'Recipient',
    'recipient_phone': '555',
    'sender_phone': '555',
    'package_note': 'Fragile',
  };
  Future<http.Response> call(http.Request req) async {
    final path = req.url.path.replaceFirst('/api/v1', '');
    if (path == '/auth/login') {
      return response({
        'access_token': 'token',
        'user': {'role': role},
      });
    }
    expect(req.headers['authorization'], 'Bearer token');
    if (path == '/auth/logout') return response({'ok': true});
    if (path == '/courier/profile') return response(profile);
    if (path == '/courier/availability') {
      final data = jsonDecode(req.body);
      online = data['online'];
      mode = data['vehicle_mode'] ?? mode;
      return response(profile);
    }
    if (path == '/courier/location') {
      locations++;
      return response(profile);
    }
    if (path == '/courier/requests') {
      return response(
        online && state == 'requested' && !declined ? [parcel] : [],
      );
    }
    if (path == '/deliveries') {
      return response(state == 'requested' ? [] : [parcel]);
    }
    if (path == '/courier/earnings') {
      return response({
        'total_cents': state == 'delivered' ? 1050 : 0,
        'today_cents': state == 'delivered' ? 1050 : 0,
        'delivery_count': state == 'delivered' ? 1 : 0,
        'currency': 'USD',
      });
    }
    if (path == '/notifications') {
      return response({'items': [], 'unread_count': 0});
    }
    if (path == '/deliveries/p1/decline') {
      declined = true;
      return response({'declined': true});
    }
    if (path == '/deliveries/p1/accept') {
      state = 'accepted';
      return response(parcel);
    }
    if (path == '/deliveries/p1/pickup') {
      state = 'picked_up';
      return response(parcel);
    }
    if (path == '/deliveries/p1/in-transit') {
      state = 'in_transit';
      return response(parcel);
    }
    if (path == '/deliveries/p1/deliver') {
      final data = jsonDecode(req.body);
      if (data['proof_method'] == 'pin' && data['pin'] == '123456' ||
          data['proof_method'] == 'contactless' && contactless) {
        state = 'delivered';
        return response(parcel);
      }
      return response({'detail': 'Invalid proof'}, 409);
    }
    return response({'detail': 'Unknown request'}, 404);
  }
}

CourierController controller(Server server) => CourierController(
  CourierApi(client: MockClient(server.call)),
  locationSource: SimulatedLocationSource(const [
    GeoPoint(32.7157, -117.1611),
  ], interval: const Duration(milliseconds: 50)),
);
void main() {
  for (final size in const [Size(360, 800), Size(390, 844), Size(430, 932)]) {
    testWidgets(
      'active courier proof action remains thumb-reachable at ${size.width}x${size.height}',
      (tester) async {
        await tester.binding.setSurfaceSize(size);
        final server = Server()
          ..online = true
          ..state = 'in_transit'
          ..contactless = true;
        final ctrl = controller(server);
        await ctrl.login('courier@example.test', 'password');
        await tester.pumpWidget(CourierApp(controller: ctrl));
        await tester.pumpAndSettle();
        final action = find.text('Confirm delivery');
        expect(action, findsOneWidget);
        final rect = tester.getRect(action);
        expect(rect.bottom, lessThan(size.height));
        expect(rect.center.dy, greaterThan(size.height * .70));
        expect(tester.takeException(), isNull);
        if (size.width == 390) {
          final semantics = tester.ensureSemantics();
          await tester.tap(find.byKey(const Key('parcelSheetButton')));
          await tester.pumpAndSettle();
          expect(find.text('Parcel details'), findsOneWidget);
          final before = tester.getCenter(find.text('Parcel details')).dy;
          await tester.drag(
            find.bySemanticsLabel(RegExp('Sheet handle')),
            const Offset(0, -170),
          );
          await tester.pumpAndSettle();
          expect(
            tester.getCenter(find.text('Parcel details')).dy,
            lessThan(before),
          );
          await tester.tap(find.text('Close details'));
          await tester.pumpAndSettle();
          semantics.dispose();
        }
        await tester.tap(action);
        await tester.pumpAndSettle();

        expect(find.text('Confirm delivery proof'), findsOneWidget);
        expect(tester.takeException(), isNull);
        if (size.width == 390) {
          await tester.enterText(find.byType(TextField).first, '000000');
          await tester.tap(find.text('Complete delivery'));
          await tester.pumpAndSettle();
          expect(find.text('Invalid proof'), findsWidgets);
          await tester.enterText(find.byType(TextField).first, '123456');
          await tester.tap(find.text('Complete delivery'));
          await tester.pumpAndSettle();
          expect(server.state, 'delivered');
        }
        await tester.pumpWidget(const SizedBox());
        ctrl.dispose();
        await tester.binding.setSurfaceSize(null);
      },
    );
  }

  test(
    'courier completes actual dispatch state transitions, proof, and earnings',
    () async {
      final server = Server(), c = controller(Server());
      c.dispose();
      final ctrl = controller(server);
      addTearDown(ctrl.dispose);
      await ctrl.login('courier@example.test', 'password');
      await ctrl.goOnline('bike');
      expect(server.mode, 'bike');
      expect(server.locations, greaterThanOrEqualTo(1));
      expect(ctrl.requests.length, 1);
      await ctrl.transition(ctrl.requests.single, 'accept');
      expect(str(ctrl.active!, 'status'), 'accepted');
      await ctrl.transition(ctrl.active!, 'pickup');
      expect(str(ctrl.active!, 'status'), 'picked_up');
      await ctrl.transition(ctrl.active!, 'in-transit');
      expect(str(ctrl.active!, 'status'), 'in_transit');
      await ctrl.transition(
        ctrl.active!,
        'deliver',
        data: {'proof_method': 'pin', 'pin': '000000'},
      );
      expect(ctrl.error, contains('Invalid proof'));
      expect(server.state, 'in_transit');
      await ctrl.transition(
        ctrl.active!,
        'deliver',
        data: {'proof_method': 'pin', 'pin': '123456'},
      );
      expect(ctrl.active, isNull);
      expect(server.state, 'delivered');
      expect(number(ctrl.earnings!, 'today_cents'), 1050);
      await ctrl.offline();
      expect(server.online, false);
      expect(ctrl.tracking, false);
    },
  );
  test('decline is durable and wrong account role rejected', () async {
    final server = Server();
    final c = controller(server);
    addTearDown(c.dispose);
    await c.login('courier@example.test', 'password');
    await c.goOnline('car');
    await c.transition(c.requests.single, 'decline');
    expect(server.declined, true);
    expect(c.requests, isEmpty);
    await c.offline();
    final wrong = Server()..role = 'driver';
    final rejected = controller(wrong);
    addTearDown(rejected.dispose);
    await rejected.login('driver@example.test', 'password');
    expect(rejected.signedIn, false);
    expect(rejected.error, contains('courier'));
  });
  testWidgets(
    'mobile courier signs in and displays mode, online and delivery map',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      final server = Server(), c = controller(Server());
      c.dispose();
      final ctrl = controller(server);
      await tester.pumpWidget(CourierApp(controller: ctrl));
      await tester.enterText(
        find.byType(TextField).at(0),
        'courier@example.test',
      );
      await tester.enterText(find.byType(TextField).at(1), 'password');
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();
      expect(find.text('Ready for your shift'), findsOneWidget);
      expect(find.byType(RideMap), findsOneWidget);
      expect(find.text('Transport mode'), findsOneWidget);
      expect(find.text('Go online'), findsOneWidget);
      expect(tester.takeException(), isNull);

      final semantics = tester.ensureSemantics();
      await tester.tap(find.bySemanticsLabel('Open workspace menu'));
      await tester.pumpAndSettle();
      expect(find.text('Courier workspace'), findsOneWidget);
      await tester.tap(find.text('Earnings'));
      await tester.pumpAndSettle();
      expect(find.byType(RideMap), findsNothing);
      await tester.tap(find.bySemanticsLabel('Open workspace menu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Deliver'));
      await tester.pumpAndSettle();
      expect(find.byType(RideMap), findsOneWidget);
      expect(tester.takeException(), isNull);
      semantics.dispose();
      await tester.pumpWidget(const SizedBox());
      ctrl.dispose();
      await tester.binding.setSurfaceSize(null);
    },
  );
}
