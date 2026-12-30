import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ride_rider/main.dart';
import 'package:ride_rider/api.dart';
import 'package:wall_street_design/src/ride_rider_components.dart';

void main() {
  testWidgets('premium Wall Street dark mode is the default at sign in', (tester) async {
    final api=RiderApi(baseUrl:'http://test.invalid/api/v1',client:MockClient((_) async=>http.Response('{}',404)));
    await tester.pumpWidget(RiderApp(api:api));
    await tester.pumpAndSettle();
    expect(find.byType(WsRiderBrandMark),findsOneWidget);
    final context=tester.element(find.byType(WsRiderBrandMark));
    expect(Theme.of(context).brightness,Brightness.dark);
    expect(find.text('Sign in'),findsOneWidget);
  });
}
