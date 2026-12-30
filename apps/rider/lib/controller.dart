import 'dart:async';
import 'package:flutter/foundation.dart';
import 'api.dart';

class RiderController extends ChangeNotifier {
  final RiderApi api;
  RiderController(this.api);
  Json? user;
  bool get isBusinessUser=>['business_manager','business_member'].contains(user?['role']);
  List<Ride> rides = [];
  List<PaymentIntent> payments = [];
  List<Json> savedPlaces = [];
  List<Json> supportTickets = [];
  int _sessionVersion = 0;
  Set<String> ratedIds = {};
  Ride? current;
  String? error;
  String? paymentWarning;
  bool busy = false;
  bool checking = false;
  bool _disposed = false;
  Timer? _timer;

  List<RiderNotice> notifications = [];
  int? unreadNotificationCount;
  String? nextNotificationCursor;
  String? notificationError;
  bool notificationCountStale = false;
  bool notificationLoading = false;
  bool notificationsLoaded = false;
  bool notificationMarking = false;
  bool unreadNotificationsOnly = false;
  bool _notificationCountChecking = false;
  bool _foreground = true;
  int _noticeRequestVersion = 0;
  int _countRequestVersion = 0;
  bool _inboxVisible = false;
  bool _hasPagedNotices = false;
  Timer? _notificationTimer;


  void _emit() { if (!_disposed) notifyListeners(); }

  Future<bool> perform(Future<void> Function() action) async {
    if (busy) return false;
    busy = true; error = null; _emit();
    try { await action(); return true; }
    catch (e) {
      if (e is ApiException && e.status == 401 && user != null) {
        signOut();
        error = 'Your session ended. Please sign in again.';
      } else {
        error = e.toString();
      }
      return false;
    } finally { busy = false; _emit(); }
  }

  Future<bool> signIn(String email, String password) => perform(() async {
    final session = await api.login(email, password);
    await _start(session.user);
  });

  Future<bool> signUp(String name, String email, String password, String phone) => perform(() async {
    final session = await api.register(name, email, password, phone);
    await _start(session.user);
  });

  Future<void> _start(Json account) async {
    final version = ++_sessionVersion;
    user = account;
    _emit();
    final noticeLoad = refreshNotifications();
    try { await _load(); await loadAccountExtras(); }
    catch (e) { if (version == _sessionVersion) error = e.toString(); }
    await noticeLoad;
    if (version != _sessionVersion || user == null || _disposed) return;
    _timer?.cancel();
    _notificationTimer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_foreground && user != null && current?.active == true && !busy) refresh(silent: true);
    });
    _notificationTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (_foreground && user != null) unawaited(refreshNotificationCount());
    });
  }

  Future<void> _load() async {
    if(isBusinessUser)return; // BusinessPortalState owns scoped trip ledger, never consumer payments.
    final version = _sessionVersion;
    final loadedRides = await api.rides();
    if(version != _sessionVersion) return;
    final active = loadedRides.where((r) => r.active).toList();
    active.sort((a,b) => b.createdAt.compareTo(a.createdAt));
    final recent = [...loadedRides]..sort((a,b) => b.createdAt.compareTo(a.createdAt));
    // Keep a completed/cancelled current ride visible until the rider dismisses it.
    final previous = current;
    final found = previous == null ? <Ride>[] : loadedRides.where((r) => r.id == previous.id).toList();
    current = active.isNotEmpty ? active.first : found.isNotEmpty ? found.first : null;
    rides = recent;
    try { final loadedPayments = await api.payments(); if(version==_sessionVersion){payments=loadedPayments; paymentWarning = null;} }
    catch (e) { if(version==_sessionVersion) paymentWarning = 'Payment service not available: $e'; }
  }

  Future<void> refresh({bool silent = false}) async {
    if (checking || user == null || busy) return;
    checking = true;
    if(!silent) {_emit();}
    try {
      await _load();
      error = null;
    } catch (e) {
      if (e is ApiException && e.status == 401) { signOut(); error = 'Your session ended. Please sign in again.'; }
      else { error = 'Could not refresh. Showing last confirmed ride information. $e'; }
    } finally { checking = false; _emit(); }
  }

  Future<bool> book(Place pickup, Place dropoff, String type) => perform(() async {
    if(current?.active == true) throw const ApiException('You already have an active ride.');
    final ride = await api.book(pickup, dropoff, type);
    current = ride;
    rides = [ride, ...rides.where((r) => r.id != ride.id)];
    _emit();
    // Authorizing a test intent makes no real charge. Completion is a separate action.
    try {
      final intent = await api.authorize(ride.id);
      payments = [intent, ...payments.where((p) => p.id != intent.id)];
      paymentWarning = null;
    } catch (e) {
      paymentWarning = 'Ride is booked, but test payment authorization failed. Retry from ride details. $e';
    }
  });

  PaymentIntent? paymentFor(String rideId) {
    final found = payments.where((p) => p.rideId == rideId).toList();
    return found.isEmpty ? null : found.first;
  }

  Future<bool> authorize(Ride ride) => perform(() async {
    final intent = await api.authorize(ride.id);
    payments = [intent, ...payments.where((p) => p.id != intent.id)];
    paymentWarning = null;
  });

  Future<bool> capture(PaymentIntent intent) => perform(() async {
    final captured = await api.capture(intent.id);
    payments = [captured, ...payments.where((p) => p.id != captured.id)];
    paymentWarning = null;
  });

  Future<bool> cancel(Ride ride, String reason) => perform(() async {
    await api.cancel(ride.id, reason);
    await _load();
  });

  Future<bool> rate(Ride ride, int stars, String comment) => perform(() async {
    await api.rate(ride.id, stars, comment);
    ratedIds.add(ride.id);
  });

  Future<void> loadAccountExtras() async {
    final version=_sessionVersion;
    try {
      final loaded=await api.places();
      if(version==_sessionVersion){savedPlaces=loaded;_emit();}
    } catch(_){/* optional service; core rides stay available */}
    try {
      final tickets=await api.tickets();
      if(version==_sessionVersion){supportTickets=tickets;_emit();}
    } catch(_){/* optional service; core rides stay available */}
  }
  Future<bool> updateProfile(String name,String phone)=>perform(()async{
    user=await api.updateProfile(name,phone);
  });
  Future<bool> addPlace(String label,Place place)=>perform(()async{
    await api.savePlace(label,place);
    savedPlaces=await api.places();
  });
  Future<bool> removePlace(String id)=>perform(()async{
    await api.deletePlace(id);
    savedPlaces=await api.places();
  });
  Future<bool> support(String category,String subject,String message,{String? rideId})=>perform(()async{
    await api.request('POST','/support',body:{'category':category,'subject':subject,'message':message,if(rideId!=null)'ride_id':rideId});
    supportTickets=await api.tickets();
  });
  Future<bool> sendSafetyReport(String rideId,String message)=>perform(()async{
    await api.safetyReport(rideId,message);
    supportTickets=await api.tickets();
  });


  /// Durable, server-scoped inbox. Requests from an old auth session cannot
  /// replace the current account's data. Cursor pagination stays in server order.
  Future<void> refreshNotifications({bool? unreadOnly, bool append = false}) async {
    if (user == null || _disposed) return;
    final filter = unreadOnly ?? unreadNotificationsOnly;
    if (append && (notificationLoading || nextNotificationCursor == null || filter != unreadNotificationsOnly)) return;
    if (filter != unreadNotificationsOnly) {
      notifications = [];
      nextNotificationCursor = null;
      notificationsLoaded = false;
    }
    unreadNotificationsOnly = filter;
    final session = _sessionVersion;
    final requestVersion = ++_noticeRequestVersion;
    final countVersion = ++_countRequestVersion;
    final cursor = append ? nextNotificationCursor : null;
    notificationLoading = true;
    notificationError = null;
    _emit();
    try {
      final page = await api.notifications(unreadOnly: filter, beforeId: cursor);
      if (session != _sessionVersion || requestVersion != _noticeRequestVersion) return;
      if (append) {
        _hasPagedNotices = true;
        final byId = {for (final n in notifications) n.id: n};
        for (final n in page.items) { byId[n.id] = n; }
        notifications = byId.values.toList();
      } else {
        _hasPagedNotices = false;
        notifications = page.items;
      }
      nextNotificationCursor = page.nextBeforeId;
      notificationsLoaded = true;
      if (countVersion == _countRequestVersion) {
        unreadNotificationCount = page.unreadCount;
        notificationCountStale = false;
      }
    } catch (e) {
      if (session != _sessionVersion || requestVersion != _noticeRequestVersion) return;
      if (e is ApiException && e.status == 401) {
        signOut();
        error = 'Your session ended. Please sign in again.';
      } else {
        notificationError = 'Could not load notifications. $e';
        if (countVersion == _countRequestVersion) notificationCountStale = true;
      }
    } finally {
      if (session == _sessionVersion && requestVersion == _noticeRequestVersion) {
        notificationLoading = false;
      }
      _emit();
    }
  }

  Future<void> refreshNotificationCount() async {
    if (user == null || _notificationCountChecking || _disposed || notificationMarking || notificationLoading) return;
    final session = _sessionVersion;
    final requestVersion = ++_countRequestVersion;
    _notificationCountChecking = true;
    try {
      final count = await api.notificationsUnreadCount();
      if (session != _sessionVersion || requestVersion != _countRequestVersion) return;
      final previousCount = unreadNotificationCount;
      unreadNotificationCount = count;
      notificationCountStale = false;
      // Refresh the first page only while inbox is visible; loaded older pages
      // remain available for manual refresh instead of jumping unexpectedly.
      if (_inboxVisible && previousCount != count && !_hasPagedNotices) {
        await refreshNotifications();
      }
    } catch (e) {
      if (session != _sessionVersion || requestVersion != _countRequestVersion) return;
      if (e is ApiException && e.status == 401) {
        signOut();
        error = 'Your session ended. Please sign in again.';
      } else {
        notificationCountStale = true;
      }
    } finally {
      if (session == _sessionVersion) _notificationCountChecking = false;
      _emit();
    }
  }

  void openInbox() {
    _inboxVisible = true;
    unawaited(refreshNotifications());
  }

  void closeInbox() {
    _inboxVisible = false;
  }

  Future<bool> markNotificationRead(RiderNotice notice) async {
    if (user == null || _disposed || notificationMarking || !notice.unread) return !notice.unread;
    final session = _sessionVersion;
    ++_noticeRequestVersion;
    ++_countRequestVersion;
    notificationLoading = false;
    notificationMarking = true;
    notificationError = null;
    _emit();
    try {
      final updated = await api.readNotification(notice.id);
      if (session != _sessionVersion) return false;
      if (updated.id != notice.id || updated.unread) throw const ApiException('The server did not confirm the notification was read.');
      notifications = unreadNotificationsOnly ? notifications.where((n) => n.id != notice.id).toList()
          : notifications.map((n) => n.id == notice.id ? updated : n).toList();
      if (unreadNotificationCount != null && unreadNotificationCount! > 0) {
        unreadNotificationCount = unreadNotificationCount! - 1;
      }
      notificationCountStale = true;
      return true;
    } catch (e) {
      if (session == _sessionVersion) notificationError = 'Unable to mark notification read. $e';
      return false;
    } finally {
      if (session == _sessionVersion) {
        notificationMarking = false;
        _emit();
        await refreshNotificationCount();
      }
    }
  }

  Future<bool> markAllNotificationsRead() async {
    if (user == null || _disposed || notificationMarking) return false;
    final session = _sessionVersion;
    ++_noticeRequestVersion;
    ++_countRequestVersion;
    notificationLoading = false;
    notificationMarking = true;
    notificationError = null;
    _emit();
    try {
      final count = await api.readAllNotifications();
      if (session != _sessionVersion) return false;
      unreadNotificationCount = count;
      notificationCountStale = false;
      notifications = unreadNotificationsOnly ? [] : notifications.map((n) => n.confirmedRead()).toList();
      nextNotificationCursor = null;
      _hasPagedNotices = false;
      await refreshNotifications();
      return true;
    } catch (e) {
      if (session == _sessionVersion) notificationError = 'Unable to mark notifications read. $e';
      return false;
    } finally {
      if (session == _sessionVersion) {
        notificationMarking = false;
        _emit();
      }
    }
  }

  void onForegroundChanged(bool foreground) {
    final resumed = foreground && !_foreground;
    _foreground = foreground;
    if (resumed && user != null) {
      unawaited(refresh(silent: true));
      unawaited(_inboxVisible ? refreshNotifications() : refreshNotificationCount());
    }
  }

  void dismissCurrent() { if (current?.active != true) { current = null; _emit(); } }

  void signOut() {
    _timer?.cancel(); _timer = null;
    _notificationTimer?.cancel(); _notificationTimer = null;
    ++_sessionVersion;
    ++_noticeRequestVersion; ++_countRequestVersion;
    notifications = []; unreadNotificationCount = null; nextNotificationCursor = null;
    notificationError = null; notificationCountStale = false;
    notificationLoading = false; notificationsLoaded = false; notificationMarking = false;
    unreadNotificationsOnly = false; _notificationCountChecking = false;
    _hasPagedNotices = false; _inboxVisible = false;
    api.signOut();
    user = null; rides = []; current = null; payments = []; savedPlaces=[]; supportTickets=[]; ratedIds.clear();
    error = null; paymentWarning = null;
    _emit();
  }

  @override
  void dispose() {
    _disposed = true;
    ++_sessionVersion; ++_noticeRequestVersion; ++_countRequestVersion;
    _timer?.cancel(); _notificationTimer?.cancel();
    api.close();
    super.dispose();
  }
}
