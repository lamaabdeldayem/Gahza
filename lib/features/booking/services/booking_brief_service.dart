import '../../../core/constants.dart';
import '../../../services/ai_service.dart';
import '../data/booking_brief.dart';
import 'package:flutter/foundation.dart';

class BookingBriefService {
  const BookingBriefService(this.ai);
  final AIService ai;

  static ({double min, double max, int minutes}) calculatePriceRange({
    required List<String> services,
    required List<ServicePrice> artistPrices,
    required int peopleCount,
  }) {
    final count = peopleCount.clamp(1, 50).toInt();
    final selected = services
        .where((s) => s.trim().isNotEmpty)
        .take(10)
        .toList();
    final matching = artistPrices.where(
      (price) => selected.contains(price.id) || selected.contains(price.name),
    );
    return (
      min: matching.fold<double>(
        0,
        (total, price) => total + price.priceMin * count,
      ),
      max: matching.fold<double>(
        0,
        (total, price) => total + price.priceMax * count,
      ),
      minutes: matching.fold<int>(0, (total, price) => total + price.minutes),
    );
  }

  Future<AiBookingBrief> generate({
    required String occasion,
    required int peopleCount,
    required List<String> services,
    required List<String> referenceTags,
    required List<ServicePrice> artistPrices,
    String notes = '',
    String preparationDetails = '',
    bool referencePhotoAttached = false,
  }) async {
    final count = peopleCount.clamp(1, 50).toInt();
    final selected = services
        .where((s) => s.trim().isNotEmpty)
        .take(10)
        .toList();
    final canonicalTags = StyleTags.validateTags(referenceTags);
    final data = await ai.generateBookingBriefData(
      composePrompt(
        occasion: occasion,
        peopleCount: count,
        services: selected,
        referenceTags: canonicalTags,
        notes: notes,
        preparationDetails: preparationDetails,
        referencePhotoAttached: referencePhotoAttached,
      ),
    );
    if (data == null && kDebugMode) {
      debugPrint('[BookingBrief] Gemini unavailable; using safe fallback brief');
    }
    final prices = calculatePriceRange(
      services: selected,
      artistPrices: artistPrices,
      peopleCount: count,
    );
    return AiBookingBrief(
      tags: data?['tags'] is List
          ? List<String>.from(data!['tags'] as List)
          : canonicalTags,
      summary:
          data?['summary'] as String? ??
          'Booking request for ${selected.join(', ')}.',
      estimatedDurationMin: data?['estDurationMin'] as int? ?? prices.minutes,
      suggestedMin: prices.min,
      suggestedMax: prices.max,
    );
  }

  static String composePrompt({
    required String occasion,
    required int peopleCount,
    required List<String> services,
    required List<String> referenceTags,
    required String notes,
    required String preparationDetails,
    required bool referencePhotoAttached,
  }) =>
      'Occasion: $occasion\n'
      'People: $peopleCount\n'
      'Services: ${services.join(', ')}\n'
      'Preparation details: $preparationDetails\n'
      'Reference look tags: ${referenceTags.join(', ')}\n'
      'Reference look photo attached: $referencePhotoAttached\n'
      'Client notes: $notes';
}
