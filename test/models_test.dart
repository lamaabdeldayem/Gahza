// test/models_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:zaffa/core/constants.dart';
import 'package:zaffa/models/artist.dart';
import 'package:zaffa/models/booking.dart';

void main() {
  test('booking status round-trips through its Firestore value', () {
    for (final s in BookingStatus.values) {
      expect(BookingStatus.parse(s.value), s);
    }
    expect(BookingStatus.parse('on_the_way'), BookingStatus.onTheWay);
    expect(BookingStatus.parse(null), BookingStatus.requested);
  });

  test('closed vs active statuses', () {
    expect(BookingStatus.completed.isClosed, isTrue);
    expect(BookingStatus.declined.isClosed, isTrue);
    expect(BookingStatus.confirmed.isActive, isTrue);
    expect(BookingStatus.arrived.step, 2);
  });

  test('artist availability uses yyyy-MM-dd keys', () {
    expect(ArtistProfile.dayKey(DateTime(2026, 12, 5)), '2026-12-05');
    const a = ArtistProfile(uid: 'a', displayName: 'Nour', blockedDates: ['2026-12-05']);
    expect(a.isAvailableOn(DateTime(2026, 12, 5, 14)), isFalse);
    expect(a.isAvailableOn(DateTime(2026, 12, 6)), isTrue);
  });

  test('group booking counts services across people', () {
    final p = [
      const OccasionPerson(name: 'Salma', roleId: 'bride', serviceIds: ['bridal_makeup', 'bridal_hair'], time: '12:00'),
      const OccasionPerson(name: 'Mama', roleId: 'mother', serviceIds: ['soiree_makeup'], time: '14:00'),
    ];
    expect(p.fold<int>(0, (n, x) => n + x.serviceIds.length), 3);
  });

  test('catalogue lookups fall back safely', () {
    expect(OccasionType.byId('wedding').en, 'Wedding');
    expect(OccasionType.byId('nope').id, 'other');
    expect(ServiceTemplate.byId('updo')!.category, ServiceCategory.hair);
    expect(StyleTags.all.toSet().length, StyleTags.all.length);
  });
}
