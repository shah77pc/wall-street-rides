import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;

typedef Json = Map<String, dynamic>;

enum WorkspaceKind {
  operations('Operations'),
  fleet('Fleet HQ'),
  finance('Financial operations'),
  merchant('Merchant HQ');

  const WorkspaceKind(this.title);
  final String title;

  bool allowsRole(Object? role) => switch (this) {
    operations => role == 'admin' || role == 'fleet_owner',
    fleet => role == 'fleet_owner',
    finance => role == 'financial_operator',
    merchant => role == 'merchant',
  };
  String get signInPrompt => switch (this) {
    operations => 'Use an approved administrator or fleet owner account.',
    fleet => 'Use an approved fleet owner account.',
    finance => 'Use an approved financial operator account.',
    merchant => 'Use an approved merchant account.',
  };
  String get subtitle => switch (this) {
    operations => 'Sign in to manage your mobility network.',
    fleet => 'Sign in to manage your fleet, drivers, vehicles and earnings.',
    finance =>
      'Sign in to review payment accounting, reconciliation and estimated payouts.',
    merchant =>
      'Sign in to manage your stores, menu, incoming orders and internal order totals.',
  };
}

class ApiException implements Exception {
  const ApiException(this.message, [this.code]);
  final String message;
  final int? code;
  @override
  String toString() => message;
}

class AdminApi {
  AdminApi({
    String baseUrl = const String.fromEnvironment(
      'RIDE_API_BASE',
      defaultValue: 'http://127.0.0.1:8000/api/v1',
    ),
    http.Client? client,
    this.workspace = WorkspaceKind.operations,
  }) : baseUrl = baseUrl.replaceAll(RegExp(r'/+$'), ''),
       _client = client ?? http.Client();

  final String baseUrl;
  final WorkspaceKind workspace;
  final http.Client _client;
  String? accessToken;
  Json? user;

  bool get isAdmin => user?['role'] == 'admin';
  bool get isFinance => user?['role'] == 'financial_operator';
  bool get isFleet => user?['role'] == 'fleet_owner';
  bool get isMerchant => user?['role'] == 'merchant';
  bool get sessionAllowed =>
      user != null &&
      workspace.allowsRole(user?['role']) &&
      user?['approved'] == true;
  String get scope => isAdmin
      ? '/admin'
      : isFinance
      ? '/finance'
      : isMerchant
      ? '/merchant'
      : '/fleet';

  Future<dynamic> request(
    String method,
    String path, {
    Json? body,
    String? idempotencyKey,
    bool authenticated = true,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final req = http.Request(method, uri)
      ..headers['Accept'] = 'application/json';
    if (authenticated && accessToken != null) {
      req.headers['Authorization'] = 'Bearer $accessToken';
    }
    if (idempotencyKey != null) {
      req.headers['Idempotency-Key'] = idempotencyKey;
    }
    if (body != null) {
      req.headers['Content-Type'] = 'application/json';
      req.body = jsonEncode(body);
    }
    try {
      final res = await _client
          .send(req)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 18));
      dynamic data;
      if (res.body.isNotEmpty) {
        try {
          data = jsonDecode(utf8.decode(res.bodyBytes));
        } catch (_) {
          throw ApiException(
            'Server returned an unreadable response.',
            res.statusCode,
          );
        }
      }
      if (res.statusCode < 200 || res.statusCode >= 300) {
        final detail = data is Map ? data['detail'] : null;
        String message;
        if (detail is List) {
          message = detail
              .map((item) => item is Map ? item['msg'] : item)
              .join('; ');
        } else {
          message = detail?.toString() ?? 'Request failed (${res.statusCode}).';
        }
        throw ApiException(message, res.statusCode);
      }
      return data;
    } on TimeoutException {
      throw const ApiException(
        'The server did not respond. Refresh and try again.',
      );
    } on http.ClientException {
      throw ApiException(
        'Could not connect to $baseUrl. Check the local backend.',
      );
    }
  }

  Future<Json> object(String path) async =>
      Map<String, dynamic>.from(await request('GET', path) as Map);
  Future<List<Json>> rows(String path) async =>
      (await request('GET', path) as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

  Future<Json> login(String email, String password) async {
    final result = Map<String, dynamic>.from(
      await request(
            'POST',
            '/auth/login',
            authenticated: false,
            body: {'email': email.trim(), 'password': password},
          )
          as Map,
    );
    final account = Map<String, dynamic>.from(result['user'] as Map);
    if (!workspace.allowsRole(account['role']) || account['approved'] != true) {
      // Any token returned for a different workspace is immediately revoked.
      accessToken = result['access_token'] as String?;
      try {
        await logout();
      } catch (_) {
        resetSession();
      }
      throw ApiException(workspace.signInPrompt, 403);
    }
    accessToken = result['access_token'] as String;
    user = account;
    return account;
  }

  Future<void> logout() async {
    try {
      if (accessToken != null) {
        await request('POST', '/auth/logout');
      }
    } finally {
      resetSession();
    }
  }

  void resetSession() {
    accessToken = null;
    user = null;
  }

  void close() => _client.close();
}

String value(dynamic v, {String fallback = '—'}) {
  if (v == null || v.toString().isEmpty) return fallback;
  return v.toString();
}

String money(dynamic cents, [dynamic currency = 'USD']) {
  if (cents is! num) return '—';
  return '${value(currency, fallback: 'USD')} ${(cents / 100).toStringAsFixed(2)}';
}

String words(dynamic v) {
  final s = value(v).replaceAll('_', ' ');
  return s == '—' ? s : s[0].toUpperCase() + s.substring(1);
}

String stamp(dynamic v) {
  final dt = DateTime.tryParse(value(v));
  if (dt == null) return '—';
  final d = dt.toLocal();
  String two(int x) => x.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
}

String shortId(dynamic id) {
  final text = value(id);
  return text.length > 8 ? text.substring(0, 8).toUpperCase() : text;
}

String location(dynamic location) =>
    location is Map ? value(location['address']) : '—';
String secureActionKey(String action, Object id) =>
    'admin-$action-$id-${DateTime.now().microsecondsSinceEpoch}';
