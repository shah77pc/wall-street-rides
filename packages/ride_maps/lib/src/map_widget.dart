import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/foundation.dart' show listEquals, mapEquals;
import 'package:wall_street_design/wall_street_design.dart';

import 'geo.dart';
import 'providers.dart';
import 'map_attribution.dart';
import 'map_schematic.dart';

enum RideMarkerKind { pickup, dropoff, driver, waypoint }

class RideMarker {
  final String id;
  final GeoPoint point;
  final String label;
  final RideMarkerKind kind;
  final VoidCallback? onTap;

  const RideMarker({
    required this.id,
    required this.point,
    required this.label,
    this.kind = RideMarkerKind.waypoint,
    this.onTap,
  });
}

/// Opt-in XYZ raster tile source. Configure a provider authorized for the app.
/// No public tile provider is hardcoded and no tiles are fetched by default.
class TileConfig {
  final String urlTemplate;
  final String attribution;
  final Map<String, String> headers;
  final int minZoom;
  final int maxZoom;
  final bool isMapbox;
  final bool maxarAttribution;

  const TileConfig({
    required this.urlTemplate,
    required this.attribution,
    this.headers = const {},
    this.minZoom = 2,
    this.maxZoom = 19,
    this.isMapbox = false,
    this.maxarAttribution = false,
  }) : assert(minZoom >= 0 && minZoom <= maxZoom && maxZoom <= 22);

  /// Opt-in classic Mapbox raster style tiles. The map renders required logo
  /// and linked attribution. No request is made by the constructor.
  factory TileConfig.mapbox({
    required String publicToken,
    String styleOwner = 'mapbox',
    String styleId = 'dark-v11',
    int minZoom = 2,
    int maxZoom = 19,
  }) {
    if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(styleOwner) ||
        !RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(styleId)) {
      throw ArgumentError('Invalid Mapbox style owner or ID.');
    }
    final token = Uri.encodeQueryComponent(
      requireMapboxPublicToken(publicToken),
    );
    return TileConfig(
      urlTemplate:
          'https://api.mapbox.com/styles/v1/$styleOwner/$styleId/tiles/256/{z}/{x}/{y}?access_token=$token',
      attribution: '© Mapbox · © OpenStreetMap · Improve this map',
      minZoom: minZoom,
      maxZoom: maxZoom,
      isMapbox: true,
      maxarAttribution: styleId.toLowerCase().contains('satellite'),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is TileConfig &&
      other.urlTemplate == urlTemplate &&
      other.attribution == attribution &&
      mapEquals(other.headers, headers) &&
      other.minZoom == minZoom &&
      other.maxZoom == maxZoom &&
      other.isMapbox == isMapbox &&
      other.maxarAttribution == maxarAttribution;

  @override
  int get hashCode => Object.hash(
    urlTemplate,
    attribution,
    minZoom,
    maxZoom,
    isMapbox,
    maxarAttribution,
    Object.hashAllUnordered(
      headers.entries.map((entry) => Object.hash(entry.key, entry.value)),
    ),
  );

  String tileUrl(int z, int x, int y) {
    if (!urlTemplate.contains('{z}') ||
        !urlTemplate.contains('{x}') ||
        !urlTemplate.contains('{y}') ||
        attribution.trim().isEmpty) {
      throw ArgumentError(
        'Tile configuration requires {z}, {x}, {y} and attribution.',
      );
    }
    final url = urlTemplate
        .replaceAll('{z}', '$z')
        .replaceAll('{x}', '$x')
        .replaceAll('{y}', '$y');
    final uri = Uri.parse(url);
    final local = const {
      'localhost',
      '127.0.0.1',
      '::1',
      '10.0.2.2',
    }.contains(uri.host);
    if (uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        (uri.scheme != 'https' && !(local && uri.scheme == 'http'))) {
      throw ArgumentError('Tile URL must use HTTPS (HTTP local dev only).');
    }
    if (uri.host == 'api.mapbox.com') {
      requireMapboxPublicToken(uri.queryParameters['access_token'] ?? '');
    }
    return url;
  }
}

/// Simple, provider-agnostic Web Mercator map with pan, pinch, wheel and button
/// zoom. Without [tileConfig] the base layer is the design system's offline
/// illustration; it is explicitly not a street map or navigation service.
class RideMap extends StatefulWidget {
  final List<RideMarker> markers;
  final List<GeoPoint> route;
  final GeoPoint? center;
  final ValueChanged<GeoPoint>? onTap;
  final TileConfig? tileConfig;
  final double initialZoom;
  final double? height;
  final bool interactive;
  final bool simulatedRoute;
  final bool animateTransitions;

  /// Obstructions over the full-bleed map, such as floating sheets. The
  /// camera fits markers/routes into the unobstructed rectangle. Tiles
  /// continue to cover the whole widget; these insets never crop the base.
  final EdgeInsets contentPadding;

  /// Independent insets for map controls, attribution and status notices.
  /// Keep enough exposed space for required provider attribution.
  final EdgeInsets controlsPadding;

  /// A one-shot logical camera destination (for example a newly offered
  /// ride's pickup). While provided, it takes priority over automatic center
  /// updates; it does not prevent manual camera gestures.
  final GeoPoint? focusPoint;

  /// Stable event identity. A new non-null ID triggers a fresh camera move.
  /// Repeated polling with the same ID does not recenter or replay motion.
  /// Without an ID, a changed focus point triggers the move.
  final String? focusId;

  /// Optional zoom for a focus event; defaults to the current zoom.
  final double? focusZoom;

  const RideMap({
    super.key,
    this.markers = const [],
    this.route = const [],
    this.center,
    this.onTap,
    this.tileConfig,
    this.initialZoom = 13,
    this.height,
    this.interactive = true,
    this.simulatedRoute = false,
    this.animateTransitions = true,
    this.contentPadding = EdgeInsets.zero,
    this.controlsPadding = EdgeInsets.zero,
    this.focusPoint,
    this.focusId,
    this.focusZoom,
  });

  @override
  State<RideMap> createState() => _RideMapState();
}

class _RideMapState extends State<RideMap> with TickerProviderStateMixin {
  static const _defaultCenter = GeoPoint(32.7157, -117.1611);
  late GeoPoint _center;
  late double _zoom;
  Size? _viewport;
  EdgeInsets? _lastContentPadding;
  bool _autoFit = true;
  bool _followBounds = true;
  GeoPoint? _activeFocus;
  bool _layoutSettling = false;
  Timer? _layoutSettleTimer;
  GeoPoint? _gestureAnchor;
  double _gestureZoom = 13;
  bool _initialFit = false;
  bool _tileFailure = false;
  bool _tileFailureScheduled = false;
  bool _motionEnabled = false;
  bool _motionInitialized = false;
  late final AnimationController _cameraController;
  late final AnimationController _routeController;
  late final AnimationController _markerController;
  late final AnimationController _pulseController;
  WsCameraMove? _cameraMove;
  ({GeoPoint center, double zoom})? _frozenTileCamera;
  final _tileResults = <String, bool>{};
  final _scheduledTiles = <String>{};
  Set<String> _visibleTileKeys = {};
  late List<GeoPoint> _lastRoute;
  late Map<String, GeoPoint> _markerTargets;
  Map<String, WsMarkerGlide> _markerGlides = {};
  Set<String> _endpointArrivals = {};
  bool _gesturing = false;

  double get _minZoom => (widget.tileConfig?.minZoom ?? 2).toDouble();
  double get _maxZoom => (widget.tileConfig?.maxZoom ?? 20).toDouble();
  bool get _allowsMotion =>
      widget.animateTransitions &&
      !(MediaQuery.maybeOf(context)?.disableAnimations ?? false) &&
      !context.wsReduceMotion;

  WsGeoPoint _wsPoint(GeoPoint p) => WsGeoPoint(p.latitude, p.longitude);
  GeoPoint _geoPoint(WsGeoPoint p) => GeoPoint(p.latitude, p.longitude);

  @override
  void initState() {
    super.initState();
    _center =
        widget.center ??
        (widget.markers.isNotEmpty
            ? widget.markers.first.point
            : _defaultCenter);
    _zoom = widget.initialZoom.clamp(_minZoom, _maxZoom);
    _activeFocus = widget.focusPoint;
    _followBounds = widget.center == null && _activeFocus == null;
    if (_activeFocus != null &&
        widget.focusZoom != null &&
        widget.focusZoom!.isFinite) {
      _zoom = widget.focusZoom!.clamp(_minZoom, _maxZoom);
    }
    _lastRoute = List.of(widget.route);
    _markerTargets = {
      for (final marker in widget.markers) marker.id: marker.point,
    };
    _cameraController =
        AnimationController(
            vsync: this,
            duration: WsMotion.camera.duration,
            value: 1,
          )
          ..addListener(_cameraFrame)
          ..addStatusListener(_cameraStatus);
    _routeController = AnimationController(
      vsync: this,
      duration: WsDuration.camera,
      value: 1,
    )..addListener(_repaintMotion);
    _markerController = AnimationController(
      vsync: this,
      duration: WsDuration.slow,
      value: 1,
    )..addListener(_repaintMotion);
    _pulseController = AnimationController(
      vsync: this,
      duration: WsMotion.pulse.duration,
      value: 1,
    )..addListener(_repaintMotion);
  }

  void _repaintMotion() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final enabled = _allowsMotion;
    if (!_motionInitialized) {
      _motionInitialized = true;
      _motionEnabled = enabled;
      if (enabled) {
        if (widget.route.length >= 2) _routeController.forward(from: 0);
        _endpointArrivals = widget.markers
            .where(
              (marker) =>
                  marker.kind == RideMarkerKind.pickup ||
                  marker.kind == RideMarkerKind.dropoff,
            )
            .map((marker) => marker.id)
            .toSet();
        if (_endpointArrivals.isNotEmpty) _pulseController.forward(from: 0);
      }
    } else if (_motionEnabled != enabled) {
      _motionEnabled = enabled;
      if (!enabled) _settleMotion();
    }
  }

  @override
  void didUpdateWidget(covariant RideMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    final enabled = _allowsMotion;
    if (_motionEnabled != enabled) {
      _motionEnabled = enabled;
      if (!enabled) _settleMotion();
    }
    if (widget.tileConfig != oldWidget.tileConfig) {
      _tileFailure = false;
      _tileFailureScheduled = false;
      _tileResults.clear();
      _scheduledTiles.clear();
      _visibleTileKeys = {};
      _zoom = _zoom.clamp(_minZoom, _maxZoom);
      _frozenTileCamera = null;
    }
    final routeChanged = !listEquals(_lastRoute, widget.route);
    final hadRoute = _lastRoute.isNotEmpty;
    if (routeChanged) {
      _lastRoute = List.of(widget.route);
      if (_motionEnabled && widget.route.length >= 2) {
        _routeController.forward(from: 0);
      } else {
        _routeController.stop();
        _routeController.value = 1;
      }
    }
    final hadMarkers = _markerTargets.isNotEmpty;
    _updateMarkerMotion();
    final size = _viewport;
    final focus = widget.focusPoint;
    if (focus != null) {
      final trigger =
          oldWidget.focusPoint == null ||
          (widget.focusId != null
              ? oldWidget.focusId != widget.focusId
              : oldWidget.focusId != null || oldWidget.focusPoint != focus);
      if (trigger && !_gesturing) {
        _activeFocus = focus;
        _autoFit = true;
        _followBounds = false;
        final requestedZoom = widget.focusZoom;
        final zoom = requestedZoom != null && requestedZoom.isFinite
            ? requestedZoom.clamp(_minZoom, _maxZoom)
            : _zoom;
        _animateCamera(
          size == null ? focus : _centerInFrame(focus, zoom, size),
          zoom,
        );
      }
      // A changing GPS center or route from repeated polling must not hijack
      // an explicit pickup focus or a subsequent manual camera gesture.
      return;
    }
    if (_activeFocus != null) {
      _activeFocus = null;
      _autoFit = false;
    }
    if (widget.center != oldWidget.center && widget.center != null) {
      _followBounds = false;
      _autoFit = true;
      _animateCamera(
        size == null
            ? widget.center!
            : _centerInFrame(widget.center!, _zoom, size),
        _zoom,
      );
    } else if (widget.center == null &&
        ((oldWidget.center != null) ||
            (!hadRoute && widget.route.isNotEmpty) ||
            (!hadMarkers && widget.markers.isNotEmpty) ||
            (_autoFit && routeChanged && widget.route.isNotEmpty))) {
      _followBounds = true;
      _autoFit = true;
      if (size != null && _initialFit) {
        _fit(size, animated: true);
      } else {
        _initialFit = false;
      }
    }
  }

  void _settleMotion() {
    final move = _cameraMove;
    _cameraMove = null;
    _cameraController.stop();
    if (move != null) {
      _center = _geoPoint(move.to);
      _zoom = move.toZoom.clamp(_minZoom, _maxZoom);
    }
    if (!_gesturing && !_layoutSettling) _frozenTileCamera = null;
    _routeController.stop();
    _routeController.value = 1;
    _markerController.stop();
    _markerController.value = 1;
    _markerGlides.clear();
    _pulseController.stop();
    _pulseController.value = 1;
    _endpointArrivals.clear();
  }

  void _updateMarkerMotion() {
    final targets = {
      for (final marker in widget.markers) marker.id: marker.point,
    };
    final changed = !mapEquals(targets, _markerTargets);
    if (!changed) return;
    final arrivals = <String>{};
    final glides = <String, WsMarkerGlide>{};
    for (final marker in widget.markers) {
      final previousTarget = _markerTargets[marker.id];
      final previousGlide = _markerGlides[marker.id];
      final from = previousGlide == null
          ? previousTarget
          : _geoPoint(previousGlide.positionAt(_markerController.value));
      if (marker.kind == RideMarkerKind.pickup ||
          marker.kind == RideMarkerKind.dropoff) {
        if (previousTarget != marker.point) arrivals.add(marker.id);
      }
      if (marker.kind == RideMarkerKind.driver &&
          from != null &&
          from != marker.point &&
          _motionEnabled &&
          distanceMeters(from, marker.point) <= 10000) {
        // Interpolate only between reported fixes, never invent future movement.
        glides[marker.id] = WsMarkerGlide.toEstimate(
          from: _wsPoint(from),
          to: _wsPoint(marker.point),
          untilNextEstimate: WsDuration.slow,
          reduceMotion: false,
        );
      }
    }
    _markerTargets = targets;
    _markerGlides = glides;
    if (glides.isNotEmpty) {
      _markerController.forward(from: 0);
    } else {
      _markerController.stop();
      _markerController.value = 1;
    }
    if (arrivals.isNotEmpty && _motionEnabled) {
      _endpointArrivals = arrivals;
      _pulseController.forward(from: 0);
    }
  }

  GeoPoint _displayMarkerPoint(RideMarker marker) {
    final glide = _markerGlides[marker.id];
    if (glide == null || !_motionEnabled || _markerController.value >= 1) {
      return marker.point;
    }
    return _geoPoint(glide.positionAt(_markerController.value));
  }

  @override
  void dispose() {
    _layoutSettleTimer?.cancel();
    _cameraController.dispose();
    _routeController.dispose();
    _markerController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  List<GeoPoint> get _points => [
    ...widget.route,
    ...widget.markers.map((marker) => marker.point),
  ];

  double _scale(double zoom) => 256 * math.pow(2, zoom).toDouble();

  Offset _project(GeoPoint p) {
    final lat = p.latitude.clamp(-85.05112878, 85.05112878) * math.pi / 180;
    final x = (p.longitude + 180) / 360;
    final y = (1 - math.log(math.tan(lat) + 1 / math.cos(lat)) / math.pi) / 2;
    return Offset(x, y.clamp(0, 1));
  }

  GeoPoint _unproject(Offset point) {
    final x = ((point.dx % 1) + 1) % 1;
    final y = point.dy.clamp(0.0, 1.0);
    final n = math.pi * (1 - 2 * y);
    final sinh = (math.exp(n) - math.exp(-n)) / 2;
    final lat = math.atan(sinh) * 180 / math.pi;
    return GeoPoint(lat, x * 360 - 180);
  }

  double _wrappedDx(double diff) => diff - diff.roundToDouble();

  Offset _screen(GeoPoint point, Size size) {
    final world = _project(point);
    final center = _project(_center);
    final scale = _scale(_zoom);
    return Offset(
      size.width / 2 + _wrappedDx(world.dx - center.dx) * scale,
      size.height / 2 + (world.dy - center.dy) * scale,
    );
  }

  GeoPoint _pointAt(Offset position, Size size) {
    final center = _project(_center);
    return _unproject(
      center + (position - size.center(Offset.zero)) / _scale(_zoom),
    );
  }

  Rect _exposedRect(Size size, EdgeInsets padding) {
    double safe(double value, double max) =>
        value.isFinite ? value.clamp(0.0, max) : 0;
    final left = safe(padding.left, size.width);
    final top = safe(padding.top, size.height);
    final right = math.max(left, size.width - safe(padding.right, size.width));
    final bottom = math.max(
      top,
      size.height - safe(padding.bottom, size.height),
    );
    return Rect.fromLTRB(left, top, right, bottom);
  }

  GeoPoint _centerInFrame(GeoPoint target, double zoom, Size size) {
    final frame = _exposedRect(size, widget.contentPadding);
    if (frame.width < 44 || frame.height < 44) return _center;
    final offset = frame.center - size.center(Offset.zero);
    if (offset == Offset.zero) return target;
    return _unproject(_project(target) - offset / _scale(zoom));
  }

  void _fit(Size size, {bool animated = false}) {
    final points = _points;
    final frame = _exposedRect(size, widget.contentPadding);
    if (points.isEmpty || frame.width < 48 || frame.height < 48) return;
    GeoPoint target;
    double targetZoom;
    if (points.length == 1) {
      target = points.first;
      targetZoom = _zoom;
    } else {
      final anchor = _project(points.first).dx;
      final world = points
          .map(_project)
          .map((p) => Offset(anchor + _wrappedDx(p.dx - anchor), p.dy));
      double? xMin, yMin, xMax, yMax;
      for (final p in world) {
        xMin = xMin == null ? p.dx : math.min(xMin, p.dx);
        xMax = xMax == null ? p.dx : math.max(xMax, p.dx);
        yMin = yMin == null ? p.dy : math.min(yMin, p.dy);
        yMax = yMax == null ? p.dy : math.max(yMax, p.dy);
      }
      final width = math.max(xMax! - xMin!, .000001);
      final height = math.max(yMax! - yMin!, .000001);
      // Preserve the usual generous marker/pulse margin. In a very compact
      // exposed strip, prioritize the 44 px marker glyph and available space.
      final usableWidth = math.max(
        frame.width - 96,
        math.max(frame.width - 44, 4).clamp(4.0, 48.0),
      );
      final usableHeight = math.max(
        frame.height - 104,
        math.max(frame.height - 44, 4).clamp(4.0, 48.0),
      );
      final worldScale = math.min(usableWidth / width, usableHeight / height);
      final fitZoom = math.log(worldScale / 256) / math.ln2;
      targetZoom = math
          .min(widget.initialZoom + 2, fitZoom)
          .clamp(_minZoom, _maxZoom);
      target = _unproject(Offset((xMin + xMax) / 2, (yMin + yMax) / 2));
    }
    target = _centerInFrame(target, targetZoom, size);
    if (animated) {
      _animateCamera(target, targetZoom);
    } else {
      _center = target;
      _zoom = targetZoom;
    }
  }

  // Sheet drag and responsive layout already animate their geometry. Reframe
  // immediately in the new exposed rectangle rather than starting an
  // independent camera flight each sheet frame. Hold the settled tile set
  // until the resize pauses, so one drag does not request many viewports.
  void _reframeLayout(Size size) {
    if (!_autoFit || _gesturing) return;
    final frame = _exposedRect(size, widget.contentPadding);
    if (frame.width < 48 || frame.height < 48) return;
    final before = (center: _center, zoom: _zoom);
    final focus = _activeFocus;
    final flight = _cameraMove;
    if (focus != null && flight != null) {
      // Concurrent sheet movement changes the padded target, not the
      // animation's progress. Preserve the single pickup camera flight.
      final adjusted = WsCameraMove(
        from: flight.from,
        to: _wsPoint(_centerInFrame(focus, flight.toZoom, size)),
        fromZoom: flight.fromZoom,
        toZoom: flight.toZoom,
        viewportWidth: size.width,
      );
      _cameraMove = adjusted;
      _center = _geoPoint(adjusted.centerAt(_cameraController.value));
      _zoom = adjusted
          .zoomAt(_cameraController.value)
          .clamp(_minZoom, _maxZoom);
      return;
    }
    _cameraController.stop();
    _cameraMove = null;
    if (_followBounds && _points.isNotEmpty) {
      _fit(size);
    } else {
      _center = _centerInFrame(
        focus ??
            widget.center ??
            (_points.isNotEmpty ? _points.first : _defaultCenter),
        _zoom,
        size,
      );
    }
    if (widget.tileConfig == null ||
        (before.center == _center && before.zoom == _zoom)) {
      return;
    }
    _frozenTileCamera ??= before;
    _layoutSettling = true;
    _layoutSettleTimer?.cancel();
    _layoutSettleTimer = Timer(WsDuration.fast, () {
      if (!mounted) return;
      setState(() {
        _layoutSettling = false;
        if (!_gesturing && _cameraMove == null) _frozenTileCamera = null;
      });
    });
  }

  // Keep the exact settled tile viewport during gesture/camera movement.
  // Transform already requested tiles visually and request only final coverage.
  void _freezeTiles() {
    if (widget.tileConfig != null) {
      _frozenTileCamera ??= (center: _center, zoom: _zoom);
    }
  }

  void _cameraFrame() {
    final move = _cameraMove;
    if (!mounted || move == null) return;
    setState(() {
      _center = _geoPoint(move.centerAt(_cameraController.value));
      _zoom = move.zoomAt(_cameraController.value).clamp(_minZoom, _maxZoom);
    });
  }

  void _cameraStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || !mounted) return;
    setState(() {
      _cameraMove = null;
      if (!_gesturing && !_layoutSettling) _frozenTileCamera = null;
    });
  }

  void _animateCamera(GeoPoint target, double targetZoom) {
    // A hand on the map takes precedence over automatic follow updates.
    if (_gesturing) return;
    targetZoom = targetZoom.clamp(_minZoom, _maxZoom);
    _cameraController.stop();
    final move = WsCameraMove(
      from: _wsPoint(_center),
      to: _wsPoint(target),
      fromZoom: _zoom,
      toZoom: targetZoom,
      viewportWidth: _viewport?.width ?? 320,
      reduceMotion: !_motionEnabled,
    );
    if (move.duration == Duration.zero) {
      setState(() {
        _cameraMove = null;
        _center = target;
        _zoom = targetZoom;
        if (!_layoutSettling) _frozenTileCamera = null;
      });
      return;
    }
    _freezeTiles();
    _cameraMove = move;
    _cameraController.duration = move.duration;
    _cameraController.forward(from: 0);
  }

  void _zoomTo(double next, {Offset? at}) {
    final size = _viewport;
    if (size == null) return;
    _autoFit = false;
    final frame = _exposedRect(size, widget.contentPadding);
    final position =
        at ?? (frame.isEmpty ? size.center(Offset.zero) : frame.center);
    final anchor = _project(_pointAt(position, size));
    final zoom = next.clamp(_minZoom, _maxZoom);
    final target = _unproject(
      anchor - (position - size.center(Offset.zero)) / _scale(zoom),
    );
    _animateCamera(target, zoom);
  }

  bool _gestureWasPinch = false;

  void _trackStart(ScaleStartDetails detail) {
    final size = _viewport;
    if (size == null) return;
    _autoFit = false;
    _cameraController.stop();
    _cameraMove = null;
    _freezeTiles();
    _gesturing = true;
    _gestureWasPinch = detail.pointerCount > 1;
    _gestureAnchor = _pointAt(detail.localFocalPoint, size);
    _gestureZoom = _zoom;
  }

  void _trackUpdate(ScaleUpdateDetails detail) {
    final anchor = _gestureAnchor;
    final size = _viewport;
    if (anchor == null || size == null || detail.scale <= 0) return;
    if (detail.pointerCount > 1) _gestureWasPinch = true;
    final zoom = (_gestureZoom + math.log(detail.scale) / math.ln2).clamp(
      _minZoom,
      _maxZoom,
    );
    setState(() {
      _zoom = zoom;
      _center = _unproject(
        _project(anchor) -
            (detail.localFocalPoint - size.center(Offset.zero)) / _scale(_zoom),
      );
    });
  }

  void _trackEnd(ScaleEndDetails detail) {
    final size = _viewport;
    _gesturing = false;
    _gestureAnchor = null;
    if (_motionEnabled && !_gestureWasPinch && size != null) {
      final velocity = detail.velocity.pixelsPerSecond;
      if (velocity.distance > 400) {
        final dx = (velocity.dx * .1).clamp(
          -size.width * .28,
          size.width * .28,
        );
        final dy = (velocity.dy * .1).clamp(
          -size.height * .28,
          size.height * .28,
        );
        final desired = _unproject(
          _project(_center) - Offset(dx, dy) / _scale(_zoom),
        );
        _animateCamera(desired, _zoom);
        return;
      }
    }
    if (!_layoutSettling) setState(() => _frozenTileCamera = null);
  }

  void _flagTileFailure() {
    if (_tileFailure || _tileFailureScheduled) return;
    _tileFailureScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        setState(() {
          _tileFailure = true;
          _tileFailureScheduled = false;
        });
      }
    });
  }

  int get _pendingTiles =>
      _visibleTileKeys.where((key) => !_tileResults.containsKey(key)).length;
  bool get _hasTileError =>
      _tileFailure || _tileResults.values.any((loaded) => !loaded);

  void _syncTileSet(Set<String> keys) {
    if (keys.length == _visibleTileKeys.length &&
        keys.containsAll(_visibleTileKeys)) {
      return;
    }
    _visibleTileKeys = keys;
    // Keep per-view bookkeeping bounded; Flutter's image cache handles reuse.
    _tileResults.removeWhere((key, _) => !keys.contains(key));
    _scheduledTiles.removeWhere((key) => !keys.contains(key));
  }

  void _markTile(String key, bool loaded) {
    if (!_visibleTileKeys.contains(key) ||
        _tileResults.containsKey(key) ||
        !_scheduledTiles.add(key)) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduledTiles.remove(key);
      if (mounted &&
          _visibleTileKeys.contains(key) &&
          !_tileResults.containsKey(key)) {
        setState(() => _tileResults[key] = loaded);
      }
    });
  }

  List<Widget> _tiles(
    Size size,
    TileConfig config,
    GeoPoint tileCenter,
    double tileZoom,
  ) {
    final z = tileZoom.floor().clamp(config.minZoom, config.maxZoom);
    final edge = 1 << z;
    final center = _project(tileCenter) * edge.toDouble();
    final tileSize = _scale(tileZoom) / edge;
    final xMin = (center.dx - size.width / 2 / tileSize).floor();
    // Only tiles intersecting the visible raster viewport; the exclusive
    // upper edge can fall exactly on a tile boundary.
    final xMax = (center.dx + size.width / 2 / tileSize).ceil() - 1;
    final yMin = math.max(0, (center.dy - size.height / 2 / tileSize).floor());
    final yMax = math.min(
      edge - 1,
      (center.dy + size.height / 2 / tileSize).ceil() - 1,
    );
    final result = <Widget>[];
    final keys = <String>{};
    outer:
    for (int y = yMin; y <= yMax; y++) {
      for (int x = xMin; x <= xMax; x++) {
        if (result.length >= 128) break outer;
        final wrappedX = ((x % edge) + edge) % edge;
        final String url;
        try {
          url = config.tileUrl(z, wrappedX, y);
        } on ArgumentError {
          _flagTileFailure();
          break outer;
        } on FormatException {
          _flagTileFailure();
          break outer;
        }
        // Config value hash, never a credential-containing URL or transient
        // object identity. Equivalent app rebuilds retain image widgets.
        final tileKey = 'tile-$z-$x-$y-${config.hashCode}';
        keys.add(tileKey);
        result.add(
          Positioned(
            key: ValueKey(tileKey),
            left: size.width / 2 + (x - center.dx) * tileSize,
            top: size.height / 2 + (y - center.dy) * tileSize,
            width: tileSize + .5,
            height: tileSize + .5,
            child: IgnorePointer(
              child: Image.network(
                url,
                headers: config.headers,
                fit: BoxFit.fill,
                excludeFromSemantics: true,
                frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
                  if (frame != null || wasSynchronouslyLoaded) {
                    _markTile(tileKey, true);
                  }
                  if (wasSynchronouslyLoaded || !_motionEnabled) return child;
                  // Fade a newly loaded tile over the local schematic placeholder.
                  // No opacity animation makes additional network requests.
                  return AnimatedOpacity(
                    opacity: frame == null ? 0 : 1,
                    duration: WsDuration.fast,
                    curve: WsEasing.standard,
                    child: child,
                  );
                },
                errorBuilder: (_, _, _) {
                  _markTile(tileKey, false);
                  return const SizedBox.expand();
                },
              ),
            ),
          ),
        );
      }
    }
    _syncTileSet(keys);
    return result;
  }

  Widget _tileLayer(Size size, TileConfig config) {
    final frozen = _frozenTileCamera;
    final tileCenter = frozen?.center ?? _center;
    final tileZoom = frozen?.zoom ?? _zoom;
    final visualScale = _scale(_zoom);
    final frozenScale = _scale(tileZoom);
    final from = _project(tileCenter), to = _project(_center);
    final translate = Offset(
      _wrappedDx(from.dx - to.dx) * visualScale,
      (from.dy - to.dy) * visualScale,
    );
    return Positioned.fill(
      child: IgnorePointer(
        child: Transform.translate(
          offset: translate,
          child: Transform.scale(
            scale: visualScale / frozenScale,
            alignment: Alignment.center,
            child: Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.none,
              children: _tiles(size, config, tileCenter, tileZoom),
            ),
          ),
        ),
      ),
    );
  }

  Color _markerColor(BuildContext context, RideMarkerKind kind) {
    final c = context.ws;
    return switch (kind) {
      RideMarkerKind.pickup => c.mapMarker,
      RideMarkerKind.dropoff => c.negative,
      RideMarkerKind.driver => c.mapRoute,
      RideMarkerKind.waypoint => c.mapRouteDone,
    };
  }

  IconData _markerIcon(RideMarkerKind kind) => switch (kind) {
    RideMarkerKind.pickup => Icons.my_location_rounded,
    RideMarkerKind.dropoff => Icons.flag_rounded,
    RideMarkerKind.driver => Icons.local_taxi_rounded,
    RideMarkerKind.waypoint => Icons.place_rounded,
  };

  Widget _marker(BuildContext context, Size size, RideMarker marker) {
    final at = _screen(_displayMarkerPoint(marker), size);
    final c = context.ws;
    final color = _markerColor(context, marker.kind);
    final fg = marker.kind == RideMarkerKind.dropoff
        ? c.backgroundPrimary
        : color.computeLuminance() > .42
        ? (c.contentPrimary.computeLuminance() < .42
              ? c.contentPrimary
              : c.contentInverse)
        : (c.contentPrimary.computeLuminance() > .42
              ? c.contentPrimary
              : c.contentInverse);
    final pulse =
        _motionEnabled &&
        _endpointArrivals.contains(marker.id) &&
        _pulseController.value < 1;
    final pulseProgress = pulse
        ? WsMotion.pulse.curve.transform(_pulseController.value)
        : 1.0;
    Widget glyph() => Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        if (pulse)
          IgnorePointer(
            child: Transform.scale(
              scale: 1 + .65 * pulseProgress,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: color.withValues(alpha: (1 - pulseProgress) * .55),
                    width: 2.5,
                  ),
                ),
              ),
            ),
          ),
        Transform.scale(
          scale: pulse
              ? WsMotion.scaleFrom + (1 - WsMotion.scaleFrom) * pulseProgress
              : 1,
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color,
              border: Border.all(color: c.mapGround, width: 3),
              boxShadow: context.wsShadows.s500,
            ),
            child: Center(
              child: Icon(
                _markerIcon(marker.kind),
                color: fg,
                size: WsSpace.s500,
              ),
            ),
          ),
        ),
      ],
    );
    final child = marker.onTap == null
        ? IgnorePointer(
            child: Semantics(
              label: marker.label,
              child: Tooltip(message: marker.label, child: glyph()),
            ),
          )
        : Tooltip(
            message: marker.label,
            child: WsPressable(
              onPressed: marker.onTap,
              semanticLabel: marker.label,
              builder: (context, state) => glyph(),
            ),
          );
    return Positioned(
      key: ValueKey('ride-marker-${marker.id}'),
      left: at.dx - 22,
      top: at.dy - 22,
      width: 44,
      height: 44,
      child: child,
    );
  }

  Widget _notice(BuildContext context, String message) {
    final colors = context.ws;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.backgroundSecondary,
        border: Border.all(color: colors.borderOpaque),
        borderRadius: BorderRadius.circular(WsRadius.r200),
        boxShadow: context.wsShadows.s400,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: WsSpace.s200,
          vertical: WsSpace.s100,
        ),
        child: Text(
          message,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: WsType.labelSmall.copyWith(color: colors.contentPrimary),
        ),
      ),
    );
  }

  Widget _zoomControls(BuildContext context, {bool compact = false}) {
    Widget button(String label, IconData icon, VoidCallback? press) => Tooltip(
      message: label,
      child: WsIconButton(
        icon: icon,
        semanticLabel: label,
        onPressed: press,
        kind: WsIconButtonKind.floating,
      ),
    );
    final fit = button(
      'Fit route and markers',
      Icons.center_focus_strong_rounded,
      () {
        final size = _viewport;
        if (size != null) {
          _autoFit = true;
          _followBounds = true;
          _activeFocus = null;
          _fit(size, animated: true);
        }
      },
    );
    if (compact) return fit;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        button(
          'Zoom in',
          Icons.add_rounded,
          _zoom >= _maxZoom ? null : () => _zoomTo(_zoom + 1),
        ),
        const SizedBox(height: WsSpace.s100),
        button(
          'Zoom out',
          Icons.remove_rounded,
          _zoom <= _minZoom ? null : () => _zoomTo(_zoom - 1),
        ),
        if (_points.isNotEmpty) ...[const SizedBox(height: WsSpace.s100), fit],
      ],
    );
  }

  Widget _map(BuildContext context, Size size) {
    final layoutChanged =
        _viewport != size || _lastContentPadding != widget.contentPadding;
    _viewport = size;
    _lastContentPadding = widget.contentPadding;
    if (!_initialFit && size.width > 100 && size.height > 100) {
      _initialFit = true;
      if (_followBounds) {
        _fit(size);
      } else {
        _center = _centerInFrame(
          _activeFocus ?? widget.center ?? _defaultCenter,
          _zoom,
          size,
        );
      }
    } else if (_initialFit && layoutChanged) {
      _reframeLayout(size);
    }
    final chrome = _exposedRect(size, widget.controlsPadding);
    final tiles = widget.tileConfig;
    final hasSimulated = tiles == null || widget.simulatedRoute;
    final route = widget.route
        .map((p) => _screen(p, size))
        .toList(growable: false);
    final color = context.ws.mapRoute;
    final children = <Widget>[
      const Positioned.fill(child: RideSchematicMap()),
      if (tiles != null) _tileLayer(size, tiles),
      Positioned.fill(
        child: IgnorePointer(
          child: CustomPaint(
            key: const ValueKey('ride-route-overlay'),
            painter: _RoutePainter(
              points: route,
              color: color,
              halo: context.ws.mapGround,
              dashed: hasSimulated,
              reveal: _motionEnabled
                  ? WsEasing.standard.transform(_routeController.value)
                  : 1,
            ),
          ),
        ),
      ),
      for (final marker in widget.markers) _marker(context, size, marker),
      Positioned(
        left: chrome.left + WsSpace.s200,
        bottom: size.height - chrome.bottom + WsSpace.s200,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: math.max(chrome.width - 16, 40),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (tiles == null)
                _notice(context, 'SCHEMATIC MAP · NOT FOR NAVIGATION'),
              if (tiles != null &&
                  !tiles.isMapbox &&
                  !tiles.urlTemplate.contains('api.mapbox.com/styles/'))
                _notice(context, tiles.attribution),
              if (tiles != null &&
                  (tiles.isMapbox ||
                      tiles.urlTemplate.contains('api.mapbox.com/styles/')))
                MapboxAttribution(
                  maxar: tiles.maxarAttribution,
                  center: _center,
                  zoom: _zoom,
                ),
              if (tiles != null &&
                  (_hasTileError ||
                      widget.simulatedRoute ||
                      _pendingTiles > 0 ||
                      _frozenTileCamera != null)) ...[
                const SizedBox(height: WsSpace.s100),
                _notice(
                  context,
                  [
                    if (_hasTileError)
                      'Some map tiles unavailable · schematic fallback',
                    if (_frozenTileCamera != null) 'Moving map view',
                    if (_frozenTileCamera == null && _pendingTiles > 0)
                      'Loading map tiles',
                    if (widget.simulatedRoute)
                      'Simulated route — not for navigation',
                  ].join(' · '),
                ),
              ],
            ],
          ),
        ),
      ),

      if (widget.interactive &&
          chrome.width >= 64 &&
          (chrome.height >= 210 ||
              (chrome.height >= 100 && _points.isNotEmpty)))
        Positioned(
          right: size.width - chrome.right + 8,
          top: chrome.top + 8,
          width: 48,
          child: _zoomControls(context, compact: chrome.height < 210),
        ),
    ];
    return ClipRect(
      child: Listener(
        onPointerSignal: widget.interactive
            ? (signal) {
                if (signal is PointerScrollEvent) {
                  _zoomTo(
                    _zoom + (signal.scrollDelta.dy < 0 ? 0.5 : -0.5),
                    at: signal.localPosition,
                  );
                }
              }
            : null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onScaleStart: widget.interactive ? _trackStart : null,
          onScaleUpdate: widget.interactive ? _trackUpdate : null,
          onScaleEnd: widget.interactive ? _trackEnd : null,
          onTapUp: widget.onTap == null
              ? null
              : (details) =>
                    widget.onTap!(_pointAt(details.localPosition, size)),
          child: Stack(fit: StackFit.expand, children: children),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.hasBoundedWidth ? constraints.maxWidth : 320.0;
      final desiredHeight =
          widget.height ??
          (constraints.hasBoundedHeight ? constraints.maxHeight : 260.0);
      final size = Size(width, constraints.constrainHeight(desiredHeight));
      if (size.isEmpty) return const SizedBox.shrink();
      return SizedBox(
        width: size.width,
        height: size.height,
        child: _map(context, size),
      );
    },
  );
}

class _RoutePainter extends CustomPainter {
  final List<Offset> points;
  final Color color;
  final Color halo;
  final bool dashed;
  final double reveal;
  _RoutePainter({
    required this.points,
    required this.color,
    required this.halo,
    required this.dashed,
    required this.reveal,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2 || reveal <= 0) return;
    // Split wrapped-world discontinuities so a short date-line crossing does
    // not draw a line across the entire viewport.
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      final p = points[i], prev = points[i - 1];
      if ((p.dx - prev.dx).abs() > math.max(size.width * 5, 3000)) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    final border = Paint()
      ..color = halo
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (!dashed && reveal >= 1) {
      canvas.drawPath(path, border);
      canvas.drawPath(path, line);
      return;
    }
    final segments = path.computeMetrics().toList();
    final total = segments.fold<double>(
      0,
      (sum, segment) => sum + segment.length,
    );
    double remaining = total * reveal.clamp(0.0, 1.0);
    for (final segment in segments) {
      if (remaining <= 0) break;
      final visible = math.min(remaining, segment.length);
      // The geometry can extend past the viewport at high zoom. Bound dashed
      // path work and always reveal just the current animated prefix.
      if (!dashed || visible > 100000) {
        final part = segment.extractPath(0, visible);
        canvas.drawPath(part, border);
        canvas.drawPath(part, line);
      } else {
        for (var start = 0.0; start < visible; start += 15) {
          final part = segment.extractPath(start, math.min(start + 9, visible));
          canvas.drawPath(part, border);
          canvas.drawPath(part, line);
        }
      }
      remaining -= segment.length;
    }
  }

  @override
  bool shouldRepaint(covariant _RoutePainter oldDelegate) =>
      oldDelegate.points != points ||
      oldDelegate.color != color ||
      oldDelegate.halo != halo ||
      oldDelegate.dashed != dashed ||
      oldDelegate.reveal != reveal;
}
