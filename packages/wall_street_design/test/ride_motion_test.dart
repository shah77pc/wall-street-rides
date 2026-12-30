import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wall_street_design/wall_street_design.dart';

void main() {
  testWidgets('shared ride motion respects reduce motion for panels and page swaps', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: rideThemeData(Brightness.dark),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: child!,
      ),
      home: const Scaffold(body: RideMotionPanel(
        child: RideMotionPage(identity: 'same', child: RideMotionEntrance(child: Text('Ready'))),
      )),
    ));
    expect(tester.widget<AnimatedSize>(find.byType(AnimatedSize)).duration, Duration.zero);
    expect(tester.widget<AnimatedSwitcher>(find.byType(AnimatedSwitcher)).duration, WsDuration.instant);
    await tester.pumpAndSettle();
    expect(find.text('Ready'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('ride theme uses shared axis route transitions for every platform', () {
    final theme=rideThemeData(Brightness.dark);
    for(final platform in TargetPlatform.values) {
      expect(theme.pageTransitionsTheme.builders[platform], isA<WsSharedAxisPageTransitionsBuilder>());
    }
  });
}
