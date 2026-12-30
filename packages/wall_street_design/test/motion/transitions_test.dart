import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wall_street_design/wall_street_design.dart';

import '../helpers/ws_test_app.dart';

Widget _host(Widget child, {bool reduce = false, ThemeData? theme}) =>
    wsTestApp(child, theme: theme, padding: EdgeInsets.zero, alignment: Alignment.topLeft, reduceMotion: reduce);

// Vertical slide in fractions of the page height; enter and exit slides add up.
double _slide(WidgetTester t, Finder f) =>
    t.widgetList<SlideTransition>(find.ancestor(of: f, matching: find.byType(SlideTransition))).fold(0.0, (a, w) => a + w.position.value.dy);

double _late(double p) => const Interval(WsMotion.handoff, 1, curve: WsEasing.standard).transform(p);
double _early(double p) => 1 - const Interval(0, WsMotion.handoff, curve: WsEasing.standard).transform(p);

class _Page extends StatelessWidget {
  const _Page(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => SizedBox.expand(child: Align(alignment: Alignment.topLeft, child: Text(title)));
}

void main() {
  group('route builders interpolate', () {
    // Each frame mounts afresh: a transition keeps following the animation object it started with.
    Future<void> frame(WidgetTester t, RouteTransitionsBuilder builder, {double primary = 1, double secondary = 0, bool reduce = false}) => t.pumpWidget(_host(
          SizedBox(
            key: UniqueKey(),
            width: 300,
            height: 200,
            child: Builder(builder: (c) => builder(c, AlwaysStoppedAnimation(primary), AlwaysStoppedAnimation(secondary), const _Page('Page'))),
          ),
          reduce: reduce,
        ));
    final page = find.text('Page');

    testWidgets('shared axis X: arrives from 24px with the hand-off, leaves toward the start', (t) async {
      for (final p in [0.0, 0.25, 0.5, 0.75, 1.0]) {
        await frame(t, wsSharedAxisTransition, primary: p);
        expect(wsFadeOf(t, page), closeTo(_late(p), 1e-9), reason: 'opacity at $p');
        expect(wsShiftOf(t, page).dx, closeTo(WsMotion.axisDistance * (1 - WsEasing.standard.transform(p)), 1e-6), reason: 'shift at $p');
      }
      // The page underneath while another is pushed on top of it.
      for (final s in [0.0, 0.5, 1.0]) {
        await frame(t, wsSharedAxisTransition, secondary: s);
        expect(wsFadeOf(t, page), closeTo(_early(s), 1e-9), reason: 'covered opacity at $s');
        expect(wsShiftOf(t, page).dx, closeTo(-WsMotion.axisDistance * WsEasing.standard.transform(s), 1e-6), reason: 'covered shift at $s');
      }
    });

    testWidgets('shared axis Y and Z, and the reverse flag', (t) async {
      await frame(t, (c, a, s, child) => wsSharedAxisTransition(c, a, s, child, axis: WsSharedAxis.y), primary: 0.5);
      expect(wsShiftOf(t, page).dy, closeTo(WsMotion.axisDistance * (1 - WsEasing.standard.transform(0.5)), 1e-6));
      expect(wsShiftOf(t, page).dx, 0);
      await frame(t, (c, a, s, child) => wsSharedAxisTransition(c, a, s, child, axis: WsSharedAxis.z), primary: 0.5);
      expect(wsScaleOf(t, page), closeTo(WsMotion.scaleFrom + (1 - WsMotion.scaleFrom) * WsEasing.standard.transform(0.5), 1e-6));
      await frame(t, (c, a, s, child) => wsSharedAxisTransition(c, a, s, child, reverse: true), primary: 0.5);
      expect(wsShiftOf(t, page).dx, lessThan(0), reason: 'a push that goes back arrives from the start side');
    });

    testWidgets('fade-through: fades in after the hand-off and settles from 98%', (t) async {
      for (final p in [0.0, 0.35, 0.6, 1.0]) {
        await frame(t, wsFadeThroughTransition, primary: p);
        expect(wsFadeOf(t, page), closeTo(_late(p), 1e-9));
        expect(wsScaleOf(t, page), closeTo(WsMotion.fadeThroughScale + (1 - WsMotion.fadeThroughScale) * _late(p), 1e-9));
        expect(wsShiftOf(t, page), Offset.zero);
      }
      await frame(t, wsFadeThroughTransition, secondary: 0.2);
      expect(wsFadeOf(t, page), closeTo(_early(0.2), 1e-9));
    });

    testWidgets('pages sit on an opaque background-primary fill', (t) async {
      await frame(t, wsFadeThroughTransition, secondary: 0.5);
      final fills = t.widgetList<ColoredBox>(find.ancestor(of: page, matching: find.byType(ColoredBox))).map((b) => b.color);
      expect(fills, contains(WsColors.light.backgroundPrimary));
      await frame(t, wsSheetRiseTransition, primary: 0.5);
      final boxes = t.widgetList<DecoratedBox>(find.ancestor(of: page, matching: find.byType(DecoratedBox))).map((b) => b.decoration).whereType<BoxDecoration>();
      expect(boxes.any((d) => d.color == WsColors.light.backgroundPrimary && d.boxShadow == WsShadows.light.s600), isTrue);
    });

    testWidgets('sheet rise follows easing-sheet', (t) async {
      for (final p in [0.0, 0.5, 1.0]) {
        await frame(t, wsSheetRiseTransition, primary: p);
        expect(_slide(t, page), closeTo(1 - WsEasing.sheet.transform(p), 1e-9));
      }
    });

    testWidgets('reduced motion: no movement, a fade over the first duration-instant', (t) async {
      final share = WsDuration.instant.inMicroseconds / WsMotion.sharedAxis.duration.inMicroseconds;
      for (final builder in <RouteTransitionsBuilder>[wsSharedAxisTransition, wsFadeThroughTransition, wsSheetRiseTransition]) {
        await frame(t, builder, primary: share / 2, reduce: true);
        expect(wsShiftOf(t, page), Offset.zero);
        expect(wsScaleOf(t, page), 1);
        expect(_slide(t, page), 0);
        expect(wsFadeOf(t, page), inExclusiveRange(0, 1));
        await frame(t, builder, primary: 0.4, reduce: true);
        expect(wsFadeOf(t, page), 1, reason: 'done by duration-instant');
      }
    });
  });

  group('in a navigator', () {
    late GlobalKey<NavigatorState> nav;
    // The home page is a shared-axis WsPageRoute; pages of other kinds hand it their own move.
    Future<void> mount(WidgetTester t, {bool reduce = false}) async {
      nav = GlobalKey<NavigatorState>();
      await t.pumpWidget(_host(
        SizedBox(
          width: 300,
          height: 200,
          child: HeroControllerScope.none(child: Navigator(key: nav, onGenerateRoute: (_) => WsPageRoute<void>(builder: (_) => const _Page('Home')))),
        ),
        reduce: reduce,
      ));
    }

    void push(String title, WsPageTransition transition) => nav.currentState!.push(WsPageRoute<void>(transition: transition, builder: (_) => _Page(title)));

    testWidgets('shared axis: push moves forward, pop moves back', (t) async {
      await mount(t);
      push('Trail runner 2', WsPageTransition.sharedAxisX);
      await t.pump();
      await t.pump(const Duration(milliseconds: 150));
      expect(wsShiftOf(t, find.text('Trail runner 2')).dx, inExclusiveRange(0, WsMotion.axisDistance), reason: 'arrives from the end side');
      expect(wsShiftOf(t, find.text('Home')).dx, lessThan(0), reason: 'the covered page moves toward the start');
      await t.pump(const Duration(milliseconds: 151));
      expect(find.text('Home'), findsNothing, reason: 'covered page is offstage once the push ends');
      nav.currentState!.pop();
      await t.pump();
      await t.pump(const Duration(milliseconds: 150));
      expect(wsShiftOf(t, find.text('Trail runner 2')).dx, greaterThan(0), reason: 'popped page leaves toward the end');
      expect(wsShiftOf(t, find.text('Home')).dx, lessThan(0), reason: 'returning page comes from the start side');
      expect(wsFadeOf(t, find.text('Trail runner 2')), 0, reason: 'gone by the hand-off');
      await t.pump(const Duration(milliseconds: 151));
      expect(find.text('Trail runner 2'), findsNothing);
      expect(wsShiftOf(t, find.text('Home')), Offset.zero);
    });

    testWidgets('fade-through hands off at 35%, and the shared-axis page below follows it', (t) async {
      await mount(t);
      push('Orders', WsPageTransition.fadeThrough);
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));
      expect(wsFadeOf(t, find.text('Home')), inExclusiveRange(0, 1), reason: 'the page below fades through, it does not slide');
      expect(wsShiftOf(t, find.text('Home')), Offset.zero);
      await t.pump(const Duration(milliseconds: 55));
      expect(wsFadeOf(t, find.text('Orders')), closeTo(0, 1e-9));
      expect(wsFadeOf(t, find.text('Home')), closeTo(0, 1e-9));
      await t.pump(const Duration(milliseconds: 196));
      expect(wsFadeOf(t, find.text('Orders')), 1);
    });

    testWidgets('sheet rise: up in duration-sheet, away in duration-fast on easing-exit; the page below stays still', (t) async {
      await mount(t);
      push('Your bag', WsPageTransition.sheetRise);
      double dy() => _slide(t, find.text('Your bag'));
      await t.pump();
      expect(dy(), 1);
      await t.pump(const Duration(milliseconds: 140));
      expect(dy(), closeTo(1 - WsEasing.sheet.transform(0.5), 1e-6));
      expect(wsShiftOf(t, find.text('Home')), Offset.zero, reason: 'the page below stays still');
      expect(wsFadeOf(t, find.text('Home')), 1);
      await t.pump(const Duration(milliseconds: 141));
      expect(dy(), 0);
      nav.currentState!.pop();
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(dy(), closeTo(WsEasing.exit.transform(0.5), 1e-6), reason: 'accelerates away');
      await t.pump(const Duration(milliseconds: 101));
      expect(find.text('Your bag'), findsNothing);
    });

    testWidgets('function builders work in any route when both pages use them', (t) async {
      final key = GlobalKey<NavigatorState>();
      PageRouteBuilder<void> route(String title) => PageRouteBuilder<void>(
            pageBuilder: (_, _, _) => _Page(title),
            transitionDuration: WsMotion.sharedAxis.duration,
            reverseTransitionDuration: WsMotion.sharedAxis.exitDuration,
            transitionsBuilder: wsSharedAxisTransition,
          );
      await t.pumpWidget(_host(SizedBox(width: 300, height: 200, child: HeroControllerScope.none(child: Navigator(key: key, onGenerateRoute: (_) => route('Home'))))));
      key.currentState!.push(route('Size guide'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 150));
      expect(wsShiftOf(t, find.text('Size guide')).dx, greaterThan(0));
      expect(wsShiftOf(t, find.text('Home')).dx, lessThan(0));
    });

    testWidgets('WsTransitionPage plays its transition in a declarative navigator', (t) async {
      Widget pages(List<Page<void>> pages) => _host(SizedBox(
            width: 300,
            height: 200,
            child: HeroControllerScope.none(child: Navigator(pages: pages, onDidRemovePage: (_) {})),
          ));
      const home = WsTransitionPage<void>(key: ValueKey('home'), child: _Page('Home'));
      await t.pumpWidget(pages(const [home]));
      await t.pumpWidget(pages(const [home, WsTransitionPage<void>(key: ValueKey('bag'), transition: WsPageTransition.sheetRise, child: _Page('Your bag'))]));
      await t.pump(const Duration(milliseconds: 140));
      expect(_slide(t, find.text('Your bag')), closeTo(1 - WsEasing.sheet.transform(0.5), 1e-6));
      await t.pump(const Duration(milliseconds: 141));
      expect(t.hasRunningAnimations, isFalse);
      // The navigator updates the page in place; the route shows the new child.
      await t.pumpWidget(pages(const [home, WsTransitionPage<void>(key: ValueKey('bag'), transition: WsPageTransition.sheetRise, child: _Page('Your bag (2)'))]));
      expect(find.text('Your bag (2)'), findsOneWidget);
    });

    testWidgets('reduced motion: pages fade in place', (t) async {
      await mount(t, reduce: true);
      push('Trail runner 2', WsPageTransition.sharedAxisX);
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));
      expect(wsShiftOf(t, find.text('Trail runner 2')), Offset.zero);
      expect(wsFadeOf(t, find.text('Trail runner 2')), inExclusiveRange(0, 1));
      await t.pump(const Duration(milliseconds: 51));
      expect(wsFadeOf(t, find.text('Trail runner 2')), 1);
    });

    testWidgets('PageTransitionsBuilders carry matching durations into MaterialPageRoute', (t) async {
      expect(const WsSharedAxisPageTransitionsBuilder().transitionDuration, WsDuration.moderate);
      expect(const WsFadeThroughPageTransitionsBuilder().reverseTransitionDuration, WsDuration.moderate);
      expect(const WsSheetRisePageTransitionsBuilder().transitionDuration, WsDuration.sheet);
      expect(const WsSheetRisePageTransitionsBuilder().reverseTransitionDuration, WsDuration.fast);
      final theme = wsTestTheme().copyWith(
        pageTransitionsTheme: const PageTransitionsTheme(builders: {
          TargetPlatform.android: WsSharedAxisPageTransitionsBuilder(),
          TargetPlatform.iOS: WsSharedAxisPageTransitionsBuilder(),
          TargetPlatform.windows: WsSharedAxisPageTransitionsBuilder(),
        }),
      );
      final key = GlobalKey<NavigatorState>();
      await t.pumpWidget(MaterialApp(theme: theme, navigatorKey: key, home: const _Page('Home')));
      key.currentState!.push(MaterialPageRoute<void>(builder: (_) => const _Page('Account')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 150));
      expect(wsShiftOf(t, find.text('Account')).dx, inExclusiveRange(0, WsMotion.axisDistance));
      await t.pump(const Duration(milliseconds: 151));
      expect(t.hasRunningAnimations, isFalse);
      expect(wsShiftOf(t, find.text('Account')), Offset.zero);
    });
  });
}
