import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

typedef Json = Map<String, dynamic>;

Json asJson(dynamic value) => value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};
double asDouble(dynamic value) => value is num ? value.toDouble() : double.tryParse('$value') ?? 0;
int asInt(dynamic value) => value is num ? value.toInt() : int.tryParse('$value') ?? 0;

String defaultApiBase() {
  const configured = String.fromEnvironment('RIDE_API_BASE');
  if (configured.isNotEmpty) return configured;
  return !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? 'http://10.0.2.2:8000/api/v1'
      : 'http://localhost:8000/api/v1';
}

class ApiException implements Exception {
  final String message;
  final int? status;
  const ApiException(this.message, [this.status]);
  @override
  String toString() => message;
}

class Place {
  final String address;
  final double lat, lng;
  const Place(this.address, this.lat, this.lng);
  factory Place.fromJson(dynamic value) {
    final json = asJson(value);
    return Place(json['address']?.toString() ?? 'Unknown location',
      asDouble(json['lat'] ?? json['latitude']), asDouble(json['lng'] ?? json['longitude']));
  }
  Json toJson() => {'address': address, 'lat': lat, 'lng': lng};
}

class Session {
  final String token;
  final Json user;
  Session.fromJson(Json json): token = json['access_token']?.toString() ?? '', user = asJson(json['user']);
}

class Fare {
  final double distanceKm, durationMin;
  final int fareCents;
  final String currency;
  Fare.fromJson(Json json) : distanceKm = asDouble(json['distance_km']),
      durationMin = asDouble(json['duration_min']), fareCents = asInt(json['fare_cents']),
      currency = (json['currency'] ?? 'USD').toString();
}

class Ride {
  final Json data;
  Ride(this.data);
  String get id => '${data['id']}';
  String get status => (data['status'] ?? 'requested').toString();
  String get vehicleType => (data['vehicle_type'] ?? 'standard').toString();
  String get driverId => data['driver_id']?.toString() ?? '';
  String get createdAt => (data['created_at'] ?? '').toString();
  String get updatedAt => (data['updated_at'] ?? '').toString();
  Fare get fare => Fare.fromJson(data);
  Place get pickup => Place.fromJson(data['pickup']);
  Place get dropoff => Place.fromJson(data['dropoff']);
  Json get driverLocation => asJson(data['driver_location']);
  bool get active => !['completed', 'cancelled'].contains(status);
}

class PaymentIntent {
  final Json data;
  PaymentIntent(this.data);
  String get id => '${data['id']}';
  String get rideId => '${data['ride_id']}';
  String get status => (data['status'] ?? '').toString();
  int get cents => asInt(data['amount_cents']);
  String get currency => (data['currency'] ?? 'USD').toString();
  bool get isTest => data['provider'] == 'test' || data['is_test'] == true;
}

String money(int cents, String currency) =>
    '${currency.toUpperCase()} ${(cents / 100).toStringAsFixed(2)}';


class RiderNotice {
  final Json data;
  final bool _confirmedRead;
  RiderNotice(this.data, {bool confirmedRead = false}) : _confirmedRead = confirmedRead;
  String get id => (data['id'] ?? '').toString();
  String get type => (data['type'] ?? '').toString();
  String get title => (data['title'] ?? 'Update').toString();
  String get message => (data['message'] ?? '').toString();
  String? get rideId => data['ride_id']?.toString();
  String? get supportId => data['support_id']?.toString();
  DateTime? get created => DateTime.tryParse((data['created_at'] ?? '').toString());
  DateTime? get readAt => DateTime.tryParse((data['read_at'] ?? '').toString());
  bool get unread => !_confirmedRead && (data['read_at'] == null || data['read_at'].toString().isEmpty);
  RiderNotice confirmedRead() => RiderNotice(data, confirmedRead: true);
}

int validatedUnreadCount(Json json) {
  final value = json['unread_count'];
  if (value is! int || value < 0) {
    throw const ApiException('Notification count was not returned by the server.');
  }
  return value;
}

List<RiderNotice> validatedNotices(Json json) {
  final raw = json['items'];
  if (raw is! List) throw const ApiException('Notification inbox was not returned by the server.');
  return raw.map((value) => RiderNotice(asJson(value))).where((notice) => notice.id.isNotEmpty).toList();
}

class RiderNoticePage {
  final List<RiderNotice> items;
  final int unreadCount;
  final String? nextBeforeId;
  RiderNoticePage.fromJson(Json json)
      : items = validatedNotices(json),
        unreadCount = validatedUnreadCount(json),
        nextBeforeId = json['next_before_id']?.toString();
}

class RiderApi {
  final String baseUrl;
  final http.Client client;
  String? token;
  RiderApi({String? baseUrl, http.Client? client}) :
      baseUrl = (baseUrl ?? defaultApiBase()).replaceAll(RegExp(r'/+$'), ''),
      client = client ?? http.Client();
  Future<dynamic> request(String method, String path, {Json? body, Map<String, String>? extraHeaders}) async {
    final headers = <String, String>{
      'Accept': 'application/json',
      if (body != null) 'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
      ...?extraHeaders
    };
    http.Response res;
    final uri = Uri.parse('$baseUrl$path');
    try {
      final req = http.Request(method, uri)..headers.addAll(headers);
      if (body != null) req.body = jsonEncode(body);
      res = await http.Response.fromStream(await client.send(req).timeout(const Duration(seconds: 18)))
          .timeout(const Duration(seconds: 18));
    } catch (_) {
      throw const ApiException('Unable to reach the ride server. Check your connection and server address.');
    }
    dynamic decoded;
    try { decoded = res.body.isEmpty ? null : jsonDecode(res.body); }
    catch (_) { decoded = null; }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      final data = asJson(decoded);
      final detail = data['detail'] ?? data['message'] ?? data['error'];
      final message = detail is List
          ? detail.map((item) => asJson(item)['msg'] ?? 'Invalid information').join('; ')
          : detail is String ? detail : 'Request failed (${res.statusCode}).';
      throw ApiException(message, res.statusCode);
    }
    return decoded;
  }

  Future<Session> login(String email, String password) async {
    final session = Session.fromJson(asJson(await request('POST', '/auth/login', body: {'email':email, 'password':password})));
    if (session.token.isEmpty) throw const ApiException('Server did not return a session.');
    if (!['rider','business_manager','business_member'].contains(session.user['role'])) {
      throw const ApiException('Please use a rider or approved business account in this app.');
    }
    token = session.token;
    return session;
  }

  Future<Session> register(String name, String email, String password, String phone) async {
    await request('POST', '/auth/register', body: {'name':name, 'email':email, 'password':password, 'role': 'rider', if(phone.isNotEmpty) 'phone':phone});
    return login(email, password);
  }

  Future<Json> me() async => asJson(await request('GET','/me'));
  Future<Json> updateProfile(String name,String phone) async => asJson(await request('PATCH','/me',body:{'name':name,'phone':phone}));
  Future<List<Json>> places() async => items(await request('GET','/places'),'places').map(asJson).toList();
  Future<void> savePlace(String label,Place place) async {
    await request('POST','/places',body:{'label':label,...place.toJson()});
  }
  Future<void> deletePlace(String id) async {
    await request('DELETE','/places/${Uri.encodeComponent(id)}');
  }
  Future<List<Json>> tickets() async => items(await request('GET','/support'),'tickets').map(asJson).toList();
  Future<List<Json>> messages(String rideId) async => items(await request('GET','/rides/${Uri.encodeComponent(rideId)}/messages'),'messages').map(asJson).toList();
  Future<void> sendMessage(String rideId,String message) async {
    await request('POST','/rides/${Uri.encodeComponent(rideId)}/messages',body:{'text':message});
  }
  Future<void> safetyReport(String rideId,String message) async {
    await request('POST','/rides/${Uri.encodeComponent(rideId)}/safety',body:{'message':message});
  }
  Future<Json> tripReceipt(String rideId) async => asJson(await request('GET','/rides/${Uri.encodeComponent(rideId)}/receipt'));
  Json ridePayload(Place pickup, Place dropoff, String vehicleType) => {
    'pickup': pickup.toJson(), 'dropoff': dropoff.toJson(), 'vehicle_type':vehicleType
  };
  Future<Fare> estimate(Place pickup, Place dropoff, String type) async =>
      Fare.fromJson(asJson(await request('POST','/rides/estimate',body:ridePayload(pickup, dropoff, type))));
  Future<Ride> book(Place pickup, Place dropoff, String type) async =>
      Ride(asJson(await request('POST','/rides',body:ridePayload(pickup, dropoff, type))));
  List<dynamic> items(dynamic data, String field) => data is List ? data : (asJson(data)[field] is List ? asJson(data)[field] as List : []);
  Future<List<Ride>> rides() async => items(await request('GET','/rides'), 'rides').map((e) => Ride(asJson(e))).toList();
  Future<Ride> ride(String id) async => Ride(asJson(await request('GET','/rides/${Uri.encodeComponent(id)}')));
  Future<void> cancel(String id, String reason) async {
    await request('POST', '/rides/${Uri.encodeComponent(id)}/cancel', body: {if(reason.isNotEmpty) 'reason':reason});
  }
  Future<void> rate(String id, int stars, String comment) async {
    await request('POST','/rides/${Uri.encodeComponent(id)}/rating',body:{'stars':stars, if(comment.isNotEmpty) 'comment':comment});
  }
  Future<List<PaymentIntent>> payments() async => items(await request('GET','/payments/intents'), 'intents')
      .map((e) => PaymentIntent(asJson(e))).toList();
  Future<PaymentIntent> authorize(String rideId) async => PaymentIntent(asJson(await request('POST','/payments/intents',
      body:{'ride_id': rideId}, extraHeaders:{'Idempotency-Key':'rider-authorize-$rideId'})));
  Future<PaymentIntent> capture(String id) async => PaymentIntent(asJson(await request('POST','/payments/intents/${Uri.encodeComponent(id)}/capture',
      extraHeaders: {'Idempotency-Key':'rider-capture-$id'})));
  Future<Json> receipt(String id) async => asJson(await request('GET','/payments/intents/${Uri.encodeComponent(id)}/receipt'));

  Future<RiderNoticePage> notifications({
    bool unreadOnly = false,
    int limit = 100,
    String? beforeId,
  }) async {
    final path = Uri(path: '/notifications', queryParameters: {
      'unread_only': unreadOnly.toString(),
      'limit': limit.toString(),
      if (beforeId != null) 'before_id': beforeId,
    }).toString();
    return RiderNoticePage.fromJson(asJson(await request('GET', path)));
  }

  Future<int> notificationsUnreadCount() async =>
      validatedUnreadCount(asJson(await request('GET', '/notifications/unread-count')));

  Future<RiderNotice> readNotification(String id) async => RiderNotice(
      asJson(await request('POST', '/notifications/${Uri.encodeComponent(id)}/read')));

  Future<int> readAllNotifications() async =>
      validatedUnreadCount(asJson(await request('POST', '/notifications/read-all')));

  void signOut() { token = null; }
  void close() { client.close(); }
}
