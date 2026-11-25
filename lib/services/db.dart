// lib/services/db.dart
//
// Typed references to the Firestore collections (requirement C):
// users, artists, artists/{id}/portfolio, occasions, bookings,
// bookings/{id}/messages, reviews.
import 'package:cloud_firestore/cloud_firestore.dart';

class Db {
  Db._();

  static FirebaseFirestore get fs => FirebaseFirestore.instance;

  static CollectionReference<Map<String, dynamic>> get users => fs.collection('users');
  static CollectionReference<Map<String, dynamic>> get artists => fs.collection('artists');
  static CollectionReference<Map<String, dynamic>> portfolio(String artistId) =>
      artists.doc(artistId).collection('portfolio');
  static CollectionReference<Map<String, dynamic>> get occasions => fs.collection('occasions');
  static CollectionReference<Map<String, dynamic>> get bookings => fs.collection('bookings');
  static CollectionReference<Map<String, dynamic>> messages(String bookingId) =>
      bookings.doc(bookingId).collection('messages');
  static CollectionReference<Map<String, dynamic>> get reviews => fs.collection('reviews');
}
