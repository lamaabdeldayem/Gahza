// lib/repositories/chat_repository.dart
//
// In-booking chat (Part 4): bookings/{id}/messages.
// Each send is ONE batch that writes the message and a small summary on the
// booking (lastMessage, lastMessageAt, chatRead.<me>). The summary lets the
// Chats list and the unread badges work from the bookings stream we already
// have, with no extra query per chat. The onMessageCreated Cloud Function
// sends the push notification.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';

import '../models/booking.dart';
import '../models/message.dart';
import '../services/db.dart';
import '../services/storage_service.dart';

class ChatRepository {
  ChatRepository._();

  /// Longest text message (same limit as firestore.rules).
  static const maxLength = 1000;

  /// The newest [limit] messages, newest first. includeMetadataChanges makes
  /// a message update from "sending" to "sent" when the server saves it.
  static Stream<List<ChatMessage>> watchMessages(String bookingId, {int limit = 60}) => Db.messages(bookingId)
      .orderBy('createdAt', descending: true)
      .limit(limit)
      .snapshots(includeMetadataChanges: true)
      .map((snap) => snap.docs.map(ChatMessage.fromDoc).toList());

  static Future<void> sendText(Booking b, String uid, String text) {
    final t = text.trim();
    if (t.isEmpty) return Future.value();
    if (t.length > maxLength) {
      throw ArgumentError('Messages can be up to $maxLength characters.');
    }
    return _send(b, uid, {'text': t}, preview: t);
  }

  /// Uploads the photo to bookings/{id}/{uid}/ (storage.rules) and sends it.
  static Future<void> sendPhoto(Booking b, String uid, XFile file) async {
    final url = await StorageService.upload(file, 'bookings/${b.id}/$uid');
    await _send(b, uid, {'imageUrl': url}, preview: '📷 Photo');
  }

  static Future<void> _send(Booking b, String uid, Map<String, dynamic> body, {required String preview}) {
    final batch = Db.fs.batch();
    batch.set(Db.messages(b.id).doc(), {
      ...body,
      'senderId': uid,
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.update(Db.bookings.doc(b.id), {
      'lastMessage': {
        'text': preview.length > 120 ? '${preview.substring(0, 120)}…' : preview,
        'senderId': uid,
      },
      'lastMessageAt': FieldValue.serverTimestamp(),
      'chatRead.$uid': FieldValue.serverTimestamp(),
      // Anti-harassment counter, checked by firestore.rules.
      if (uid == b.clientId && b.status == BookingStatus.requested && !b.artistReplied)
        'clientMsgsBeforeReply': FieldValue.increment(1),
      if (uid == b.artistId && !b.artistReplied) 'artistReplied': true,
    });
    return batch.commit();
  }

  /// Marks the chat as read for [uid] (clears the unread dot and badge).
  static Future<void> markRead(Booking b, String uid) =>
      Db.bookings.doc(b.id).update({'chatRead.$uid': FieldValue.serverTimestamp()});
}
