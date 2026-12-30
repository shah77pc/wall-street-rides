import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

const demoMode = bool.fromEnvironment('DEMO_MODE');
const apiConfig = String.fromEnvironment(
  'RIDE_API_BASE',
  defaultValue: String.fromEnvironment('API_BASE'),
);
String get apiBase => apiConfig.isNotEmpty
    ? apiConfig
    : !kIsWeb && defaultTargetPlatform == TargetPlatform.android
    ? 'http://10.0.2.2:8000/api/v1'
    : 'http://127.0.0.1:8000/api/v1';
typedef Json = Map<String, dynamic>;
Json map(dynamic value) => value is Map ? Map<String, dynamic>.from(value) : {};
List<Json> rows(dynamic value) => value is List ? value.map(map).toList() : [];
String str(Json value, String key, [String fallback = '']) =>
    value[key]?.toString() ?? fallback;
int number(Json value, String key) => value[key] is num
    ? (value[key] as num).round()
    : int.tryParse(str(value, key)) ?? 0;
String cash(int cents, String currency) =>
    '${currency == 'USD' ? r'$' : '$currency '}${(cents / 100).toStringAsFixed(2)}';

class CourierException implements Exception {
  const CourierException(this.message);
  final String message;
  @override
  String toString() => message;
}

class CourierApi {
  CourierApi({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      _base = (baseUrl ?? apiBase).replaceFirst(RegExp(r'/+$'), '');
  final http.Client _client;
  final String _base;
  String? _token;
  Future<dynamic> request(String method, String path, [Json? body]) async {
    try {
      final r = http.Request(method, Uri.parse('$_base$path'));
      r.headers['Accept'] = 'application/json';
      if (_token != null) r.headers['Authorization'] = 'Bearer $_token';
      if (body != null) {
        r.headers['Content-Type'] = 'application/json';
        r.body = jsonEncode(body);
      }
      final response = await http.Response.fromStream(
        await _client.send(r).timeout(const Duration(seconds: 12)),
      ).timeout(const Duration(seconds: 12));
      dynamic data;
      if (response.bodyBytes.isNotEmpty) {
        try {
          data = jsonDecode(utf8.decode(response.bodyBytes));
        } on FormatException {
          if (response.statusCode < 400) {
            throw const CourierException('Invalid backend response.');
          }
        }
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final detail = map(data)['detail'];
        throw CourierException(
          detail is String
              ? detail
              : 'Request failed (${response.statusCode}).',
        );
      }
      return data;
    } on TimeoutException {
      throw const CourierException('Server timed out. Retry when connected.');
    } on http.ClientException {
      throw const CourierException('Cannot connect to the ride platform.');
    }
  }

  Future<Json> login(String email, String password) async {
    final data = map(
      await request('POST', '/auth/login', {
        'email': email,
        'password': password,
      }),
    );
    if (str(map(data['user']), 'role') != 'courier') {
      throw const CourierException(
        'Sign in using an authorized courier account.',
      );
    }
    _token = data['access_token']?.toString();
    if (_token == null) {
      throw const CourierException('Could not establish session.');
    }
    try {
      return await profile();
    } catch (_) {
      _token = null;
      rethrow;
    }
  }

  Future<Json> register(String name, String email, String password) async {
    await request('POST', '/auth/register', {
      'name': name,
      'email': email,
      'password': password,
      'role': 'courier',
    });
    return login(email, password);
  }

  Future<Json> profile() async => map(await request('GET', '/courier/profile'));
  Future<Json> availability(bool online, {String? mode}) async => map(
    await request('POST', '/courier/availability', {
      'online': online,
      'vehicle_mode': ?mode,
    }),
  );
  Future<Json> location(double lat, double lng) async =>
      map(await request('POST', '/courier/location', {'lat': lat, 'lng': lng}));
  Future<List<Json>> requests() async =>
      rows(await request('GET', '/courier/requests'));
  Future<List<Json>> deliveries() async =>
      rows(await request('GET', '/deliveries'));
  Future<Json> earnings() async =>
      map(await request('GET', '/courier/earnings'));
  Future<Json> action(String id, String action, {Json? data}) async => map(
    await request(
      'POST',
      '/deliveries/${Uri.encodeComponent(id)}/$action',
      data,
    ),
  );
  Future<List<Json>> events(String id) async => rows(
    await request('GET', '/deliveries/${Uri.encodeComponent(id)}/events'),
  );
  Future<Json> inbox() async =>
      map(await request('GET', '/notifications?limit=100'));
  Future<Json> read(String id) async => map(
    await request('POST', '/notifications/${Uri.encodeComponent(id)}/read'),
  );
  Future<void> readAll() async {
    await request('POST', '/notifications/read-all');
  }

  Future<void> logout() async {
    try {
      await request('POST', '/auth/logout');
    } finally {
      _token = null;
    }
  }

  void close() => _client.close();
}
