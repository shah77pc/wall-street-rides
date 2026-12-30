import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:ride_maps/ride_maps.dart';

import 'api.dart';

const configuredGeocoder = String.fromEnvironment(
  'GEOCODING_URL',
  defaultValue: String.fromEnvironment('GEOCODER_URL'),
);
const configuredRouter = String.fromEnvironment(
  'ROUTING_URL',
  defaultValue: String.fromEnvironment('ROUTER_URL'),
);
const configuredTiles = String.fromEnvironment(
  'TILE_URL_TEMPLATE',
  defaultValue: String.fromEnvironment('MAP_TILE_URL'),
);
const configuredAttribution = String.fromEnvironment(
  'TILE_ATTRIBUTION',
  defaultValue: String.fromEnvironment('MAP_ATTRIBUTION'),
);

const mapProvider = String.fromEnvironment('MAP_PROVIDER');
const mapboxPublicToken = String.fromEnvironment('MAPBOX_PUBLIC_TOKEN');
const mapboxStyleOwner = String.fromEnvironment(
  'MAPBOX_STYLE_OWNER',
  defaultValue: 'mapbox',
);
const mapboxStyleId = String.fromEnvironment(
  'MAPBOX_STYLE_ID',
  defaultValue: 'dark-v11',
);
const mapboxProfile = String.fromEnvironment(
  'MAPBOX_PROFILE',
  defaultValue: 'driving',
);
const mapboxLanguage = String.fromEnvironment(
  'MAPBOX_LANGUAGE',
  defaultValue: 'en',
);
const mapboxCountry = String.fromEnvironment('MAPBOX_COUNTRY');
const mapboxPermanentGeocoding = bool.fromEnvironment(
  'MAPBOX_PERMANENT_GEOCODING',
);
const mapboxUseSearchBox = bool.fromEnvironment('MAPBOX_USE_SEARCH_BOX');

bool get mapboxEnabled =>
    (!demoMode || const bool.fromEnvironment('MAPBOX_TEST_MODE')) &&
    mapProvider == 'mapbox' &&
    mapboxPublicToken.startsWith('pk.');

RideGeoService createGeoService() {
  if (mapboxEnabled) {
    return RideGeoService.mapbox(
      publicToken: mapboxPublicToken,
      profile: mapboxProfile,
      language: mapboxLanguage,
      country: mapboxCountry.isEmpty ? null : mapboxCountry,
      permanentGeocoding: mapboxPermanentGeocoding,
      useSearchBox: mapboxUseSearchBox,
    );
  }

  if (configuredGeocoder.isNotEmpty &&
      configuredRouter.isNotEmpty &&
      !demoMode) {
    return RideGeoService.network(
      geocodingEndpoint: Uri.parse(configuredGeocoder),
      routingEndpoint: Uri.parse(configuredRouter),
    );
  }
  return RideGeoService.demo();
}

TileConfig? get configuredTileConfig {
  if (mapboxEnabled) {
    return TileConfig.mapbox(
      publicToken: mapboxPublicToken,
      styleOwner: mapboxStyleOwner,
      styleId: mapboxStyleId,
    );
  }
  if (configuredTiles.isNotEmpty &&
      configuredAttribution.isNotEmpty &&
      !demoMode) {
    return TileConfig(
      urlTemplate: configuredTiles,
      attribution: configuredAttribution,
    );
  }
  return null;
}

GeoPoint placePoint(RidePlace place) =>
    GeoPoint(place.coordinates.lat, place.coordinates.lng);

class DriverController extends ChangeNotifier {
  DriverController(
    this.api, {
    LocationSource? locationSource,
    RideGeoService? geoService,
  }) : _providedLocationSource = locationSource,
       geoService = geoService ?? createGeoService();

  final DriverApi api;
  final LocationSource? _providedLocationSource;
  final RideGeoService geoService;
  LocationSource? _locationSource;
  DriverProfile? profile;
  List<Ride> rides = [];
  List<Ride> requests = [];
  Earnings? earnings;
  String? error;
  String? locationError;
  List<DriverNotification> notifications = [];
  int unreadNotifications = 0;
  String? nextNotificationCursor;
  String? notificationError;
  bool notificationsLoading = false;
  bool notificationsMutating = false;
  bool _notificationPrimed = false;
  bool _olderNotificationsLoaded = false;
  final Set<String> _seenNotifications = {};
  DriverNotification? _pendingDispatchAlert;

  GeoPoint? position;
  RouteResult? route;
  bool loading = false;
  bool refreshing = false;
  bool tracking = false;
  bool _sendingPosition = false;
  bool _disposed = false;
  int _generation = 0;
  Timer? _timer;
  Timer? _heartbeat;
  bool _foreground = true;
  bool _resumeTracking = false;
  bool _heartbeatBusy = false;
  StreamSubscription<GeoPoint>? _locationSubscription;
  final Set<String> _declined = {};
  String? _routeKey;

  Ride? get activeRide {
    for (final ride in rides) {
      if (ride.status.active) return ride;
    }
    return null;
  }

  List<Ride> get offers {
    return requests
        .where((ride) => !_declined.contains(ride.id))
        .toList(growable: false);
  }

  bool get signedIn => profile != null;

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  Future<void> signIn(String email, String password) => _action(() async {
    profile = await api.login(email, password);
    _startPolling();
    await refresh();
  });

  Future<void> register({
    required String name,
    required String email,
    required String password,
    String? phone,
  }) => _action(() async {
    profile = await api.register(
      name: name,
      email: email,
      password: password,
      phone: phone,
    );
    _startPolling();
    await refresh();
  });

  void _startPolling() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!loading) unawaited(refresh());
    });
  }

  Future<void> refresh() async {
    if (!signedIn || refreshing || _disposed) return;
    final generation = _generation;
    refreshing = true;
    final inbox = refreshNotifications();
    _emit();
    try {
      final result = await Future.wait<Object>([
        api.profile(),
        api.rides(),
        api.requests(),
        api.earnings(),
      ]);
      if (generation != _generation || _disposed) return;
      profile = result[0] as DriverProfile;
      rides = result[1] as List<Ride>;
      requests = result[2] as List<Ride>;
      earnings = result[3] as Earnings;
      if (profile?.online == false && tracking) await _stopLocation();
      error = null;
      unawaited(_refreshRoute());
    } catch (e) {
      if (generation == _generation) error = e.toString();
    } finally {
      if (generation == _generation) refreshing = false;
      _emit();
    }
    await inbox;
  }

  DriverNotification? takeDispatchAlert() {
    final alert = _pendingDispatchAlert;
    _pendingDispatchAlert = null;
    return alert;
  }

  Future<void> refreshNotifications({bool older = false}) async {
    if (!signedIn ||
        _disposed ||
        notificationsLoading ||
        notificationsMutating ||
        (older && nextNotificationCursor == null)) {
      return;
    }
    final generation = _generation;
    notificationsLoading = true;
    _emit();
    try {
      final page = await api.notifications(
        beforeId: older ? nextNotificationCursor : null,
      );
      if (generation != _generation || _disposed) return;
      if (_notificationPrimed && !older && profile?.online == true) {
        for (final item in page.items) {
          if (item.type == 'ride_requested' &&
              item.unread &&
              !_seenNotifications.contains(item.id)) {
            _pendingDispatchAlert = item;
            break;
          }
        }
      }
      _seenNotifications.addAll(page.items.map((item) => item.id));
      _notificationPrimed = true;
      _mergeNotifications(page.items);
      unreadNotifications = page.unreadCount;
      if (older) _olderNotificationsLoaded = true;
      if (older || !_olderNotificationsLoaded) {
        nextNotificationCursor = page.nextBeforeId;
      }
      notificationError = null;
    } catch (e) {
      if (generation == _generation) notificationError = e.toString();
    } finally {
      if (generation == _generation) notificationsLoading = false;
      _emit();
    }
  }

  void _mergeNotifications(List<DriverNotification> incoming) {
    final merged = {for (final item in notifications) item.id: item};
    for (final item in incoming) {
      merged[item.id] = item;
    }
    notifications = merged.values.toList()
      ..sort(
        (a, b) => (b.createdAt ?? DateTime(1970)).compareTo(
          a.createdAt ?? DateTime(1970),
        ),
      );
  }

  Future<void> markNotificationRead(DriverNotification item) async {
    if (!item.unread || notificationsMutating || notificationsLoading) return;
    final generation = _generation;
    notificationsMutating = true;
    _emit();
    try {
      final result = await api.markNotificationRead(item.id);
      if (generation != _generation || _disposed) return;
      _mergeNotifications([result]);
      if (!result.unread && unreadNotifications > 0) unreadNotifications--;
      notificationError = null;
    } catch (e) {
      if (generation == _generation) notificationError = e.toString();
    } finally {
      if (generation == _generation) notificationsMutating = false;
      _emit();
    }
  }

  Future<void> markAllNotificationsRead() async {
    if (notificationsMutating ||
        notificationsLoading ||
        unreadNotifications == 0) {
      return;
    }
    final generation = _generation;
    notificationsMutating = true;
    _emit();
    try {
      final unread = await api.markAllNotificationsRead();
      if (generation != _generation || _disposed) return;
      unreadNotifications = unread;
      notifications = notifications
          .map((item) => item.markRead(DateTime.now()))
          .toList();
      notificationError = null;
    } catch (e) {
      if (generation == _generation) notificationError = e.toString();
    } finally {
      if (generation == _generation) notificationsMutating = false;
      _emit();
    }
    await refreshNotifications();
  }

  Future<void> setForeground(bool foreground) async {
    if (_foreground == foreground || _disposed) return;
    _foreground = foreground;
    if (!signedIn) return;
    if (foreground) {
      await refresh();
      final resume = _resumeTracking;
      _resumeTracking = false;
      if (resume && profile?.online == true && !tracking && !loading) {
        await goOnline();
      }
      return;
    }
    if (!tracking) return;
    // Native drivers without an active trip go offline when backgrounded.
    // Demo mode retains server availability for multi-tab testing, but pauses GPS.
    _resumeTracking = activeRide != null || demoMode;
    final generation = _generation;
    await _stopLocation();
    if (!_resumeTracking &&
        profile?.online == true &&
        generation == _generation) {
      try {
        final result = await api.availability(false);
        if (generation == _generation && !_disposed) profile = result;
      } catch (e) {
        if (generation == _generation) {
          locationError =
              'GPS paused; server availability could not be updated: $e';
        }
      }
    }
    _emit();
  }

  Future<void> _heartbeatLocation() async {
    if (!_foreground ||
        !tracking ||
        profile?.online != true ||
        _heartbeatBusy ||
        _disposed) {
      return;
    }
    final source = _locationSource;
    if (source == null) return;
    _heartbeatBusy = true;
    final generation = _generation;
    try {
      final point = await source.current();
      if (!_foreground || !tracking || generation != _generation || _disposed) {
        return;
      }
      position = point;
      await _publishPosition(point);
    } catch (_) {
      if (generation == _generation && tracking) {
        locationError = 'Location could not be refreshed. Resume location sharing when available.';
        await _stopLocation();
        if (profile?.online == true && activeRide == null) {
          try {
            profile = await api.availability(false);
          } catch (_) {
            locationError =
                'GPS stopped and offline status could not be confirmed.';
          }
        }
        _emit();
      }
    } finally {
      _heartbeatBusy = false;
    }
  }

  LocationSource _source() {
    if (_providedLocationSource != null) return _providedLocationSource;
    if (!demoMode) return DeviceLocationSource();
    final point = profile?.coordinates;
    final start = point == null
        ? const GeoPoint(32.7157, -117.1611)
        : GeoPoint(point.lat, point.lng);
    return SimulatedLocationSource([
      start,
      GeoPoint(start.latitude + 0.0002, start.longitude + 0.0002),
      GeoPoint(start.latitude + 0.0003, start.longitude + 0.0003),
      GeoPoint(start.latitude + 0.0004, start.longitude + 0.0004),
    ]);
  }

  Future<void> goOnline() => _action(() async {
    final current = profile;
    if (current == null || !current.approved) {
      throw const ApiException(
        'Your account must be approved before going online.',
      );
    }
    if (current.vehicle == null) {
      throw const ApiException(
        'Ask your fleet manager or administrator to assign a vehicle.',
      );
    }
    locationError = null;
    final source = _locationSource ??= _source();
    final access = await source.requestAccess();
    if (access != LocationAccess.granted) {
      final message = switch (access) {
        LocationAccess.denied =>
          'Location permission is required to receive nearby ride requests.',
        LocationAccess.deniedForever =>
          'Enable location permission in your device settings.',
        LocationAccess.serviceDisabled =>
          'Enable location services on your device.',
        _ => 'Device location is not available on this platform.',
      };
      locationError = message;
      throw ApiException(message);
    }
    final initial = await source.current();
    if (!_foreground) {
      throw const ApiException('Return to the app before sharing location.');
    }
    if (!demoMode &&
        configuredApiBase.startsWith('http://') &&
        !configuredApiBase.contains('localhost') &&
        !configuredApiBase.contains('127.0.0.1') &&
        !configuredApiBase.contains('10.0.2.2')) {
      throw const ApiException(
        'An HTTPS API endpoint is required before sharing real location.',
      );
    }
    bool wentOnline = false;
    try {
      if (!current.online) {
        profile = await api.availability(true);
        wentOnline = true;
      }
      profile = await api.location(initial.latitude, initial.longitude);
    } catch (_) {
      if (wentOnline) {
        try {
          profile = await api.availability(false);
        } catch (_) {
          // A subsequent poll will reconcile the server state.
        }
      }
      rethrow;
    }
    position = initial;
    tracking = true;
    _heartbeat?.cancel();
    _heartbeat = Timer.periodic(
      const Duration(seconds: 20),
      (_) => unawaited(_heartbeatLocation()),
    );
    await _locationSubscription?.cancel();
    _locationSubscription = source.watch().listen(
      (point) {
        position = point;
        _emit();
        unawaited(_publishPosition(point));
      },
      onError: (Object e) {
        locationError =
            'Location updates paused. Re-enable location and try again.';
        tracking = false;
        _emit();
      },
      onDone: () {
        tracking = false;
        _emit();
      },
    );
    await refresh();
  });

  Future<void> _publishPosition(GeoPoint point) async {
    if (!_foreground ||
        !tracking ||
        profile?.online != true ||
        !signedIn ||
        _disposed ||
        _sendingPosition) {
      return;
    }
    _sendingPosition = true;
    final generation = _generation;
    try {
      final result = await api.location(point.latitude, point.longitude);
      if (generation != _generation || !tracking || !_foreground) return;
      profile = result;
      locationError = null;
      unawaited(_refreshRoute());
    } catch (e) {
      if (generation == _generation) {
        locationError = 'Location could not be sent: $e';
      }
    } finally {
      _sendingPosition = false;
      _emit();
    }
  }

  Future<void> _stopLocation() async {
    _heartbeat?.cancel();
    _heartbeat = null;
    tracking = false;
    final subscription = _locationSubscription;
    _locationSubscription = null;
    await subscription?.cancel();
    position = null;
    _locationSource = null;
  }

  Future<void> goOffline() => _action(() async {
    if (activeRide != null) {
      throw const ApiException(
        'Complete or cancel the active trip before going offline.',
      );
    }
    await _stopLocation();
    profile = await api.availability(false);
    await refresh();
  });

  Future<void> perform(Ride ride, String action, {String? reason}) =>
      _action(() async {
        final updated = await api.transition(ride.id, action, reason: reason);
        rides = [updated, ...rides.where((item) => item.id != updated.id)];
        requests = requests.where((item) => item.id != updated.id).toList();
        _routeKey = null;
        route = null;
        await refresh();
      });

  Future<void> declineOffer(Ride ride) => _action(() async {
    // Only remove the offer after the server confirms the durable decline.
    await api.decline(ride.id);
    _declined.add(ride.id);
    requests = requests.where((item) => item.id != ride.id).toList();
    await refresh();
  });

  Future<void> _refreshRoute() async {
    final ride = activeRide;
    if (ride == null) {
      if (route != null) {
        route = null;
        _routeKey = null;
        _emit();
      }
      return;
    }
    final from = ride.status == RideStatus.inProgress
        ? (position ?? placePoint(ride.pickup))
        : (position ??
              (ride.location != null
                  ? GeoPoint(ride.location!.lat, ride.location!.lng)
                  : placePoint(ride.pickup)));
    final to = ride.status == RideStatus.inProgress
        ? placePoint(ride.dropoff)
        : placePoint(ride.pickup);
    final key =
        '${ride.id}:${ride.status}:${from.latitude.toStringAsFixed(3)}:${from.longitude.toStringAsFixed(3)}';
    if (_routeKey == key) return;
    _routeKey = key;
    try {
      final result = await geoService.route(from, to);
      if (_routeKey == key && !_disposed) {
        route = result;
        _emit();
      }
    } catch (_) {
      // No direct-line route is substituted if a configured routing provider fails.
      if (_routeKey == key) {
        route = null;
        _emit();
      }
    }
  }

  Future<void> signOut() => _action(() async {
    if (activeRide != null) {
      throw const ApiException(
        'Finish or cancel your active trip before signing out.',
      );
    }
    if (profile?.online == true) {
      await _stopLocation();
      await api.availability(false);
    }
    _generation++;
    _timer?.cancel();
    await _stopLocation();
    try {
      await api.logout();
    } finally {
      profile = null;
      rides = [];
      requests = [];
      earnings = null;
      route = null;
      locationError = null;
      refreshing = false;
      _declined.clear();
      notifications = [];
      unreadNotifications = 0;
      nextNotificationCursor = null;
      notificationError = null;
      notificationsLoading = false;
      notificationsMutating = false;
      _notificationPrimed = false;
      _olderNotificationsLoaded = false;
      _seenNotifications.clear();
      _pendingDispatchAlert = null;
      _resumeTracking = false;
    }
  });

  Future<void> _action(Future<void> Function() run) async {
    if (loading) return;
    loading = true;
    error = null;
    _emit();
    try {
      await run();
    } catch (e) {
      error = e.toString();
    } finally {
      loading = false;
      _emit();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _heartbeat?.cancel();
    unawaited(_locationSubscription?.cancel());
    geoService.close();
    api.close();
    super.dispose();
  }
}
