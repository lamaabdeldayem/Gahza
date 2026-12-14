// lib/features/client/discover_filters.dart
//
// Search + filters for the Home screen (Provider, requirement D):
// text search, makeup/hair chips, and the sheet filters: area (or "near
// me"), occasion and maximum starting price.
import 'package:flutter/widgets.dart';

import '../../core/constants.dart';
import '../../models/artist.dart';
import '../../services/location_service.dart';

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

  String get query => _query;
  ServiceCategory? get category => _category;
  String? get occasionId => _occasionId;
  String? get area => _area;
  bool get nearMe => _nearMe;
  double? get maxPrice => _maxPrice;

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
    if (_nearMe) out.sort((a, b) => distanceKm(a)!.compareTo(distanceKm(b)!));
    return out;
  }
}
