// test/chat_logic_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:zaffa/features/chat/chat_logic.dart';
import 'package:zaffa/models/booking.dart';
import 'package:zaffa/models/message.dart';

final t0 = DateTime(2026, 12, 12, 15, 0);

Booking booking({
  String id = 'b',
  BookingStatus status = BookingStatus.requested,
  String? lastBy,
  DateTime? lastAt,
  Map<String, DateTime> read = const {},
  DateTime? date,
}) =>
    Booking(
      id: id,
      clientId: 'client',
      artistId: 'artist',
      status: status,
      occasionType: 'wedding',
      date: date ?? DateTime(2026, 12, 20),
      location: const GeoAddress(address: ''),
      people: const [],
      lastMessageText: lastBy == null ? null : 'hi',
      lastMessageSenderId: lastBy,
      lastMessageAt: lastAt,
      chatRead: read,
    );

ChatMessage msg(String by, DateTime at) => ChatMessage(id: '$by$at', senderId: by, text: 'x', createdAt: at);

void main() {
  group('unread', () {
    test('no messages → nothing unread', () {
      expect(booking().hasUnreadFor('client'), isFalse);
    });
    test('my own message is never unread for me', () {
      expect(booking(lastBy: 'client', lastAt: t0).hasUnreadFor('client'), isFalse);
    });
    test("the other person's new message is unread until I open the chat", () {
      expect(booking(lastBy: 'artist', lastAt: t0).hasUnreadFor('client'), isTrue);
      expect(
        booking(lastBy: 'artist', lastAt: t0, read: {'client': t0.subtract(const Duration(minutes: 1))})
            .hasUnreadFor('client'),
        isTrue,
      );
      expect(
        booking(lastBy: 'artist', lastAt: t0, read: {'client': t0.add(const Duration(seconds: 1))})
            .hasUnreadFor('client'),
        isFalse,
      );
    });
  });

  test('messages group when same sender, same day, under 5 minutes apart', () {
    expect(sameRun(msg('a', t0), msg('a', t0.add(const Duration(minutes: 4)))), isTrue);
    expect(sameRun(msg('a', t0), msg('a', t0.add(const Duration(minutes: 6)))), isFalse);
    expect(sameRun(msg('a', t0), msg('b', t0.add(const Duration(minutes: 1)))), isFalse);
  });

  test('seen when the other person opened the chat after the message', () {
    final m = msg('client', t0);
    expect(seenBy(null, m), isFalse);
    expect(seenBy(t0.subtract(const Duration(seconds: 1)), m), isFalse);
    expect(seenBy(t0, m), isTrue);
  });

  test('chat is read-only only for declined and cancelled bookings', () {
    final closed = BookingStatus.values.where((s) => chatIsClosed(booking(status: s))).toSet();
    expect(closed, {BookingStatus.declined, BookingStatus.cancelled});
  });

  test('chats list: newest message first, then quiet active bookings, closed quiet ones hidden', () {
    final list = chatListOrder([
      booking(id: 'quietLate', date: DateTime(2026, 12, 30)),
      booking(id: 'old', lastBy: 'artist', lastAt: t0),
      booking(id: 'quietSoon', date: DateTime(2026, 12, 15)),
      booking(id: 'new', lastBy: 'client', lastAt: t0.add(const Duration(hours: 1))),
      booking(id: 'cancelledQuiet', status: BookingStatus.cancelled),
    ]);
    expect(list.map((b) => b.id), ['new', 'old', 'quietSoon', 'quietLate']);
  });

  group('message limit before the artist replies', () {
    Booking pending({int sent = 0, bool replied = false, BookingStatus status = BookingStatus.requested}) => Booking(
          id: 'b',
          clientId: 'client',
          artistId: 'artist',
          status: status,
          occasionType: 'wedding',
          date: DateTime(2026, 12, 20),
          location: const GeoAddress(address: ''),
          people: const [],
          clientMsgsBeforeReply: sent,
          artistReplied: replied,
        );

    test('client gets 3 messages on a new request', () {
      expect(clientMessagesLeft(pending()), 3);
      expect(clientMessagesLeft(pending(sent: 1)), 2);
      expect(clientMessagesLeft(pending(sent: 5)), 0);
    });

    test('no limit once the artist writes or answers the request', () {
      expect(clientMessagesLeft(pending(sent: 3, replied: true)), isNull);
      expect(clientMessagesLeft(pending(sent: 3, status: BookingStatus.offered)), isNull);
      expect(clientMessagesLeft(pending(status: BookingStatus.confirmed)), isNull);
    });
  });
}
