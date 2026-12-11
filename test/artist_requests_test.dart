// test/artist_requests_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:zaffa/features/artist/artist_requests_screen.dart';
import 'package:zaffa/features/artist/request_reply_screen.dart';
import 'package:zaffa/models/booking.dart';

Booking booking(
  BookingStatus status, {
  double estimateMin = 0,
  double estimateMax = 0,
  double travelFee = 0,
  double? clientCounter,
}) =>
    Booking(
      id: 'b1',
      clientId: 'c1',
      artistId: 'a1',
      status: status,
      occasionType: 'wedding',
      date: DateTime(2026, 12, 20),
      location: const GeoAddress(address: 'Sheikh Zayed'),
      people: const [],
      estimateMin: estimateMin,
      estimateMax: estimateMax,
      travelFee: travelFee,
      clientCounter: clientCounter,
    );

void main() {
  test('only requested and countered bookings need a reply (New tab + badge)', () {
    final waiting = BookingStatus.values.where((s) => needsReply(booking(s))).toSet();
    expect(waiting, {BookingStatus.requested, BookingStatus.countered});
  });

  test('new request: price starts at the middle of the estimate + travel, rounded to 100', () {
    final b = booking(BookingStatus.requested, estimateMin: 3000, estimateMax: 4500, travelFee: 250);
    expect(startingPrice(b), 4000); // (3750 + 250) = 4000
  });

  test('counter-offer: price starts at what the client suggested', () {
    final b = booking(BookingStatus.countered, estimateMin: 3000, estimateMax: 4500, clientCounter: 3600);
    expect(startingPrice(b), 3600);
  });

  test('no estimate: falls back to 1000 + travel', () {
    expect(startingPrice(booking(BookingStatus.requested, travelFee: 300)), 1300);
  });
}
