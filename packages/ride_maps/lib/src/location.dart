import 'dart:async';

import 'package:geolocator/geolocator.dart';

import 'geo.dart';

enum LocationAccess {
  granted,
  denied,
  deniedForever,
  serviceDisabled,
  unavailable,
}

class LocationUnavailableException implements Exception {
  final LocationAccess access;
  final String message;
  const LocationUnavailableException(this.access, this.message);

  @override
  String toString() => message;
}

/// The host app owns consent and lifecycle. Call requestAccess only in response
/// to a user gesture and cancel watch when the driver goes offline.
abstract interface class LocationSource {
  bool get simulated;
  Future<LocationAccess> checkAccess();
  Future<LocationAccess> requestAccess();
  Future<GeoPoint> current();
  Stream<GeoPoint> watch();
}

/// Device geolocation. Does not request access automatically, transmit, persist,
/// or track in the background. The application must publish any authorized
/// online driver updates to its own backend.
class DeviceLocationSource implements LocationSource {
  final int distanceFilter;
  final Duration timeout;

  DeviceLocationSource({
    this.distanceFilter = 10,
    this.timeout = const Duration(seconds: 20),
  }) {
    if (distanceFilter < 0 || timeout <= Duration.zero) {
      throw ArgumentError('Invalid location settings.');
    }
  }

  @override
  bool get simulated => false;

  LocationAccess _fromPermission(LocationPermission permission) {
    if (permission == LocationPermission.always ||
        permission == LocationPermission.whileInUse) {
      return LocationAccess.granted;
    }
    if (permission == LocationPermission.deniedForever) {
      return LocationAccess.deniedForever;
    }
    return LocationAccess.denied;
  }

  @override
  Future<LocationAccess> checkAccess() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return LocationAccess.serviceDisabled;
      }
      return _fromPermission(await Geolocator.checkPermission());
    } on Exception {
      return LocationAccess.unavailable;
    }
  }

  @override
  Future<LocationAccess> requestAccess() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return LocationAccess.serviceDisabled;
      }
      final existing = await Geolocator.checkPermission();
      if (existing != LocationPermission.denied &&
          existing != LocationPermission.unableToDetermine) {
        return _fromPermission(existing);
      }
      return _fromPermission(await Geolocator.requestPermission());
    } on Exception {
      return LocationAccess.unavailable;
    }
  }

  Future<void> _ensureAccess() async {
    final access = await checkAccess();
    if (access == LocationAccess.granted) return;
    final message = switch (access) {
      LocationAccess.denied => 'Location permission is required.',
      LocationAccess.deniedForever =>
        'Enable location in your device settings.',
      LocationAccess.serviceDisabled => 'Turn on your device location service.',
      _ => 'Location is unavailable on this device.',
    };
    throw LocationUnavailableException(access, message);
  }

  @override
  Future<GeoPoint> current() async {
    await _ensureAccess();
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: distanceFilter,
          timeLimit: timeout,
        ),
      );
      return GeoPoint(position.latitude, position.longitude);
    } on TimeoutException {
      throw const LocationUnavailableException(
        LocationAccess.unavailable,
        'Timed out waiting for a GPS fix.',
      );
    } on Exception {
      throw const LocationUnavailableException(
        LocationAccess.unavailable,
        'Unable to retrieve a GPS fix.',
      );
    }
  }

  @override
  Stream<GeoPoint> watch() async* {
    await _ensureAccess();
    try {
      await for (final position in Geolocator.getPositionStream(
        locationSettings: LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: distanceFilter,
        ),
      )) {
        yield GeoPoint(position.latitude, position.longitude);
      }
    } on Exception {
      throw const LocationUnavailableException(
        LocationAccess.unavailable,
        'Live location became unavailable.',
      );
    }
  }
}

/// Deterministic, explicit simulation. It moves through the chosen points,
/// then stays at the final point (unless loop is enabled).
class SimulatedLocationSource implements LocationSource {
  final List<GeoPoint> track;
  final Duration interval;
  final bool loop;
  GeoPoint get _first => track.first;
  GeoPoint? _last;

  SimulatedLocationSource(
    List<GeoPoint> track, {
    this.interval = const Duration(seconds: 3),
    this.loop = false,
  }) : track = List.unmodifiable(track) {
    if (track.isEmpty || interval <= Duration.zero) {
      throw ArgumentError(
        'Simulation requires a non-empty route and positive interval.',
      );
    }
  }

  @override
  bool get simulated => true;

  @override
  Future<LocationAccess> checkAccess() async => LocationAccess.granted;

  @override
  Future<LocationAccess> requestAccess() async => LocationAccess.granted;

  @override
  Future<GeoPoint> current() async => _last ?? _first;

  @override
  Stream<GeoPoint> watch() {
    late StreamController<GeoPoint> controller;
    Timer? timer;
    int index = 0;
    bool cancelled = false;
    void emit() {
      if (cancelled || controller.isClosed || controller.isPaused) return;
      _last = track[index];
      controller.add(_last!);
      if (index < track.length - 1) {
        index++;
      } else if (loop) {
        index = 0;
      }
    }

    void startTimer() {
      if (cancelled) return;
      timer?.cancel();
      timer = Timer.periodic(interval, (_) => emit());
    }

    controller = StreamController<GeoPoint>(
      onListen: () {
        emit();
        startTimer();
      },
      onPause: () => timer?.cancel(),
      onResume: startTimer,
      onCancel: () {
        cancelled = true;
        timer?.cancel();
      },
    );
    return controller.stream;
  }
}
