import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether a set of interfaces means the device has no network at all.
///
/// Only "none" (or nothing reported) counts as offline. Any interface,
/// even one behind a captive portal, counts as online: a false "online"
/// still fails at the call and gets the same message, but a false
/// "offline" would block a booking that would have worked.
bool isOfflineResult(List<ConnectivityResult> results) =>
    results.isEmpty || results.every((r) => r == ConnectivityResult.none);

/// Follows the device's network interfaces and keeps the latest answer
/// to hand, so a repository can check it synchronously before a write.
class ConnectivityMonitor {
  ConnectivityMonitor([Connectivity? connectivity])
    : _connectivity = connectivity ?? Connectivity() {
    unawaited(_start());
  }

  final Connectivity _connectivity;
  final _changes = StreamController<bool>.broadcast();
  StreamSubscription<List<ConnectivityResult>>? _subscription;
  bool _offline = false;

  /// The latest answer. False until the platform has said otherwise.
  bool get isOffline => _offline;

  /// True when the device went offline, false when it came back.
  Stream<bool> get changes => _changes.stream;

  void _set(List<ConnectivityResult> results) {
    final offline = isOfflineResult(results);
    if (offline == _offline || _changes.isClosed) return;
    _offline = offline;
    _changes.add(offline);
  }

  Future<void> _start() async {
    // A platform without the plugin (a unit test) reads as online, which
    // only means no short-circuit: the call itself still decides.
    try {
      _subscription = _connectivity.onConnectivityChanged.listen(
        _set,
        onError: (Object _) {},
      );
      _set(await _connectivity.checkConnectivity());
    } on Object {
      _offline = false;
    }
  }

  void dispose() {
    _subscription?.cancel();
    _changes.close();
  }
}

final connectivityMonitorProvider = Provider<ConnectivityMonitor>((ref) {
  final monitor = ConnectivityMonitor();
  ref.onDispose(monitor.dispose);
  return monitor;
});

/// Whether the device is offline, live, for the banner.
final isOfflineProvider = StreamProvider<bool>((ref) async* {
  final monitor = ref.watch(connectivityMonitorProvider);
  yield monitor.isOffline;
  yield* monitor.changes;
});
