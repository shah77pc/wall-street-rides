import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wall_street_design/wall_street_design.dart';

import '../helpers/ws_golden.dart';
import '../helpers/ws_test_app.dart';

void main() {
  group('contrast', () {
    test('body text roles meet 4.5:1 on secondary backgrounds in both themes', () {
      for (final c in [WsColors.dark, WsColors.light]) {
        for (final fg in [c.contentPrimary, c.contentSecondary, c.contentTertiary, c.contentAccent]) {
          expect(contrastRatio(fg, c.backgroundSecondary), greaterThanOrEqualTo(4.5));
        }
        expect(contrastRatio(c.contentOnAccent, c.accent), greaterThanOrEqualTo(4.5));
      }
    });

    test('status colors stay legible on their subtle fills in both themes', () {
      // Banner and field text sits in the status color on its own -subtle fill. The subtle fills
      // are translucent, so they render over the surface they sit on (background-secondary here).
      // Regression guard: dark negative was 4.40:1 before negative was brightened to clear 4.5:1.
      for (final theme in {'dark': WsColors.dark, 'light': WsColors.light}.entries) {
        final c = theme.value;
        final pairs = {
          'positive': (c.positive, c.positiveSubtle),
          'warning': (c.warning, c.warningSubtle),
          'negative': (c.negative, c.negativeSubtle),
        };
        for (final e in pairs.entries) {
          final ground = Color.alphaBlend(e.value.$2, c.backgroundSecondary);
          expect(contrastRatio(e.value.$1, ground), greaterThanOrEqualTo(4.5), reason: '${e.key} on its subtle fill, ${theme.key}');
        }
      }
    });

    test('morph keeps on-accent and accent text readable for any design color', () {
      const designs = [Color(0xFFFFD60A), Color(0xFF14B88A), Color(0xFFE2557A), Color(0xFF1B1B1B), Color(0xFFF2F2F2), Color(0xFF7C5CFF)];
      for (final b in Brightness.values) {
        final base = b == Brightness.dark ? WsColors.dark : WsColors.light;
        for (final d in designs) {
          final m = wsMorphColors(base, d, b);
          expect(contrastRatio(m.contentOnAccent, m.accent), greaterThanOrEqualTo(4.5), reason: '$d on-accent $b');
          expect(contrastRatio(m.contentAccent, m.backgroundSecondary), greaterThanOrEqualTo(4.5), reason: '$d text $b');
        }
      }
    });

    testWidgets('every tone keeps 4.5:1 on its fills, inside a morph scope too', (t) async {
      const designs = [null, Color(0xFFFFD60A), Color(0xFF14B88A), Color(0xFFE2557A), Color(0xFF1B1B1B), Color(0xFFF2F2F2), Color(0xFF7C5CFF)];
      final failures = <String>[];
      for (final b in Brightness.values) {
        for (final d in designs) {
          late BuildContext ctx;
          await t.pumpWidget(Theme(data: wsThemeData(b), child: WsMorphScope(color: d, child: Builder(builder: (context) {
            ctx = context;
            return const SizedBox();
          }))));
          await t.pumpAndSettle();
          final c = ctx.ws;
          for (final tone in WsTone.values) {
            final tc = wsToneColors(ctx, tone);
            final ground = Color.alphaBlend(tc.background, c.backgroundSecondary);
            final subtle = contrastRatio(tc.foreground, ground), solid = contrastRatio(tc.onSolid, tc.solid);
            if (subtle < 4.5) failures.add('$tone on its subtle fill, $d $b: ${subtle.toStringAsFixed(2)}');
            if (solid < 4.5) failures.add('$tone on its solid fill, $d $b: ${solid.toStringAsFixed(2)}');
          }
        }
      }
      expect(failures, isEmpty);
    });
  });

  group('server colors', () {
    test('fromTokens overrides named roles, ignores unknown keys and keeps the rest', () {
      final c = WsColors.fromTokens(const {'content-primary': 0xFF101820, 'not-a-token': 0xFFFF0000}, fallback: WsColors.light);
      expect(c.contentPrimary, const Color(0xFF101820));
      expect(c.backgroundPrimary, WsColors.light.backgroundPrimary);
      expect(WsColors.fromTokens(const {}, fallback: WsColors.dark), WsColors.dark);
    });

    test('wsThemeData uses the override as its base, and morph plus contrast still apply on top', () {
      final server = WsColors.fromTokens(const {'content-primary': 0xFF101820, 'background-secondary': 0xFFFAF7F2}, fallback: WsColors.light);
      final plain = wsThemeData(Brightness.light, colors: server).extension<WsThemeExt>()!;
      expect(plain.colors.contentPrimary, const Color(0xFF101820));
      expect(plain.base, server);
      const design = Color(0xFFFFD60A);
      final morphed = wsThemeData(Brightness.light, colors: server, morph: design).extension<WsThemeExt>()!;
      expect(morphed.colors.contentPrimary, const Color(0xFF101820), reason: 'the morph leaves non-accent roles alone');
      expect(morphed.colors.accent, design);
      expect(contrastRatio(morphed.colors.contentAccent, morphed.colors.backgroundSecondary), greaterThanOrEqualTo(4.5));
      expect(contrastRatio(morphed.colors.contentOnAccent, morphed.colors.accent), greaterThanOrEqualTo(4.5));
      expect(wsThemeData(Brightness.dark).extension<WsThemeExt>()!.colors, WsColors.dark, reason: 'defaults unchanged');
    });

    testWidgets('WsTheme passes the palette for its brightness and WsMorphScope morphs from it', (t) async {
      final dark = WsColors.fromTokens(const {'content-primary': 0xFFF5F0E6}, fallback: WsColors.dark);
      late WsColors seen, scoped;
      await t.pumpWidget(WsTheme(
        darkColors: dark,
        lightColors: WsColors.light,
        child: Builder(builder: (context) {
          seen = context.ws;
          return WsMorphScope(color: const Color(0xFF2F5D50), child: Builder(builder: (context) {
            scoped = context.ws;
            return const SizedBox();
          }));
        }),
      ));
      await t.pumpAndSettle();
      expect(seen.contentPrimary, const Color(0xFFF5F0E6));
      expect(scoped.contentPrimary, const Color(0xFFF5F0E6));
      expect(scoped.accent, const Color(0xFF2F5D50));
    });

    testWidgets('WsMorphScope keeps the app\'s own theme extensions', (t) async {
      late ThemeData scoped;
      final data = wsThemeData(Brightness.dark).copyWith(extensions: [...wsThemeData(Brightness.dark).extensions.values, const _AppExt()]);
      await t.pumpWidget(Theme(data: data, child: WsMorphScope(color: const Color(0xFF2F5D50), child: Builder(builder: (context) {
        scoped = Theme.of(context);
        return const SizedBox();
      }))));
      await t.pumpAndSettle();
      expect(scoped.extension<_AppExt>(), isNotNull);
      expect(scoped.extension<WsThemeExt>()!.colors.accent, const Color(0xFF2F5D50));
    });

    test('WsThemeExt fades shadows across a light/dark switch', () {
      final dark = wsThemeData(Brightness.dark).extension<WsThemeExt>()!, light = wsThemeData(Brightness.light).extension<WsThemeExt>()!;
      final mid = dark.lerp(light, 0.25).shadows.s500.single.color;
      expect(mid, isNot(WsShadows.dark.s500.single.color));
      expect(mid, isNot(WsShadows.light.s500.single.color));
      expect(identical(dark.lerp(light, 1).shadows, WsShadows.light), isTrue);
    });
  });

  testWidgets('WsPressable stays one labeled tap node when it keeps its children', (t) async {
    final handle = t.ensureSemantics();
    var long = 0;
    await t.pumpWidget(wsTestApp(
      WsPressable(
        onPressed: () {},
        onLongPress: () => long++,
        semanticLabel: 'Linen wrap dress',
        builder: (context, s) => const Text(r'Linen wrap dress, $64'),
      ),
      padding: EdgeInsets.zero,
      alignment: Alignment.center,
    ));
    await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
    expect(find.semantics.byAction(SemanticsAction.tap), findsOne);
    final node = find.semantics.byAction(SemanticsAction.longPress);
    expect(node, findsOne);
    t.semantics.longPress(node);
    expect(long, 1);
    handle.dispose();
  });

  group('interaction', () {
    test('wsTapTargetSize defaults to wsMinTapTarget square', () {
      expect(wsTapTargetSize(null), const Size.square(wsMinTapTarget));
      expect(wsTapTargetSize(56), const Size.square(56));
    });

    testWidgets('WsPressable grows its hit area to minSize around a smaller visual', (t) async {
      await t.pumpWidget(wsTestApp(
        WsPressable(onPressed: () {}, semanticLabel: 'Wishlist', builder: (context, s) => const SizedBox.square(dimension: 16)),
        padding: EdgeInsets.zero,
        alignment: Alignment.center,
      ));
      expectWsTapTarget(t, find.byType(WsPressable));
      await t.pumpWidget(wsTestApp(
        WsPressable(onPressed: () {}, semanticLabel: 'Wishlist', minSize: wsTapTargetSize(64), builder: (context, s) => const SizedBox.square(dimension: 16)),
        padding: EdgeInsets.zero,
        alignment: Alignment.center,
      ));
      expect(t.getSize(find.byType(WsPressable)), const Size.square(64));
    });

    testWidgets('a disabled WsPressable ignores taps and keys and reports enabled:false', (t) async {
      final handle = t.ensureSemantics();
      final states = <WsInteraction>[];
      await t.pumpWidget(wsTestApp(
        WsPressable(
          builder: (context, s) {
            states.add(s);
            return const Text('Sold out');
          },
        ),
        padding: EdgeInsets.zero,
        alignment: Alignment.center,
      ));
      expect(states.last.enabled, isFalse);
      await t.tap(find.text('Sold out'), warnIfMissed: false);
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      expect(FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<WsPressable>(), isNull, reason: 'not in the Tab order');
      expect(states.last.focused, isFalse);
      expect(t.getSemantics(find.bySemanticsLabel('Sold out')), isSemantics(label: 'Sold out', isButton: true, hasEnabledState: true, isEnabled: false, hasTapAction: false, hasFocusAction: false));
      handle.dispose();
    });
  });

  group('WsMorphController', () {
    testWidgets('debounces requests and applies only the latest', (t) async {
      final morph = WsMorphController();
      addTearDown(morph.dispose);
      const a = Color(0xFF2F5D50), b = Color(0xFFD8B4A0);
      morph.request(a);
      await t.pump(WsMorphController.debounce ~/ 2);
      morph.request(b);
      await t.pump(WsMorphController.debounce ~/ 2);
      expect(morph.value, isNull, reason: 'the newer request restarts the wait');
      await t.pump(WsMorphController.debounce);
      expect(morph.value, b);
    });

    testWidgets('a zero or negative delay applies at once and cancels a pending request', (t) async {
      final morph = WsMorphController();
      addTearDown(morph.dispose);
      const a = Color(0xFF2F5D50), b = Color(0xFFD8B4A0);
      morph.request(a);
      morph.request(b, delay: const Duration(milliseconds: -50));
      expect(morph.value, b);
      await t.pump(WsMorphController.debounce * 2);
      expect(morph.value, b, reason: 'the cancelled request never lands');
      morph.request(null, delay: Duration.zero);
      expect(morph.value, isNull);
    });

    testWidgets('a request after dispose is ignored', (t) async {
      final morph = WsMorphController()..dispose();
      morph.request(const Color(0xFF2F5D50));
      morph.request(null, delay: Duration.zero);
      await t.pump(WsMorphController.debounce * 2);
    });
  });

  testWidgets('WsRovingFocus keeps focus in the group when the focused option is removed', (t) async {
    Widget app(int n) => wsTestApp(_Roving(count: n), padding: EdgeInsets.zero, alignment: Alignment.center);
    await t.pumpWidget(app(3));
    final state = t.state<_RovingState>(find.byType(_Roving));
    state.focusNodes[2].requestFocus();
    await t.pump();
    await t.pumpWidget(app(2));
    await t.pump();
    expect(state.focusNodes.length, 2);
    expect(state.focusNodes[1].hasFocus, isTrue);
  });

  group('typography', () {
    test('wsThemeData defaults to bundled Inter and keeps Inter Tight on display styles', () {
      for (final b in Brightness.values) {
        final t = wsThemeData(b).textTheme;
        expect(t.bodyMedium!.fontFamily, 'packages/wall_street_design/Inter');
        expect(t.labelLarge!.fontFamily, 'packages/wall_street_design/Inter');
        expect(t.displayLarge!.fontFamily, 'packages/wall_street_design/InterTight');
      }
    });

    testWidgets('unstyled Text uses Inter, never Roboto', (t) async {
      late TextStyle style;
      await t.pumpWidget(MaterialApp(theme: wsThemeData(Brightness.dark), home: Builder(builder: (context) {
        style = DefaultTextStyle.of(context).style;
        return const Text('x');
      })));
      expect(style.fontFamily, isNot(contains('Roboto')));
      final themed = Theme.of(t.element(find.text('x'))).textTheme.bodyMedium!;
      expect(themed.fontFamily, 'packages/wall_street_design/Inter');
    });

    test('every WsType style names a bundled family with the package prefix and an unprefixed system fallback', () {
      const prefix = 'packages/${WsType.package}/';
      const bundled = {'Inter', 'InterTight', 'IBMPlexMono'};
      expect(WsType.styles, hasLength(19));
      for (final e in WsType.styles.entries) {
        final family = e.value.fontFamily!;
        expect(family, startsWith(prefix), reason: '${e.key} would fall back to Roboto in the app');
        expect(bundled, contains(family.substring(prefix.length)), reason: e.key);
        expect(e.value.fontFamilyFallback, isNotEmpty, reason: '${e.key}: non-Latin text would show tofu');
        expect(e.value.fontFamilyFallback!.where((f) => f.startsWith('packages/')), isEmpty, reason: '${e.key}: system fallbacks must stay unprefixed');
        final copied = e.value.copyWith(color: const Color(0xFF000000));
        expect(copied.fontFamily, family, reason: '${e.key}: copyWith keeps the family');
        expect(copied.fontFamilyFallback, e.value.fontFamilyFallback, reason: '${e.key}: copyWith keeps the fallback');
      }
    });

    test('weights, tracking and tabular figures follow DESIGN_SYSTEM.md', () {
      for (final e in WsType.styles.entries) {
        final s = e.value, k = e.key;
        if (k.startsWith('display-')) {
          expect(s.fontFamily, endsWith('/InterTight'), reason: k);
          expect(s.fontWeight, FontWeight.w800, reason: k);
          expect(s.letterSpacing, lessThan(0), reason: '$k: display is tightly tracked');
          expect(s.height, lessThan(1.2), reason: '$k: display leading is tight');
        } else if (k.startsWith('heading-') || k.startsWith('eta-') || k == 'label-caps') {
          expect(s.fontWeight, FontWeight.w600, reason: k);
        } else if (k.startsWith('label-')) {
          expect(s.fontWeight, FontWeight.w500, reason: k);
        } else if (k.startsWith('paragraph-')) {
          expect(s.fontWeight, FontWeight.w400, reason: k);
        } else if (k.startsWith('mono-')) {
          expect(s.fontFamily, endsWith('/IBMPlexMono'), reason: k);
          expect(s.fontWeight, FontWeight.w500, reason: k);
        }
        final tabular = s.fontFeatures?.contains(const FontFeature.tabularFigures()) ?? false;
        expect(tabular, k.startsWith('eta-') || k.startsWith('mono-'), reason: '$k tabular figures');
      }
    });

    testWidgets('the theme default text carries the unprefixed system fallback', (t) async {
      late TextStyle style;
      // Material (as under every Scaffold) is what applies the theme's bodyMedium as DefaultTextStyle.
      await t.pumpWidget(MaterialApp(theme: wsThemeData(Brightness.light), home: Material(child: Builder(builder: (context) {
        style = DefaultTextStyle.of(context).style;
        return const SizedBox();
      }))));
      expect(style.fontFamily, 'packages/wall_street_design/Inter');
      expect(style.fontFamilyFallback, WsType.sansFallback);
      expect(wsThemeData(Brightness.dark).textTheme.bodyMedium!.fontFamilyFallback, WsType.sansFallback);
      expect(wsThemeData(Brightness.dark).textTheme.displayLarge!.fontFamily, 'packages/wall_street_design/InterTight');
    });

    test('mono styles ask only for the bundled 500 weight, and every style sets a matching wght axis', () {
      final all = [
        WsType.displayLarge, WsType.displayMedium, WsType.displaySmall, WsType.etaLarge, WsType.etaSmall,
        WsType.headingXlarge, WsType.headingLarge, WsType.headingMedium, WsType.headingSmall,
        WsType.labelLarge, WsType.labelMedium, WsType.labelSmall, WsType.labelCaps,
        WsType.paragraphLarge, WsType.paragraphMedium, WsType.paragraphSmall, WsType.paragraphXsmall,
        WsType.monoMedium, WsType.monoSmall,
      ];
      for (final s in all) {
        final wght = s.fontVariations!.singleWhere((v) => v.axis == 'wght').value;
        expect(wght, s.fontWeight!.value.toDouble(), reason: '${s.fontFamily} ${s.fontWeight}');
        if (s.fontFamily!.endsWith('IBMPlexMono')) expect(s.fontWeight, FontWeight.w500);
      }
    });
  });

  test('OKLCH lerp hits its endpoints', () {
    const a = Color(0xFFE11900), b = Color(0xFF06C167);
    expect(lerpOklch(a, b, 0), a);
    expect(lerpOklch(a, b, 1), b);
    final mid = lerpOklch(a, b, 0.5);
    expect(relativeLuminance(mid), greaterThan(0.1), reason: 'red to green should not pass through dark brown');
  });

  testWidgets('foundation golden: type scale and color roles', (tester) async {
    await wsGolden(tester, 'foundation_type', (context) {
      final c = context.ws;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Arriving Thursday', style: WsType.displaySmall.copyWith(color: c.contentPrimary)),
          Text('2 d 4 h', style: WsType.etaLarge.copyWith(color: c.contentAccent)),
          Text('Trending near you', style: WsType.headingMedium.copyWith(color: c.contentPrimary)),
          Text('Left the Los Angeles sort facility', style: WsType.paragraphMedium.copyWith(color: c.contentSecondary)),
          Text('ESTIMATED LOCATION', style: WsType.labelCaps.copyWith(color: c.contentSecondary)),
          Text('9400 1112 0202 6834 5129 05', style: WsType.monoMedium.copyWith(color: c.contentPrimary)),
          const SizedBox(height: WsSpace.s300),
          Row(children: [
            for (final col in [c.accent, c.positive, c.warning, c.negative, c.info])
              Container(width: 40, height: 40, margin: const EdgeInsets.only(right: WsSpace.s200), decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(WsRadius.r200))),
            Icon(Icons.local_shipping_rounded, color: c.contentPrimary),
          ]),
        ],
      );
    }, size: const Size(520, 360));
  });
}

class _AppExt extends ThemeExtension<_AppExt> {
  const _AppExt();
  @override
  _AppExt copyWith() => this;
  @override
  _AppExt lerp(covariant _AppExt? other, double t) => this;
}

class _Roving extends StatefulWidget {
  const _Roving({required this.count});
  final int count;
  @override
  State<_Roving> createState() => _RovingState();
}

class _RovingState extends State<_Roving> with WsRovingFocus<_Roving> {
  @override
  Widget build(BuildContext context) {
    syncFocusNodes(widget.count);
    syncTabStop(0);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (var i = 0; i < widget.count; i++)
        WsPressable(focusNode: focusNodes[i], onPressed: () {}, semanticLabel: 'Slot $i', builder: (context, s) => Text('Slot $i')),
    ]);
  }
}
