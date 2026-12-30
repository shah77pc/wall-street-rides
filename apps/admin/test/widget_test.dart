import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ride_admin/api.dart';
import 'package:ride_admin/main.dart';
import 'package:wall_street_design/ride_admin_components.dart';

http.Response jsonResponse(Object? data, [int status = 200]) => http.Response(
  jsonEncode(data),
  status,
  headers: {'content-type': 'application/json'},
);

void main() {
  test('API includes bearer credentials and idempotency key', () async {
    final api = AdminApi(
      client: MockClient((r) async {
        if (r.url.path.endsWith('/auth/login')) {
          return jsonResponse({
            'access_token': 'token',
            'user': {
              'id': 'admin',
              'role': 'admin',
              'name': 'Admin',
              'approved': true,
            },
          });
        }
        expect(r.headers['Authorization'], 'Bearer token');
        expect(r.headers['Idempotency-Key'], 'key');
        expect(jsonDecode(r.body), {'amount_cents': 500});
        return jsonResponse({'status': 'refunded'});
      }),
    );
    await api.login('admin@example.test', 'pass');
    expect(api.isAdmin, true);
    await api.request(
      'POST',
      '/payments/intents/id/refund',
      body: {'amount_cents': 500},
      idempotencyKey: 'key',
    );
    api.close();
  });
  test(
    'only administrator or approved fleet owner can access console',
    () async {
      final api = AdminApi(
        client: MockClient(
          (r) async => jsonResponse({
            'access_token': 'token',
            'user': {'role': 'rider', 'approved': true},
          }),
        ),
      );
      await expectLater(
        api.login('rider@example.test', 'pass'),
        throwsA(isA<ApiException>()),
      );
      expect(api.accessToken, isNull);
      api.close();
    },
  );
  testWidgets('sign in then navigate admin fleet operations', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(() => tester.view.resetPhysicalSize());
    addTearDown(() => tester.view.resetDevicePixelRatio());
    final client = MockClient((r) async {
      final path = r.url.path;
      if (path.endsWith('/auth/login')) {
        return jsonResponse({
          'access_token': 'token',
          'user': {
            'id': 'admin',
            'name': 'Admin',
            'role': 'admin',
            'approved': true,
          },
        });
      }
      if (path.endsWith('/admin/dashboard')) {
        return jsonResponse({
          'active_rides': 0,
          'driver_count': 1,
          'online_drivers': 1,
          'completed_rides': 0,
          'revenue_cents': 0,
          'rider_count': 1,
          'fleet_count': 1,
          'vehicle_count': 1,
          'open_tickets': 0,
        });
      }
      if (path.endsWith('/admin/fleets')) {
        return jsonResponse([
          {
            'id': 'fleet1',
            'name': 'Metro Fleet',
            'owner_name': 'Owner',
            'status': 'active',
            'vehicle_count': 1,
            'driver_count': 1,
          },
        ]);
      }
      if (path.endsWith('/admin/vehicles')) {
        return jsonResponse([
          {
            'id': 'vehicle1',
            'make': 'Toyota',
            'model': 'Prius',
            'year': 2026,
            'plate': 'TEST1',
            'status': 'active',
            'vehicle_type': 'standard',
            'capacity': 4,
            'fleet_name': 'Metro Fleet',
          },
        ]);
      }
      if (path.endsWith('/admin/users')) return jsonResponse([]);
      return jsonResponse([]);
    });
    final api = AdminApi(client: client);
    await tester.pumpWidget(RideAdminApp(api: api));
    await tester.enterText(
      find.byType(EditableText).at(0),
      'admin@example.test',
    );
    await tester.enterText(find.byType(EditableText).at(1), 'DemoPass123!');
    await tester.pump();
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Network health and live operations'), findsOneWidget);
    expect(find.text('Active trips'), findsWidgets);
    await tester.tap(find.text('Fleets').first);
    await tester.pumpAndSettle();
    expect(find.text('Metro Fleet'), findsOneWidget);
    await tester.tap(find.text('Create fleet'));
    await tester.pumpAndSettle();
    expect(find.text('Fleet name'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vehicles').first);
    await tester.pumpAndSettle();
    expect(find.text('TEST1'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    api.close();
  });
  testWidgets('fleet owner sees only their scoped operations routes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(() => tester.view.resetPhysicalSize());
    addTearDown(() => tester.view.resetDevicePixelRatio());
    final client = MockClient((r) async {
      expect(r.url.path.contains('/admin/'), false);
      expect(r.headers['Authorization'], 'Bearer fleet-token');
      if (r.url.path.endsWith('/fleet/dashboard')) {
        return jsonResponse({
          'active_rides': 0,
          'driver_count': 1,
          'online_drivers': 1,
          'completed_rides': 0,
          'gross_fare_cents': 0,
          'fleet_count': 1,
          'vehicle_count': 1,
        });
      }
      if (r.url.path.endsWith('/fleet/fleets')) {
        return jsonResponse([
          {
            'id': 'fleet1',
            'name': 'My Fleet',
            'status': 'active',
            'vehicle_count': 1,
            'driver_count': 1,
          },
        ]);
      }
      return jsonResponse([]);
    });
    final api = AdminApi(client: client)
      ..accessToken = 'fleet-token'
      ..user = {
        'id': 'fleet-user',
        'name': 'Fleet Owner',
        'role': 'fleet_owner',
        'approved': true,
      };
    await tester.pumpWidget(RideAdminApp(api: api));
    await tester.pumpAndSettle();
    expect(find.text('Accounts'), findsNothing);
    expect(find.text('Audit events'), findsNothing);
    expect(find.text('Fare settings'), findsNothing);
    expect(find.text('Support & safety'), findsNothing);
    await tester.tap(find.text('Fleets').first);
    await tester.pumpAndSettle();
    expect(find.text('My Fleet'), findsOneWidget);
    expect(find.text('Create fleet'), findsNothing);
    await tester.tap(find.text('Vehicles').first);
    await tester.pumpAndSettle();
    expect(find.text('Add vehicle'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    api.close();
  });
  testWidgets('admin inbox and reconciliation use authenticated data', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(() => tester.view.resetPhysicalSize());
    addTearDown(() => tester.view.resetDevicePixelRatio());
    bool read = false;
    final client = MockClient((r) async {
      expect(r.headers['Authorization'], 'Bearer admin-token');
      final path = r.url.path;
      if (path.endsWith('/admin/dashboard')) {
        return jsonResponse({
          'active_rides': 0,
          'driver_count': 2,
          'online_drivers': 1,
          'completed_rides': 1,
          'revenue_cents': 900,
          'fleet_count': 1,
          'vehicle_count': 2,
        });
      }
      if (path.endsWith('/notifications/unread-count')) {
        return jsonResponse({'unread_count': read ? 0 : 1});
      }
      if (path.endsWith('/notifications/notif1/read')) {
        read = true;
        return jsonResponse({
          'id': 'notif1',
          'read_at': '2026-12-28T00:00:00Z',
        });
      }
      if (path.endsWith('/notifications/read-all')) {
        read = true;
        return jsonResponse({'updated_count': 1, 'unread_count': 0});
      }
      if (path.endsWith('/notifications')) {
        return jsonResponse({
          'unread_count': read ? 0 : 1,
          'next_before_id': null,
          'items': [
            {
              'id': 'notif1',
              'type': 'ride_requested',
              'title': 'Ride requested',
              'message': 'A local ride was requested.',
              'created_at': '2026-12-28T00:00:00Z',
              'read_at': read ? '2026-12-28T00:00:01Z' : null,
            },
          ],
        });
      }
      if (path.endsWith('/payments/reconciliation')) {
        return jsonResponse({
          'generated_at': '2026-12-28T00:00:00Z',
          'discrepancy_count': 1,
          'ride_count': 1,
          'intent_count': 0,
          'settled': false,
          'currencies': [
            {
              'currency': 'USD',
              'completed_fare_cents': 900,
              'authorized_cents': 0,
              'captured_cents': 0,
              'refunded_cents': 0,
              'net_captured_cents': 0,
              'missing_capture_cents': 900,
            },
          ],
          'discrepancies': [
            {
              'code': 'completed_without_capture',
              'severity': 'warning',
              'ride_id': 'ride1',
              'payment_status': 'missing',
              'ride_status': 'completed',
              'explanation': 'Completed ride has no captured payment.',
            },
          ],
        });
      }
      return jsonResponse([]);
    });
    final api = AdminApi(client: client)
      ..accessToken = 'admin-token'
      ..user = {
        'id': 'admin',
        'role': 'admin',
        'name': 'Admin',
        'approved': true,
      };
    await tester.pumpWidget(RideAdminApp(api: api));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is WsAdminIconButton && w.tooltip == 'Open notifications',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Ride requested'), findsWidgets);
    await tester.tap(find.text('Mark all read'));
    await tester.pumpAndSettle();
    expect(read, true);
    await tester.tap(find.text('Reconciliation').first);
    await tester.pumpAndSettle();
    expect(find.text('Per-currency reconciliation'), findsOneWidget);
    expect(
      find.text('Completed ride has no captured payment.'),
      findsOneWidget,
    );
    expect(find.text('Export CSV'), findsNWidgets(2));
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    api.close();
  });
  testWidgets('financial operator sees only read-only finance workspaces', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(() => tester.view.resetPhysicalSize());
    addTearDown(() => tester.view.resetDevicePixelRatio());
    final item = {
      'ride_id': 'ride1',
      'driver_id': 'd1',
      'driver_name': 'Driver',
      'fleet_name': 'Fleet',
      'fare_cents': 1200,
      'currency': 'USD',
      'driver_earnings_cents': 960,
      'fleet_share_cents': 240,
      'net_captured_cents': 1200,
      'payment_status': 'captured',
      'settled': false,
    };
    final totals = {
      'currency': 'USD',
      'fare_cents': 1200,
      'driver_earnings_cents': 960,
      'fleet_share_cents': 240,
      'captured_cents': 1200,
      'refunded_cents': 0,
      'net_captured_cents': 1200,
      'completed_ride_count': 1,
    };
    final client = MockClient((req) async {
      expect(req.method, 'GET');
      expect(req.url.path.contains('/admin/'), false);
      expect(req.url.path.contains('/fleet/'), false);
      expect(req.url.path.contains('/payments/'), false);
      final path = req.url.path;
      if (path.endsWith('/finance/dashboard')) return jsonResponse(totals);
      if (path.endsWith('/finance/payment-ledger')) {
        return jsonResponse([
          {
            'id': 'intent1',
            'ride_id': 'ride1',
            'status': 'captured',
            'amount_cents': 1200,
            'currency': 'USD',
            'refunded_cents': 0,
            'provider': 'test',
          },
        ]);
      }
      if (path.endsWith('/finance/trips')) return jsonResponse([item]);
      if (path.endsWith('/finance/payout-ledger')) {
        return jsonResponse({
          'currency': 'USD',
          'settled': false,
          'items': [item],
          'totals': totals,
        });
      }
      if (path.endsWith('/notifications/unread-count')) {
        return jsonResponse({'unread_count': 0});
      }
      return jsonResponse({});
    });
    final api = AdminApi(client: client, workspace: WorkspaceKind.finance)
      ..accessToken = 'finance-token'
      ..user = {
        'id': 'finance',
        'role': 'financial_operator',
        'name': 'Finance',
        'approved': true,
      };
    await tester.pumpWidget(RideAdminApp(api: api));
    await tester.pumpAndSettle();
    expect(find.text('Read-only financial access'), findsOneWidget);
    expect(find.text('Accounts'), findsNothing);
    expect(find.text('Staff access'), findsNothing);
    expect(find.text('Fleets'), findsNothing);
    await tester.tap(find.text('Payout estimates').first);
    await tester.pumpAndSettle();
    expect(find.text('Unsettled payout ledger'), findsOneWidget);
    expect(find.text('Not settled'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    api.close();
  });
  testWidgets('merchant sees only own workspace and advances a placed order', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(() => tester.view.resetPhysicalSize());
    addTearDown(() => tester.view.resetDevicePixelRatio());
    String state = 'placed';
    final client = MockClient((req) async {
      final path = req.url.path;
      expect(path.contains('/admin/'), false);
      expect(path.contains('/fleet/'), false);
      expect(path.contains('/finance/'), false);
      if (path.endsWith('/merchant/orders/order1/accept')) {
        expect(req.method, 'POST');
        state = 'accepted';
        return jsonResponse({'id': 'order1', 'status': state});
      }
      if (path.endsWith('/merchant/orders')) {
        return jsonResponse([
          {
            'id': 'order1',
            'store_name': 'Test kitchen',
            'status': state,
            'fulfillment_status': state,
            'subtotal_cents': 1500,
            'delivery_fee_cents': 400,
            'total_cents': 1900,
            'currency': 'USD',
            'payment_status': 'not_processed',
          },
        ]);
      }
      if (path.endsWith('/notifications/unread-count')) {
        return jsonResponse({'unread_count': 0});
      }
      return jsonResponse([]);
    });
    final api = AdminApi(client: client, workspace: WorkspaceKind.merchant)
      ..accessToken = 'merchant-token'
      ..user = {
        'id': 'merchant',
        'role': 'merchant',
        'name': 'Merchant',
        'approved': true,
      };
    await tester.pumpWidget(RideAdminApp(api: api));
    await tester.pumpAndSettle();
    expect(find.text('Merchant operations'), findsOneWidget);
    expect(find.text('Staff access'), findsNothing);
    expect(find.text('Reconciliation'), findsNothing);
    expect(find.text('Stores & catalog'), findsOneWidget);
    // The wide ledger can be horizontally scrolled to the row action.
    final accept = find.text('Accept');
    await tester.ensureVisible(accept);
    await tester.tap(accept);
    await tester.pumpAndSettle();
    expect(state, 'accepted');
    expect(find.text('Prepare'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    api.close();
  });
  testWidgets(
    'merchant phone viewport uses responsive cards and navigable drawer',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(() => tester.view.resetPhysicalSize());
      addTearDown(() => tester.view.resetDevicePixelRatio());
      final client = MockClient((req) async {
        final path = req.url.path;
        if (path.endsWith('/merchant/orders')) {
          return jsonResponse([
            {
              'id': 'order-phone',
              'store_name': 'Phone kitchen',
              'status': 'placed',
              'fulfillment_status': 'placed',
              'subtotal_cents': 900,
              'delivery_fee_cents': 300,
              'total_cents': 1200,
              'currency': 'USD',
              'payment_status': 'not_processed',
            },
          ]);
        }
        if (path.endsWith('/merchant/stores')) {
          return jsonResponse([
            {
              'id': 'store1',
              'name': 'Phone kitchen',
              'pickup': {
                'address': 'Market Street',
                'lat': 32.7,
                'lng': -117.1,
              },
              'open': true,
              'active': true,
            },
          ]);
        }
        if (path.endsWith('/notifications/unread-count')) {
          return jsonResponse({'unread_count': 0});
        }
        return jsonResponse([]);
      });
      final api = AdminApi(client: client, workspace: WorkspaceKind.merchant)
        ..accessToken = 'merchant-token'
        ..user = {
          'id': 'merchant',
          'role': 'merchant',
          'name': 'Merchant',
          'approved': true,
        };
      await tester.pumpWidget(RideAdminApp(api: api));
      await tester.pumpAndSettle();
      expect(find.text('Merchant operations'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(
        find.byWidgetPredicate(
          (w) => w is WsAdminIconButton && w.tooltip == 'Open navigation',
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Stores & catalog').first);
      await tester.pumpAndSettle();
      expect(find.text('Merchant stores'), findsOneWidget);
      expect(find.text('Phone kitchen'), findsOneWidget);
      expect(find.text('Menu & items'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      api.close();
    },
  );
}
