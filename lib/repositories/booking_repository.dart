// lib/repositories/booking_repository.dart
//
// Live booking streams for both sides of the workflow (requirement J + D)
// and the client's booking request (Day 2). Day 3 adds the client's status
// actions. Lama (artist side) can use watchArtistBookings().
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/booking.dart';
import '../services/db.dart';

class BookingRepository {
  BookingRepository._();

  /// The client's bookings, newest occasion first.
  static Stream<List<Booking>> watchClientBookings(String clientId) => Db.bookings
      .where('clientId', isEqualTo: clientId)
      .orderBy('date', descending: true)
      .snapshots()
      .map((snap) => snap.docs.map(Booking.fromDoc).toList());

  /// Requests and bookings sent to an artist, newest occasion first.
  static Stream<List<Booking>> watchArtistBookings(String artistId) => Db.bookings
      .where('artistId', isEqualTo: artistId)
      .orderBy('date', descending: true)
      .snapshots()
      .map((snap) => snap.docs.map(Booking.fromDoc).toList());

  /// One booking, or null if it doesn't exist (or was never visible to us).
  static Stream<Booking?> watchBooking(String bookingId) => Db.bookings
      .doc(bookingId)
      .snapshots()
      .map((doc) => doc.exists ? Booking.fromDoc(doc) : null);

  /// Sends a booking request to an artist: creates bookings/{id} with status
  /// "requested" (the only status the security rules allow a client to
  /// create). The onBookingCreated Cloud Function then notifies the artist.
  /// Returns the new booking id.
  static Future<String> createRequest({
    required String clientId,
    required String clientName,
    String? clientPhotoUrl,
    required String artistId,
    required String artistName,
    String? artistPhotoUrl,
    required String occasionType,
    required DateTime startsAt,
    required String place,
    required String address,
    required List<OccasionPerson> people,
    required double estimateMin,
    required double estimateMax,
    required double travelFee,
    String notes = '',
    String? referencePhotoUrl,
  }) async {
    final ref = Db.bookings.doc();
    await ref.set({
      'clientId': clientId,
      'artistId': artistId,
      'status': BookingStatus.requested.value,
      'occasionType': occasionType,
      'date': Timestamp.fromDate(startsAt),
      'location': {
        ...GeoAddress(address: address.trim()).toMap(),
        'place': place, // 'home' | 'venue'
      },
      'people': people.map((p) => p.toMap()).toList(),
      'clientName': clientName,
      'clientPhotoUrl': clientPhotoUrl,
      'artistName': artistName,
      'artistPhotoUrl': artistPhotoUrl,
      'referencePhotoUrl': referencePhotoUrl,
      'styleTags': <String>[], // filled by the AI later (Part 3)
      'notes': notes.trim(),
      'brief': null, // AI booking brief (Part 3)
      'estimateMin': estimateMin,
      'estimateMax': estimateMax,
      'price': null, // set by the artist's offer (Part 4)
      'clientCounter': null,
      'offers': <Map<String, dynamic>>[],
      'travelFee': travelFee,
      'depositAmount': 0,
      'depositPaid': false,
      'depositReleased': false,
      'qrCode': _checkInCode(),
      'reviewed': false,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
      'statusTimes': {'requested': FieldValue.serverTimestamp()},
    });
    return ref.id;
  }

  /// Random secret shown as a QR code on the client's phone on the day.
  static String _checkInCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Random.secure();
    return List.generate(16, (_) => chars[r.nextInt(chars.length)]).join();
  }
}
