// lib/services/db.dart

import 'package:cloud_firestore/cloud_firestore.dart';

class Db {
  Db._();

  static FirebaseFirestore get fs => FirebaseFirestore.instance;

  static CollectionReference<Map<String, dynamic>> get users =>
      fs.collection('users');

  // Owner-only user metadata.
  static DocumentReference<Map<String, dynamic>> privateMeta(String uid) =>
      users.doc(uid).collection('private').doc('meta');

  static CollectionReference<Map<String, dynamic>> get artists =>
      fs.collection('artists');

  /// Owner-only: the artist's exact studio pin.
  static DocumentReference<Map<String, dynamic>> studio(String artistId) =>
      artists.doc(artistId).collection('private').doc('studio');

  static CollectionReference<Map<String, dynamic>> portfolio(String artistId) =>
      artists.doc(artistId).collection('portfolio');

  static CollectionReference<Map<String, dynamic>> get occasions =>
      fs.collection('occasions');

  static CollectionReference<Map<String, dynamic>> get bookings =>
      fs.collection('bookings');

  static CollectionReference<Map<String, dynamic>> messages(String bookingId) =>
      bookings.doc(bookingId).collection('messages');

  static CollectionReference<Map<String, dynamic>> get reviews =>
      fs.collection('reviews');
}
