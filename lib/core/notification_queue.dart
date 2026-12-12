// lib/core/notification_queue.dart

import 'notification_routes.dart';

class NotificationQueue {
  String? _pendingRoute;
  String? _recipientUid;

  final Set<String> _seenIds = {};

  bool get hasPending => _pendingRoute != null;

  String? get pendingRoute => _pendingRoute;

  bool enqueue(Object? payload, {String? messageId, String? recipientUid}) {
    final route = NotificationRoutes.resolve(payload);

    if (route == null) {
      return false;
    }

    // Prevent handling the same notification twice.
    if (messageId != null && messageId.isNotEmpty) {
      if (_seenIds.contains(messageId)) {
        return false;
      }

      _seenIds.add(messageId);

      // Avoid keeping an unlimited number of IDs.
      if (_seenIds.length > 100) {
        _seenIds.remove(_seenIds.first);
      }
    }

    // The most recently tapped notification
    // becomes the pending destination.
    _pendingRoute = route;
    _recipientUid = recipientUid;

    return true;
  }

  String? take({required bool sessionReady, required String? currentUid}) {
    if (!sessionReady ||
        currentUid == null ||
        currentUid.isEmpty ||
        _pendingRoute == null) {
      return null;
    }

    // Do not open a notification belonging
    // to a different authenticated account.
    if (_recipientUid != null && _recipientUid != currentUid) {
      clear();
      return null;
    }

    final route = _pendingRoute;

    clear();

    return route;
  }

  void clear() {
    _pendingRoute = null;
    _recipientUid = null;
  }

  void reset() {
    clear();
    _seenIds.clear();
  }
}
