import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ride_operations/api.dart';
import 'package:ride_operations/controller.dart';
import 'package:ride_operations/main.dart';

http.Response response(dynamic data, [int status = 200]) => http.Response(
  jsonEncode(data),
  status,
  headers: {'content-type': 'application/json'},
);

class Server {
  String role = 'dispatcher',
      rideStatus = 'requested',
      caseStatus = 'open',
      caseResponse = '';
  final calls = <String>[], notes = <Json>[];
  bool notificationRead = false;
  Json get ride => {
    'id': 'ride1',
    'status': rideStatus,
    'rider_name': 'Rider Test',
    'pickup': {'address': 'Downtown', 'lat': 32.71, 'lng': -117.16},
    'dropoff': {'address': 'Balboa Park', 'lat': 32.73, 'lng': -117.14},
    'vehicle_type': 'standard',
    'distance_km': 4,
    'duration_min': 10,
    'fare_cents': 1250,
    'currency': 'USD',
    'driver_id': rideStatus == 'accepted' ? 'driver1' : null,
    'driver_name': rideStatus == 'accepted' ? 'Test Driver' : null,
  };
  Json get driver => {
    'id': 'driver1',
    'name': 'Test Driver',
    'available_for_dispatch': rideStatus == 'requested',
    'online': true,
    'vehicle': {
      'make': 'Toyota',
      'model': 'Prius',
      'plate': 'TEST',
      'vehicle_type': 'standard',
    },
    'location': {'lat': 32.71, 'lng': -117.16},
  };
  Json get ticket => {
    'id': 'case1',
    'status': caseStatus,
    'subject': 'Lost item',
    'message': 'Please help find my bag',
    'user_name': 'Test rider',
    'category': 'general',
    'response': caseResponse,
    'note_count': notes.length,
    'notes': notes,
  };
  Future<http.Response> call(http.Request req) async {
    final path = req.url.path.replaceFirst('/api/v1', '');
    calls.add(path);
    if (path == '/auth/login') {
      return response({
        'access_token': 'abc',
        'user': {
          'id': 'staff',
          'name': 'Test Staff',
          'email': 'staff@example.test',
          'role': role,
          'approved': true,
        },
      });
    }
    expect(req.headers['authorization'], 'Bearer abc');
    if (path == '/auth/logout') return response({'ok': true});
    if (path == '/dispatch/dashboard') {
      return response({
        'requested_count': rideStatus == 'requested' ? 1 : 0,
        'active_ride_count': rideStatus == 'accepted' ? 1 : 0,
        'online_drivers': 1,
        'available_drivers': 1,
        'driver_count': 1,
      });
    }
    if (path == '/dispatch/queue') {
      return response(rideStatus == 'requested' ? [ride] : []);
    }
    if (path == '/dispatch/rides') {
      return response(rideStatus == 'accepted' ? [ride] : []);
    }
    if (path == '/dispatch/drivers') return response([driver]);
    if (path == '/dispatch/rides/ride1/assign') {
      expect(jsonDecode(req.body)['driver_id'], 'driver1');
      rideStatus = 'accepted';
      return response(ride);
    }
    if (path == '/dispatch/rides/ride1/cancel') {
      expect(jsonDecode(req.body)['reason'], 'Rider requested');
      rideStatus = 'cancelled';
      return response(ride);
    }
    if (path == '/support-agent/cases') return response([ticket]);
    if (path == '/support-agent/cases/case1' && req.method == 'PATCH') {
      final data = jsonDecode(req.body);
      caseStatus = data['status'];
      caseResponse = data['response'] ?? caseResponse;
      return response(ticket);
    }
    if (path == '/support-agent/cases/case1') return response(ticket);
    if (path == '/support-agent/cases/case1/notes') {
      notes.add({
        'id': 'note1',
        'author_name': 'Test Staff',
        'text': jsonDecode(req.body)['text'],
        'created_at': '2026-12-28T00:00:00Z',
      });
      return response(notes.last);
    }
    if (path == '/notifications') {
      return response({
        'items': [
          {
            'id': 'n1',
            'title': 'Staff update',
            'message': 'A case was opened',
            'read_at': notificationRead ? '2026-12-28T00:00:00Z' : null,
          },
        ],
        'unread_count': notificationRead ? 0 : 1,
        'next_before_id': null,
      });
    }
    if (path == '/notifications/n1/read') {
      notificationRead = true;
      return response({
        'id': 'n1',
        'title': 'Staff update',
        'message': 'A case was opened',
        'read_at': '2026-12-28T00:00:00Z',
      });
    }
    if (path == '/notifications/read-all') {
      notificationRead = true;
      return response({'unread_count': 0});
    }
    return response({'detail': 'Unknown request'}, 404);
  }
}

void main() {
  test(
    'dispatcher has only dispatch endpoints and manual assignment lifecycle',
    () async {
      final server = Server(),
          c = OpsController(OpsApi(client: MockClient(Server().call)));
      c.dispose();
      final controller = OpsController(OpsApi(client: MockClient(server.call)));
      addTearDown(controller.dispose);
      await controller.login('dispatcher@example.test', 'password');
      expect(controller.session?.dispatch, true);
      expect(controller.session?.support, false);
      expect(
        server.calls.where((p) => p.startsWith('/support-agent')),
        isEmpty,
      );
      expect(controller.queue.length, 1);
      await controller.assign('ride1', 'driver1');
      expect(server.rideStatus, 'accepted');
      expect(controller.active.length, 1);
      await controller.cancel('ride1', 'Rider requested');
      expect(server.rideStatus, 'cancelled');
      expect(controller.active, isEmpty);
      await controller.markRead(controller.notifications.single);
      expect(controller.unread, 0);
    },
  );
  test('support agent only sees cases, notes and status changes', () async {
    final server = Server()..role = 'support_agent';
    final c = OpsController(OpsApi(client: MockClient(server.call)));
    addTearDown(c.dispose);
    await c.login('support@example.test', 'password');
    expect(c.session?.support, true);
    expect(server.calls.where((p) => p.startsWith('/dispatch')), isEmpty);
    await c.chooseCase('case1');
    expect(c.selectedCase?['subject'], 'Lost item');
    await c.addNote('case1', 'Checked vehicle');
    expect(server.notes.single['text'], 'Checked vehicle');
    await c.updateCase('case1', 'resolved', 'We located your bag');
    expect(server.caseStatus, 'resolved');
    expect(server.caseResponse, 'We located your bag');
    await c.markAll();
    expect(c.unread, 0);
  });
  test('nonstaff login rejected before privileged operations', () async {
    final server = Server()..role = 'driver';
    final c = OpsController(OpsApi(client: MockClient(server.call)));
    addTearDown(c.dispose);
    await c.login('driver@example.test', 'password');
    expect(c.session, isNull);
    expect(c.loginError, contains('authorized'));
    expect(
      server.calls.where(
        (p) => p.startsWith('/dispatch') || p.startsWith('/support-agent'),
      ),
      isEmpty,
    );
  });
  testWidgets(
    'desktop dispatcher entry and actual confirm assignment workflow',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 1280));
      final server = Server(),
          c = OpsController(OpsApi(client: MockClient(Server().call)));
      c.dispose();
      final controller = OpsController(OpsApi(client: MockClient(server.call)));
      await tester.pumpWidget(OperationsApp(controller: controller));
      await tester.enterText(
        find.byType(TextField).at(0),
        'dispatcher@example.test',
      );
      await tester.enterText(find.byType(TextField).at(1), 'password');
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();
      expect(find.text('Operations overview'), findsOneWidget);
      expect(find.text('Support'), findsNothing);
      await tester.tap(find.text('Dispatch'));
      await tester.pumpAndSettle();
      expect(find.text('Dispatch command'), findsOneWidget);
      await tester.ensureVisible(find.text('Assign'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Assign'));
      await tester.pumpAndSettle();
      expect(find.text('Assign this driver?'), findsOneWidget);
      await tester.tap(find.text('Confirm assignment'));
      await tester.pumpAndSettle();
      expect(server.rideStatus, 'accepted');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
      await tester.binding.setSurfaceSize(null);
    },
  );
  testWidgets(
    'mobile support role entry has no dispatch permission and renders support queue',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      final server = Server()..role = 'support_agent',
          c = OpsController(OpsApi(client: MockClient(Server().call)));
      c.dispose();
      final controller = OpsController(OpsApi(client: MockClient(server.call)));
      await controller.login('support@example.test', 'password');
      await tester.pumpWidget(OperationsApp(controller: controller));
      await tester.pumpAndSettle();
      expect(find.text('Dispatch'), findsNothing);
      expect(find.text('Support'), findsOneWidget);
      await tester.tap(find.text('Support'));
      await tester.pumpAndSettle();
      expect(find.text('Support operations'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
      await tester.binding.setSurfaceSize(null);
    },
  );
}
