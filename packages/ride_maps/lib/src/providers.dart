import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

import 'geo.dart';

/// A stable, UI-friendly failure. No credentials or precise locations are logged.
class RideGeoException implements Exception {
  final String message;
  const RideGeoException(this.message);
  @override
  String toString() => message;
}

/// Injected geospatial search and route service. The demo factory never calls a
/// network provider. Configure authorized HTTPS endpoints explicitly for live use.
abstract class RideGeoService {
  factory RideGeoService.demo() = DemoGeoProvider;
  factory RideGeoService.network({
    required Uri geocodingEndpoint,
    required Uri routingEndpoint,
    Map<String, String> headers,
    Duration timeout,
    http.Client? client,
    bool fallbackToDemo,
  }) = NetworkGeoProvider;

  factory RideGeoService.mapbox({
    required String publicToken,
    String profile,
    String language,
    String? country,
    bool permanentGeocoding,
    bool useSearchBox,
    Duration timeout,
    http.Client? client,
  }) = MapboxGeoProvider;

  Future<List<PlaceResult>> search(String query, {int limit = 8});
  Future<RouteResult> route(GeoPoint from, GeoPoint to);
  void close();
}

/// Local fixtures for exercising the whole booking/dispatch flow. These are
/// approximate positions, not validated street addresses or navigation data.
class DemoGeoProvider implements RideGeoService {
  const DemoGeoProvider();

  static const places = [
    PlaceResult(
      id: 'sd-airport',
      name: 'San Diego International Airport',
      address: 'Harbor Drive, San Diego (demo)',
      point: GeoPoint(32.7338, -117.1933),
      simulated: true,
    ),
    PlaceResult(
      id: 'sd-downtown',
      name: 'Downtown San Diego',
      address: 'San Diego, California (demo)',
      point: GeoPoint(32.7157, -117.1611),
      simulated: true,
    ),
    PlaceResult(
      id: 'sd-gaslamp',
      name: 'Gaslamp Quarter',
      address: 'Fifth Avenue, San Diego (demo)',
      point: GeoPoint(32.7112, -117.1603),
      simulated: true,
    ),
    PlaceResult(
      id: 'sd-balboa',
      name: 'Balboa Park',
      address: 'Park Boulevard, San Diego (demo)',
      point: GeoPoint(32.7313, -117.1466),
      simulated: true,
    ),
    PlaceResult(
      id: 'sd-zoo',
      name: 'San Diego Zoo',
      address: 'Zoo Drive, San Diego (demo)',
      point: GeoPoint(32.7353, -117.1490),
      simulated: true,
    ),
    PlaceResult(
      id: 'sd-la-jolla',
      name: 'La Jolla Cove',
      address: 'La Jolla, San Diego (demo)',
      point: GeoPoint(32.8500, -117.2728),
      simulated: true,
    ),
    PlaceResult(
      id: 'sd-old-town',
      name: 'Old Town Transit Center',
      address: 'Old Town, San Diego (demo)',
      point: GeoPoint(32.7553, -117.1996),
      simulated: true,
    ),
    PlaceResult(
      id: 'sd-pacific-beach',
      name: 'Pacific Beach',
      address: 'Pacific Beach, San Diego (demo)',
      point: GeoPoint(32.7979, -117.2561),
      simulated: true,
    ),
    PlaceResult(
      id: 'sd-mission-valley',
      name: 'Mission Valley',
      address: 'Mission Valley, San Diego (demo)',
      point: GeoPoint(32.7760, -117.1558),
      simulated: true,
    ),
    PlaceResult(
      id: 'sd-petco',
      name: 'Petco Park',
      address: 'Park Boulevard, San Diego (demo)',
      point: GeoPoint(32.7076, -117.1570),
      simulated: true,
    ),
    PlaceResult(
      id: 'sd-fashion-valley',
      name: 'Fashion Valley',
      address: 'Fashion Valley, San Diego (demo)',
      point: GeoPoint(32.7680, -117.1662),
      simulated: true,
    ),
    PlaceResult(
      id: 'sd-seaport',
      name: 'Seaport Village',
      address: 'Harbor Drive, San Diego (demo)',
      point: GeoPoint(32.7094, -117.1702),
      simulated: true,
    ),
  ];

  @override
  Future<List<PlaceResult>> search(String query, {int limit = 8}) async {
    _checkLimit(limit);
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return places.take(limit).toList(growable: false);
    final tokens = q.split(RegExp(r'\s+'));
    return places
        .where((p) {
          final text = '${p.name} ${p.address}'.toLowerCase();
          return tokens.every(text.contains);
        })
        .take(limit)
        .toList(growable: false);
  }

  @override
  Future<RouteResult> route(GeoPoint from, GeoPoint to) async {
    // Schematic L bend. Never follow these coordinates on the road.
    final elbow = GeoPoint(to.latitude, from.longitude);
    final first = distanceMeters(from, elbow);
    final second = distanceMeters(elbow, to);
    final meters = first + second;
    final firstSeconds = estimateTravelTime(first).inSeconds;
    final secondSeconds = estimateTravelTime(second).inSeconds;
    final steps = [
      RouteStep(
        instruction: 'Demo only: Begin following the schematic path.',
        maneuverType: 'depart',
        location: from,
        distanceMeters: first,
        durationSeconds: firstSeconds,
        simulated: true,
        points: [from, elbow],
      ),
      RouteStep(
        instruction: 'Demo only: Continue along the schematic segment.',
        maneuverType: 'continue',
        location: elbow,
        distanceMeters: second,
        durationSeconds: secondSeconds,
        simulated: true,
        points: [elbow, to],
      ),
      RouteStep(
        instruction: 'Demo only: Simulated arrival at destination.',
        maneuverType: 'arrive',
        location: to,
        distanceMeters: 0,
        durationSeconds: 0,
        simulated: true,
      ),
    ];
    return RouteResult(
      points: [from, elbow, to],
      distanceMeters: meters,
      durationSeconds: firstSeconds + secondSeconds,
      simulated: true,
      source: 'Offline schematic (not real road routing)',
      legs: [
        RouteLeg(
          summary: 'Demo only: schematic route',
          distanceMeters: meters,
          durationSeconds: firstSeconds + secondSeconds,
          simulated: true,
          steps: steps,
        ),
      ],
    );
  }

  @override
  void close() {}
}

void _checkLimit(int limit) {
  if (limit < 1 || limit > 50) throw ArgumentError.value(limit, 'limit');
}

/// Nominatim-compatible search and OSRM-compatible routing. The endpoints must
/// be operated/authorized by your application. Nothing is configured by default.
/// Fallback, if explicitly enabled, returns marked simulated results only.
class NetworkGeoProvider implements RideGeoService {
  final Uri geocodingEndpoint;
  final Uri routingEndpoint;
  final Map<String, String> headers;
  final Duration timeout;
  final bool fallbackToDemo;
  final http.Client _client;
  final bool _ownsClient;
  bool _closed = false;

  NetworkGeoProvider({
    required this.geocodingEndpoint,
    required this.routingEndpoint,
    Map<String, String> headers = const {},
    this.timeout = const Duration(seconds: 12),
    http.Client? client,
    this.fallbackToDemo = false,
  }) : headers = Map.unmodifiable(headers),
       _client = client ?? http.Client(),
       _ownsClient = client == null {
    _validateEndpoint(geocodingEndpoint);
    _validateEndpoint(routingEndpoint);
    if (timeout <= Duration.zero) throw ArgumentError.value(timeout, 'timeout');
  }

  String get routeSourceName => 'Configured routing provider';

  static void _validateEndpoint(Uri endpoint) {
    final local = const {
      'localhost',
      '127.0.0.1',
      '::1',
      '10.0.2.2',
    }.contains(endpoint.host);
    if (endpoint.host.isEmpty ||
        endpoint.userInfo.isNotEmpty ||
        (endpoint.scheme != 'https' && !(local && endpoint.scheme == 'http'))) {
      throw ArgumentError(
        'Use a valid HTTPS provider endpoint (local HTTP only for development).',
      );
    }
  }

  Future<dynamic> _get(Uri uri) async {
    if (_closed) throw const RideGeoException('Location service is closed.');
    try {
      final response = await _client
          .get(uri, headers: {'Accept': 'application/json', ...headers})
          .timeout(timeout);
      if (response.statusCode == 429) {
        throw const RideGeoException(
          'Location provider is busy. Try again shortly.',
        );
      }
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw const RideGeoException(
          'Location provider authorization failed. Check the public token or provider restrictions.',
        );
      }
      if (response.statusCode != 200) {
        throw const RideGeoException('Location provider returned an error.');
      }
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on TimeoutException {
      throw const RideGeoException('Location provider timed out.');
    } on FormatException {
      throw const RideGeoException('Location provider returned invalid data.');
    } on http.ClientException {
      throw const RideGeoException('Location provider is unreachable.');
    }
  }

  @override
  Future<List<PlaceResult>> search(String query, {int limit = 8}) async {
    _checkLimit(limit);
    final q = query.trim();
    if (q.isEmpty) return const [];
    if (q.length > 300) throw const RideGeoException('Search is too long.');
    final uri = geocodingEndpoint.replace(
      queryParameters: {
        ...geocodingEndpoint.queryParameters,
        'q': q,
        'format': 'jsonv2',
        'limit': '$limit',
      },
    );
    try {
      final result = await _get(uri);
      if (result is! List) throw const FormatException('Expected list.');
      final places = <PlaceResult>[];
      for (final entry in result.take(limit)) {
        if (entry is! Map) continue;
        final data = Map<String, dynamic>.from(entry);
        try {
          final point = GeoPoint.fromJson(data);
          final address = data['display_name']?.toString() ?? '';
          if (address.trim().isEmpty) continue;
          final candidate = data['name']?.toString().trim();
          places.add(
            PlaceResult(
              id: '${data['place_id'] ?? point}',
              name: candidate == null || candidate.isEmpty
                  ? address.split(',').first
                  : candidate,
              address: address,
              point: point,
              simulated: false,
            ),
          );
        } on FormatException {
          // Bad rows must not hide usable provider results.
        }
      }
      if (result.isNotEmpty && places.isEmpty) {
        throw const FormatException('All place results invalid.');
      }
      return places;
    } on FormatException {
      if (fallbackToDemo) {
        return const DemoGeoProvider().search(q, limit: limit);
      }
      throw const RideGeoException('Search provider returned invalid places.');
    } on RideGeoException {
      if (fallbackToDemo) {
        return const DemoGeoProvider().search(q, limit: limit);
      }
      rethrow;
    }
  }

  @override
  Future<RouteResult> route(GeoPoint from, GeoPoint to) async {
    final base = routingEndpoint.path.replaceFirst(RegExp(r'/+$'), '');
    final coords =
        '${from.longitude},${from.latitude};${to.longitude},${to.latitude}';
    final uri = routingEndpoint.replace(
      path: '$base/$coords',
      queryParameters: {
        ...routingEndpoint.queryParameters,
        'overview': 'full',
        'geometries': 'geojson',
        'steps': 'true',
      },
    );
    try {
      final data = await _get(uri);
      if (data is! Map || data['code'] != 'Ok') {
        throw const RideGeoException(
          'No route is available between those locations.',
        );
      }
      final routes = data['routes'];
      if (routes is! List || routes.isEmpty || routes.first is! Map) {
        throw const FormatException('Missing routes.');
      }
      final route = routes.first as Map;
      final geometry = route['geometry'];
      if (geometry is! Map || geometry['coordinates'] is! List) {
        throw const FormatException('Missing route geometry.');
      }
      final coordinates = geometry['coordinates'] as List;
      if (coordinates.length < 2 || coordinates.length > 100000) {
        throw const FormatException('Invalid route geometry length.');
      }
      final points = <GeoPoint>[];
      for (final item in coordinates) {
        if (item is! List || item.length < 2) {
          throw const FormatException('Invalid geometry.');
        }
        points.add(GeoPoint.fromJson({'lon': item[0], 'lat': item[1]}));
      }
      final distance = _metric(route['distance']);
      final seconds = _metric(route['duration']);
      return RouteResult(
        points: points,
        distanceMeters: distance,
        durationSeconds: math.max(0, seconds.round()),
        simulated: false,
        source: routeSourceName,
        legs: _parseLegs(route['legs']),
      );
    } on FormatException {
      if (fallbackToDemo) return const DemoGeoProvider().route(from, to);
      throw const RideGeoException(
        'Routing provider returned invalid geometry.',
      );
    } on RideGeoException {
      if (fallbackToDemo) return const DemoGeoProvider().route(from, to);
      rethrow;
    }
  }

  static List<RouteLeg> _parseLegs(dynamic value) {
    // Older or proxy providers may supply geometry only. In that case callers
    // can display the route, but must not invent turn instructions.
    if (value == null) return const [];
    if (value is! List || value.length > 128) {
      throw const FormatException('Invalid route legs.');
    }
    final legs = <RouteLeg>[];
    int count = 0;
    for (final item in value) {
      if (item is! Map) throw const FormatException('Invalid leg.');
      final rawSteps = item['steps'];
      if (rawSteps != null && rawSteps is! List) {
        throw const FormatException('Invalid leg steps.');
      }
      final steps = <RouteStep>[];
      for (final raw in (rawSteps as List? ?? const [])) {
        if (++count > 10000 || raw is! Map) {
          throw const FormatException('Invalid route steps.');
        }
        final maneuver = raw['maneuver'];
        if (maneuver is! Map ||
            maneuver['type'] is! String ||
            maneuver['location'] is! List ||
            (maneuver['location'] as List).length < 2) {
          throw const FormatException('Invalid maneuver data.');
        }
        final type = _text(maneuver['type']) ?? '';
        if (type.isEmpty) throw const FormatException('Invalid maneuver type.');
        final modifier = _text(maneuver['modifier']);
        final road = _text(raw['name']) ?? _text(raw['ref']);
        final coords = maneuver['location'] as List;
        final loc = GeoPoint.fromJson({'lon': coords[0], 'lat': coords[1]});
        final exit = maneuver['exit'];
        final exitNumber = exit is int && exit > 0 ? exit : null;
        final geometry = raw['geometry'];
        final stepPoints = <GeoPoint>[];
        if (geometry != null) {
          if (geometry is! Map || geometry['coordinates'] is! List) {
            throw const FormatException('Invalid step geometry.');
          }
          final points = geometry['coordinates'] as List;
          if (points.length > 25000) {
            throw const FormatException('Step geometry too large.');
          }
          for (final point in points) {
            if (point is! List || point.length < 2) {
              throw const FormatException('Invalid step geometry coordinate.');
            }
            stepPoints.add(
              GeoPoint.fromJson({'lon': point[0], 'lat': point[1]}),
            );
          }
        }
        steps.add(
          RouteStep(
            instruction:
                _text(maneuver['instruction']) ??
                _instruction(type, modifier, road, exitNumber),
            maneuverType: type,
            modifier: modifier,
            roadName: road,
            location: loc,
            distanceMeters: _metric(raw['distance']),
            durationSeconds: _metric(raw['duration']).round(),
            simulated: false,
            exitNumber: exitNumber,
            points: stepPoints,
          ),
        );
      }
      legs.add(
        RouteLeg(
          summary: _text(item['summary']) ?? '',
          distanceMeters: _metric(item['distance']),
          durationSeconds: _metric(item['duration']).round(),
          simulated: false,
          steps: steps,
        ),
      );
    }
    return legs;
  }

  // Provider-supplied names remain plain text and are bounded for UI rendering.
  static String? _text(dynamic raw) {
    if (raw is! String) return null;
    final text = raw.replaceAll(RegExp(r'[\x00-\x1F\x7F]'), ' ').trim();
    if (text.isEmpty) return null;
    return text.length > 200 ? text.substring(0, 200) : text;
  }

  static String _instruction(
    String type,
    String? modifier,
    String? road,
    int? exit,
  ) {
    final onto = road == null ? '' : ' onto $road';
    final on = road == null ? '' : ' on $road';
    final toward = road == null ? '' : ' toward $road';
    final direction = switch (modifier) {
      'left' => 'left',
      'right' => 'right',
      'slight left' => 'slightly left',
      'slight right' => 'slightly right',
      'sharp left' => 'sharply left',
      'sharp right' => 'sharply right',
      'straight' => 'straight',
      'uturn' => 'a U-turn',
      _ => null,
    };
    return switch (type) {
      'depart' => road == null ? 'Start on the route.' : 'Start on $road.',
      'arrive' => 'Arrive at your destination.',
      'turn' || 'end of road' => switch (direction) {
        'a U-turn' => 'Make a U-turn$onto.',
        'straight' => 'Continue straight$onto.',
        null => 'Follow the route$onto.',
        _ => 'Turn $direction$onto.',
      },
      'new name' || 'continue' =>
        modifier == 'uturn' ? 'Make a U-turn$onto.' : 'Continue$on.',
      'merge' =>
        direction == null || direction == 'straight' || direction == 'a U-turn'
            ? 'Merge$onto.'
            : 'Merge $direction$onto.',
      'fork' =>
        direction == null || direction == 'a U-turn'
            ? 'Keep following the route$toward.'
            : 'Keep $direction at the fork$toward.',
      'on ramp' => 'Take the entrance ramp$toward.',
      'off ramp' => 'Take the exit ramp$toward.',
      'roundabout' || 'rotary' || 'roundabout turn' =>
        exit == null
            ? 'Enter the roundabout$toward.'
            : 'Enter the roundabout and take exit $exit$onto.',
      'exit roundabout' || 'exit rotary' => 'Exit the roundabout$onto.',
      _ => 'Follow the configured route$toward.',
    };
  }

  static double _metric(dynamic value) {
    if (value is! num || !value.isFinite || value < 0) {
      throw const FormatException('Invalid route metric.');
    }
    return value.toDouble();
  }

  @override
  void close() {
    _closed = true;
    if (_ownsClient) _client.close();
  }
}

/// Accepts a Mapbox public token only. Never pass secret tokens into a client.
/// Validation failures intentionally omit the supplied token.
String requireMapboxPublicToken(String input) {
  final token = input.trim();
  if (!RegExp(r'^pk\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$').hasMatch(token)) {
    throw ArgumentError(
      'Mapbox configuration requires a valid public pk token.',
    );
  }
  return token;
}

/// Mapbox Geocoding v6 (or explicit one-off Search Box POI search) plus
/// Directions v5. Mapbox requests are metered and opt-in; construction alone
/// performs no network request. A permanent-storage geocoding flag is explicit
/// and must only be enabled after the deployment owner authorizes its cost.
class MapboxGeoProvider extends NetworkGeoProvider {
  final String language;
  final String? country;
  final bool permanentGeocoding;
  final bool useSearchBox;

  MapboxGeoProvider({
    required String publicToken,
    String profile = 'driving',
    this.language = 'en',
    this.country,
    this.permanentGeocoding = false,
    this.useSearchBox = false,
    super.timeout,
    super.client,
  }) : super(
         geocodingEndpoint: _mapboxSearchEndpoint(
           publicToken,
           useSearchBox,
           permanentGeocoding,
         ),
         routingEndpoint: _mapboxRouteEndpoint(publicToken, profile, language),
       ) {
    if (language.trim().isEmpty) {
      throw ArgumentError('Mapbox language is required.');
    }
    if (country != null &&
        !RegExp(r'^[A-Za-z]{2}(,[A-Za-z]{2})*$').hasMatch(country!)) {
      throw ArgumentError('Mapbox country must contain ISO country codes.');
    }
  }

  @override
  String get routeSourceName => 'Mapbox Directions v5';

  static Uri _mapboxSearchEndpoint(
    String token,
    bool searchBox,
    bool permanent,
  ) {
    if (searchBox && permanent) {
      throw ArgumentError(
        'Mapbox Search Box does not permit permanent storage.',
      );
    }
    return Uri.https(
      'api.mapbox.com',
      searchBox ? '/search/searchbox/v1/forward' : '/search/geocode/v6/forward',
      {'access_token': requireMapboxPublicToken(token)},
    );
  }

  static Uri _mapboxRouteEndpoint(
    String token,
    String profile,
    String language,
  ) {
    if (!const {
      'driving',
      'driving-traffic',
      'walking',
      'cycling',
    }.contains(profile)) {
      throw ArgumentError('Unsupported Mapbox directions profile.');
    }
    return Uri.https('api.mapbox.com', '/directions/v5/mapbox/$profile', {
      'access_token': requireMapboxPublicToken(token),
      'language': language,
      'alternatives': 'false',
    });
  }

  @override
  Future<List<PlaceResult>> search(String query, {int limit = 8}) async {
    _checkLimit(limit);
    final q = query.trim();
    if (q.isEmpty) return const [];
    if (q.length > 256 ||
        (!useSearchBox &&
            (q.contains(';') || q.split(RegExp(r'\s+')).length > 20))) {
      throw const RideGeoException('Shorten the Mapbox search query.');
    }
    final uri = geocodingEndpoint.replace(
      queryParameters: {
        ...geocodingEndpoint.queryParameters,
        'q': q,
        'limit': '${math.min(limit, 10)}',
        'language': language,
        'country': ?country,
        if (!useSearchBox) 'permanent': '$permanentGeocoding',
        if (!useSearchBox) 'autocomplete': 'false',
      },
    );
    try {
      final data = await _get(uri);
      if (data is! Map ||
          data['type'] != 'FeatureCollection' ||
          data['features'] is! List) {
        throw const FormatException('Invalid Mapbox search response.');
      }
      final entries = data['features'] as List;
      final results = <PlaceResult>[];
      for (final feature in entries.take(math.min(limit, 10))) {
        if (feature is! Map) continue;
        final geometry = feature['geometry'];
        final props = feature['properties'];
        if (geometry is! Map ||
            props is! Map ||
            geometry['type'] != 'Point' ||
            geometry['coordinates'] is! List ||
            (geometry['coordinates'] as List).length < 2) {
          continue;
        }
        final coords = geometry['coordinates'] as List;
        try {
          final point = GeoPoint.fromJson({'lon': coords[0], 'lat': coords[1]});
          final id =
              NetworkGeoProvider._text(props['mapbox_id']) ??
              NetworkGeoProvider._text(feature['id']);
          final name =
              NetworkGeoProvider._text(props['name_preferred']) ??
              NetworkGeoProvider._text(props['name']);
          final address =
              NetworkGeoProvider._text(props['full_address']) ??
              [
                NetworkGeoProvider._text(props['name']),
                NetworkGeoProvider._text(props['place_formatted']),
              ].whereType<String>().join(', ');
          if (id == null || (name == null && address.isEmpty)) continue;
          results.add(
            PlaceResult(
              id: id,
              name: name ?? address,
              address: address.isEmpty ? name! : address,
              point: point,
              simulated: false,
              storageAllowed: permanentGeocoding && !useSearchBox,
              source: 'Mapbox',
            ),
          );
        } on FormatException {
          // Skip malformed features without hiding usable rows.
        }
      }
      if (entries.isNotEmpty && results.isEmpty) {
        throw const FormatException('Invalid Mapbox search features.');
      }
      return results;
    } on FormatException {
      throw const RideGeoException('Mapbox returned invalid place results.');
    }
  }
}
