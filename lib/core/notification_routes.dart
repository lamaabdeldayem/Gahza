// lib/core/notification_routes.dart

import 'app_routes.dart';

class NotificationRoutes {
  NotificationRoutes._();

  static final _validId = RegExp(r'^[A-Za-z0-9_-]{1,128}$');

  static String? resolve(Object? payload) {
    if (payload is String) {
      return _resolveRoute(payload);
    }

    if (payload is Map) {
      // Existing Cloud Functions send a route.
      if (payload.containsKey('route')) {
        final route = payload['route'];

        return route is String ? _resolveRoute(route) : null;
      }

      // Support structured notification payloads.
      final type = payload['type'];
      final bookingId = payload['bookingId'];

      if (bookingId is! String || !_validId.hasMatch(bookingId)) {
        return null;
      }

      switch (type) {
        case 'booking':
        case 'booking_request':
        case 'booking_update':
        case 'booking_reminder':
          return AppRoutes.bookingPath(bookingId);

        case 'chat':
        case 'chat_message':
        case 'new_message':
          return AppRoutes.chatPath(bookingId);

        default:
          return null;
      }
    }

    return null;
  }

  static String? _resolveRoute(String route) {
    final value = route.trim();

    if (value.isEmpty ||
        value.length > 512 ||
        !value.startsWith('/') ||
        value.startsWith('//')) {
      return null;
    }

    final uri = Uri.tryParse(value);

    if (uri == null ||
        uri.hasScheme ||
        uri.hasAuthority ||
        uri.hasQuery ||
        uri.hasFragment) {
      return null;
    }

    final segments = uri.pathSegments;

    // Canonical booking and chat routes.
    if (segments.length == 2) {
      final id = segments[1];

      if (!_validId.hasMatch(id)) {
        return null;
      }

      if (segments[0] == 'booking') {
        return AppRoutes.bookingPath(id);
      }

      if (segments[0] == 'chat') {
        return AppRoutes.chatPath(id);
      }
    }

    // Backward compatibility:
    // /booking/:id/chat -> /chat/:id
    if (segments.length == 3 &&
        segments[0] == 'booking' &&
        segments[2] == 'chat') {
      final id = segments[1];

      if (_validId.hasMatch(id)) {
        return AppRoutes.chatPath(id);
      }
    }

    return null;
  }
}
