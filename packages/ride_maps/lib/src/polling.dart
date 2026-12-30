import 'dart:async';

/// Poll an already-authorized resource without overlapping requests. Consumers
/// cancel the returned subscription when leaving a live-trip screen. Errors are
/// surfaced and subsequent polls retry; there is no silent stale-data fallback.
Stream<T> pollUpdates<T>(
  Future<T> Function() fetch, {
  Duration interval = const Duration(seconds: 3),
}) {
  if (interval <= Duration.zero) {
    throw ArgumentError.value(interval, 'interval');
  }
  late StreamController<T> controller;
  Timer? timer;
  bool busy = false;
  bool cancelled = false;
  late Future<void> Function() run;

  void schedule() {
    if (!cancelled && !controller.isPaused && controller.hasListener) {
      timer?.cancel();
      timer = Timer(interval, run);
    }
  }

  run = () async {
    if (busy || cancelled || controller.isPaused || !controller.hasListener) {
      return;
    }
    busy = true;
    try {
      final value = await fetch();
      if (!cancelled && !controller.isClosed) controller.add(value);
    } catch (error, stack) {
      if (!cancelled && !controller.isClosed) controller.addError(error, stack);
    } finally {
      busy = false;
      schedule();
    }
  };

  controller = StreamController<T>(
    onListen: run,
    onPause: () => timer?.cancel(),
    onResume: () {
      if (!busy) unawaited(run());
    },
    onCancel: () {
      cancelled = true;
      timer?.cancel();
    },
  );
  return controller.stream;
}
