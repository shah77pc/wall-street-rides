import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ride_admin/api.dart';

void main() {
  test(
    'independent fleet portal rejects every non-fleet_owner role and clears token',
    () async {
      for (final role in [
        'rider',
        'driver',
        'admin',
        'dispatcher',
        'support_agent','merchant','courier','business_manager','business_member',
        'financial_operator',
      ]) {
        var revoked = false;
        final api = AdminApi(
          workspace: WorkspaceKind.fleet,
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
    },
  );
  test('independent fleet portal accepts only approved fleet_owner', () async {
    final api = AdminApi(
      workspace: WorkspaceKind.fleet,
      client: MockClient(
        (req) async => http.Response(
          jsonEncode({
            'access_token': 'test-token',
            'user': {'id': 'u', 'role': 'fleet_owner', 'approved': true},
          }),
          200,
        ),
      ),
    );
    await api.login('demo@example.test', 'test-password');
    expect(api.sessionAllowed, true);
    expect(api.scope, '/fleet');
    api.close();
  });
}
