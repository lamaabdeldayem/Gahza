// lib/core/artist_filters.dart
//
// Search & filter for Discover (optional feature): occasion, style, price,
// area, rating, available date and free text. Pure, so it is unit-tested;
// DiscoverProvider holds the current value.
import '../models/artist.dart';

enum ArtistSort { recommended, rating, priceLow, priceHigh }

class ArtistFilters {
  const ArtistFilters({
    this.query = '',
    this.occasion,
    this.area,
    this.style,
    this.maxPrice,
    this.minRating = 0,
    this.date,
    this.verifiedOnly = false,
    this.sort = ArtistSort.recommended,
  });

  final String query;
  final String? occasion;
  final String? area;
  final String? style;
  final double? maxPrice;
  final double minRating;
  final DateTime? date;
  final bool verifiedOnly;
  final ArtistSort sort;

  /// Number of active filters (shown on the filter button).
  int get activeCount => [
        occasion != null,
        area != null,
        style != null,
        maxPrice != null,
        minRating > 0,
        date != null,
        verifiedOnly,
      ].where((b) => b).length;

  bool matches(ArtistProfile a) {
    // Artists with no services yet can't be booked.
    if (a.services.isEmpty) return false;
    final q = query.trim().toLowerCase();
    if (q.isNotEmpty) {
      final hay = [
        a.displayName,
        a.bio,
        ...a.areas,
        ...a.styleTags,
        ...a.services.map((s) => s.name),
      ].join(' ').toLowerCase();
      if (!hay.contains(q)) return false;
    }
    if (occasion != null && !a.occasions.contains(occasion)) return false;
    if (area != null && !a.areas.contains(area)) return false;
    if (style != null && !a.styleTags.contains(style)) return false;
    if (maxPrice != null && a.priceFrom > maxPrice!) return false;
    if (minRating > 0 && a.rating < minRating) return false;
    if (date != null && !a.isAvailableOn(date!)) return false;
    if (verifiedOnly && !a.verified) return false;
    return true;
  }

  List<ArtistProfile> apply(List<ArtistProfile> all) {
    final list = all.where(matches).toList();
    switch (sort) {
      case ArtistSort.recommended:
        list.sort((a, b) {
          if (a.verified != b.verified) return a.verified ? -1 : 1;
          // rating weighted by how many reviews back it up
          final sa = a.rating * (1 + a.reviewCount / 10) + a.portfolioCount * 0.05;
          final sb = b.rating * (1 + b.reviewCount / 10) + b.portfolioCount * 0.05;
          return sb.compareTo(sa);
        });
      case ArtistSort.rating:
        list.sort((a, b) => b.rating.compareTo(a.rating));
      case ArtistSort.priceLow:
        list.sort((a, b) => a.priceFrom.compareTo(b.priceFrom));
      case ArtistSort.priceHigh:
        list.sort((a, b) => b.priceFrom.compareTo(a.priceFrom));
    }
    return list;
  }

  ArtistFilters copyWith({
    String? query,
    String? Function()? occasion,
    String? Function()? area,
    String? Function()? style,
    double? Function()? maxPrice,
    double? minRating,
    DateTime? Function()? date,
    bool? verifiedOnly,
    ArtistSort? sort,
  }) =>
      ArtistFilters(
        query: query ?? this.query,
        occasion: occasion != null ? occasion() : this.occasion,
        area: area != null ? area() : this.area,
        style: style != null ? style() : this.style,
        maxPrice: maxPrice != null ? maxPrice() : this.maxPrice,
        minRating: minRating ?? this.minRating,
        date: date != null ? date() : this.date,
        verifiedOnly: verifiedOnly ?? this.verifiedOnly,
        sort: sort ?? this.sort,
      );

  /// Keeps the text and sort, clears the rest.
  ArtistFilters cleared() => ArtistFilters(query: query, sort: sort);
}
