import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../components/action/buttons.dart';
import '../components/data_tracking/tracking.dart';
import '../components/surfaces_nav/map_preview.dart';
import '../foundation/gallery.dart';
import '../foundation/interaction.dart';
import '../foundation/theme.dart';
import '../foundation/tokens.g.dart';
import 'map_motion.dart';
import 'motion_docs.dart';
import 'motion_specs.dart';
import 'number_ticker.dart';
import 'primitives.dart';
import 'transitions.dart';

const String _group = 'Motion';

/// Gallery entries for the 'motion' section, in display order.
final List<WsGalleryEntry> motionGallery = <WsGalleryEntry>[
  WsGalleryEntry(
    name: 'WsMotion',
    group: _group,
    summary: 'Named motion specs tied to the duration and easing tokens, each with its reduced-motion form.',
    examples: [
      WsGalleryExample('Easing curves with the durations they pair with', (_) => const WsEasingChart(), height: 760, width: 600),
      WsGalleryExample('Duration tokens on one scale', (_) => const WsDurationScale(), height: 240, width: 600),
      WsGalleryExample('Spec catalog', (_) => const WsMotionSpecTable(), height: 580, width: 600),
    ],
  ),
  WsGalleryEntry(
    name: 'WsAppear',
    group: _group,
    summary: 'Brings an element in with a fade and a small rise or scale, and takes it out faster than it came.',
    examples: [
      WsGalleryExample('Fade up, scale in and fade', (_) => const _AppearDemo(), height: 160, width: 600),
    ],
  ),
  WsGalleryEntry(
    name: 'WsStagger',
    group: _group,
    summary: 'Staggers a list or grid entrance top to bottom, 30ms apart, capped at six steps.',
    examples: [
      WsGalleryExample('Orders: rows 7 and 8 start with row 6', (_) => const _StaggerDemo(), height: 420, width: 520),
    ],
  ),
  WsGalleryEntry(
    name: 'WsSwitcher',
    group: _group,
    summary: 'Swaps content in place with a fade, fade-through or shared-axis hand-off whenever its key changes.',
    examples: [
      WsGalleryExample('Shared axis X: checkout steps', (_) => const _SwitcherDemo(WsSwitchKind.axisX, _checkout, numbered: true), height: 160, width: 520),
      WsGalleryExample('Shared axis Y: orders, one order, its tracking', (_) => const _SwitcherDemo(WsSwitchKind.axisY, _orderLevels), height: 160, width: 520),
      WsGalleryExample('Shared axis Z: category to product', (_) => const _SwitcherDemo(WsSwitchKind.axisZ, _categories), height: 160, width: 520),
      WsGalleryExample('Fade through: unrelated destinations', (_) => const _SwitcherDemo(WsSwitchKind.fadeThrough, _destinations), height: 160, width: 520),
      WsGalleryExample('Fade: tab content', (_) => const _SwitcherDemo(WsSwitchKind.fade, _tabs), height: 160, width: 520),
    ],
  ),
  WsGalleryEntry(
    name: 'WsNumberTicker',
    group: _group,
    summary: 'Rolls only the digits that change in a price, count or ETA, with tabular figures and no layout jump.',
    examples: [
      WsGalleryExample('ETA countdown, price and bag count', (_) => const _TickerDemo(), height: 150, width: 600),
    ],
  ),
  WsGalleryEntry(
    name: 'WsPulse',
    group: _group,
    summary: 'One calm ring every 2.4s for live state, or a single ring when something just changed.',
    examples: [
      WsGalleryExample('Live, single and pill-shaped', (_) => const _PulseDemo(), height: 110, width: 520),
    ],
  ),
  WsGalleryEntry(
    name: 'WsPressScale',
    group: _group,
    summary: 'Press feedback by scale: 98% in 100ms, back in 200ms; color alone under reduced motion.',
    examples: [
      WsGalleryExample('Press and hold a tile', (_) => const _PressDemo(), height: 120, width: 520),
    ],
  ),
  WsGalleryEntry(
    name: 'wsSharedAxisTransition',
    group: _group,
    summary: 'Router-agnostic page transitions: shared axis, fade-through and sheet rise, with matching PageTransitionsBuilders.',
    examples: [
      WsGalleryExample('Push and pop inside a small navigator', (_) => const _RouteDemo(), height: 260, width: 560),
    ],
  ),
  WsGalleryEntry(
    name: 'WsMarkerGlide',
    group: _group,
    summary: 'Pure map motion: the vehicle glides between estimates and turns the short way; camera moves scale with distance.',
    examples: [
      WsGalleryExample('Estimates, a scan correction and camera timing', (_) => const _GlideDemo(), height: 360, width: 560),
    ],
  ),
];

// A small secondary button for demo controls.
Widget _control(String label, VoidCallback onPressed, {IconData? icon}) =>
    WsButton(label: label, onPressed: onPressed, kind: WsButtonKind.secondary, size: WsButtonSize.small, leadingIcon: icon);

// A card resting on background-primary.
class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(WsSpace.s300),
      decoration: BoxDecoration(color: context.ws.backgroundSecondary, borderRadius: BorderRadius.circular(WsRadius.r300), boxShadow: context.wsShadows.s400),
      child: child,
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.icon, this.title, this.body);

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    return _Card(
      child: Row(children: [
        Icon(icon, size: 20, color: c.contentPrimary),
        const SizedBox(width: WsSpace.s200),
        Expanded(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.labelMedium.copyWith(color: c.contentPrimary)),
            Text(body, maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.paragraphSmall.copyWith(color: c.contentSecondary)),
          ]),
        ),
      ]),
    );
  }
}

class _AppearDemo extends StatefulWidget {
  const _AppearDemo();

  @override
  State<_AppearDemo> createState() => _AppearDemoState();
}

class _AppearDemoState extends State<_AppearDemo> {
  int _run = 0;
  bool _shown = true;

  @override
  Widget build(BuildContext context) {
    final caption = WsType.labelSmall.copyWith(color: context.ws.contentSecondary);
    Widget column(String label, Widget child) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(label, style: caption), const SizedBox(height: WsSpace.s200), child]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        column('Fade up', WsAppear(key: ValueKey('up$_run'), visible: _shown, child: const _Note(Icons.shopping_bag_rounded, 'Added to bag', 'Trail runner 2, size 10'))),
        const SizedBox(width: WsSpace.s400),
        column('Scale in', WsAppear.scale(key: ValueKey('scale$_run'), visible: _shown, child: const _Note(Icons.check_circle_rounded, 'Order placed', 'Arriving Thursday'))),
        const SizedBox(width: WsSpace.s400),
        column('Fade', WsAppear.fade(key: ValueKey('fade$_run'), visible: _shown, child: const _Note(Icons.favorite_rounded, 'Saved', 'Wrap midi dress'))),
      ]),
      const SizedBox(height: WsSpace.s400),
      Row(children: [
        _control('Replay', () => setState(() {
              _run++;
              _shown = true;
            }), icon: Icons.replay_rounded),
        const SizedBox(width: WsSpace.s200),
        _control(_shown ? 'Hide' : 'Show', () => setState(() => _shown = !_shown)),
      ]),
    ]);
  }
}

const _orders = [
  ('#WS-10482', 'Trail runner 2', 'Out for delivery'),
  ('#WS-10479', 'Ribbed tank top', 'In transit'),
  ('#WS-10471', 'Wireless headphones', 'In transit'),
  ('#WS-10466', 'Merino crew sweater', 'Delivered'),
  ('#WS-10458', 'Wrap midi dress', 'Delivered'),
  ('#WS-10451', 'Leather card holder', 'Delivered'),
  ('#WS-10447', 'Vitamin C serum', 'Delivered'),
  ('#WS-10440', 'Linen duvet cover', 'Delivered'),
];

class _StaggerDemo extends StatefulWidget {
  const _StaggerDemo();

  @override
  State<_StaggerDemo> createState() => _StaggerDemoState();
}

class _StaggerDemoState extends State<_StaggerDemo> {
  int _run = 0;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      WsStagger(
        key: ValueKey(_run),
        child: Column(
          children: WsStagger.items([
            for (final (number, title, status) in _orders)
              Container(
                key: ValueKey(number),
                height: 40,
                margin: const EdgeInsets.only(bottom: WsSpace.s100),
                padding: const EdgeInsets.symmetric(horizontal: WsSpace.s300),
                decoration: BoxDecoration(color: c.backgroundSecondary, borderRadius: BorderRadius.circular(WsRadius.r200)),
                child: Row(children: [
                  SizedBox(width: 96, child: Text(number, maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.monoSmall.copyWith(color: c.contentSecondary))),
                  Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.labelMedium.copyWith(color: c.contentPrimary))),
                  Text(status, style: WsType.paragraphSmall.copyWith(color: c.contentSecondary)),
                ]),
              ),
          ]),
        ),
      ),
      const SizedBox(height: WsSpace.s300),
      Row(children: [
        _control('Replay', () => setState(() => _run++), icon: Icons.replay_rounded),
        const SizedBox(width: WsSpace.s300),
        Text('Entrance: ${WsMotion.staggerTotal(_orders.length).inMilliseconds} ms for ${_orders.length} rows', style: WsType.paragraphSmall.copyWith(color: c.contentSecondary)),
      ]),
    ]);
  }
}

typedef _Panel = (String, IconData, String);

const List<_Panel> _checkout = [
  ('Address', Icons.location_on_rounded, '350 5th Ave, New York, NY 10118'),
  ('Delivery', Icons.local_shipping_rounded, 'Standard, arrives Thu Nov 13'),
  ('Review', Icons.receipt_long_rounded, '2 items, \$167.99 with tax'),
];

const List<_Panel> _orderLevels = [
  ('Your orders', Icons.receipt_long_rounded, '3 on the way, 14 delivered'),
  ('Order #WS-10482', Icons.shopping_bag_rounded, 'Trail runner 2 and 1 more item'),
  ('Tracking', Icons.local_shipping_rounded, 'Out for delivery, arriving by 6 pm'),
];

const List<_Panel> _categories = [
  ('Women', Icons.checkroom_rounded, 'Dresses, tops, shoes and bags'),
  ('Dresses', Icons.style_rounded, 'Midi, maxi and wrap dresses'),
  ('Wrap midi dress', Icons.sell_rounded, '\$98.00 in 6 colors'),
];

const List<_Panel> _destinations = [
  ('Home', Icons.home_rounded, 'Trending near you'),
  ('Orders', Icons.receipt_long_rounded, '3 on the way'),
  ('Account', Icons.person_rounded, 'Addresses, payments and sizes'),
];

const List<_Panel> _tabs = [
  ('Active', Icons.local_shipping_rounded, '3 orders on the way'),
  ('Past', Icons.inventory_2_rounded, '14 delivered this year'),
  ('Returns', Icons.assignment_return_rounded, '1 refund in progress'),
];

class _SwitcherDemo extends StatefulWidget {
  const _SwitcherDemo(this.kind, this.panels, {this.numbered = false});

  final WsSwitchKind kind;
  final List<_Panel> panels;

  // Shows "Step n of 3" before the title.
  final bool numbered;

  @override
  State<_SwitcherDemo> createState() => _SwitcherDemoState();
}

class _SwitcherDemoState extends State<_SwitcherDemo> {
  int _step = 0;
  bool _back = false;

  void _go(int delta) => setState(() {
        _back = delta < 0;
        _step = (_step + delta) % widget.panels.length;
      });

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final (name, icon, body) = widget.panels[_step];
    final title = widget.numbered ? 'Step ${_step + 1} of ${widget.panels.length}: $name' : name;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(WsRadius.r300),
        child: Container(
          height: 92,
          color: c.backgroundSecondary,
          padding: const EdgeInsets.all(WsSpace.s400),
          child: WsSwitcher(
            switchKey: _step,
            kind: widget.kind,
            reverse: _back,
            child: Row(children: [
              Icon(icon, size: 24, color: c.contentPrimary),
              const SizedBox(width: WsSpace.s300),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.headingSmall.copyWith(color: c.contentPrimary)),
                  Text(body, maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.paragraphSmall.copyWith(color: c.contentSecondary)),
                ]),
              ),
            ]),
          ),
        ),
      ),
      const SizedBox(height: WsSpace.s300),
      Row(children: [
        _control('Back', () => _go(-1), icon: Icons.arrow_back_rounded),
        const SizedBox(width: WsSpace.s200),
        _control('Next', () => _go(1), icon: Icons.arrow_forward_rounded),
      ]),
    ]);
  }
}

String _money(double v) => '\$${v.toStringAsFixed(2)}';

class _TickerDemo extends StatefulWidget {
  const _TickerDemo();

  @override
  State<_TickerDemo> createState() => _TickerDemoState();
}

class _TickerDemoState extends State<_TickerDemo> {
  static const _prices = [94.50, 84.99, 104.49, 9.99];
  int _minutes = 12;
  int _price = 0;
  int _items = 3;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final caption = WsType.labelSmall.copyWith(color: c.contentSecondary);
    Widget column(String label, Widget value, Widget control) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: caption),
            const SizedBox(height: WsSpace.s100),
            SizedBox(height: 44, child: Align(alignment: AlignmentDirectional.centerStart, child: value)),
            const SizedBox(height: WsSpace.s200),
            control,
          ]),
        );
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      column(
        'Arriving in',
        WsNumberTicker('$_minutes min', style: WsType.etaLarge.copyWith(color: c.contentPrimary), semanticsLabel: 'Arriving in $_minutes minutes'),
        _control('1 min later', () => setState(() => _minutes = _minutes <= 1 ? 12 : _minutes - 1)),
      ),
      column(
        'Total',
        WsNumberTicker(_money(_prices[_price]), style: WsType.headingLarge.copyWith(color: c.contentPrimary)),
        _control('Next price', () => setState(() => _price = (_price + 1) % _prices.length)),
      ),
      column(
        'Bag, crossfade mode',
        WsNumberTicker('$_items items', mode: WsTickerMode.fade, style: WsType.labelLarge.copyWith(color: c.contentPrimary)),
        _control('Add one', () => setState(() => _items = _items >= 12 ? 1 : _items + 1)),
      ),
    ]);
  }
}

class _PulseDemo extends StatefulWidget {
  const _PulseDemo();

  @override
  State<_PulseDemo> createState() => _PulseDemoState();
}

class _PulseDemoState extends State<_PulseDemo> {
  int _added = 0;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final caption = WsType.labelSmall.copyWith(color: c.contentSecondary);
    Widget item(String label, Widget child) => Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(height: 64, child: Center(child: child)),
          const SizedBox(height: WsSpace.s100),
          Text(label, style: caption),
        ]);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      item(
        'Live: positive',
        WsPulse(
          color: c.positive,
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: c.mapMarker, shape: BoxShape.circle, boxShadow: context.wsShadows.s400),
            child: Icon(Icons.local_shipping_rounded, size: 20, color: c.backgroundPrimary),
          ),
        ),
      ),
      const SizedBox(width: WsSpace.s800),
      item(
        'Once per change',
        WsPulse(
          repeat: false,
          trigger: _added,
          child: WsIconButton(icon: Icons.shopping_bag_rounded, semanticLabel: 'Add to bag', onPressed: () => setState(() => _added++)),
        ),
      ),
      const SizedBox(width: WsSpace.s800),
      item(
        'Pill',
        WsPulse(
          borderRadius: BorderRadius.circular(WsRadius.pill),
          color: c.positive,
          child: Container(
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: WsSpace.s300),
            decoration: BoxDecoration(color: c.positiveSubtle, borderRadius: BorderRadius.circular(WsRadius.pill)),
            child: Align(widthFactor: 1, child: Text('Live', style: WsType.labelSmall.copyWith(color: c.positive))),
          ),
        ),
      ),
    ]);
  }
}

class _PressDemo extends StatelessWidget {
  const _PressDemo();

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final press = WsMotion.press.resolve(context);
    Widget tile(String title, String price, Color design) => WsPressable(
          onPressed: () {},
          semanticLabel: '$title, $price',
          borderRadius: BorderRadius.circular(WsRadius.r300),
          builder: (context, state) => wsPressScale(
            state,
            AnimatedContainer(
              duration: state.pressed ? press.duration : press.exitDuration,
              curve: state.pressed ? press.curve : press.exitCurve,
              width: 240,
              padding: const EdgeInsets.all(WsSpace.s200),
              decoration: BoxDecoration(
                color: state.active ? c.backgroundTertiary : c.backgroundSecondary,
                borderRadius: BorderRadius.circular(WsRadius.r300),
                boxShadow: context.wsShadows.s400,
              ),
              child: Row(children: [
                Container(width: 64, height: 64, decoration: BoxDecoration(color: design, borderRadius: BorderRadius.circular(WsRadius.r200))),
                const SizedBox(width: WsSpace.s300),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.labelMedium.copyWith(color: c.contentPrimary)),
                    Text(price, style: WsType.paragraphSmall.copyWith(color: c.contentSecondary)),
                  ]),
                ),
              ]),
            ),
          ),
        );
    return Wrap(spacing: WsSpace.s400, runSpacing: WsSpace.s400, children: [
      tile('Ribbed tank top', '\$28.00', const Color(0xFFE2557A)),
      tile('Wireless headphones', '\$129.00', const Color(0xFF2F5D50)),
    ]);
  }
}

class _RouteDemo extends StatelessWidget {
  const _RouteDemo();

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(WsRadius.r300),
      // The border sits in front: each page paints its own opaque fill.
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(border: Border.all(color: context.ws.borderOpaque), borderRadius: BorderRadius.circular(WsRadius.r300)),
        // The demo navigator has no heroes; the app's hero controller belongs to the root navigator.
        child: HeroControllerScope.none(
          child: Navigator(onGenerateRoute: (_) => WsPageRoute<void>(builder: (_) => const _DemoPage.home())),
        ),
      ),
    );
  }
}

class _DemoPage extends StatelessWidget {
  const _DemoPage.home()
      : title = 'Home',
        body = 'Pick a destination to see its transition.',
        home = true;

  const _DemoPage(this.title, this.body) : home = false;

  final String title;
  final String body;
  final bool home;

  static WsPageRoute<void> _route(Widget page, WsPageTransition transition) => WsPageRoute<void>(transition: transition, builder: (_) => page);

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final nav = Navigator.of(context);
    return ColoredBox(
      color: c.backgroundPrimary,
      child: Padding(
        padding: const EdgeInsets.all(WsSpace.s400),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: WsType.headingLarge.copyWith(color: c.contentPrimary)),
          const SizedBox(height: WsSpace.s100),
          Text(body, style: WsType.paragraphMedium.copyWith(color: c.contentSecondary)),
          const Spacer(),
          if (home)
            Wrap(spacing: WsSpace.s200, runSpacing: WsSpace.s200, children: [
              _control('Product: shared axis', () => nav.push(_route(const _DemoPage('Trail runner 2', 'Shared axis X: forward on push, back on pop.'), WsPageTransition.sharedAxisX))),
              _control('Orders: fade through', () => nav.push(_route(const _DemoPage('Orders', 'Fade through: an unrelated destination.'), WsPageTransition.fadeThrough))),
              _control(
                'Bag: sheet rise',
                () => nav.push(_route(
                  _DemoPage('Your bag', 'Sheet rise: up in ${WsMotion.sheetRise.duration.inMilliseconds} ms, away in ${WsMotion.sheetRise.exitDuration.inMilliseconds} ms.'),
                  WsPageTransition.sheetRise,
                )),
              ),
            ])
          else
            _control('Back', nav.pop, icon: Icons.arrow_back_rounded),
        ]),
      ),
    );
  }
}

// The demo map: a few estimates along the preview's major roads, as fractions of the map.
const _stops = [Offset(0.06, 0.4164), Offset(0.3718, 0.3977), Offset(0.396, 0.70), Offset(0.3718, 0.3977), Offset(0.90, 0.366)];

// Ground scale of the demo: about 1.2 km across.
const double _worldAcross = 0.000036;
final ({double x, double y}) _origin = wsMercator(const WsGeoPoint(33.4600, -112.0800));

class _GlideDemo extends StatefulWidget {
  const _GlideDemo();

  @override
  State<_GlideDemo> createState() => _GlideDemoState();
}

class _GlideDemoState extends State<_GlideDemo> with SingleTickerProviderStateMixin {
  // A real estimate arrives every few minutes; the demo compresses that to three seconds.
  static const _demoInterval = Duration(seconds: 3);

  late final AnimationController _t = AnimationController(vsync: this);
  Size _size = Size.zero;
  int _stop = 0;
  WsMarkerGlide? _glide;

  // Map fractions to places and back, with one scale on both axes (as on a real map), so the
  // headings the glide computes match the roads on screen.
  WsGeoPoint _geo(Offset f) => wsFromMercator(_origin.x + f.dx * _worldAcross, _origin.y + f.dy * _size.height / _size.width * _worldAcross);

  Offset _screen(WsGeoPoint p) {
    final w = wsMercator(p);
    return Offset((w.x - _origin.x) / _worldAcross * _size.width, (w.y - _origin.y) / _worldAcross * _size.width);
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  void _run(WsMarkerGlide glide) {
    setState(() => _glide = glide);
    _t.duration = glide.duration;
    if (glide.isJump) {
      _t.value = 1;
    } else {
      _t.forward(from: 0);
    }
  }

  void _next() {
    final glide = _glide;
    if (glide == null || _size.width <= 0) return;
    _stop = (_stop + 1) % _stops.length;
    _run(WsMarkerGlide.toEstimate(
      from: glide.positionAt(_t.value),
      to: _geo(_stops[_stop]),
      untilNextEstimate: _demoInterval,
      fromHeading: glide.headingAt(_t.value),
      reduceMotion: context.wsReduceMotion,
    ));
  }

  void _correct() {
    final glide = _glide;
    if (glide == null || _size.width <= 0) return;
    _stop = 0;
    _run(WsMarkerGlide.correction(from: glide.positionAt(_t.value), to: _geo(_stops[0]), heading: glide.headingAt(_t.value), reduceMotion: context.wsReduceMotion));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final reduce = context.wsReduceMotion;
    String ms(Duration d) => '${d.inMilliseconds} ms';
    final rows = [
      ('Recenter by a fifth of the screen', wsCameraDuration(screens: 0.2, reduceMotion: reduce)),
      ('Fit the route: one screen, two zoom levels', wsCameraDuration(screens: 1, zoomDelta: 2, reduceMotion: reduce)),
      ('Fly to another city: 40 screens', wsCameraDuration(screens: 40, reduceMotion: reduce)),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(
        height: 200,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(WsRadius.r300),
          child: LayoutBuilder(builder: (context, box) {
            _size = box.biggest;
            // With no width the fraction-to-place mapping divides by zero; there is nothing to show.
            if (_size.width <= 0) return const SizedBox.shrink();
            final start = _geo(_stops.first);
            _glide ??= WsMarkerGlide(path: [start, start], duration: Duration.zero, fromHeading: 0);
            return WsMapPreview(
              child: Stack(children: [
                Positioned.fill(child: CustomPaint(painter: _RoutePainter([for (final s in _stops) Offset(s.dx * _size.width, s.dy * _size.height)], c.mapRoute))),
                AnimatedBuilder(
                  animation: _t,
                  builder: (context, _) {
                    final glide = _glide!;
                    // The marker's 64px (scale-1600) box is centered on its position.
                    const half = WsSpace.s1600 / 2;
                    final at = _screen(glide.positionAt(_t.value));
                    return Positioned(left: at.dx - half, top: at.dy - half, child: WsVehicleMarker(heading: glide.headingAt(_t.value)));
                  },
                ),
              ]),
            );
          }),
        ),
      ),
      const SizedBox(height: WsSpace.s300),
      Row(children: [
        _control('Next estimate', _next, icon: Icons.navigation_rounded),
        const SizedBox(width: WsSpace.s200),
        _control('Scan moves it back', _correct, icon: Icons.qr_code_scanner_rounded),
      ]),
      const SizedBox(height: WsSpace.s300),
      for (final (label, d) in rows)
        Padding(
          padding: const EdgeInsets.only(bottom: WsSpace.s0),
          child: Row(children: [
            Expanded(child: Text(label, style: WsType.paragraphSmall.copyWith(color: c.contentSecondary))),
            Text(ms(d), style: WsType.monoSmall.copyWith(color: c.contentPrimary)),
          ]),
        ),
    ]);
  }
}

class _RoutePainter extends CustomPainter {
  _RoutePainter(this.points, this.color);

  final List<Offset> points;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final p in points.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  // The points are rebuilt on every layout, so compare them by value.
  @override
  bool shouldRepaint(_RoutePainter old) => old.color != color || !listEquals(old.points, points);
}
