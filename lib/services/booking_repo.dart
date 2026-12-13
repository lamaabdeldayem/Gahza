// lib/services/booking_repo.dart
//
// The client ⇄ artist workflow (requirement J). Every step is one Firestore
// update that firestore.rules checks (who may move the booking from which
// status to which), and that a Cloud Function turns into a push for the
// other person. Both phones watch the booking through a StreamProvider, so
// the change shows up live on both.
//
//   requested ─► offered ◄─► countered
//       │            │
//       ▼            ▼
//   declined     confirmed (deposit) ─► on_the_way ─► arrived (QR) ─► completed
//                    │
//                cancelled
import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

import '../core/constants.dart';
import '../core/pricing.dart';
import '../models/app_user.dart';
import '../models/artist.dart';
import '../models/booking.dart';
import '../models/message.dart';
import 'ai_service.dart';
import 'db.dart';
import 'route_service.dart';
import 'storage_service.dart';

class BookingException implements Exception {
  const BookingException(this.message);
  final String message;
  @override
  String toString() => message;
}

class BookingRepo {
  BookingRepo._();

  // ----------------------------------------------------------------- reads
  static Stream<Booking> watch(String id) => Db.bookings.doc(id).snapshots().map((d) {
        if (!d.exists) throw const BookingException('This booking no longer exists.');
        return Booking.fromDoc(d);
      });

  static Stream<List<Booking>> watchForClient(String uid) => Db.bookings
      .where('clientId', isEqualTo: uid)
      .orderBy('date', descending: true)
      .snapshots()
      .map((q) => q.docs.map(Booking.fromDoc).toList());

  static Stream<List<Booking>> watchForArtist(String uid) => Db.bookings
      .where('artistId', isEqualTo: uid)
      .orderBy('date', descending: true)
      .snapshots()
      .map((q) => q.docs.map(Booking.fromDoc).toList());

  // --------------------------------------------------------------- request
  /// Step 1: the client sends a group request to one artist. Saves the
  /// occasion, uploads the reference look, works out the route and travel
  /// fee (REST) and asks Gemini for a brief for the artist, then creates the
  /// booking. The brief is optional: if the AI fails the artist can make it
  /// later from the booking screen.
  static Future<String> request({
    required AppUser client,
    required ArtistProfile artist,
    required String occasionType,
    required DateTime day,
    required GeoAddress location,
    required List<OccasionPerson> people,
    required String notes,
    required List<String> styleTags,
    XFile? referencePhoto,
  }) async {
    if (people.isEmpty || people.any((p) => p.serviceIds.isEmpty)) {
      throw const BookingException('Every person needs at least one service.');
    }
    if (!artist.isAvailableOn(day)) {
      throw const BookingException('The artist is not available on that day.');
    }
    final ref = Db.bookings.doc();
    final start = _startTime(day, people);
    final qr = newQrSecret(ref.id);

    // Run the slow parts side by side.
    final photoBytes = referencePhoto == null ? null : await referencePhoto.readAsBytes();
    final uploadF = referencePhoto == null
        ? Future<String?>.value()
        : StorageService.upload(referencePhoto, 'users/${client.uid}/looks');
    final routeF = (location.hasCoords && artist.lat != null && artist.lng != null)
        ? RouteService.drive(artist.lat!, artist.lng!, location.lat!, location.lng!)
        : Future<RouteInfo?>.value();
    final briefF = _brief(artist, occasionType, start, people, notes, styleTags, photoBytes);

    final photoUrl = await uploadF;
    final route = await routeF;
    final brief = await briefF;
    final estimate = Pricing.estimate(artist, people);

    final occasion = Db.occasions.doc();
    await occasion.set({
      'clientId': client.uid,
      'type': occasionType,
      'date': Timestamp.fromDate(start),
      'location': location.toMap(),
      'people': people.map((p) => p.toMap()).toList(),
      'referencePhotoUrl': photoUrl,
      'styleTags': styleTags,
      'notes': notes,
      'bookingIds': [ref.id],
      // check-in secret: only the client can read occasions
      'qrCode': qr,
      'createdAt': FieldValue.serverTimestamp(),
    });

    await ref.set({
      'clientId': client.uid,
      'artistId': artist.uid,
      'occasionId': occasion.id,
      'status': BookingStatus.requested.value,
      'occasionType': occasionType,
      'date': Timestamp.fromDate(start),
      'location': location.toMap(),
      'people': people.map((p) => p.toMap()).toList(),
      'clientName': client.name,
      'clientPhotoUrl': client.photoUrl,
      'artistName': artist.displayName,
      'artistPhotoUrl': artist.photoUrl,
      'referencePhotoUrl': photoUrl,
      'styleTags': styleTags,
      'notes': notes,
      'brief': brief,
      'estimateMin': estimate.min,
      'estimateMax': estimate.max,
      'workMinutes': Pricing.minutes(artist, people),
      'distanceKm': route?.km,
      'travelFee': Pricing.travelFee(artist.travelFee, route?.km),
      'offers': <Map<String, dynamic>>[],
      'depositAmount': 0,
      'depositPaid': false,
      'depositReleased': false,
      'qrHash': qrHash(qr),
      'reviewed': false,
      'statusTimes': {'requested': FieldValue.serverTimestamp()},
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    return ref.id;
  }

  /// The booking time is the earliest person's slot on the occasion day.
  static DateTime _startTime(DateTime day, List<OccasionPerson> people) {
    final mins = people
        .map((p) => p.time.split(':'))
        .where((t) => t.length == 2)
        .map((t) => int.parse(t[0]) * 60 + int.parse(t[1]))
        .fold<int?>(null, (a, b) => a == null || b < a ? b : a);
    return DateTime(day.year, day.month, day.day).add(Duration(minutes: mins ?? 12 * 60));
  }

  static Future<String?> _brief(
    ArtistProfile artist,
    String occasionType,
    DateTime date,
    List<OccasionPerson> people,
    String notes,
    List<String> styleTags,
    Uint8List? photo,
  ) async {
    try {
      return await AiService.bookingBrief(
        occasion: OccasionType.byId(occasionType).en,
        date: '${date.day}/${date.month}/${date.year}',
        people: [
          for (final p in people)
            '${p.name} (${PersonRole.byId(p.roleId).en}) at ${p.time}: '
                '${p.serviceIds.map((id) => ServiceTemplate.byId(id)?.en ?? id).join(', ')}',
        ],
        notes: notes,
        styleTags: styleTags,
        artistPrices: artist.services
            .map((s) => '${ServiceTemplate.byId(s.id)?.en ?? s.name} '
                '${s.priceMin.toStringAsFixed(0)}-${s.priceMax.toStringAsFixed(0)} EGP')
            .join('; '),
        referenceJpeg: photo,
      );
    } catch (e) {
      debugPrint('Booking brief failed: $e');
      return null;
    }
  }

  /// Regenerates the brief from the booking (artist or client).
  static Future<void> regenerateBrief(Booking b, ArtistProfile artist) async {
    final brief = await AiService.bookingBrief(
      occasion: OccasionType.byId(b.occasionType).en,
      date: '${b.date.day}/${b.date.month}/${b.date.year}',
      people: [
        for (final p in b.people)
          '${p.name} (${PersonRole.byId(p.roleId).en}) at ${p.time}: '
              '${p.serviceIds.map((id) => ServiceTemplate.byId(id)?.en ?? id).join(', ')}',
      ],
      notes: b.notes,
      styleTags: b.styleTags,
      artistPrices: artist.services
          .map((s) => '${ServiceTemplate.byId(s.id)?.en ?? s.name} '
              '${s.priceMin.toStringAsFixed(0)}-${s.priceMax.toStringAsFixed(0)} EGP')
          .join('; '),
    );
    await Db.bookings.doc(b.id).update({'brief': brief, 'updatedAt': FieldValue.serverTimestamp()});
  }

  /// `ZAFFA:{bookingId}:{12 random chars}` – shown as a QR on the client's
  /// phone and scanned by the artist on arrival.
  static String newQrSecret(String bookingId) {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Random.secure();
    final secret = List.generate(12, (_) => chars[r.nextInt(chars.length)]).join();
    return 'ZAFFA:$bookingId:$secret';
  }

  /// Lowercase hex SHA-256, the same value firestore.rules computes with
  /// hashing.sha256(code).toHexString().lower().
  static String qrHash(String code) => sha256.convert(utf8.encode(code)).toString();

  /// The client's check-in secret, from her occasion doc.
  static Future<String?> qrSecret(Booking b) async {
    if (b.occasionId == null) return null;
    final d = await Db.occasions.doc(b.occasionId).get();
    return d.data()?['qrCode'] as String?;
  }

  // ------------------------------------------------------------ transitions
  static Future<void> _move(String id, BookingStatus to, [Map<String, dynamic> extra = const {}]) =>
      Db.bookings.doc(id).update({
        ...extra,
        'status': to.value,
        'statusTimes.${to.value}': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

  static Map<String, dynamic> _offer(String by, double amount, String? note) => {
        'offers': FieldValue.arrayUnion([
          Offer(by: by, amount: amount, at: DateTime.now(), note: note).toMap(),
        ]),
      };

  /// Step 2 (artist): accept with a price, or answer a counter-offer.
  static Future<void> offer(Booking b, double amount, {String? note}) {
    _require(b, const {BookingStatus.requested, BookingStatus.countered});
    return _move(b.id, BookingStatus.offered, {
      'price': amount,
      ..._offer('artist', amount, note),
    });
  }

  /// Step 2 (artist): can't take it.
  static Future<void> decline(Booking b, {String? reason}) {
    _require(b, const {BookingStatus.requested, BookingStatus.countered});
    return _move(b.id, BookingStatus.declined, {'declineReason': reason});
  }

  /// Step 2 (client): suggest another price.
  static Future<void> counter(Booking b, double amount, {String? note}) {
    _require(b, const {BookingStatus.offered});
    return _move(b.id, BookingStatus.countered, {
      'clientCounter': amount,
      ..._offer('client', amount, note),
    });
  }

  /// Step 3 (client): accept the offer and pay the (simulated) deposit.
  static Future<void> confirm(Booking b, {required String cardLast4}) {
    _require(b, const {BookingStatus.offered});
    return _move(b.id, BookingStatus.confirmed, {
      'depositAmount': Pricing.deposit(b.total),
      'commission': Pricing.commission(b.total),
      'depositPaid': true,
      'payment': {
        'method': 'card',
        'last4': cardLast4,
        'simulated': true,
        'ref': 'SIM-${DateTime.now().millisecondsSinceEpoch}',
      },
    });
  }

  static Future<void> cancel(Booking b, {String? reason}) {
    if (!b.clientCanCancel) throw const BookingException('This booking can no longer be cancelled.');
    return _move(b.id, BookingStatus.cancelled, {'cancelReason': reason});
  }

  /// Step 4 (artist): leaving now; saves the live ETA for the client.
  static Future<void> onTheWay(Booking b, {RouteInfo? route}) {
    _require(b, const {BookingStatus.confirmed});
    return _move(b.id, BookingStatus.onTheWay, {
      'etaMinutes': route?.minutes,
      'etaKm': route?.km,
      'etaAt': FieldValue.serverTimestamp(),
    });
  }

  /// Step 4 (artist): scanned the client's QR code at the door. Checked
  /// here for a quick answer, and again by the security rules, which only
  /// accept "arrived" with a code whose hash matches.
  static Future<void> checkIn(Booking b, String scanned) {
    _require(b, const {BookingStatus.onTheWay});
    final code = scanned.trim();
    if (qrHash(code) != b.qrHash) {
      throw const BookingException('This QR code is not for this booking.');
    }
    return _move(b.id, BookingStatus.arrived, {
      'checkInCode': code,
      'checkedInAt': FieldValue.serverTimestamp(),
    });
  }

  /// Step 4 (artist): done; the deposit is released to the artist.
  static Future<void> complete(Booking b) {
    _require(b, const {BookingStatus.arrived});
    return _move(b.id, BookingStatus.completed, {'depositReleased': true});
  }

  static void _require(Booking b, Set<BookingStatus> from) {
    if (!from.contains(b.status)) {
      throw BookingException('The booking is already ${b.status.value.replaceAll('_', ' ')}.');
    }
  }

  // -------------------------------------------------------------------- chat
  static Stream<List<ChatMessage>> watchMessages(String bookingId) => Db.messages(bookingId)
      .orderBy('createdAt', descending: true)
      .limit(200)
      .snapshots()
      .map((q) => q.docs.map(ChatMessage.fromDoc).toList());

  static Future<void> sendText(String bookingId, String senderId, String text) =>
      Db.messages(bookingId).add({
        'senderId': senderId,
        'text': text.trim(),
        'createdAt': FieldValue.serverTimestamp(),
      });

  static Future<void> sendPhoto(String bookingId, String senderId, XFile file) async {
    final url = await StorageService.upload(file, 'bookings/$bookingId/$senderId');
    await Db.messages(bookingId).add({
      'senderId': senderId,
      'imageUrl': url,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }
}
