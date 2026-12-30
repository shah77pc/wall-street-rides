import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:ride_maps/ride_maps.dart';

import 'api.dart';

const mapProvider = String.fromEnvironment('MAP_PROVIDER');
const mapboxToken = String.fromEnvironment('MAPBOX_PUBLIC_TOKEN');
const mapboxTestMode = bool.fromEnvironment('MAPBOX_TEST_MODE');
bool get mapboxEnabled =>
    (!demoMode || mapboxTestMode) &&
    mapProvider == 'mapbox' &&
    mapboxToken.startsWith('pk.');
GeoPoint? geo(dynamic value) {
  final data = map(value),
      lat = double.tryParse(str(map(value), 'lat')),
      lng = double.tryParse(str(map(value), 'lng'));
  if (data.isEmpty ||
      lat == null ||
      lng == null ||
      !lat.isFinite ||
      !lng.isFinite ||
      lat.abs() > 90 ||
      lng.abs() > 180) {
    return null;
  }
  return GeoPoint(lat, lng);
}

class CourierController extends ChangeNotifier {
  CourierController(this.api, {LocationSource? locationSource})
    : _provided = locationSource;
  final CourierApi api;
  final LocationSource? _provided;
  Json? profile, earnings;
  List<Json> requests = [], deliveries = [], notifications = [];
  int unread = 0;
  bool busy = false, refreshing = false, tracking = false, foreground = true;
  String? error, gpsError, inboxError;
  GeoPoint? position;
  RouteResult? route;
  RideGeoService? _routeService;
  String? _routeMode;
  String? _routeKey;
  LocationSource? _source;
  StreamSubscription<GeoPoint>? _sub;
  Timer? _poll, _heartbeat;
  bool _sending = false, _disposed = false, _resume = false;
  int _epoch = 0;
  String? _transportChoice;
  String get transportMode =>
      _transportChoice ?? str(profile ?? {}, 'vehicle_mode', 'car');
  void selectTransport(String value) {
    if (profile?['online'] == true || !['bike', 'car', 'van'].contains(value)) {
      return;
    }
    _transportChoice = value;
    _emit();
  }

  bool get signedIn => profile != null;
  Json? get active {
    for (final d in deliveries) {
      if (['accepted', 'picked_up', 'in_transit'].contains(str(d, 'status'))) {
        return d;
      }
    }
    return null;
  }

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  Future<void> login(String email, String password, {String? name}) =>
      act(() async {
        profile = name == null
            ? await api.login(email, password)
            : await api.register(name, email, password);
        await refresh();
        _poll?.cancel();
        _poll = Timer.periodic(const Duration(seconds: 4), (_) {
          if (!busy) unawaited(refresh());
        });
      });
  Future<void> refresh() async {
    if (!signedIn || refreshing || _disposed) return;
    final epoch = _epoch;
    refreshing = true;
    _emit();
    try {
      final data = await Future.wait<Object>([
        api.profile(),
        api.requests(),
        api.deliveries(),
        api.earnings(),
      ]);
      if (epoch != _epoch) return;
      profile = data[0] as Json;
      requests = data[1] as List<Json>;
      deliveries = data[2] as List<Json>;
      earnings = data[3] as Json;
      if (profile?['online'] != true && tracking) await _stop();
      error = null;
      unawaited(_refreshRoute());
    } catch (e) {
      if (epoch == _epoch) error = e.toString();
    }
    try {
      final inbox = await api.inbox();
      if (epoch == _epoch) {
        notifications = rows(inbox['items']);
        unread = number(inbox, 'unread_count');
        inboxError = null;
      }
    } catch (e) {
      if (epoch == _epoch) inboxError = e.toString();
    }
    if (epoch == _epoch) {
      refreshing = false;
      _emit();
    }
  }

  Future<void> _refreshRoute() async {
    final delivery = active;
    if (!mapboxEnabled || delivery == null) {
      if (route != null) {
        route = null;
        _routeKey = null;
        _emit();
      }
      return;
    }
    final pickup = geo(delivery['pickup']), dropoff = geo(delivery['dropoff']);
    final from = position ?? geo(profile?['location']) ?? pickup;
    final destination = str(delivery, 'status') == 'accepted'
        ? pickup
        : dropoff;
    if (from == null || destination == null) return;
    final key =
        '${str(delivery, 'id')}:${str(delivery, 'status')}:${from.latitude.toStringAsFixed(3)}:${from.longitude.toStringAsFixed(3)}';
    if (_routeKey == key) return;
    _routeKey = key;
    try {
      final mode = transportMode == 'bike' ? 'cycling' : 'driving';
      if (_routeService == null || _routeMode != mode) {
        _routeService?.close();
        _routeMode = mode;
        _routeService = RideGeoService.mapbox(
          publicToken: mapboxToken,
          profile: mode,
          permanentGeocoding: false,
          useSearchBox: false,
        );
      }
      final result = await _routeService!.route(from, destination);
      if (!_disposed && _routeKey == key) {
        route = result;
        _emit();
      }
    } catch (_) {
      if (_routeKey == key) {
        route = null;
        _emit();
      }
    }
  }

  LocationSource _locationSource() {
    if (_provided != null) return _provided;
    if (!demoMode) return DeviceLocationSource();
    final start =
        geo(profile?['location']) ?? const GeoPoint(32.7157, -117.1611);
    return SimulatedLocationSource([
      start,
      GeoPoint(start.latitude + .0002, start.longitude + .0002),
      GeoPoint(start.latitude + .0004, start.longitude + .0004),
    ]);
  }

  Future<void> goOnline(String mode) => act(() async {
    if (profile?['approved'] != true) {
      throw const CourierException(
        'Your courier account must be approved first.',
      );
    }
    gpsError = null;
    final source = _source ??= _locationSource();
    if (await source.requestAccess() != LocationAccess.granted) {
      throw const CourierException(
        'Enable foreground location permission to go online.',
      );
    }
    final point = await source.current();
    if (!foreground) {
      throw const CourierException(
        'Return to the app before sharing location.',
      );
    }
    final wasOnline = profile?['online'] == true;
    try {
      profile = await api.availability(true, mode: mode);
      profile = await api.location(point.latitude, point.longitude);
    } catch (_) {
      if (!wasOnline) {
        try {
          profile = await api.availability(false);
        } catch (_) {}
      }
      rethrow;
    }
    position = point;
    tracking = true;
    await _sub?.cancel();
    _sub = source.watch().listen(
      (point) {
        position = point;
        _emit();
        unawaited(_publish(point));
      },
      onError: (Object e) {
        gpsError = 'GPS stopped. Resume location when available.';
        unawaited(_stop());
        _emit();
      },
    );
    _heartbeat?.cancel();
    _heartbeat = Timer.periodic(const Duration(seconds: 20), (_) async {
      if (!tracking || !foreground || _sending) return;
      try {
        final point = await source.current();
        if (tracking && foreground) {
          position = point;
          await _publish(point);
        }
      } catch (_) {
        gpsError = 'Could not refresh GPS. Re-enable location.';
        await _stop();
        _emit();
      }
    });
    await refresh();
  });
  Future<void> _publish(GeoPoint point) async {
    if (!tracking ||
        !foreground ||
        profile?['online'] != true ||
        _sending ||
        _disposed) {
      return;
    }
    _sending = true;
    try {
      final result = await api.location(point.latitude, point.longitude);
      if (tracking && foreground) {
        profile = result;
        gpsError = null;
        unawaited(_refreshRoute());
      }
    } catch (e) {
      gpsError = 'GPS update failed: $e';
    } finally {
      _sending = false;
      _emit();
    }
  }

  Future<void> _stop() async {
    tracking = false;
    _heartbeat?.cancel();
    _heartbeat = null;
    final sub = _sub;
    _sub = null;
    await sub?.cancel();
    position = null;
    _source = null;
  }

  Future<void> lifecycle(bool value) async {
    if (value == foreground || _disposed) return;
    foreground = value;
    if (value) {
      await refresh();
      final resume = _resume;
      _resume = false;
      if (resume && profile?['online'] == true && !tracking) {
        await goOnline(str(profile!, 'vehicle_mode', 'car'));
      }
      return;
    }
    if (!tracking) return;
    _resume = active != null || demoMode;
    await _stop();
    if (!_resume && profile?['online'] == true) {
      try {
        profile = await api.availability(false);
      } catch (e) {
        gpsError = 'GPS stopped; offline status not confirmed: $e';
      }
    }
    _emit();
  }

  Future<void> offline() => act(() async {
    if (active != null) {
      throw const CourierException(
        'Finish your active delivery before going offline.',
      );
    }
    await _stop();
    profile = await api.availability(false);
    await refresh();
  });
  Future<void> transition(Json delivery, String action, {Json? data}) =>
      act(() async {
        final id = str(delivery, 'id');
        final result = await api.action(id, action, data: data);
        requests.removeWhere((d) => str(d, 'id') == id);
        if (action != 'decline' && result['id'] != null) {
          deliveries = [result, ...deliveries.where((d) => str(d, 'id') != id)];
        }
        await refresh();
      });
  Future<void> read(Json item) => act(() async {
    await api.read(str(item, 'id'));
    await refresh();
  });
  Future<void> readAll() => act(() async {
    await api.readAll();
    await refresh();
  });
  Future<void> logout() => act(() async {
    if (active != null) {
      throw const CourierException(
        'Finish or cancel your active delivery before signing out.',
      );
    }
    if (profile?['online'] == true) {
      await _stop();
      await api.availability(false);
    }
    _epoch++;
    _poll?.cancel();
    await _stop();
    try {
      await api.logout();
    } finally {
      profile = null;
      route = null;
      _routeKey = null;
      _transportChoice = null;
      requests = [];
      deliveries = [];
      earnings = null;
      notifications = [];
      unread = 0;
      refreshing = false;
    }
  });
  Future<void> act(Future<void> Function() work) async {
    if (busy) return;
    busy = true;
    error = null;
    _emit();
    try {
      await work();
    } catch (e) {
      error = e.toString();
    } finally {
      busy = false;
      _emit();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _poll?.cancel();
    _heartbeat?.cancel();
    unawaited(_sub?.cancel());
    _routeService?.close();
    api.close();
    super.dispose();
  }
}
