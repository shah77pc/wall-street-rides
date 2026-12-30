import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ride_admin/api.dart';

void main() {
  test('merchant portal rejects all other roles and revokes session', () async {
    for (final role in [
      'rider',
      'driver',
      'admin',
      'fleet_owner',
      'financial_operator',
      'dispatcher',
      'support_agent',
      'courier',
      'business_manager',
    ]) {
      var revoked = false;
      final api = AdminApi(
        workspace: WorkspaceKind.merchant,
        client: MockClient((req) async {
          if (req.url.path.endsWith('/logout')) {
            revoked = true;
            return http.Response('{}', 200);
          }
          return http.Response(
            jsonEncode({
              'access_token': 'test-token',
              'user': {'id': 'u', 'role': role, 'approved': true},
            }),
            200,
          );
        }),
      );
      await expectLater(
        api.login('demo@example.test', 'test-password'),
        throwsA(isA<ApiException>()),
      );
      expect(api.accessToken, isNull);
      expect(api.user, isNull);
      expect(revoked, true);
      api.close();
    }
  });
  test(
    'only approved merchant logs into merchant-specific API scope',
    () async {
      for (final approved in [false, true]) {
        final api = AdminApi(
          workspace: WorkspaceKind.merchant,
          client: MockClient(
            (req) async => http.Response(
              jsonEncode({
                'access_token': 'test-token',
                'user': {'id': 'u', 'role': 'merchant', 'approved': approved},
              }),
              200,
            ),
          ),
        );
        if (approved) {
          await api.login('merchant@example.test', 'password');
          expect(api.sessionAllowed, true);
          expect(api.scope, '/merchant');
        } else {
          await expectLater(
            api.login('merchant@example.test', 'password'),
            throwsA(isA<ApiException>()),
          );
          expect(api.sessionAllowed, false);
        }
        api.close();
      }
    },
  );
}
