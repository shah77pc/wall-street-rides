import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

const demoMode = bool.fromEnvironment('DEMO_MODE');
const configuredApiBase = String.fromEnvironment(
  'RIDE_API_BASE',
  defaultValue: String.fromEnvironment('API_BASE'),
);

String get apiBase {
  if (configuredApiBase.isNotEmpty) return configuredApiBase;
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    return 'http://10.0.2.2:8000/api/v1';
  }
  return 'http://localhost:8000/api/v1';
}

typedef Json = Map<String, dynamic>;

Json jsonMap(dynamic value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

class ApiException implements Exception {
  const ApiException(this.message, [this.statusCode]);
  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class DriverApi {
  DriverApi({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      _baseUrl = (baseUrl ?? apiBase).replaceFirst(RegExp(r'/+$'), '');

  final http.Client _client;
  final String _baseUrl;
  String? _token;

  Future<dynamic> _send(String method, String path, [Json? body]) async {
    try {
      final request = http.Request(method, Uri.parse('$_baseUrl$path'));
      request.headers['Accept'] = 'application/json';
      if (_token != null) request.headers['Authorization'] = 'Bearer $_token';
      if (body != null) {
        request.headers['Content-Type'] = 'application/json';
        request.body = jsonEncode(body);
      }
      final response = await http.Response.fromStream(
        await _client.send(request).timeout(const Duration(seconds: 12)),
      ).timeout(const Duration(seconds: 12));
      dynamic payload;
      if (response.body.isNotEmpty) {
        try {
          payload = jsonDecode(utf8.decode(response.bodyBytes));
        } on FormatException {
          if (response.statusCode < 400) {
            throw const ApiException(
              'The server returned an invalid response.',
            );
          }
        }
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final detail = jsonMap(payload)['detail'];
        final error = jsonMap(payload)['message'];
        throw ApiException(
          detail is String
              ? detail
              : error is String
              ? error
              : response.statusCode == 422
              ? 'Check the entered information and try again.'
              : 'Request failed (${response.statusCode}).',
          response.statusCode,
        );
      }
      return payload;
    } on TimeoutException {
      throw const ApiException(
        'Connection timed out. Check the server and try again.',
      );
    } on http.ClientException {
      throw const ApiException(
        'Cannot reach the ride platform. Check your network and API URL.',
      );
    }
  }

  Future<DriverProfile> login(String email, String password) async {
    final response = jsonMap(
      await _send('POST', '/auth/login', {
        'email': email,
        'password': password,
      }),
    );
    final role = jsonMap(response['user'])['role'];
    if (role != 'driver') {
      throw const ApiException('Please sign in using a driver account.');
    }
    _token = response['access_token'] as String?;
    if (_token == null) {
      throw const ApiException('Session could not be established.');
    }
    try {
      return await profile();
    } catch (_) {
      _token = null;
      rethrow;
    }
  }

  Future<DriverProfile> register({
    required String name,
    required String email,
    required String password,
    String? phone,
  }) async {
    await _send('POST', '/auth/register', {
      'name': name,
      'email': email,
      'password': password,
      'role': 'driver',
      if (phone != null && phone.isNotEmpty) 'phone': phone,
    });
    return login(email, password);
  }

  Future<DriverProfile> profile() async =>
      DriverProfile.fromJson(jsonMap(await _send('GET', '/driver/profile')));

  Future<DriverProfile> availability(bool online) async =>
      DriverProfile.fromJson(
        jsonMap(
          await _send('POST', '/driver/availability', {'online': online}),
        ),
      );

  Future<DriverProfile> location(double lat, double lng) async =>
      DriverProfile.fromJson(
        jsonMap(
          await _send('POST', '/driver/location', {'lat': lat, 'lng': lng}),
        ),
      );

  Future<List<Ride>> requests() async =>
      _rides(await _send('GET', '/driver/requests'));
  Future<List<Ride>> rides() async => _rides(await _send('GET', '/rides'));
  Future<Ride> ride(String id) async => Ride.fromJson(
    jsonMap(await _send('GET', '/rides/${Uri.encodeComponent(id)}')),
  );

  Future<Ride> transition(String id, String action, {String? reason}) async =>
      Ride.fromJson(
        jsonMap(
          await _send(
            'POST',
            '/rides/${Uri.encodeComponent(id)}/$action',
            action == 'cancel' ? {'reason': reason ?? 'Driver cancelled'} : {},
          ),
        ),
      );

  Future<void> decline(String id) async {
    await _send('POST', '/rides/${Uri.encodeComponent(id)}/decline');
  }

  Future<void> rate(String id, int stars, String? comment) async {
    await _send('POST', '/rides/${Uri.encodeComponent(id)}/rating', {
      'stars': stars,
      if (comment != null && comment.isNotEmpty) 'comment': comment,
    });
  }

  Future<Earnings> earnings() async =>
      Earnings.fromJson(jsonMap(await _send('GET', '/driver/earnings')));

  List<Ride> _rides(dynamic response) {
    final data = response is List ? response : jsonMap(response)['rides'];
    if (data is! List) {
      throw const ApiException('The server returned an invalid ride list.');
    }
    return data.map((item) => Ride.fromJson(jsonMap(item))).toList();
  }

  Future<void> editProfile(String name, String phone) async {
    await _send('PATCH', '/me', {'name': name, 'phone': phone});
  }

  Future<void> changePassword(String oldPassword, String newPassword) async {
    await _send('POST', '/auth/change-password', {
      'current_password': oldPassword,
      'new_password': newPassword,
    });
  }

  Future<void> fleetConsent(String fleetId) async {
    await _send('POST', '/driver/fleet-consent', {'fleet_id': fleetId});
  }

  Future<List<Json>> messages(String rideId) async => _listMaps(
    await _send('GET', '/rides/${Uri.encodeComponent(rideId)}/messages'),
  );

  Future<void> sendMessage(String rideId, String text) async {
    await _send('POST', '/rides/${Uri.encodeComponent(rideId)}/messages', {
      'text': text,
    });
  }

  Future<Json> receipt(String rideId) async => jsonMap(
    await _send('GET', '/rides/${Uri.encodeComponent(rideId)}/receipt'),
  );

  Future<List<Json>> events(String rideId) async => _listMaps(
    await _send('GET', '/rides/${Uri.encodeComponent(rideId)}/events'),
  );

  Future<NotificationPage> notifications({
    String? beforeId,
    bool unreadOnly = false,
  }) async {
    final query = Uri(
      queryParameters: {
        'unread_only': unreadOnly.toString(),
        'limit': '100',
        'before_id': ?beforeId,
      },
    ).query;
    return NotificationPage.fromJson(
      jsonMap(await _send('GET', '/notifications?$query')),
    );
  }

  Future<DriverNotification> markNotificationRead(String id) async =>
      DriverNotification.fromJson(
        jsonMap(
          await _send('POST', '/notifications/${Uri.encodeComponent(id)}/read'),
        ),
      );

  Future<int> markAllNotificationsRead() async {
    final data = jsonMap(await _send('POST', '/notifications/read-all'));
    return _double(data['unread_count']).round();
  }

  Future<List<Json>> tickets() async =>
      _listMaps(await _send('GET', '/support'));

  Future<void> support({
    required String subject,
    required String message,
    required String category,
    String? rideId,
  }) async {
    await _send('POST', '/support', {
      'subject': subject,
      'message': message,
      'category': category,
      'ride_id': ?rideId,
    });
  }

  Future<void> safety(
    String rideId,
    String message, {
    Coordinates? location,
  }) async {
    await _send('POST', '/rides/${Uri.encodeComponent(rideId)}/safety', {
      'message': message,
      if (location != null) 'lat': location.lat,
      if (location != null) 'lng': location.lng,
    });
  }

  List<Json> _listMaps(dynamic data) {
    if (data is! List) {
      throw const ApiException('The server returned an invalid list.');
    }
    return data.map((item) => jsonMap(item)).toList();
  }

  Future<void> logout() async {
    try {
      await _send('POST', '/auth/logout');
    } finally {
      _token = null;
    }
  }

  void close() => _client.close();
}

class Coordinates {
  const Coordinates(this.lat, this.lng);
  final double lat;
  final double lng;

  factory Coordinates.fromJson(Json json) =>
      Coordinates(_double(json['lat']), _double(json['lng']));
}

class RidePlace {
  const RidePlace(this.address, this.coordinates);
  final String address;
  final Coordinates coordinates;

  factory RidePlace.fromJson(Json json) => RidePlace(
    json['address']?.toString() ?? 'Unknown address',
    Coordinates.fromJson(json),
  );
}

class Vehicle {
  const Vehicle({
    required this.id,
    required this.make,
    required this.model,
    required this.plate,
    required this.type,
    this.year,
  });
  final String id, make, model, plate, type;
  final int? year;

  factory Vehicle.fromJson(Json json) => Vehicle(
    id: json['id'].toString(),
    make: json['make']?.toString() ?? '',
    model: json['model']?.toString() ?? '',
    plate: json['plate']?.toString() ?? '',
    type: json['vehicle_type']?.toString() ?? 'standard',
    year: int.tryParse(json['year']?.toString() ?? ''),
  );

  String get label => [
    if (year != null) '$year',
    make,
    model,
  ].where((p) => p.isNotEmpty).join(' ');
}

class DriverProfile {
  const DriverProfile({
    required this.id,
    required this.name,
    required this.email,
    required this.approved,
    required this.online,
    this.phone,
    this.vehicle,
    this.fleetName,
    this.fleetId,
    this.coordinates,
  });
  final String id, name, email;
  final bool approved, online;
  final String? phone, fleetName, fleetId;
  final Vehicle? vehicle;
  final Coordinates? coordinates;

  factory DriverProfile.fromJson(Json json) {
    final fleet = jsonMap(json['fleet']);
    final vehicle = jsonMap(json['vehicle']);
    return DriverProfile(
      id: json['id'].toString(),
      name: json['name']?.toString() ?? 'Driver',
      email: json['email']?.toString() ?? '',
      phone: json['phone']?.toString(),
      approved: json['approved'] == true,
      online: json['online'] == true,
      vehicle: vehicle.isNotEmpty ? Vehicle.fromJson(vehicle) : null,
      fleetName: fleet['name']?.toString(),
      fleetId: fleet['id']?.toString(),
      coordinates: json['location'] == null
          ? null
          : Coordinates.fromJson(jsonMap(json['location'])),
    );
  }
}

enum RideStatus {
  requested,
  accepted,
  arrived,
  inProgress,
  completed,
  cancelled,
  unknown;

  static RideStatus parse(dynamic value) => switch (value) {
    'requested' => requested,
    'accepted' => accepted,
    'arrived' => arrived,
    'in_progress' => inProgress,
    'completed' => completed,
    'cancelled' => cancelled,
    _ => unknown,
  };

  String get label => switch (this) {
    requested => 'New request',
    accepted => 'Head to pickup',
    arrived => 'Waiting for rider',
    inProgress => 'Trip in progress',
    completed => 'Completed',
    cancelled => 'Cancelled',
    unknown => 'Unknown status',
  };

  String? get nextAction => switch (this) {
    requested => 'accept',
    accepted => 'arrive',
    arrived => 'start',
    inProgress => 'complete',
    _ => null,
  };

  String? get nextLabel => switch (this) {
    requested => 'Accept ride',
    accepted => 'I have arrived',
    arrived => 'Start trip',
    inProgress => 'Complete trip',
    _ => null,
  };

  bool get active => this == accepted || this == arrived || this == inProgress;
}

class Ride {
  const Ride({
    required this.id,
    required this.pickup,
    required this.dropoff,
    required this.status,
    required this.vehicleType,
    required this.distanceKm,
    required this.durationMin,
    required this.fareCents,
    required this.currency,
    this.riderName,
    this.driverId,
    this.createdAt,
    this.updatedAt,
    this.location,
  });

  final String id, vehicleType, currency;
  final RidePlace pickup, dropoff;
  final RideStatus status;
  final double distanceKm, durationMin;
  final int fareCents;
  final String? riderName, driverId;
  final DateTime? createdAt, updatedAt;
  final Coordinates? location;

  factory Ride.fromJson(Json json) => Ride(
    id: json['id'].toString(),
    pickup: RidePlace.fromJson(jsonMap(json['pickup'])),
    dropoff: RidePlace.fromJson(jsonMap(json['dropoff'])),
    status: RideStatus.parse(json['status']),
    vehicleType: json['vehicle_type']?.toString() ?? 'standard',
    distanceKm: _double(json['distance_km']),
    durationMin: _double(json['duration_min']),
    fareCents: _double(json['fare_cents']).round(),
    currency: json['currency']?.toString() ?? 'USD',
    riderName: json['rider_name']?.toString(),
    driverId: json['driver_id']?.toString(),
    createdAt: DateTime.tryParse(json['created_at']?.toString() ?? ''),
    updatedAt: DateTime.tryParse(json['updated_at']?.toString() ?? ''),
    location: json['driver_location'] == null
        ? null
        : Coordinates.fromJson(jsonMap(json['driver_location'])),
  );
}

class Earnings {
  const Earnings({
    this.totalCents = 0,
    this.todayCents = 0,
    this.tripCount = 0,
    this.currency = 'USD',
  });

  final int totalCents, todayCents, tripCount;
  final String currency;

  factory Earnings.fromJson(Json json) => Earnings(
    totalCents: _double(json['total_cents']).round(),
    todayCents: _double(json['today_cents']).round(),
    tripCount: _double(json['trip_count']).round(),
    currency: json['currency']?.toString() ?? 'USD',
  );
}

double _double(dynamic value) => value is num
    ? value.toDouble()
    : double.tryParse(value?.toString() ?? '') ?? 0;

String money(int cents, String currency) {
  final absolute = (cents.abs() / 100).toStringAsFixed(2);
  final sign = cents < 0 ? '-' : '';
  return currency == 'USD' ? '$sign\$$absolute' : '$sign$currency $absolute';
}

class DriverNotification {
  const DriverNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.message,
    this.rideId,
    this.supportId,
    this.createdAt,
    this.readAt,
  });
  final String id, type, title, message;
  final String? rideId, supportId;
  final DateTime? createdAt, readAt;
  bool get unread => readAt == null;
  factory DriverNotification.fromJson(Json json) => DriverNotification(
    id: json['id'].toString(),
    type: json['type']?.toString() ?? 'notification',
    title: json['title']?.toString() ?? 'Notification',
    message: json['message']?.toString() ?? '',
    rideId: json['ride_id']?.toString(),
    supportId: json['support_id']?.toString(),
    createdAt: DateTime.tryParse(json['created_at']?.toString() ?? ''),
    readAt: DateTime.tryParse(json['read_at']?.toString() ?? ''),
  );
  DriverNotification markRead(DateTime time) => DriverNotification(
    id: id,
    type: type,
    title: title,
    message: message,
    rideId: rideId,
    supportId: supportId,
    createdAt: createdAt,
    readAt: readAt ?? time,
  );
}

class NotificationPage {
  const NotificationPage(this.items, this.unreadCount, this.nextBeforeId);
  final List<DriverNotification> items;
  final int unreadCount;
  final String? nextBeforeId;
  factory NotificationPage.fromJson(Json json) => NotificationPage(
    (json['items'] is List ? json['items'] as List : const [])
        .map((item) => DriverNotification.fromJson(jsonMap(item)))
        .toList(),
    _double(json['unread_count']).round(),
    json['next_before_id']?.toString(),
  );
}
