import 'package:flutter/foundation.dart';

/// Lightweight reactive connectivity tracker.
///
/// Services set [isOnline] after every API call succeeds or fails with a
/// network error.  UI widgets listen via [addListener] / [ValueListenableBuilder]
/// to show/hide the offline banner — no extra packages needed.
class ConnectivityService extends ChangeNotifier {
  ConnectivityService._internal();

  static final ConnectivityService _instance = ConnectivityService._internal();
  factory ConnectivityService() => _instance;

  bool _online = true;
  DateTime? _lastSyncedAt;

  bool get isOnline => _online;
  bool get isOffline => !_online;
  DateTime? get lastSyncedAt => _lastSyncedAt;

  /// Mark the app as online (call after a successful API response).
  void markOnline() {
    _lastSyncedAt = DateTime.now();
    if (!_online) {
      _online = true;
      notifyListeners();
    }
  }

  /// Mark the app as offline (call when an API call fails with network error).
  void markOffline() {
    if (_online) {
      _online = false;
      notifyListeners();
    }
  }
}
