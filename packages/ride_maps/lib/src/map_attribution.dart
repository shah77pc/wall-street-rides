import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:wall_street_design/wall_street_design.dart';

import 'geo.dart';

/// Provider attribution links for the offline portfolio source preview.
class MapboxAttribution extends StatefulWidget {
  final bool routeOnly;
  final bool searchOnly;
  final bool maxar;
  final GeoPoint? center;
  final double? zoom;

  const MapboxAttribution({
    super.key,
    this.routeOnly = false,
    this.searchOnly = false,
    this.maxar = false,
    this.center,
    this.zoom,
  });

  @override
  State<MapboxAttribution> createState() => _MapboxAttributionState();
}

class _MapboxAttributionState extends State<MapboxAttribution> {
  bool _failed = false;

  Future<void> _open(Uri url) async {
    try {
      final opened = await launchUrl(url);
      if (mounted) setState(() => _failed = !opened);
    } on Exception {
      if (mounted) setState(() => _failed = true);
    }
  }

  Widget _link(String label, Uri url, {Widget? child}) => WsPressable(
    onPressed: () => _open(url),
    semanticLabel: label,
    link: true,
    button: false,
    borderRadius: BorderRadius.circular(WsRadius.r100),
    builder: (context, state) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: WsSpace.s100),
      child:
          child ??
          Text(
            label,
            style: WsType.labelSmall.copyWith(
              color: context.ws.contentPrimary,
              decoration: TextDecoration.underline,
            ),
          ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final center = widget.center;
    final zoom = widget.zoom;
    final feedback = Uri.parse(
      center == null || zoom == null
          ? 'https://apps.mapbox.com/feedback/'
          : 'https://apps.mapbox.com/feedback/#/${center.longitude.toStringAsFixed(5)}/${center.latitude.toStringAsFixed(5)}/${zoom.round()}',
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.backgroundSecondary,
        border: Border.all(color: c.borderOpaque),
        borderRadius: BorderRadius.circular(WsRadius.r200),
        boxShadow: context.wsShadows.s400,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: WsSpace.s100),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: WsSpace.s100,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (widget.routeOnly || widget.searchOnly)
                  Text(
                    widget.routeOnly
                        ? 'Directions powered by'
                        : 'Search powered by',
                    style: WsType.labelSmall.copyWith(
                      color: c.contentSecondary,
                    ),
                  ),
                _link(
                  'Mapbox',
                  Uri.parse('https://www.mapbox.com/'),
                ),
                if (!widget.routeOnly && !widget.searchOnly) ...[
                  _link(
                    '© Mapbox',
                    Uri.parse('https://www.mapbox.com/about/maps/'),
                  ),
                  _link(
                    '© OpenStreetMap',
                    Uri.parse('https://www.openstreetmap.org/copyright'),
                  ),
                  if (widget.maxar)
                    _link('© Maxar', Uri.parse('https://www.maxar.com/')),
                  _link('Improve this map', feedback),
                ],
              ],
            ),
            if (_failed)
              Padding(
                padding: const EdgeInsets.only(bottom: WsSpace.s100),
                child: Text(
                  'Could not open attribution link.',
                  style: WsType.labelSmall.copyWith(color: c.negative),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Reusable dark-first Bazaar maneuver list. For an active navigation service,
/// applications need additional real-time guidance/navigation safety logic.
class RideRouteInstructions extends StatelessWidget {
  final RouteResult route;
  const RideRouteInstructions({super.key, required this.route});

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final steps = route.steps;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.backgroundSecondary,
        borderRadius: BorderRadius.circular(WsRadius.r300),
        border: Border.all(color: c.borderOpaque),
      ),
      child: Padding(
        padding: const EdgeInsets.all(WsSpace.s400),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              route.simulated
                  ? 'Schematic route instructions'
                  : 'Route preview',
              style: WsType.labelLarge.copyWith(color: c.contentPrimary),
            ),
            const SizedBox(height: WsSpace.s100),
            Text(
              '${(route.distanceMeters / 1000).toStringAsFixed(1)} km · ${(route.durationSeconds / 60).ceil()} min',
              style: WsType.labelMedium.copyWith(color: c.contentSecondary),
            ),
            if (route.simulated) ...[
              const SizedBox(height: WsSpace.s200),
              Text(
                'Demo only. Do not use for real navigation.',
                style: WsType.labelSmall.copyWith(color: c.warning),
              ),
            ],
            if (steps.isEmpty) ...[
              const SizedBox(height: WsSpace.s200),
              Text(
                'Turn instructions are unavailable for this route.',
                style: WsType.paragraphSmall.copyWith(
                  color: c.contentSecondary,
                ),
              ),
            ],
            for (var i = 0; i < steps.length; i++) ...[
              const SizedBox(height: WsSpace.s300),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: c.accentSubtle,
                      borderRadius: BorderRadius.circular(WsRadius.r200),
                    ),
                    child: SizedBox.square(
                      dimension: 36,
                      child: Center(
                        child: Text(
                          '${i + 1}',
                          style: WsType.labelMedium.copyWith(
                            color: c.contentAccent,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: WsSpace.s300),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          steps[i].instruction,
                          style: WsType.paragraphSmall.copyWith(
                            color: c.contentPrimary,
                          ),
                        ),
                        Text(
                          '${steps[i].distanceMeters.round()} m',
                          style: WsType.labelSmall.copyWith(
                            color: c.contentSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: WsSpace.s300),
            if (route.source.startsWith('Mapbox'))
              const MapboxAttribution(routeOnly: true)
            else
              Text(
                route.source,
                style: WsType.labelSmall.copyWith(color: c.contentSecondary),
              ),
          ],
        ),
      ),
    );
  }
}
