// lib/models/message.dart
import 'package:cloud_firestore/cloud_firestore.dart';

/// bookings/{id}/messages/{id}
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.senderId,
    this.text,
    this.imageUrl,
    this.createdAt,
  });

  final String id;
  final String senderId;
  final String? text;
  final String? imageUrl;
  final DateTime? createdAt;

  factory ChatMessage.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    return ChatMessage(
      id: doc.id,
      senderId: (d['senderId'] ?? '') as String,
      text: d['text'] as String?,
      imageUrl: d['imageUrl'] as String?,
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }
}
