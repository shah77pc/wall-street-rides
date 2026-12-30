import 'dart:async';

import 'package:flutter/foundation.dart';

import 'api.dart';

class OpsController extends ChangeNotifier {
  OpsController(this.api);
  final OpsApi api;
  StaffSession? session;
  Json? dashboard;
  List<Json> queue = [],
      active = [],
      drivers = [],
      cases = [],
      notifications = [];
  Json? selectedCase;
  int unread = 0;
  String? nextNotification;
  String? loginError, actionError, dispatchError, supportError, inboxError;
  bool busy = false, refreshing = false, loadingCase = false;
  Timer? _timer;
  int _epoch = 0;
  bool _disposed = false, _olderLoaded = false;
  void _emit() {
    if (!_disposed) notifyListeners();
  }

  Future<void> login(String email, String password) async {
    if (busy) return;
    busy = true;
    loginError = null;
    _emit();
    try {
      session = await api.login(email, password);
      await refresh();
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 6), (_) {
        if (!busy) unawaited(refresh());
      });
    } catch (e) {
      loginError = e.toString();
    } finally {
      busy = false;
      _emit();
    }
  }

  Future<void> refresh() async {
    final s = session;
    if (s == null || refreshing || _disposed) return;
    final epoch = _epoch;
    refreshing = true;
    _emit();
    await Future.wait([
      if (s.dispatch)
        () async {
          try {
            final data = await Future.wait<Object>([
              api.dispatchMetrics(),
              api.queue(),
              api.activeRides(),
              api.drivers(),
            ]);
            if (epoch != _epoch) return;
            dashboard = data[0] as Json;
            queue = data[1] as List<Json>;
            active = data[2] as List<Json>;
            drivers = data[3] as List<Json>;
            dispatchError = null;
          } catch (e) {
            if (epoch == _epoch) dispatchError = e.toString();
          }
        }(),
      if (s.support)
        () async {
          try {
            final data = await api.cases();
            if (epoch != _epoch) return;
            cases = data;
            supportError = null;
            final id = selectedCase == null ? null : str(selectedCase!, 'id');
            if (id != null && !loadingCase) {
              final result = await api.getCase(id);
              if (epoch == _epoch && str(selectedCase ?? {}, 'id') == id) {
                selectedCase = result;
              }
            }
          } catch (e) {
            if (epoch == _epoch) supportError = e.toString();
          }
        }(),
      () async {
        try {
          final page = await api.notifications();
          if (epoch != _epoch) return;
          _mergeNotifications(page);
          if (!_olderLoaded) {
            nextNotification = page['next_before_id']?.toString();
          }
          inboxError = null;
        } catch (e) {
          if (epoch == _epoch) inboxError = e.toString();
        }
      }(),
    ]);
    if (epoch == _epoch) {
      refreshing = false;
      _emit();
    }
  }

  void _mergeNotifications(Json page) {
    final merged = {for (final item in notifications) str(item, 'id'): item};
    for (final item in rows(page['items'])) {
      merged[str(item, 'id')] = item;
    }
    notifications = merged.values.toList()
      ..sort((a, b) => str(b, 'created_at').compareTo(str(a, 'created_at')));
    unread = integer(page, 'unread_count');
  }

  Future<void> loadOlder() async {
    if (nextNotification == null) return;
    await act(() async {
      final data = await api.notifications(before: nextNotification);
      _mergeNotifications(data);
      _olderLoaded = true;
      nextNotification = data['next_before_id']?.toString();
    });
  }

  Future<void> markRead(Json item) => act(() async {
    if (item['read_at'] != null) return;
    final result = await api.readNotification(str(item, 'id'));
    notifications = notifications
        .map((n) => str(n, 'id') == str(result, 'id') ? result : n)
        .toList();
    if (result['read_at'] != null && unread > 0) unread--;
  });
  Future<void> markAll() => act(() async {
    final result = await api.readAll();
    unread = integer(result, 'unread_count');
    final now = DateTime.now().toIso8601String();
    notifications = notifications
        .map((n) => {...n, 'read_at': n['read_at'] ?? now})
        .toList();
    await refresh();
  });
  Future<void> chooseCase(String id) async {
    if (session?.support != true || loadingCase) return;
    final epoch = _epoch;
    loadingCase = true;
    selectedCase = null;
    actionError = null;
    _emit();
    try {
      final data = await api.getCase(id);
      if (epoch == _epoch) selectedCase = data;
    } catch (e) {
      if (epoch == _epoch) actionError = e.toString();
    } finally {
      if (epoch == _epoch) loadingCase = false;
      _emit();
    }
  }

  Future<void> updateCase(String id, String status, String? response) =>
      act(() async {
        if (session?.support != true) {
          throw const OpsException('Support role required.');
        }
        await api.updateCase(id, status: status, response: response);
        selectedCase = await api.getCase(id);
        await refresh();
      });
  Future<void> addNote(String id, String note) => act(() async {
    if (session?.support != true) {
      throw const OpsException('Support role required.');
    }
    await api.addNote(id, note);
    selectedCase = await api.getCase(id);
    await refresh();
  });
  Future<void> assign(String id, String driver) => act(() async {
    if (session?.dispatch != true) {
      throw const OpsException('Dispatch role required.');
    }
    final ride = await api.assign(id, driver);
    queue.removeWhere((r) => str(r, 'id') == id);
    active = [ride, ...active.where((r) => str(r, 'id') != id)];
    await refresh();
  });
  Future<void> cancel(String id, String reason) => act(() async {
    if (session?.dispatch != true) {
      throw const OpsException('Dispatch role required.');
    }
    await api.cancel(id, reason);
    queue.removeWhere((r) => str(r, 'id') == id);
    active.removeWhere((r) => str(r, 'id') == id);
    await refresh();
  });
  Future<void> act(Future<void> Function() work) async {
    if (busy || _disposed) return;
    busy = true;
    actionError = null;
    _emit();
    try {
      await work();
    } catch (e) {
      actionError = e.toString();
    } finally {
      busy = false;
      _emit();
    }
  }

  Future<void> signOut() async {
    if (busy) return;
    _epoch++;
    _timer?.cancel();
    busy = true;
    _emit();
    try {
      await api.logout();
    } catch (_) {
    } finally {
      session = null;
      dashboard = null;
      queue = [];
      active = [];
      drivers = [];
      cases = [];
      notifications = [];
      selectedCase = null;
      unread = 0;
      nextNotification = null;
      _olderLoaded = false;
      busy = false;
      refreshing = false;
      loadingCase = false;
      actionError = null;
      dispatchError = null;
      supportError = null;
      inboxError = null;
      _emit();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    api.close();
    super.dispose();
  }
}
