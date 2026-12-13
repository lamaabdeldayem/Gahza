// lib/features/client/discover_filters.dart
//
// Search + filters for the Home screen (Provider, requirement D):
// text search, occasion chip, area and maximum starting price.
import 'package:flutter/widgets.dart';

import '../../models/artist.dart';

class DiscoverFilters extends ChangeNotifier {
  /// The search box text; owned here so "Clear filters" can empty it.
  final searchController = TextEditingController();

  String _query = '';
  String? _occasionId;
  String? _area;
  double? _maxPrice;

  String get query => _query;
  String? get occasionId => _occasionId;
  String? get area => _area;
  double? get maxPrice => _maxPrice;

  /// Area or price set from the filter sheet (shows a dot on the button).
  bool get hasSheetFilters => _area != null || _maxPrice != null;
  bool get isActive => _query.isNotEmpty || _occasionId != null || hasSheetFilters;

  void setQuery(String text) {
    final q = text.trim().toLowerCase();
    if (q == _query) return;
    _query = q;
    notifyListeners();
  }

  /// Tapping the selected occasion again clears it.
  void toggleOccasion(String id) {
    _occasionId = _occasionId == id ? null : id;
    notifyListeners();
  }

  /// Area and max price are applied together from the filter sheet.
  void setSheetFilters({String? area, double? maxPrice}) {
    _area = area;
    _maxPrice = maxPrice;
    notifyListeners();
  }

  void clear() {
    searchController.clear();
    _query = '';
    _occasionId = null;
    _area = null;
    _maxPrice = null;
    notifyListeners();
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  /// Artists matching the current filters. The search looks at the name,
  /// bio, areas, style tags and service names.
  List<ArtistProfile> apply(List<ArtistProfile> artists) {
    return artists.where((a) {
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
  }
}
