import '../../../core/constants.dart';
import '../../../services/ai_service.dart';
import '../data/booking_brief.dart';

class BookingBriefService {
  const BookingBriefService(this.ai);
  final AIService ai;

  Future<AiBookingBrief> generate({
    required String occasion,
    required int peopleCount,
    required List<String> services,
    required List<String> referenceTags,
    required List<ServicePrice> artistPrices,
    String notes = '',
  }) async {
    final count = peopleCount.clamp(1, 50);
    final selected = services
        .where((s) => s.trim().isNotEmpty)
        .take(10)
        .toList();
    final data = await ai.generateBookingBriefData(
      'Occasion: $occasion\nPeople: $count\nServices: ${selected.join(', ')}\nReference tags: ${referenceTags.join(', ')}\nNotes: $notes',
    );
    final min = artistPrices
        .where(
          (price) =>
              selected.contains(price.id) || selected.contains(price.name),
        )
        .fold<double>(0, (total, price) => total + price.priceMin * count);
    final max = artistPrices
        .where(
          (price) =>
              selected.contains(price.id) || selected.contains(price.name),
        )
        .fold<double>(0, (total, price) => total + price.priceMax * count);
    return AiBookingBrief(
      tags: data?['tags'] is List
          ? List<String>.from(data!['tags'] as List)
          : StyleTags.validateTags(referenceTags),
      summary:
          data?['summary'] as String? ??
          'Booking request for ${selected.join(', ')}.',
      estimatedDurationMin:
          data?['estDurationMin'] as int? ??
          artistPrices
              .where(
                (p) => selected.contains(p.id) || selected.contains(p.name),
              )
              .fold<int>(0, (total, p) => total + p.minutes),
      suggestedMin: min,
      suggestedMax: max,
    );
  }
}
