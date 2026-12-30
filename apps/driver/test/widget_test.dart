import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ride_driver/api.dart';
import 'package:ride_driver/controller.dart';
import 'package:ride_driver/main.dart';
import 'package:ride_maps/ride_maps.dart';

Json get driver => {
  'id': 'd1',
  'name': 'Demo Driver',
  'email': 'driver@example.test',
  'phone': '555',
  'role': 'driver',
  'approved': true,
  'online': false,
  'location': null,
  'vehicle': {
    'id': 'v1',
    'make': 'Toyota',
    'model': 'Prius',
    'plate': 'TEST123',
    'year': 2022,
    'vehicle_type': 'standard',
  },
  'fleet': {'id': 'f1', 'name': 'Demo Fleet'},
};
Json ride(String state) => {
  'id': 'r1',
  'status': state,
  'driver_id': state == 'requested' ? null : 'd1',
  'pickup': {'address': 'Downtown', 'lat': 32.7157, 'lng': -117.1611},
  'dropoff': {'address': 'Balboa Park', 'lat': 32.7341, 'lng': -117.1446},
  'vehicle_type': 'standard',
  'distance_km': 4.0,
  'duration_min': 10,
  'fare_cents': 1250,
  'currency': 'USD',
  'rider_name': 'Test rider',
  'created_at': '2026-12-28T12:00:00Z',
};
http.Response response(dynamic data, [int status = 200]) => http.Response(
  jsonEncode(data),
  status,
  headers: {'content-type': 'application/json'},
);

Json notification(String id, String type) => {
  'id': id,
  'type': type,
  'title': type == 'ride_requested' ? 'New ride request' : 'Account approved',
  'message': 'Dispatch test notification',
  'ride_id': type == 'ride_requested' ? 'r1' : null,
  'support_id': null,
  'created_at': id == 'n1' ? '2026-12-28T12:00:00Z' : '2026-12-28T12:01:00Z',
  'read_at': null,
};

class MockBackend {
  final List<Json> inbox = [];
  bool online = false;
  bool declined = false;
  bool failDecline = false;
  String status = 'requested';
  double? lat;
  int locations = 0;
  bool authenticated = false;
  Future<http.Response> call(http.Request req) async {
    final path = req.url.path.replaceFirst('/api/v1', '');
    if (path == '/auth/login') {
      authenticated = true;
      return response({
        'access_token': 'demo',
        'user': {'role': 'driver'},
      });
    }
    expect(req.headers['authorization'], 'Bearer demo');
    if (path == '/notifications') {
      return response({
        'items': inbox.reversed.toList(),
        'unread_count': inbox.where((item) => item['read_at'] == null).length,
        'next_before_id': null,
      });
    }
    if (path == '/notifications/read-all') {
      for (final item in inbox) {
        item['read_at'] ??= '2026-12-28T13:00:00Z';
      }
      return response({'updated_count': inbox.length, 'unread_count': 0});
    }
    if (path.startsWith('/notifications/') && path.endsWith('/read')) {
      final item = inbox.firstWhere(
        (entry) => entry['id'] == path.split('/')[2],
      );
      item['read_at'] ??= '2026-12-28T13:00:00Z';
      return response(item);
    }
    if (path == '/driver/profile') {
      return response({...driver, 'online': online});
    }
    if (path == '/driver/requests') {
      return response(
        online && !declined && status == 'requested' ? [ride(status)] : [],
      );
    }
    if (path == '/rides') {
      return response(status == 'requested' ? [] : [ride(status)]);
    }
    if (path == '/driver/earnings') {
      return response({
        'total_cents': status == 'completed' ? 1000 : 0,
        'today_cents': status == 'completed' ? 1000 : 0,
        'trip_count': status == 'completed' ? 1 : 0,
        'currency': 'USD',
      });
    }
    if (path == '/driver/availability') {
      online = jsonDecode(req.body)['online'] as bool;
      return response({...driver, 'online': online});
    }
    if (path == '/driver/location') {
      locations++;
      lat = (jsonDecode(req.body)['lat'] as num).toDouble();
      return response({...driver, 'online': online});
    }
    if (path == '/rides/r1/decline') {
      if (failDecline) return response({'detail': 'Unavailable'}, 503);
      declined = true;
      return response({'ride_id': 'r1', 'declined': true});
    }
    if (path.startsWith('/rides/r1/')) {
      status = switch (path.split('/').last) {
        'accept' => 'accepted',
        'arrive' => 'arrived',
        'start' => 'in_progress',
        'complete' => 'completed',
        'cancel' => 'cancelled',
        _ => status,
      };
      return response(ride(status));
    }
    if (path == '/auth/logout') return response({'ok': true});
    return response({'detail': 'Not found'}, 404);
  }
}

void main() {
  testWidgets(
    'genuine backend dispatch animates bottom amber line once, re-centers pickup, and reveals offer',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      final server = MockBackend()..declined = true;
      final c = DriverController(
        DriverApi(client: MockClient(server.call)),
        locationSource: SimulatedLocationSource(const [
          GeoPoint(32.714, -117.165),
        ], interval: const Duration(minutes: 5)),
      );
      await c.signIn('driver@example.test', 'test');
      await c.goOnline();
      await tester.pumpWidget(DriverApp(controller: c));
      await tester.pumpAndSettle();
      final mapFinder = find.byType(RideMap);
      expect(tester.getSize(mapFinder).height, greaterThan(780));
      expect(tester.widget<RideMap>(mapFinder).focusId, isNull);
      expect(find.text('Accept ride'), findsNothing);
      server.declined = false;
      server.inbox.add(notification('n1', 'ride_requested'));
      await c.refresh();
      await tester.pump();
      final line = find.byKey(const Key('rideOfferRisingLine'));
      expect(line, findsOneWidget);
      final y = tester.getCenter(line).dy;
      await tester.pump(const Duration(milliseconds: 80));
      expect(line, findsOneWidget);
      expect(tester.getCenter(line).dy, lessThan(y));
      await tester.pumpAndSettle();
      expect(find.text('Accept ride'), findsOneWidget);
      expect(find.text('NEW RIDE'), findsOneWidget);
      expect(find.text('View rides'), findsNothing);
      expect(c.unreadNotifications, 1);
      final mapWidget = tester.widget<RideMap>(mapFinder);
      expect(mapWidget.focusId, 'r1');
      expect(mapWidget.focusPoint, const GeoPoint(32.7157, -117.1611));
      expect(line, findsNothing);
      await c.refresh();
      await tester.pumpAndSettle();
      expect(line, findsNothing);
      expect(find.text('Accept ride'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
      await tester.binding.setSurfaceSize(null);
    },
  );
  for (final size in const [Size(360, 800), Size(390, 844), Size(430, 932)]) {
    testWidgets(
      'active driver primary action remains thumb-reachable at ${size.width}x${size.height}',
      (tester) async {
        await tester.binding.setSurfaceSize(size);
        final server = MockBackend()
          ..online = true
          ..status = 'accepted';
        final controller = DriverController(
          DriverApi(client: MockClient(server.call)),
        );
        await controller.signIn('driver@example.test', 'test');
        await tester.pumpWidget(DriverApp(controller: controller));
        await tester.pumpAndSettle();
        final action = find.text('I have arrived');
        expect(action, findsOneWidget);
        final rect = tester.getRect(action);
        expect(rect.bottom, lessThan(size.height));
        expect(rect.center.dy, greaterThan(size.height * .70));
        expect(tester.takeException(), isNull);
        if (size.width == 390) {
          final semantics = tester.ensureSemantics();
          await tester.tap(find.byKey(const Key('tripSheetButton')));
          await tester.pumpAndSettle();
          expect(find.text('Trip details'), findsOneWidget);
          final before = tester.getCenter(find.text('Trip details')).dy;
          await tester.drag(
            find.bySemanticsLabel(RegExp('Sheet handle')),
            const Offset(0, -170),
          );
          await tester.pumpAndSettle();
          expect(
            tester.getCenter(find.text('Trip details')).dy,
            lessThan(before),
          );
          await tester.tap(find.text('Close details'));
          await tester.pumpAndSettle();
          semantics.dispose();
        }
        await tester.tap(action);
        await tester.pump();
        if (size.width == 390) {
          await tester.pump(const Duration(milliseconds: 120));
          final animating = tester
              .widgetList<FadeTransition>(find.byType(FadeTransition))
              .any((fade) => fade.opacity.value > 0 && fade.opacity.value < 1);
          expect(animating, isTrue);
        }
        await tester.pumpAndSettle();

        expect(server.status, 'arrived');
        expect(find.text('Start trip'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        controller.dispose();
        await tester.binding.setSurfaceSize(null);
      },
    );
  }

  test('ride lifecycle never offers invalid next actions', () {
    expect(RideStatus.requested.nextAction, 'accept');
    expect(RideStatus.accepted.nextAction, 'arrive');
    expect(RideStatus.arrived.nextAction, 'start');
    expect(RideStatus.inProgress.nextAction, 'complete');
    expect(RideStatus.completed.nextAction, isNull);
    expect(RideStatus.cancelled.active, isFalse);
    expect(Ride.fromJson(ride('in_progress')).status, RideStatus.inProgress);
    expect(money(1250, 'USD'), r'$12.50');
  });
  test(
    'driver scope, location, availability, all trip transitions and earnings',
    () async {
      final server = MockBackend();
      final controller = DriverController(
        DriverApi(
          client: MockClient(server.call),
          baseUrl: 'http://localhost:8000/api/v1',
        ),
        locationSource: SimulatedLocationSource(const [
          GeoPoint(32.7157, -117.1611),
          GeoPoint(32.716, -117.161),
        ], interval: const Duration(milliseconds: 20)),
      );
      addTearDown(controller.dispose);
      await controller.signIn('driver@example.test', 'test');
      expect(controller.profile?.fleetName, 'Demo Fleet');
      expect(controller.offers, isEmpty);
      await controller.goOnline();
      expect(controller.error, isNull);
      expect(server.online, isTrue);
      expect(server.locations, greaterThanOrEqualTo(1));
      expect(controller.offers.single.id, 'r1');
      await controller.perform(controller.offers.single, 'accept');
      expect(controller.activeRide?.status, RideStatus.accepted);
      await controller.perform(controller.activeRide!, 'arrive');
      expect(controller.activeRide?.status, RideStatus.arrived);
      await controller.perform(controller.activeRide!, 'start');
      expect(controller.activeRide?.status, RideStatus.inProgress);
      await controller.perform(controller.activeRide!, 'complete');
      expect(controller.activeRide, isNull);
      expect(controller.earnings?.todayCents, 1000);
      await controller.goOffline();
      expect(server.online, isFalse);
      expect(controller.tracking, isFalse);
    },
  );
  test('decline is only hidden after durable server confirmation', () async {
    final server = MockBackend();
    final controller = DriverController(
      DriverApi(client: MockClient(server.call)),
      locationSource: SimulatedLocationSource(const [
        GeoPoint(32.7157, -117.1611),
      ], interval: const Duration(milliseconds: 20)),
    );
    addTearDown(controller.dispose);
    await controller.signIn('driver@example.test', 'test');
    await controller.goOnline();
    server.failDecline = true;
    await controller.declineOffer(controller.offers.single);
    expect(controller.error, contains('Unavailable'));
    expect(controller.offers.single.id, 'r1');
    expect(server.declined, isFalse);
    server.failDecline = false;
    await controller.declineOffer(controller.offers.single);
    expect(server.declined, isTrue);
    expect(controller.offers, isEmpty);
    await controller.refresh();
    expect(controller.offers, isEmpty);
    expect(server.status, 'requested');
    await controller.goOffline();
  });

  test(
    'notification inbox persists, alerts once for new dispatch and marks read',
    () async {
      final server = MockBackend();
      server.inbox.add(notification('n1', 'account_approval'));
      final controller = DriverController(
        DriverApi(client: MockClient(server.call)),
        locationSource: SimulatedLocationSource(const [
          GeoPoint(32.7157, -117.1611),
        ], interval: const Duration(milliseconds: 20)),
      );
      addTearDown(controller.dispose);
      await controller.signIn('driver@example.test', 'test');
      expect(controller.unreadNotifications, 1);
      expect(controller.takeDispatchAlert(), isNull);
      await controller.goOnline();
      server.inbox.add(notification('n2', 'ride_requested'));
      await controller.refresh();
      expect(controller.unreadNotifications, 2);
      expect(controller.takeDispatchAlert()?.id, 'n2');
      await controller.refresh();
      expect(controller.takeDispatchAlert(), isNull);
      await controller.markNotificationRead(
        controller.notifications.firstWhere((item) => item.id == 'n2'),
      );
      expect(controller.unreadNotifications, 1);
      expect(server.inbox.last['read_at'], isNotNull);
      await controller.markAllNotificationsRead();
      expect(controller.unreadNotifications, 0);
      await controller.goOffline();
      await controller.signOut();
      await controller.signIn('driver@example.test', 'test');
      expect(controller.notifications.length, 2);
      expect(controller.notifications.every((item) => !item.unread), isTrue);
      expect(controller.takeDispatchAlert(), isNull);
    },
  );

  test(
    'foreground lifecycle stops GPS and sends offline status between trips',
    () async {
      final server = MockBackend();
      final controller = DriverController(
        DriverApi(client: MockClient(server.call)),
        locationSource: SimulatedLocationSource(const [
          GeoPoint(32.7157, -117.1611),
        ], interval: const Duration(milliseconds: 20)),
      );
      addTearDown(controller.dispose);
      await controller.signIn('driver@example.test', 'test');
      await controller.goOnline();
      expect(controller.tracking, isTrue);
      await controller.setForeground(false);
      final sent = server.locations;
      expect(controller.tracking, isFalse);
      expect(server.online, isFalse);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(server.locations, sent);
      await controller.setForeground(true);
      expect(controller.tracking, isFalse);
    },
  );

  testWidgets(
    'mobile dark cockpit shows responsive Wall Street navigation and notification inbox',
    (tester) async {
      final priorError = FlutterError.onError;
      FlutterError.onError = (details) {
        debugPrint(details.toString());
        priorError?.call(details);
      };
      addTearDown(() => FlutterError.onError = priorError);
      await tester.binding.setSurfaceSize(const Size(390, 844));
      final server = MockBackend();
      final controller = DriverController(
        DriverApi(client: MockClient(server.call)),
      );
      await controller.signIn('driver@example.test', 'test');
      await tester.pumpWidget(DriverApp(controller: controller));
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byType(DriverHome))).brightness,
        Brightness.dark,
      );
      expect(find.text('Ready for your shift'), findsOneWidget);
      expect(find.byType(RideMap), findsOneWidget);
      expect(find.text('Go online'), findsOneWidget);
      final layoutError = tester.takeException();
      if (layoutError != null) debugPrint(layoutError.toString());
      expect(layoutError, isNull);
      await tester.tap(find.byKey(const Key('inboxButton')));
      await tester.pumpAndSettle();
      expect(find.text('Notifications'), findsOneWidget);
      final dialogError = tester.takeException();
      if (dialogError != null) debugPrint(dialogError.toString());
      expect(dialogError, isNull);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      final semantics = tester.ensureSemantics();
      await tester.tap(find.bySemanticsLabel('Open workspace menu'));
      await tester.pumpAndSettle();
      expect(find.text('Driver workspace'), findsOneWidget);
      await tester.tap(find.text('Earnings'));
      await tester.pumpAndSettle();
      expect(find.byType(RideMap), findsNothing);
      await tester.tap(find.bySemanticsLabel('Open workspace menu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Drive'));
      await tester.pumpAndSettle();
      expect(find.byType(RideMap), findsOneWidget);
      expect(tester.takeException(), isNull);
      semantics.dispose();
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
      await tester.binding.setSurfaceSize(null);
    },
  );

  testWidgets('sign-in entry point validates and opens the driver dashboard', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1100, 800));
    final server = MockBackend();
    final controller = DriverController(
      DriverApi(client: MockClient(server.call)),
    );
    await tester.pumpWidget(DriverApp(controller: controller));
    expect(find.text('Welcome back.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), 'driver@example.test');
    await tester.enterText(find.byType(TextField).at(1), 'password');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(server.authenticated, isTrue);
    expect(find.byType(DriverHome), findsOneWidget);
    expect(find.text('Demo Fleet'), findsOneWidget);
    await tester.tap(find.byKey(const Key('inboxButton')));
    await tester.pumpAndSettle();
    expect(find.text('Notifications'), findsOneWidget);
    expect(find.text('No notifications'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
    await tester.binding.setSurfaceSize(null);
  });
}
