// lib/repositories/booking_repository.dart
//
// Live booking streams for both sides of the workflow (requirement J + D)
// and the client's booking request (Day 2). Day 3 adds the client's status
// actions. Lama (artist side) can use watchArtistBookings().
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/booking.dart';
import '../models/booking_flow.dart';
import '../services/db.dart';
import '../features/booking/data/booking_brief.dart';
import '../core/constants.dart';

class BookingRepository {
  BookingRepository._();

  /// The client's bookings, newest occasion first.
  static Stream<List<Booking>> watchClientBookings(String clientId) => Db
      .bookings
      .where('clientId', isEqualTo: clientId)
      .orderBy('date', descending: true)
      .snapshots()
      .map((snap) => snap.docs.map(Booking.fromDoc).toList());

  /// Requests and bookings sent to an artist, newest occasion first.
  static Stream<List<Booking>> watchArtistBookings(String artistId) => Db
      .bookings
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
    List<String> referenceTags = const [],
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
      'styleTags': StyleTags.validateTags(referenceTags),
      'notes': notes.trim(),
      'brief': null, // AI booking brief (Part 3)
      'aiBrief': null, // Structured AI booking brief (Part 3)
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

  /// Saves the structured Part 3 brief while mirroring its summary to the
  /// legacy field consumed by the artist request screen.
  static Future<void> saveAiBrief(String bookingId, AiBookingBrief brief) {
    return Db.bookings.doc(bookingId).update({
      'brief': brief.summary,
      'aiBrief': brief.toMap(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  // ------------------------------------------------------------------ moves
  // Each move changes only the fields the security rules allow for it, and
  // stamps statusTimes.<status> so the timeline can show when it happened.

  static Future<void> _move(
    Booking b,
    BookingStatus to,
    BookingActor by, [
    Map<String, Object?> extra = const {},
  ]) {
    if (!BookingFlow.canTransition(b.status, to, by)) {
      throw StateError(
        'A ${by.name} can\'t move a booking from ${b.status.value} to ${to.value}.',
      );
    }
    return Db.bookings.doc(b.id).update({
      'status': to.value,
      'updatedAt': FieldValue.serverTimestamp(),
      'statusTimes.${to.value}': FieldValue.serverTimestamp(),
      ...extra,
    });
  }

  static Map<String, dynamic> _offer(String by, double amount, String? note) =>
      Offer(
        by: by,
        amount: amount,
        at: DateTime.now(),
        note: (note ?? '').trim().isEmpty ? null : note!.trim(),
      ).toMap();

  // ------------------------------------------------------------ client side

  /// Accept the artist's offer and pay the (simulated) deposit.
  static Future<void> confirmWithDeposit(Booking b) => _move(
    b,
    BookingStatus.confirmed,
    BookingActor.client,
    {'depositPaid': true, 'depositAmount': BookingFlow.deposit(b.total)},
  );

  /// Suggest another TOTAL (travel included); the artist answers with a new
  /// offer or declines.
  static Future<void> counter(Booking b, double total, {String? note}) =>
      _move(b, BookingStatus.countered, BookingActor.client, {
        'clientCounter': total,
        'offers': FieldValue.arrayUnion([_offer('client', total, note)]),
      });

  static Future<void> cancel(Booking b, {String? reason}) => _move(
    b,
    BookingStatus.cancelled,
    BookingActor.client,
    {'cancelReason': (reason ?? '').trim().isEmpty ? null : reason!.trim()},
  );

  // ------------------------------------------------------------ artist side
  // Used by the debug panel on the booking screen; Part 4 (artist requests)
  // can call these too.

  /// The artist's offer as a TOTAL (travel included), like the price the
  /// client sees. Stored as price = total − travel fee.
  static Future<void> sendOffer(Booking b, double total, {String? note}) {
    final price = total - b.travelFee;
    if (price <= 0) {
      throw ArgumentError(
        'The total must be more than the travel fee (${b.travelFee.round()}).',
      );
    }
    return _move(b, BookingStatus.offered, BookingActor.artist, {
      'price': price,
      'offers': FieldValue.arrayUnion([_offer('artist', total, note)]),
    });
  }

  static Future<void> decline(Booking b, {String? reason}) => _move(
    b,
    BookingStatus.declined,
    BookingActor.artist,
    {'declineReason': (reason ?? '').trim().isEmpty ? null : reason!.trim()},
  );

  static Future<void> markOnTheWay(Booking b) =>
      _move(b, BookingStatus.onTheWay, BookingActor.artist);

  /// Part 5 calls this after scanning the client's QR code.
  static Future<void> markArrived(Booking b) =>
      _move(b, BookingStatus.arrived, BookingActor.artist);

  static Future<void> markCompleted(Booking b) =>
      _move(b, BookingStatus.completed, BookingActor.artist);

  /// Random secret shown as a QR code on the client's phone on the day.
  static String _checkInCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Random.secure();
    return List.generate(16, (_) => chars[r.nextInt(chars.length)]).join();
  }
}
