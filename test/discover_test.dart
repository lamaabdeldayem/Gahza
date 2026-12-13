// test/discover_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:zaffa/core/constants.dart';
import 'package:zaffa/core/format.dart';
import 'package:zaffa/features/client/discover_filters.dart';
import 'package:zaffa/models/artist.dart';

ArtistService _service(String name, double min, double max,
        [ServiceCategory category = ServiceCategory.makeup]) =>
    ArtistService(
      id: name,
      name: name,
      category: category,
      priceMin: min,
      priceMax: max,
      minutes: 60,
    );

void main() {
  final nour = ArtistProfile(
    uid: 'nour',
    displayName: 'Nour Studio',
    areas: const ['New Cairo'],
    occasions: const ['wedding', 'engagement'],
    styleTags: const ['soft glam'],
    services: [_service('Bridal makeup', 3500, 5000), _service('Lashes', 200, 300)],
  );
  final layla = ArtistProfile(
    uid: 'layla',
    displayName: 'Layla Hair',
    areas: const ['Sheikh Zayed'],
    occasions: const ['henna'],
    styleTags: const ['beach waves'],
    services: [_service('Updo', 800, 1200, ServiceCategory.hair)],
  );
  final all = [nour, layla];

  test('no filters returns everyone', () {
    final f = DiscoverFilters();
    expect(f.apply(all), all);
    expect(f.isActive, isFalse);
  });

  test('search matches name, area, style tag and service, ignoring case', () {
    final f = DiscoverFilters();
    f.setQuery('LAYLA');
    expect(f.apply(all), [layla]);
    f.setQuery('new cairo');
    expect(f.apply(all), [nour]);
    f.setQuery('waves');
    expect(f.apply(all), [layla]);
    f.setQuery('bridal');
    expect(f.apply(all), [nour]);
    f.setQuery('nothing like this');
    expect(f.apply(all), isEmpty);
  });

  test('occasion chip filters and toggles off', () {
    final f = DiscoverFilters();
    f.toggleOccasion('henna');
    expect(f.apply(all), [layla]);
    f.toggleOccasion('henna');
    expect(f.occasionId, isNull);
    expect(f.apply(all), all);
  });

  test('clear resets search and occasion', () {
    final f = DiscoverFilters()
      ..setQuery('nour')
      ..toggleOccasion('wedding');
    expect(f.isActive, isTrue);
    f.clear();
    expect(f.isActive, isFalse);
    expect(f.searchController.text, '');
  });

  test('area and max price filters from the sheet', () {
    final f = DiscoverFilters();
    f.setSheetFilters(area: 'Sheikh Zayed');
    expect(f.apply(all), [layla]);
    expect(f.hasSheetFilters, isTrue);
    f.setSheetFilters(maxPrice: 500);
    expect(f.apply(all), [nour]); // Nour starts at 200, Layla at 800
    f.setSheetFilters(area: 'Sheikh Zayed', maxPrice: 500);
    expect(f.apply(all), isEmpty);
    f.clear();
    expect(f.hasSheetFilters, isFalse);
    expect(f.apply(all), all);
  });

  test('price from is the cheapest service', () {
    expect(nour.priceFrom, 200);
  });

  test('EGP formatting', () {
    expect(egp(3500), 'EGP 3,500');
    expect(egpRange(3500, 5000), 'EGP 3,500 – 5,000');
    expect(egpRange(800, 800), 'EGP 800');
  });

  test('makeup / hair chips filter by service category', () {
    final f = DiscoverFilters()..toggleCategory(ServiceCategory.hair);
    expect(f.apply(all), [layla]);
    expect(f.isActive, isTrue);
    f.toggleCategory(ServiceCategory.makeup);
    expect(f.apply(all), [nour]);
    f.toggleCategory(ServiceCategory.makeup);
    expect(f.isActive, isFalse);
  });

  test('occasion from the sheet', () {
    final f = DiscoverFilters()..setSheetFilters(occasionId: 'henna');
    expect(f.hasSheetFilters, isTrue);
    expect(f.apply(all), [layla]);
  });

  test('near me keeps close artists, closest first, and clears the area', () {
    final km = {'nour': 12.0, 'layla': 4.0};
    final f = DiscoverFilters()..setSheetFilters(area: 'New Cairo', nearMe: true);
    expect(f.area, isNull);
    expect(f.apply(all, distanceKm: (a) => km[a.uid]), [layla, nour]);
    km['nour'] = 40;
    expect(f.apply(all, distanceKm: (a) => km[a.uid]), [layla]);
    expect(f.apply(all, distanceKm: (_) => null), isEmpty);
  });
}
