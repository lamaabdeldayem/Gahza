// lib/features/chat/chat_logic.dart
//
// Small pure helpers for the chat screens (unit-tested in
// test/chat_logic_test.dart).
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/l10n.dart';
import '../../models/booking.dart';
import '../../models/message.dart';

/// Messages closer than this, from the same person, are drawn as one group
/// (tight spacing, one time label).
const kChatRunGap = Duration(minutes: 5);

/// A message still being sent has no server time yet: treat it as "now".
DateTime sentAt(ChatMessage m) => m.createdAt ?? DateTime.now();

bool sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

/// True when [newer] continues [older]'s group: same sender, same day,
/// less than [kChatRunGap] apart.
bool sameRun(ChatMessage older, ChatMessage newer) {
  if (older.senderId != newer.senderId) return false;
  final a = sentAt(older), b = sentAt(newer);
  return sameDay(a, b) && b.difference(a) < kChatRunGap;
}

/// The chat can't get new messages once the booking was declined or cancelled.
bool chatIsClosed(Booking b) =>
    b.status == BookingStatus.declined || b.status == BookingStatus.cancelled;

/// Has the other person opened the chat after [m] was sent?
bool seenBy(DateTime? otherReadAt, ChatMessage m) =>
    otherReadAt != null && m.createdAt != null && !otherReadAt.isBefore(m.createdAt!);

/// "Today", "Yesterday", "Fri, 12 Dec" (+ year if not this year).
String dayLabel(BuildContext context, DateTime d, {DateTime? now}) {
  final n = now ?? DateTime.now();
  if (sameDay(d, n)) return context.tr('Today', 'النهارده');
  if (sameDay(d, n.subtract(const Duration(days: 1)))) return context.tr('Yesterday', 'امبارح');
  return DateFormat(d.year == n.year ? 'EEE, d MMM' : 'd MMM yyyy').formatL(d);
}

/// Time on the Chats list: "3:15 PM" today, "Yesterday", "Tue", or "12 Dec".
String listTime(BuildContext context, DateTime d, {DateTime? now}) {
  final n = now ?? DateTime.now();
  if (sameDay(d, n)) return TimeOfDay.fromDateTime(d).formatL(context);
  if (sameDay(d, n.subtract(const Duration(days: 1)))) return context.tr('Yesterday', 'امبارح');
  if (n.difference(d).inDays < 7) return DateFormat('EEE').formatL(d);
  return DateFormat('d MMM').formatL(d);
}

/// Chats list order: chats with messages first (newest message first), then
/// active bookings with no messages yet (soonest occasion first). Closed
/// bookings with no messages are left out.
List<Booking> chatListOrder(List<Booking> all) {
  final talked = all.where((b) => b.hasMessages).toList()
    ..sort((a, b) => (b.lastMessageAt ?? DateTime.now()).compareTo(a.lastMessageAt ?? DateTime.now()));
  final quiet = all.where((b) => !b.hasMessages && b.status.isActive).toList()
    ..sort((a, b) => a.date.compareTo(b.date));
  return [...talked, ...quiet];
}

/// Anti-harassment limit: before the artist has answered a new request, the
/// client can send this many messages. After the artist replies (a message,
/// an offer, or accepting) the chat is unlimited.
const kClientMessagesBeforeReply = 3;

/// Messages the client may still send, or null when there is no limit.
/// Mirrors firestore.rules, which count with the booking's
/// clientMsgsBeforeReply field.
int? clientMessagesLeft(Booking b) {
  if (b.status != BookingStatus.requested || b.artistReplied) return null;
  final left = kClientMessagesBeforeReply - b.clientMsgsBeforeReply;
  return left < 0 ? 0 : left;
}
