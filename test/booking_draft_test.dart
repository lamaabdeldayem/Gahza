// test/booking_draft_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:zaffa/core/constants.dart';
import 'package:zaffa/features/client/booking/booking_draft.dart';
import 'package:zaffa/models/artist.dart';
import 'package:zaffa/models/booking.dart';

void main() {
  const artist = ArtistProfile(
    uid: 'nour',
    displayName: 'Nour Studio',
    blockedDates: ['2026-12-20'],
    travelFee: 250,
    services: [
      ArtistService(
          id: 'bridal_makeup', name: 'Bridal makeup', category: ServiceCategory.makeup,
          priceMin: 3500, priceMax: 5000, minutes: 120),
      ArtistService(
          id: 'updo', name: 'Updo', category: ServiceCategory.hair,
          priceMin: 800, priceMax: 800, minutes: 45),
    ],
  );

  BookingDraft complete() => BookingDraft(
        occasionType: 'wedding',
        date: DateTime(2026, 12, 19),
        startTime: '19:00',
        address: '12 Street 9, Maadi',
        people: const [
          OccasionPerson(name: 'Salma', roleId: 'bride', serviceIds: ['bridal_makeup', 'updo'], time: '15:00'),
          OccasionPerson(name: 'Mama', roleId: 'mother', serviceIds: ['updo'], time: '17:00'),
        ],
      );

  test('a complete draft has no issues', () {
    expect(complete().issues(artist), isEmpty);
  });

  test('an empty draft lists everything that is missing, in order', () {
    expect(BookingDraft().issues(artist), [
      DraftIssue.occasion,
      DraftIssue.date,
      DraftIssue.time,
      DraftIssue.address,
      DraftIssue.people,
    ]);
  });

  test("the artist's blocked day is refused", () {
    final d = complete()..date = DateTime(2026, 12, 20);
    expect(d.issues(artist), [DraftIssue.dayUnavailable]);
  });

  test('a person without services or time is flagged', () {
    final d = complete()
      ..people = [const OccasionPerson(name: 'Sara', roleId: 'sister', serviceIds: [], time: '')];
    expect(d.issues(artist), [DraftIssue.services]);
  });

  test('estimate adds every service of every person', () {
    final e = complete().estimate(artist);
    expect(e.min, 3500 + 800 + 800);
    expect(e.max, 5000 + 800 + 800);
    expect(complete().serviceCount, 3);
  });

  test('startsAt combines the date and the start time', () {
    expect(complete().startsAt, DateTime(2026, 12, 19, 19, 0));
    expect(BookingDraft(date: DateTime(2026, 12, 19)).startsAt, isNull);
  });

  test('draft survives a save/restore round trip (Hive)', () {
    final saved = complete()..notes = 'Hijab styling please';
    final restored = BookingDraft.fromMap(saved.toMap());
    expect(restored.occasionType, 'wedding');
    expect(restored.date, DateTime(2026, 12, 19));
    expect(restored.startTime, '19:00');
    expect(restored.address, '12 Street 9, Maadi');
    expect(restored.people.length, 2);
    expect(restored.people.first.serviceIds, ['bridal_makeup', 'updo']);
    expect(restored.notes, 'Hijab styling please');
    expect(restored.savedAt, isNotNull);
    expect(restored.issues(artist), isEmpty);
  });

  test('time helpers', () {
    expect(BookingDraft.parseTime('09:05'), (9, 5));
    expect(BookingDraft.parseTime('25:00'), isNull);
    expect(BookingDraft.parseTime(null), isNull);
    expect(BookingDraft.formatTime(7, 3), '07:03');
  });

  group('travel fee per area', () {
    const traveller = ArtistProfile(
      uid: 'mai',
      displayName: 'Mai',
      areas: ['Zamalek', 'North Coast'],
      areaFees: {'Zamalek': 500, 'North Coast': 2000},
      travelFee: 500,
    );

    test('the fee follows the area', () {
      expect(traveller.travelFeeFor('Zamalek'), 500);
      expect(traveller.travelFeeFor('North Coast'), 2000);
      expect(traveller.travelFeeFor(null), 500);
    });

    test('an artist with areas needs one of them picked', () {
      final d = complete();
      expect(d.issues(traveller), contains(DraftIssue.area));
      d.area = 'Maadi';
      expect(d.issues(traveller), contains(DraftIssue.area));
      d.area = 'North Coast';
      expect(d.issues(traveller), isNot(contains(DraftIssue.area)));
    });

    test('the area survives saving the draft', () {
      final d = complete()..area = 'Zamalek';
      expect(BookingDraft.fromMap(d.toMap()).area, 'Zamalek');
    });
  });
}
