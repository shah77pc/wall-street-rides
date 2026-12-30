import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ride_admin/api.dart';

void main() {
  test(
    'independent finance portal rejects every non-financial_operator role and clears token',
    () async {
      for (final role in [
        'rider',
        'driver',
        'admin',
        'dispatcher',
        'support_agent','merchant','courier','business_manager','business_member',
        'fleet_owner',
      ]) {
        var revoked = false;
        final api = AdminApi(
          workspace: WorkspaceKind.finance,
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
  test(
    'independent finance portal accepts only approved financial_operator',
    () async {
      final api = AdminApi(
        workspace: WorkspaceKind.finance,
        client: MockClient(
          (req) async => http.Response(
            jsonEncode({
              'access_token': 'test-token',
              'user': {
                'id': 'u',
                'role': 'financial_operator',
                'approved': true,
              },
            }),
            200,
          ),
        ),
      );
      await api.login('demo@example.test', 'test-password');
      expect(api.sessionAllowed, true);
      expect(api.scope, '/finance');
      api.close();
    },
  );
}
