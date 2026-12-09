import '../../../core/constants.dart';

class ServicePrice {
  const ServicePrice({
    required this.id,
    required this.name,
    required this.priceMin,
    required this.priceMax,
    required this.minutes,
  });
  final String id;
  final String name;
  final double priceMin;
  final double priceMax;
  final int minutes;
}

class AiBookingBrief {
  const AiBookingBrief({
    required this.tags,
    required this.summary,
    required this.estimatedDurationMin,
    required this.suggestedMin,
    required this.suggestedMax,
  });
  final List<String> tags;
  final String summary;
  final int estimatedDurationMin;
  final double suggestedMin;
  final double suggestedMax;

  Map<String, dynamic> toMap() => {
    'tags': StyleTags.validateTags(tags),
    'summary': summary,
    'estDurationMin': estimatedDurationMin,
    'suggestedMin': suggestedMin,
    'suggestedMax': suggestedMax,
  };
}
