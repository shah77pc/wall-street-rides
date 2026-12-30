import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

const demoMode = bool.fromEnvironment('DEMO_MODE');
const configuredBase = String.fromEnvironment(
  'RIDE_API_BASE',
  defaultValue: String.fromEnvironment('API_BASE'),
);
String get apiBase => configuredBase.isNotEmpty
    ? configuredBase
    : !kIsWeb && defaultTargetPlatform == TargetPlatform.android
    ? 'http://10.0.2.2:8000/api/v1'
    : 'http://127.0.0.1:8000/api/v1';
typedef Json = Map<String, dynamic>;
Json map(dynamic data) => data is Map ? Map<String, dynamic>.from(data) : {};
List<Json> rows(dynamic data) => data is List ? data.map(map).toList() : [];
String str(Json data, String key, [String fallback = '']) =>
    data[key]?.toString() ?? fallback;
int integer(Json data, String key) => data[key] is num
    ? (data[key] as num).round()
    : int.tryParse(str(data, key)) ?? 0;
String money(int cents, String currency) =>
    '${currency == 'USD' ? r'$' : '$currency '}${(cents / 100).toStringAsFixed(2)}';
String timestamp(dynamic input) =>
    DateTime.tryParse(input?.toString() ?? '')
        ?.toLocal()
        .toString()
        .split('.')
        .first ??
    '—';

class OpsException implements Exception {
  const OpsException(this.message, [this.status]);
  final String message;
  final int? status;
  @override
  String toString() => message;
}

class StaffSession {
  const StaffSession(this.user, this.token);
  final Json user;
  final String token;
  String get role => str(user, 'role');
  bool get dispatch => role == 'dispatcher' || role == 'admin';
  bool get support => role == 'support_agent' || role == 'admin';
  String get name => str(user, 'name', 'Staff member');
  String get roleLabel => switch (role) {
    'admin' => 'Administrator',
    'dispatcher' => 'Dispatcher',
    'support_agent' => 'Support agent',
    _ => role,
  };
}

class OpsApi {
  OpsApi({http.Client? client, String? baseUrl})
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
            throw const OpsException(
              'Invalid response from operations server.',
            );
          }
        }
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final detail = map(data)['detail'];
        throw OpsException(
          detail is String
              ? detail
              : 'Server request failed (${response.statusCode}).',
          response.statusCode,
        );
      }
      return data;
    } on TimeoutException {
      throw const OpsException(
        'Operations server did not respond. Retry when connected.',
      );
    } on http.ClientException {
      throw const OpsException('Cannot connect to the operations server.');
    }
  }

  Future<StaffSession> login(String email, String password) async {
    final data = map(
      await request('POST', '/auth/login', {
        'email': email,
        'password': password,
      }),
    );
    final token = str(data, 'access_token'), user = map(data['user']);
    final session = StaffSession(user, token);
    if (!session.dispatch && !session.support) {
      // Reject roles that aren't permitted to use this console; no privileged requests made.
      if (token.isNotEmpty) {
        _token = token;
        try {
          await logout();
        } catch (_) {}
      }
      throw const OpsException(
        'Use an authorized dispatcher, support agent or administrator account.',
        403,
      );
    }
    if (token.isEmpty) {
      throw const OpsException('The server did not establish a staff session.');
    }
    _token = token;
    return session;
  }

  Future<void> logout() async {
    try {
      await request('POST', '/auth/logout');
    } finally {
      _token = null;
    }
  }

  Future<Json> dispatchMetrics() async =>
      map(await request('GET', '/dispatch/dashboard'));
  Future<List<Json>> queue() async =>
      rows(await request('GET', '/dispatch/queue'));
  Future<List<Json>> activeRides() async =>
      rows(await request('GET', '/dispatch/rides'));
  Future<List<Json>> drivers() async =>
      rows(await request('GET', '/dispatch/drivers'));
  Future<Json> assign(String id, String driver) async => map(
    await request('POST', '/dispatch/rides/${Uri.encodeComponent(id)}/assign', {
      'driver_id': driver,
    }),
  );
  Future<Json> cancel(String id, String reason) async => map(
    await request('POST', '/dispatch/rides/${Uri.encodeComponent(id)}/cancel', {
      'reason': reason,
    }),
  );
  Future<List<Json>> cases() async =>
      rows(await request('GET', '/support-agent/cases'));
  Future<Json> getCase(String id) async => map(
    await request('GET', '/support-agent/cases/${Uri.encodeComponent(id)}'),
  );
  Future<Json> updateCase(
    String id, {
    required String status,
    String? response,
  }) async => map(
    await request('PATCH', '/support-agent/cases/${Uri.encodeComponent(id)}', {
      'status': status,
      'response': ?response,
    }),
  );
  Future<Json> addNote(String id, String text) async => map(
    await request(
      'POST',
      '/support-agent/cases/${Uri.encodeComponent(id)}/notes',
      {'text': text},
    ),
  );
  Future<Json> notifications({String? before}) async => map(
    await request(
      'GET',
      '/notifications?${Uri(queryParameters: {'limit': '100', 'unread_only': 'false', 'before_id': ?before}).query}',
    ),
  );
  Future<Json> readNotification(String id) async => map(
    await request('POST', '/notifications/${Uri.encodeComponent(id)}/read'),
  );
  Future<Json> readAll() async =>
      map(await request('POST', '/notifications/read-all'));
  void close() => _client.close();
}
