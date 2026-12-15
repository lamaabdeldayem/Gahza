// lib/features/client/discover_filters.dart
//
// Search + filters for the Home screen (Provider, requirement D):
// text search, makeup/hair chips, and the sheet filters: area (or "near
// me"), occasion and maximum starting price.
import 'package:flutter/widgets.dart';

import '../../core/constants.dart';
import '../../models/artist.dart';
import '../../services/location_service.dart';

/// How the artist lists are ordered. Not a filter: it never hides anyone.
enum ArtistSort { recommended, closest, rating }

class DiscoverFilters extends ChangeNotifier {
  /// The search box text; owned here so "Clear filters" can empty it.
  final searchController = TextEditingController();

  /// "Near me" keeps artists whose studio is within this distance.
  static const nearMeKm = 15.0;

  String _query = '';
  ServiceCategory? _category;
  String? _occasionId;
  String? _area;
  bool _nearMe = false;
  double? _maxPrice;
  ArtistSort _sort = ArtistSort.recommended;

  String get query => _query;
  ServiceCategory? get category => _category;
  String? get occasionId => _occasionId;
  String? get area => _area;
  bool get nearMe => _nearMe;
  double? get maxPrice => _maxPrice;
  ArtistSort get sort => _sort;

  void setSort(ArtistSort s) {
    if (s == _sort) return;
    _sort = s;
    notifyListeners();
  }

  /// Set from the filter sheet (shows a dot on the button).
  bool get hasSheetFilters => _area != null || _nearMe || _occasionId != null || _maxPrice != null;
  bool get isActive => _query.isNotEmpty || _category != null || hasSheetFilters;

  void setQuery(String text) {
    final q = text.trim().toLowerCase();
    if (q == _query) return;
    _query = q;
    notifyListeners();
  }

  /// Makeup / hair chips at the top; tapping the selected one clears it.
  void toggleCategory(ServiceCategory c) {
    _category = _category == c ? null : c;
    notifyListeners();
  }

  /// Tapping the selected occasion again clears it.
  void toggleOccasion(String id) {
    _occasionId = _occasionId == id ? null : id;
    notifyListeners();
  }

  /// The sheet's choices are applied together. [nearMe] and [area] are one
  /// dropdown, so setting one clears the other.
  void setSheetFilters({String? area, bool nearMe = false, String? occasionId, double? maxPrice}) {
    _nearMe = nearMe;
    _area = nearMe ? null : area;
    _occasionId = occasionId;
    _maxPrice = maxPrice;
    notifyListeners();
  }

  void clear() {
    searchController.clear();
    _query = '';
    _category = null;
    _occasionId = null;
    _area = null;
    _nearMe = false;
    _maxPrice = null;
    notifyListeners();
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  /// Artists matching the current filters. The search looks at the name,
  /// bio, areas, style tags and service names. With "near me" the results
  /// are sorted closest first; [distanceKm] is swappable for tests.
  List<ArtistProfile> apply(
    List<ArtistProfile> artists, {
    double? Function(ArtistProfile) distanceKm = LocationService.distanceKm,
  }) {
    final out = artists.where((a) {
      if (_category != null && !a.services.any((s) => s.category == _category)) return false;
      if (_nearMe) {
        final km = distanceKm(a);
        if (km == null || km > nearMeKm) return false;
      }
      if (_occasionId != null && !a.occasions.contains(_occasionId)) return false;
      if (_area != null && !a.areas.contains(_area)) return false;
      if (_maxPrice != null && a.priceFrom > _maxPrice!) return false;
      if (_query.isEmpty) return true;
      final text = [
        a.displayName,
        a.bio,
        ...a.areas,
        ...a.styleTags,
        ...a.services.map((s) => s.name),
      ].join(' ').toLowerCase();
      return text.contains(_query);
    }).toList();
    if (_nearMe && _sort == ArtistSort.recommended) {
      out.sort((a, b) => distanceKm(a)!.compareTo(distanceKm(b)!));
      return out;
    }
    return sorted(out, distanceKm: distanceKm);
  }

  /// [artists] in the chosen order. Closest: artists without a pinned
  /// studio (or with no device location) go last. Top rated: rating, then
  /// number of reviews; artists with no reviews go last. Ties keep their
  /// original order.
  List<ArtistProfile> sorted(
    List<ArtistProfile> artists, {
    double? Function(ArtistProfile) distanceKm = LocationService.distanceKm,
  }) {
    final indexed = artists.indexed.toList();
    int byIndex((int, ArtistProfile) a, (int, ArtistProfile) b) => a.$1.compareTo(b.$1);
    switch (_sort) {
      case ArtistSort.recommended:
        return List.of(artists);
      case ArtistSort.closest:
        indexed.sort((a, b) {
          final da = distanceKm(a.$2), db = distanceKm(b.$2);
          if (da == null && db == null) return byIndex(a, b);
          if (da == null) return 1;
          if (db == null) return -1;
          final c = da.compareTo(db);
          return c != 0 ? c : byIndex(a, b);
        });
      case ArtistSort.rating:
        indexed.sort((a, b) {
          final ra = a.$2.reviewCount == 0 ? -1.0 : a.$2.rating;
          final rb = b.$2.reviewCount == 0 ? -1.0 : b.$2.rating;
          var c = rb.compareTo(ra);
          if (c == 0) c = b.$2.reviewCount.compareTo(a.$2.reviewCount);
          return c != 0 ? c : byIndex(a, b);
        });
    }
    return [for (final e in indexed) e.$2];
  }
}
