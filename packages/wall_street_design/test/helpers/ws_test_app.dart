import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wall_street_design/wall_street_design.dart';

// One theme instance per brightness for every pump: a new ThemeData would start MaterialApp's theme animation.
final Map<Brightness, ThemeData> _themes = {for (final b in Brightness.values) b: wsThemeData(b)};

/// The padding behaviour tests put around the widget under test.
const EdgeInsets wsTestPadding = EdgeInsets.all(24);

/// Hosts [child] in a Wall Street themed app for behaviour tests.
///
/// [padding] and [alignment] place [child] in the Scaffold body. [mediaSize] is the screen size
/// the page sees (routes pushed above it see the test view). [reduceMotion] sets
/// `MediaQuery.disableAnimations` and [textDirection] applies to every route.
Widget wsTestApp(
  Widget child, {
  Brightness brightness = Brightness.light,
  ThemeData? theme,
  EdgeInsetsGeometry padding = wsTestPadding,
  AlignmentGeometry? alignment,
  Size? mediaSize,
  bool reduceMotion = false,
  TextDirection textDirection = TextDirection.ltr,
}) {
  Widget body = alignment == null ? child : Align(alignment: alignment, child: child);
  if (padding != EdgeInsets.zero) body = Padding(padding: padding, child: body);
  Widget home = Scaffold(body: body);
  if (mediaSize != null) home = MediaQuery(data: MediaQueryData(size: mediaSize), child: home);
  return MaterialApp(
    theme: theme ?? wsTestTheme(brightness),
    builder: (context, app) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
      child: Directionality(textDirection: textDirection, child: app!),
    ),
    home: home,
  );
}

/// The theme [wsTestApp] uses for [brightness]; the same instance on every call.
ThemeData wsTestTheme([Brightness brightness = Brightness.light]) => _themes[brightness]!;

/// The semantic colors [wsTestApp] provides for [brightness].
WsColors wsTestColors([Brightness brightness = Brightness.light]) => wsTestTheme(brightness).extension<WsThemeExt>()!.colors;

/// Sets the test view to [size] logical pixels and restores it when the test ends.
void wsSetViewSize(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
}

/// Expects [finder]'s hit area to be at least [wsMinTapTarget] in each dimension.
void expectWsTapTarget(WidgetTester tester, Finder finder) {
  final size = tester.getSize(finder);
  expect(size.width, greaterThanOrEqualTo(wsMinTapTarget), reason: 'tap target width');
  expect(size.height, greaterThanOrEqualTo(wsMinTapTarget), reason: 'tap target height');
}

/// The combined opacity the [FadeTransition]s above [finder] apply to it.
double wsFadeOf(WidgetTester tester, Finder finder) =>
    tester.widgetList<FadeTransition>(find.ancestor(of: finder, matching: find.byType(FadeTransition))).fold(1.0, (a, w) => a * w.opacity.value);

/// The combined translation the [Transform]s above [finder] apply to it.
Offset wsShiftOf(WidgetTester tester, Finder finder) =>
    tester.widgetList<Transform>(find.ancestor(of: finder, matching: find.byType(Transform))).fold(Offset.zero, (a, w) {
      final v = w.transform.getTranslation();
      return a + Offset(v.x, v.y);
    });

/// The combined scale the [ScaleTransition]s above [finder] apply to it.
double wsScaleOf(WidgetTester tester, Finder finder) =>
    tester.widgetList<ScaleTransition>(find.ancestor(of: finder, matching: find.byType(ScaleTransition))).fold(1.0, (a, w) => a * w.scale.value);
