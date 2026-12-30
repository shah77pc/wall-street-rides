import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wall_street_design/src/motion/motion_gallery.dart';
import 'package:wall_street_design/wall_street_design.dart';

import '../helpers/ws_golden.dart';
import '../helpers/ws_test_app.dart';
import 'filmstrip.dart';

class _Note extends StatelessWidget {
  const _Note(this.icon, this.title, this.body);

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    return Container(
      width: 156,
      padding: const EdgeInsets.all(WsSpace.s200),
      decoration: BoxDecoration(color: c.backgroundSecondary, borderRadius: BorderRadius.circular(WsRadius.r300), boxShadow: context.wsShadows.s400),
      child: Row(children: [
        Icon(icon, size: 20, color: c.contentPrimary),
        const SizedBox(width: WsSpace.s200),
        Expanded(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.labelSmall.copyWith(color: c.contentPrimary)),
            Text(body, maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.paragraphXsmall.copyWith(color: c.contentSecondary)),
          ]),
        ),
      ]),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step(this.title, this.body);

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: WsType.labelMedium.copyWith(color: c.contentPrimary)),
      Text(body, maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.paragraphXsmall.copyWith(color: c.contentSecondary)),
    ]);
  }
}

// A small page: a title and a few content bars of the given widths.
class _Page extends StatelessWidget {
  const _Page(this.title, this.bars);

  final String title;
  final List<double> bars;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    return Padding(
      padding: const EdgeInsets.all(WsSpace.s300),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: WsType.labelMedium.copyWith(color: c.contentPrimary)),
        const SizedBox(height: WsSpace.s200),
        for (final w in bars)
          Container(
            width: w,
            height: 10,
            margin: const EdgeInsets.only(bottom: WsSpace.s200),
            decoration: BoxDecoration(color: c.backgroundTertiary, borderRadius: BorderRadius.circular(WsRadius.r100)),
          ),
      ]),
    );
  }
}

const _home = _Page('Home', [120, 96, 72]);
const _product = _Page('Trail runner 2', [140, 60, 110]);
const _orders = _Page('Orders', [100, 100, 100]);
const _bag = _Page('Your bag', [130, 130, 80]);

// The home page is a shared-axis WsPageRoute; other kinds hand it their own move.
Widget _navigator(FilmCue cue) => HeroControllerScope.none(
      child: Navigator(key: cue.nav, onGenerateRoute: (_) => WsPageRoute<void>(builder: (_) => _home)),
    );

void _push(FilmCue cue, Widget page, WsPageTransition transition) => cue.nav.currentState!.push(WsPageRoute<void>(transition: transition, builder: (_) => page));

FilmStrip _switch(String title, String detail, WsSwitchKind kind, {bool reverse = false, bool reduce = false, Duration? duration}) => FilmStrip(
      title: title,
      detail: detail,
      duration: duration ?? (kind == WsSwitchKind.fade ? WsDuration.fast : WsDuration.moderate),
      reduce: reduce,
      cue: (c) => c.phase.value = 1,
      subject: (c) => Padding(
        padding: const EdgeInsets.all(WsSpace.s200),
        child: Builder(
          builder: (context) => Container(
            padding: const EdgeInsets.all(WsSpace.s300),
            decoration: BoxDecoration(color: context.ws.backgroundSecondary, borderRadius: BorderRadius.circular(WsRadius.r300)),
            child: ValueListenableBuilder<int>(
              valueListenable: c.phase,
              builder: (context, v, _) => WsSwitcher(
                switchKey: v,
                kind: kind,
                reverse: reverse,
                child: SizedBox(
                  width: double.infinity,
                  child: v == 0 ? const _Step('Address', '350 5th Ave, Apt 4B') : const _Step('Delivery', 'Standard, Thu Nov 13'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

FilmStrip _tick(String title, String detail, String from, String to, TextStyle style, {WsTickerMode mode = WsTickerMode.roll}) => FilmStrip(
      title: title,
      detail: detail,
      duration: WsDuration.number,
      cue: (c) => c.phase.value = 1,
      subject: (c) => Builder(
        builder: (context) => Center(
          child: ValueListenableBuilder<int>(
            valueListenable: c.phase,
            builder: (context, v, _) => WsNumberTicker(v == 0 ? from : to, mode: mode, style: style.copyWith(color: context.ws.contentPrimary)),
          ),
        ),
      ),
    );

Widget _tile(BuildContext context) {
  final c = context.ws;
  return Container(
    width: 136,
    padding: const EdgeInsets.all(WsSpace.s200),
    decoration: BoxDecoration(color: c.backgroundSecondary, borderRadius: BorderRadius.circular(WsRadius.r300), boxShadow: context.wsShadows.s400),
    child: Row(children: [
      Container(width: 40, height: 40, decoration: BoxDecoration(color: const Color(0xFFE2557A), borderRadius: BorderRadius.circular(WsRadius.r200))),
      const SizedBox(width: WsSpace.s200),
      Expanded(child: Text('Ribbed tank top', maxLines: 2, style: WsType.labelSmall.copyWith(color: c.contentPrimary))),
    ]),
  );
}

// A hairline at the tile's resting size, so the 98% press shows against it.
Widget _pressed(BuildContext context, Widget tile) => Stack(alignment: Alignment.center, children: [
      Container(
        width: 136,
        height: 56,
        decoration: BoxDecoration(border: Border.all(color: context.ws.contentTertiary), borderRadius: BorderRadius.circular(WsRadius.r300)),
      ),
      tile,
    ]);

void main() {
  testWidgets('filmstrip: WsAppear', (t) async {
    await filmstripGolden(t, 'motion_appear', [
      FilmStrip(
        title: 'WsAppear: fade up',
        detail: 'Enter: duration-moderate 300 ms, easing-enter, rises 8 px',
        duration: WsDuration.moderate,
        subject: (_) => const Center(child: WsAppear(child: _Note(Icons.shopping_bag_rounded, 'Added to bag', 'Trail runner 2'))),
      ),
      FilmStrip(
        title: 'WsAppear.scale: scale in',
        detail: 'Enter: duration-moderate 300 ms, easing-enter, from 96%',
        duration: WsDuration.moderate,
        subject: (_) => const Center(child: WsAppear.scale(child: _Note(Icons.check_circle_rounded, 'Order placed', 'Arriving Thursday'))),
      ),
      FilmStrip(
        title: 'WsAppear: exit',
        detail: 'Exit: duration-fast 200 ms, easing-exit, back down 8 px, never delayed',
        duration: WsDuration.fast,
        cue: (c) => c.phase.value = 1,
        subject: (c) => Center(
          child: ValueListenableBuilder<int>(
            valueListenable: c.phase,
            builder: (context, v, _) => WsAppear(animateOnMount: false, visible: v == 0, child: const _Note(Icons.undo_rounded, 'Removed from bag', 'Undo')),
          ),
        ),
      ),
      FilmStrip(
        title: 'WsAppear.scale under reduced motion',
        detail: 'Fade only: duration-instant 100 ms, no rise, no scale',
        duration: WsDuration.instant,
        reduce: true,
        subject: (_) => const Center(child: WsAppear.scale(child: _Note(Icons.check_circle_rounded, 'Order placed', 'Arriving Thursday'))),
      ),
    ]);
  });

  testWidgets('filmstrip: WsStagger', (t) async {
    await filmstripGolden(t, 'motion_stagger', [
      FilmStrip(
        title: 'WsStagger: eight rows',
        detail: 'duration-stagger 30 ms apart; rows 7 and 8 start with row 6; 450 ms in all',
        duration: WsMotion.staggerTotal(8),
        height: 144,
        subject: (_) => Builder(
          builder: (context) => Padding(
            padding: const EdgeInsets.all(WsSpace.s100),
            child: WsStagger(
              child: Column(
                children: WsStagger.items([
                  for (var i = 0; i < 8; i++)
                    Container(
                      key: ValueKey(i),
                      height: 16,
                      margin: const EdgeInsets.only(bottom: 1),
                      padding: const EdgeInsets.symmetric(horizontal: WsSpace.s200),
                      alignment: Alignment.centerLeft,
                      decoration: BoxDecoration(color: context.ws.backgroundTertiary, borderRadius: BorderRadius.circular(WsRadius.r100)),
                      child: Text('Row ${i + 1}  #WS-104${82 - i * 3}', style: WsType.paragraphXsmall.copyWith(color: context.ws.contentPrimary)),
                    ),
                ]),
              ),
            ),
          ),
        ),
      ),
      FilmStrip(
        title: 'WsStagger under reduced motion',
        detail: 'Every row fades in together over duration-instant 100 ms',
        duration: WsDuration.instant,
        height: 144,
        reduce: true,
        subject: (_) => Builder(
          builder: (context) => Padding(
            padding: const EdgeInsets.all(WsSpace.s100),
            child: WsStagger(
              child: Column(
                children: WsStagger.items([
                  for (var i = 0; i < 8; i++)
                    Container(
                      key: ValueKey(i),
                      height: 16,
                      margin: const EdgeInsets.only(bottom: 1),
                      padding: const EdgeInsets.symmetric(horizontal: WsSpace.s200),
                      alignment: Alignment.centerLeft,
                      decoration: BoxDecoration(color: context.ws.backgroundTertiary, borderRadius: BorderRadius.circular(WsRadius.r100)),
                      child: Text('Row ${i + 1}', style: WsType.paragraphXsmall.copyWith(color: context.ws.contentPrimary)),
                    ),
                ]),
              ),
            ),
          ),
        ),
      ),
    ]);
  });

  testWidgets('filmstrip: WsSwitcher', (t) async {
    await filmstripGolden(t, 'motion_switcher', [
      _switch('WsSwitcher: fade', 'duration-fast 200 ms, easing-standard: both cross at once', WsSwitchKind.fade),
      _switch('WsSwitcher: fade through', 'duration-moderate 300 ms: old gone by 35%, new settles from 98%', WsSwitchKind.fadeThrough),
      _switch('WsSwitcher: shared axis X, forward', 'duration-moderate 300 ms: both shift 24 px toward the start, hand off at 35%', WsSwitchKind.axisX),
      _switch('WsSwitcher: shared axis X, back', 'The same move toward the end edge', WsSwitchKind.axisX, reverse: true),
      _switch('WsSwitcher: shared axis Y', 'Both shift 24 px upward, hand off at 35%', WsSwitchKind.axisY),
      _switch('WsSwitcher: shared axis Z', 'New grows in from 96%, old grows past to 104%', WsSwitchKind.axisZ),
      _switch('WsSwitcher: shared axis X under reduced motion', 'A duration-instant 100 ms crossfade, no movement', WsSwitchKind.axisX, reduce: true, duration: WsDuration.instant),
    ]);
  });

  testWidgets('filmstrip: WsNumberTicker', (t) async {
    await filmstripGolden(t, 'motion_ticker', [
      _tick('WsNumberTicker: ETA countdown', 'duration-number 400 ms, easing-standard: the changing digit rolls down', '12 min', '11 min', WsType.etaLarge),
      _tick('WsNumberTicker: gaining a digit', 'Digits roll up; the new position grows from zero width', r'$9.99', r'$10.49', WsType.headingLarge),
      _tick('WsNumberTicker: words change', 'Different words change as a whole: the old text is gone by 35%, then the new one fades in', '12 min', 'Thu 8 pm', WsType.etaSmall),
      _tick('WsNumberTicker: crossfade mode', 'Changing digits crossfade in place, for dense rows', '3 items', '4 items', WsType.labelLarge, mode: WsTickerMode.fade),
    ]);
  });

  testWidgets('filmstrip: WsPulse and WsPressScale', (t) async {
    await filmstripGolden(t, 'motion_pulse_press', [
      FilmStrip(
        title: 'WsPulse: live ring',
        detail: 'duration-pulse 1600 ms, easing-enter, grows 12 px and fades; repeats every 2400 ms',
        duration: WsDuration.pulse,
        subject: (_) => Builder(
          builder: (context) => Center(
            child: WsPulse(
              color: context.ws.positive,
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: context.ws.mapMarker, shape: BoxShape.circle, boxShadow: context.wsShadows.s400),
                child: Icon(Icons.local_shipping_rounded, size: 20, color: context.ws.backgroundPrimary),
              ),
            ),
          ),
        ),
      ),
      FilmStrip(
        title: 'WsPulse: one ring, pill shape',
        detail: 'repeat: false plays a single ring per change',
        duration: WsDuration.pulse,
        subject: (_) => Builder(
          builder: (context) => Center(
            child: WsPulse(
              repeat: false,
              borderRadius: BorderRadius.circular(WsRadius.pill),
              child: Container(
                height: 28,
                padding: const EdgeInsets.symmetric(horizontal: WsSpace.s300),
                decoration: BoxDecoration(color: context.ws.accentSubtle, borderRadius: BorderRadius.circular(WsRadius.pill)),
                child: Align(widthFactor: 1, child: Text('3 in your bag', style: WsType.labelSmall.copyWith(color: context.ws.contentAccent))),
              ),
            ),
          ),
        ),
      ),
      FilmStrip(
        title: 'WsPressScale: press',
        detail: 'To 98% in duration-instant 100 ms, easing-standard; the hairline marks the resting size',
        duration: WsDuration.instant,
        cue: (c) => c.phase.value = 1,
        subject: (c) => Center(
          child: ValueListenableBuilder<int>(
            valueListenable: c.phase,
            builder: (context, v, _) => _pressed(context, WsPressScale(pressed: v == 1, child: _tile(context))),
          ),
        ),
      ),
      FilmStrip(
        title: 'WsPressScale: release',
        detail: 'Back to 100% in duration-fast 200 ms',
        duration: WsDuration.fast,
        prepare: (c) => c.phase.value = 1,
        cue: (c) => c.phase.value = 2,
        subject: (c) => Center(
          child: ValueListenableBuilder<int>(
            valueListenable: c.phase,
            builder: (context, v, _) => _pressed(context, WsPressScale(pressed: v == 1, child: _tile(context))),
          ),
        ),
      ),
    ]);
  });

  testWidgets('filmstrip: page transitions', (t) async {
    await filmstripGolden(t, 'motion_routes', [
      FilmStrip(
        title: 'wsSharedAxisTransition: push',
        detail: 'duration-moderate 300 ms: the new page arrives from 24 px, the old one leaves toward the start',
        duration: WsMotion.sharedAxis.duration,
        subject: _navigator,
        cue: (c) => _push(c, _product, WsPageTransition.sharedAxisX),
      ),
      FilmStrip(
        title: 'wsSharedAxisTransition: pop',
        detail: 'The same 300 ms backwards: the page leaves toward the end, the one below returns',
        duration: WsMotion.sharedAxis.exitDuration,
        subject: _navigator,
        prepare: (c) => _push(c, _product, WsPageTransition.sharedAxisX),
        cue: (c) => c.nav.currentState!.pop(),
      ),
      FilmStrip(
        title: 'wsFadeThroughTransition: push',
        detail: 'duration-moderate 300 ms: the old content fades over its fill, then the new page settles from 98%',
        duration: WsMotion.fadeThrough.duration,
        subject: _navigator,
        cue: (c) => _push(c, _orders, WsPageTransition.fadeThrough),
      ),
      FilmStrip(
        title: 'wsSheetRiseTransition: push',
        detail: 'duration-sheet 280 ms, easing-sheet, casting shadow-600; the page below stays still',
        duration: WsMotion.sheetRise.duration,
        subject: _navigator,
        cue: (c) => _push(c, _bag, WsPageTransition.sheetRise),
      ),
      FilmStrip(
        title: 'wsSheetRiseTransition: pop',
        detail: 'duration-fast 200 ms, easing-exit: accelerates away',
        duration: WsMotion.sheetRise.exitDuration,
        subject: _navigator,
        prepare: (c) => _push(c, _bag, WsPageTransition.sheetRise),
        cue: (c) => c.nav.currentState!.pop(),
      ),
      FilmStrip(
        title: 'wsSharedAxisTransition under reduced motion',
        detail: 'The page fades in over the first duration-instant 100 ms of the route and never moves',
        duration: WsMotion.sharedAxis.duration,
        subject: _navigator,
        reduce: true,
        cue: (c) => _push(c, _product, WsPageTransition.sharedAxisX),
      ),
    ]);
  });

  group('gallery', () {
    for (final entry in motionGallery) {
      testWidgets(entry.name, (t) => wsGalleryGolden(t, entry));
    }

    testWidgets('every demo control works in both themes', (t) async {
      await loadWsFonts();
      wsSetViewSize(t, const Size(700, 600));
      for (final b in Brightness.values) {
        for (final entry in motionGallery) {
          for (final e in entry.examples) {
            await t.pumpWidget(WsGoldenFrame(key: ValueKey((b, entry.name, e.label)), brightness: b, child: SizedBox(width: e.width, height: e.height, child: Builder(builder: e.builder))));
            await t.pump(const Duration(seconds: 1));
            final buttons = find.byType(WsButton).evaluate().map((el) => (el.widget as WsButton).label).toList();
            for (final label in [...buttons, 'Back']) {
              // A push can cover the remaining controls; skip the ones no longer on screen.
              final button = find.widgetWithText(WsButton, label);
              if (button.evaluate().isEmpty) continue;
              await t.tap(button.first, warnIfMissed: false);
              await t.pump(const Duration(milliseconds: 500));
            }
            await t.pump(const Duration(seconds: 4));
            expect(t.takeException(), isNull, reason: '${entry.name}: ${e.label}');
          }
        }
      }
      await t.pumpWidget(const SizedBox());
    });
  });
}
