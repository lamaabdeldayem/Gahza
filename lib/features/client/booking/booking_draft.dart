// lib/features/client/booking/booking_draft.dart
//
// The "Build your occasion" form state. Saved to Hive after every change
// (requirement I: drafts), checked before sending (requirement A: input
// validation) and turned into a bookings/{id} document by BookingRepository.
import '../../../models/artist.dart';
import '../../../models/booking.dart';

/// What is still missing before the request can be sent.
enum DraftIssue { occasion, date, time, dayUnavailable, area, address, people, services }

class BookingDraft {
  BookingDraft({
    this.occasionType,
    this.date,
    this.startTime,
    this.place = 'home',
    this.area,
    this.address = '',
    List<OccasionPerson>? people,
    this.notes = '',
    this.referencePhotoUrl,
    this.savedAt,
  }) : people = people ?? [];

  String? occasionType;

  /// The day of the occasion (time part ignored).
  DateTime? date;

  /// When the occasion starts, "HH:mm".
  String? startTime;

  /// 'home' or 'venue'.
  String place;

  /// One of the artist's areas; sets the travel fee.
  String? area;
  String address;
  List<OccasionPerson> people;
  String notes;
  String? referencePhotoUrl;
  DateTime? savedAt;

  bool get isEmpty =>
      occasionType == null &&
      date == null &&
      startTime == null &&
      address.trim().isEmpty &&
      people.isEmpty &&
      notes.trim().isEmpty &&
      referencePhotoUrl == null;

  /// Date + start time, or null until both are chosen.
  DateTime? get startsAt {
    final d = date;
    final t = parseTime(startTime);
    if (d == null || t == null) return null;
    return DateTime(d.year, d.month, d.day, t.$1, t.$2);
  }

  /// Total services across everyone.
  int get serviceCount => people.fold(0, (n, p) => n + p.serviceIds.length);

  /// Price range of all chosen services (without travel), using the
  /// artist's own prices. Services she no longer offers are ignored.
  ({double min, double max}) estimate(ArtistProfile artist) {
    var min = 0.0;
    var max = 0.0;
    for (final person in people) {
      for (final id in person.serviceIds) {
        for (final s in artist.services) {
          if (s.id == id) {
            min += s.priceMin;
            max += s.priceMax < s.priceMin ? s.priceMin : s.priceMax;
          }
        }
      }
    }
    return (min: min, max: max);
  }

  /// Everything that blocks sending, in the order the form shows it.
  List<DraftIssue> issues(ArtistProfile artist) {
    return [
      if (occasionType == null) DraftIssue.occasion,
      if (date == null) DraftIssue.date,
      if (date != null && !artist.isAvailableOn(date!)) DraftIssue.dayUnavailable,
      if (startTime == null) DraftIssue.time,
      if (artist.areas.isNotEmpty && !artist.areas.contains(area)) DraftIssue.area,
      if (address.trim().length < 5) DraftIssue.address,
      if (people.isEmpty) DraftIssue.people,
      if (people.any((p) => p.serviceIds.isEmpty || p.time.isEmpty)) DraftIssue.services,
    ];
  }

  Map<String, dynamic> toMap() => {
        'occasionType': occasionType,
        'date': date?.toIso8601String(),
        'startTime': startTime,
        'place': place,
        'area': area,
        'address': address,
        'people': people.map((p) => p.toMap()).toList(),
        'notes': notes,
        'referencePhotoUrl': referencePhotoUrl,
        'savedAt': DateTime.now().toIso8601String(),
      };

  factory BookingDraft.fromMap(Map<dynamic, dynamic> m) {
    DateTime? parse(Object? v) => v is String ? DateTime.tryParse(v) : null;
    return BookingDraft(
      occasionType: m['occasionType'] as String?,
      date: parse(m['date']),
      startTime: m['startTime'] as String?,
      place: (m['place'] as String?) ?? 'home',
      area: m['area'] as String?,
      address: (m['address'] as String?) ?? '',
      people: ((m['people'] as List?) ?? const [])
          .map((e) => OccasionPerson.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      notes: (m['notes'] as String?) ?? '',
      referencePhotoUrl: m['referencePhotoUrl'] as String?,
      savedAt: parse(m['savedAt']),
    );
  }

  /// "14:30" -> (14, 30); null if missing or malformed.
  static (int, int)? parseTime(String? hhmm) {
    if (hhmm == null) return null;
    final parts = hhmm.split(':');
    if (parts.length != 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) return null;
    return (h, m);
  }

  /// (14, 5) -> "14:05"
  static String formatTime(int hour, int minute) =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
}
