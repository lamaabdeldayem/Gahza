// test/booking_flow_test.dart
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zaffa/features/booking/booking_sheets.dart';
import 'package:zaffa/models/booking.dart';
import 'package:zaffa/models/booking_flow.dart';

void main() {
  final s = BookingStatus.values;
  const client = BookingActor.client;
  const artist = BookingActor.artist;

  group('allowed moves (same list as firestore.rules)', () {
    test('artist answers a request or a counter-offer', () {
      for (final from in [BookingStatus.requested, BookingStatus.countered]) {
        expect(BookingFlow.canTransition(from, BookingStatus.offered, artist), isTrue);
        expect(BookingFlow.canTransition(from, BookingStatus.declined, artist), isTrue);
      }
    });

    test('client accepts, counters or cancels an offer', () {
      expect(BookingFlow.nextFor(BookingStatus.offered, client),
          {BookingStatus.confirmed, BookingStatus.countered, BookingStatus.cancelled});
    });

    test('day-of steps belong to the artist, in order', () {
      expect(BookingFlow.canTransition(BookingStatus.confirmed, BookingStatus.onTheWay, artist), isTrue);
      expect(BookingFlow.canTransition(BookingStatus.onTheWay, BookingStatus.arrived, artist), isTrue);
      expect(BookingFlow.canTransition(BookingStatus.arrived, BookingStatus.completed, artist), isTrue);
      // no skipping
      expect(BookingFlow.canTransition(BookingStatus.confirmed, BookingStatus.completed, artist), isFalse);
    });

    test('client can cancel until the artist is on the way', () {
      for (final from in [BookingStatus.requested, BookingStatus.offered, BookingStatus.countered, BookingStatus.confirmed]) {
        expect(BookingFlow.canTransition(from, BookingStatus.cancelled, client), isTrue, reason: from.value);
      }
      for (final from in [BookingStatus.onTheWay, BookingStatus.arrived, BookingStatus.completed]) {
        expect(BookingFlow.canTransition(from, BookingStatus.cancelled, client), isFalse, reason: from.value);
      }
    });

    test('forbidden: each side cannot make the other side\'s moves', () {
      expect(BookingFlow.canTransition(BookingStatus.offered, BookingStatus.confirmed, artist), isFalse);
      expect(BookingFlow.canTransition(BookingStatus.requested, BookingStatus.offered, client), isFalse);
      expect(BookingFlow.canTransition(BookingStatus.confirmed, BookingStatus.onTheWay, client), isFalse);
    });

    test('closed bookings never move', () {
      for (final from in [BookingStatus.completed, BookingStatus.declined, BookingStatus.cancelled]) {
        for (final to in s) {
          expect(BookingFlow.canTransition(from, to, client), isFalse);
          expect(BookingFlow.canTransition(from, to, artist), isFalse);
        }
      }
    });
  });

  test('whose turn it is', () {
    expect(BookingFlow.waitingOn(BookingStatus.requested), artist);
    expect(BookingFlow.waitingOn(BookingStatus.offered), client);
    expect(BookingFlow.waitingOn(BookingStatus.countered), artist);
    expect(BookingFlow.waitingOn(BookingStatus.completed), isNull);
  });

  test('timeline position', () {
    expect(BookingFlow.timelineIndex(BookingStatus.requested), 0);
    expect(BookingFlow.timelineIndex(BookingStatus.countered), 1);
    expect(BookingFlow.timelineIndex(BookingStatus.completed), 5);
    expect(BookingFlow.timelineIndex(BookingStatus.cancelled), -1);
  });

  test('deposit is 20% rounded to the pound', () {
    expect(BookingFlow.deposit(7800), 1560);
    expect(BookingFlow.deposit(1234), 247);
  });

  group('demo payment checks', () {
    test('card number uses the Luhn check', () {
      expect(isValidCardNumber('4242424242424242'), isTrue);
      expect(isValidCardNumber('4242424242424241'), isFalse);
      expect(isValidCardNumber('1234'), isFalse);
    });

    test('expiry must be MM/YY and not in the past', () {
      final now = DateTime(2026, 12, 11);
      expect(isValidExpiry('12/26', now), isTrue);
      expect(isValidExpiry('01/27', now), isTrue);
      expect(isValidExpiry('11/26', now), isFalse);
      expect(isValidExpiry('13/27', now), isFalse);
      expect(isValidExpiry('1227', now), isFalse);
    });

    test('card fields format like a real card', () {
      TextEditingValue type(TextInputFormatter f, String old, String now) =>
          f.formatEditUpdate(TextEditingValue(text: old), TextEditingValue(text: now));
      expect(type(CardNumberFormatter(), '', '4242424242424242').text, '4242 4242 4242 4242');
      expect(type(CardNumberFormatter(), '4242 424', '4242 4242').text, '4242 4242');
      expect(type(CardNumberFormatter(), '', '42424242424242429999').text, '4242 4242 4242 4242');
      expect(type(ExpiryFormatter(), '', '4').text, '04/');
      expect(type(ExpiryFormatter(), '1', '12').text, '12/');
      expect(type(ExpiryFormatter(), '12/', '12/2').text, '12/2');
      expect(type(ExpiryFormatter(), '12/', '12').text, '12');
      expect(type(ExpiryFormatter(), '', '1227').text, '12/27');
      expect(cardBrand('4242 4242'), 'Visa');
      expect(cardBrand('5555 5555'), 'Mastercard');
      expect(cardBrand('5078 0312'), 'Meeza');
      expect(cardBrand(''), isNull);
    });
  });
}
