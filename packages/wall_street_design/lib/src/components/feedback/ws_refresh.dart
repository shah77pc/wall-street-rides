import 'package:flutter/material.dart';

import '../../foundation/gallery.dart';
import '../../foundation/theme.dart';
import '../../foundation/tokens.g.dart';

/// Pull-to-refresh for a scrollable list, e.g. a customer's orders or a product's reviews. Pulling
/// past the top edge shows an `accent` spinner on a `background-secondary` disc and calls
/// [onRefresh]; the spinner stays until the returned future completes.
///
/// A themed Material [RefreshIndicator] rather than a custom one: it already tracks overscroll on
/// every platform, cooperates with nested scroll views, and keeps the disc in the same place on
/// every screen. Wrapping it here keeps the colors on the system so screens never pass raw ones.
///
/// The pull is a touch gesture only; keyboard and screen-reader users cannot perform it, so a
/// screen that relies on fresh data should also offer a visible way to reload (a retry in an error
/// state, or a refresh button in the toolbar).
class WsRefresh extends StatelessWidget {
  /// Wraps [child] with pull-to-refresh.
  const WsRefresh({super.key, required this.onRefresh, required this.child, this.displacement = WsSpace.s1000, this.edgeOffset = 0, this.semanticLabel});

  /// Reloads the data. The spinner shows until the future completes, so return the actual load,
  /// not a fire-and-forget call.
  final Future<void> Function() onRefresh;

  /// The scrollable to refresh. Give it `AlwaysScrollableScrollPhysics` so a list shorter than the
  /// screen, or an empty state, can still be pulled.
  final Widget child;

  /// How far below the top edge the spinner settles while refreshing.
  final double displacement;

  /// Where the spinner starts, from the top edge; set it to the height of anything drawn over the
  /// top of [child], such as a translucent header, so the spinner appears below it.
  final double edgeOffset;

  /// What screen readers announce for the spinner: "Refreshing orders". Null uses Material's
  /// localized "Refresh".
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    return RefreshIndicator(
      onRefresh: onRefresh,
      color: c.accent,
      backgroundColor: c.backgroundSecondary,
      displacement: displacement,
      edgeOffset: edgeOffset,
      semanticsLabel: semanticLabel,
      child: child,
    );
  }
}

Future<void> _noRefresh() async {}

/// Gallery entries for [WsRefresh].
final List<WsGalleryEntry> refreshGallery = <WsGalleryEntry>[
  WsGalleryEntry(
    name: 'WsRefresh',
    group: 'Feedback & status',
    summary: 'Pull-to-refresh for a list; the accent spinner shows during the pull and until the reload completes.',
    examples: [
      WsGalleryExample('Pull to refresh', (_) => const WsRefresh(onRefresh: _noRefresh, semanticLabel: 'Refreshing orders', child: _OrderRows()), height: 200),
    ],
  ),
];

// A few order rows to pull on in the gallery.
class _OrderRows extends StatelessWidget {
  const _OrderRows();

  static const _orders = [
    ('Order #WS-10482', 'Out for delivery'),
    ('Order #WS-10391', 'Delivered Mon, Nov 18'),
    ('Order #WS-10277', 'Refund issued'),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: _orders.length,
      separatorBuilder: (_, _) => Divider(height: 1, thickness: 1, color: c.borderOpaque),
      itemBuilder: (context, i) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: WsSpace.s400, vertical: WsSpace.s300),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_orders[i].$1, style: WsType.labelMedium.copyWith(color: c.contentPrimary)),
          Text(_orders[i].$2, style: WsType.paragraphSmall.copyWith(color: c.contentSecondary)),
        ]),
      ),
    );
  }
}
