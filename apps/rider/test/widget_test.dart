import 'package:flutter_test/flutter_test.dart';
import 'package:ride_rider/api.dart';
import 'package:ride_rider/main.dart';

void main() {
  testWidgets('Rider authentication is the actual initial screen', (tester) async {
    await tester.pumpWidget(RiderApp(api: RiderApi()));
    expect(find.text('WALL STREET'), findsOneWidget);
    expect(find.text('RIDES'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
  });
}
