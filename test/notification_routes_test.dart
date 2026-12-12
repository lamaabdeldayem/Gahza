import 'package:flutter_test/flutter_test.dart';

import 'package:zaffa/core/notification_routes.dart';
import 'package:zaffa/core/notification_queue.dart';

void main() {
  group('Notification route validation', () {
    test('accepts booking routes', () {
      expect(NotificationRoutes.resolve('/booking/abc123'), '/booking/abc123');
    });

    test('accepts chat routes', () {
      expect(NotificationRoutes.resolve('/chat/abc123'), '/chat/abc123');
    });

    test('converts legacy nested chat route', () {
      expect(
        NotificationRoutes.resolve('/booking/abc123/chat'),
        '/chat/abc123',
      );
    });

    test('accepts a map containing a route', () {
      expect(
        NotificationRoutes.resolve({'route': '/booking/abc123'}),
        '/booking/abc123',
      );
    });

    test('accepts structured booking notification', () {
      expect(
        NotificationRoutes.resolve({
          'type': 'booking_request',
          'bookingId': 'abc123',
        }),
        '/booking/abc123',
      );
    });

    test('accepts structured chat notification', () {
      expect(
        NotificationRoutes.resolve({
          'type': 'chat_message',
          'bookingId': 'abc123',
        }),
        '/chat/abc123',
      );
    });

    test('accepts booking reminder', () {
      expect(
        NotificationRoutes.resolve({
          'type': 'booking_reminder',
          'bookingId': 'abc123',
        }),
        '/booking/abc123',
      );
    });

    test('rejects null payload', () {
      expect(NotificationRoutes.resolve(null), isNull);
    });

    test('rejects empty payload', () {
      expect(NotificationRoutes.resolve(''), isNull);
    });

    test('rejects external URLs', () {
      expect(
        NotificationRoutes.resolve('https://example.com/booking/abc123'),
        isNull,
      );
    });

    test('rejects admin destinations', () {
      expect(NotificationRoutes.resolve('/admin/artists'), isNull);
    });

    test('rejects authentication destinations', () {
      expect(NotificationRoutes.resolve('/sign-in'), isNull);
    });

    test('rejects missing booking ID', () {
      expect(NotificationRoutes.resolve('/booking/'), isNull);
    });

    test('rejects unknown notification type', () {
      expect(
        NotificationRoutes.resolve({'type': 'unknown', 'bookingId': 'abc123'}),
        isNull,
      );
    });

    test('rejects invalid booking ID type', () {
      expect(
        NotificationRoutes.resolve({'type': 'booking', 'bookingId': 123}),
        isNull,
      );
    });

    test('rejects path traversal', () {
      expect(NotificationRoutes.resolve('/booking/../admin'), isNull);
    });

    test('rejects query parameters', () {
      expect(NotificationRoutes.resolve('/booking/abc123?admin=true'), isNull);
    });

    test('rejects URL fragments', () {
      expect(NotificationRoutes.resolve('/booking/abc123#test'), isNull);
    });

    test('rejects invalid route field type', () {
      expect(NotificationRoutes.resolve({'route': 123}), isNull);
    });

    test('rejects unsupported payload types', () {
      expect(NotificationRoutes.resolve(123), isNull);
    });

    test('rejects encoded slash in booking ID', () {
      expect(NotificationRoutes.resolve('/booking/abc%2Fdef'), isNull);
    });
  });

  group('Pending notification queue', () {
    late NotificationQueue queue;

    setUp(() {
      queue = NotificationQueue();
    });

    test('valid notification is queued', () {
      expect(queue.enqueue('/booking/abc123'), isTrue);

      expect(queue.hasPending, isTrue);
    });

    test('invalid notification is not queued', () {
      expect(queue.enqueue('/admin/artists'), isFalse);

      expect(queue.hasPending, isFalse);
    });

    test('waits until session is ready', () {
      queue.enqueue('/booking/abc123');

      expect(queue.take(sessionReady: false, currentUid: 'user1'), isNull);

      expect(queue.hasPending, isTrue);
    });

    test('opens pending route after session restoration', () {
      queue.enqueue('/booking/abc123');

      expect(
        queue.take(sessionReady: true, currentUid: 'user1'),
        '/booking/abc123',
      );

      expect(queue.hasPending, isFalse);
    });

    test('does not open without authenticated user', () {
      queue.enqueue('/booking/abc123');

      expect(queue.take(sessionReady: true, currentUid: null), isNull);

      expect(queue.hasPending, isTrue);
    });

    test('notification is consumed only once', () {
      queue.enqueue('/chat/abc123');

      expect(
        queue.take(sessionReady: true, currentUid: 'user1'),
        '/chat/abc123',
      );

      expect(queue.take(sessionReady: true, currentUid: 'user1'), isNull);
    });

    test('duplicate message ID is rejected', () {
      expect(queue.enqueue('/booking/abc123', messageId: 'message1'), isTrue);

      expect(queue.enqueue('/booking/abc123', messageId: 'message1'), isFalse);
    });

    test('different notification IDs are accepted', () {
      expect(queue.enqueue('/booking/abc123', messageId: 'message1'), isTrue);

      expect(queue.enqueue('/chat/abc123', messageId: 'message2'), isTrue);
    });

    test('latest tapped notification takes priority', () {
      queue.enqueue('/booking/abc123');
      queue.enqueue('/chat/xyz456');

      expect(
        queue.take(sessionReady: true, currentUid: 'user1'),
        '/chat/xyz456',
      );
    });

    test('recipient can open their notification', () {
      queue.enqueue('/booking/abc123', recipientUid: 'user1');

      expect(
        queue.take(sessionReady: true, currentUid: 'user1'),
        '/booking/abc123',
      );
    });

    test('different account cannot open notification', () {
      queue.enqueue('/booking/abc123', recipientUid: 'user1');

      expect(queue.take(sessionReady: true, currentUid: 'user2'), isNull);

      expect(queue.hasPending, isFalse);
    });

    test('clearing queue removes pending destination', () {
      queue.enqueue('/booking/abc123');

      queue.clear();

      expect(queue.hasPending, isFalse);
      expect(queue.pendingRoute, isNull);
    });

    test('reset clears duplicate tracking', () {
      queue.enqueue('/booking/abc123', messageId: 'message1');

      queue.reset();

      expect(queue.enqueue('/booking/abc123', messageId: 'message1'), isTrue);
    });
  });
}
