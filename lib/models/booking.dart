// lib/models/booking.dart
import 'package:cloud_firestore/cloud_firestore.dart';

/// Workflow (requirement J):
/// requested -> offered (artist) <-> countered (client) -> confirmed (deposit)
/// -> on_the_way -> arrived (QR scan) -> completed -> review
enum BookingStatus {
  requested('requested'),
  offered('offered'),
  countered('countered'),
  confirmed('confirmed'),
  onTheWay('on_the_way'),
  arrived('arrived'),
  completed('completed'),
  declined('declined'),
  cancelled('cancelled');

  const BookingStatus(this.value);
  final String value;

  static BookingStatus parse(String? v) => BookingStatus.values
      .firstWhere((s) => s.value == v, orElse: () => BookingStatus.requested);

  bool get isClosed =>
      this == completed || this == declined || this == cancelled;

  bool get isActive => !isClosed;

  /// Position on the progress tracker (confirmed → completed).
  int get step => switch (this) {
        confirmed => 0,
        onTheWay => 1,
        arrived => 2,
        completed => 3,
        _ => -1,
      };
}

class GeoAddress {
  const GeoAddress({required this.address, this.lat, this.lng});
  final String address;
  final double? lat;
  final double? lng;

  bool get hasCoords => lat != null && lng != null;

  factory GeoAddress.fromMap(Map<String, dynamic>? m) => GeoAddress(
        address: (m?['address'] ?? '') as String,
        lat: (m?['lat'] as num?)?.toDouble(),
        lng: (m?['lng'] as num?)?.toDouble(),
      );

  Map<String, dynamic> toMap() => {'address': address, 'lat': lat, 'lng': lng};
}

/// One person in a group booking: "Mother – soirée makeup + updo at 13:00".
class OccasionPerson {
  const OccasionPerson({
    required this.name,
    required this.roleId,
    required this.serviceIds,
    required this.time,
  });

  final String name;
  final String roleId;
  final List<String> serviceIds;

  /// "HH:mm" on the occasion date.
  final String time;

  factory OccasionPerson.fromMap(Map<String, dynamic> m) => OccasionPerson(
        name: (m['name'] ?? '') as String,
        roleId: (m['role'] ?? 'guest') as String,
        serviceIds: List<String>.from(m['services'] ?? const []),
        time: (m['time'] ?? '') as String,
      );

  Map<String, dynamic> toMap() =>
      {'name': name, 'role': roleId, 'services': serviceIds, 'time': time};

  OccasionPerson copyWith({String? name, String? roleId, List<String>? serviceIds, String? time}) =>
      OccasionPerson(
        name: name ?? this.name,
        roleId: roleId ?? this.roleId,
        serviceIds: serviceIds ?? this.serviceIds,
        time: time ?? this.time,
      );
}

/// One offer in the negotiation history.
class Offer {
  const Offer({required this.by, required this.amount, required this.at, this.note});
  final String by; // 'artist' | 'client'
  final double amount;
  final DateTime at;
  final String? note;

  factory Offer.fromMap(Map<String, dynamic> m) => Offer(
        by: (m['by'] ?? '') as String,
        amount: (m['amount'] as num? ?? 0).toDouble(),
        at: (m['at'] as Timestamp?)?.toDate() ?? DateTime.now(),
        note: m['note'] as String?,
      );

  Map<String, dynamic> toMap() =>
      {'by': by, 'amount': amount, 'at': Timestamp.fromDate(at), 'note': note};
}

/// bookings/{id} – one client ⇄ one artist for one occasion.
class Booking {
  const Booking({
    required this.id,
    required this.clientId,
    required this.artistId,
    required this.status,
    required this.occasionType,
    required this.date,
    required this.location,
    required this.people,
    this.occasionId,
    this.clientName = '',
    this.clientPhotoUrl,
    this.artistName = '',
    this.artistPhotoUrl,
    this.referencePhotoUrl,
    this.styleTags = const [],
    this.notes = '',
    this.brief,
    this.price,
    this.clientCounter,
    this.offers = const [],
    this.travelFee = 0,
    this.depositAmount = 0,
    this.depositPaid = false,
    this.depositReleased = false,
    this.qrHash = '',
    this.reviewed = false,
    this.createdAt,
    this.updatedAt,
    this.statusTimes = const {},
    this.estimateMin = 0,
    this.estimateMax = 0,
    this.workMinutes = 0,
    this.distanceKm,
    this.etaMinutes,
    this.etaAt,
  });

  final String id;
  final String clientId;
  final String artistId;
  final BookingStatus status;
  final String occasionType;
  final DateTime date;
  final GeoAddress location;
  final List<OccasionPerson> people;
  final String? occasionId;
  final String clientName;
  final String? clientPhotoUrl;
  final String artistName;
  final String? artistPhotoUrl;
  final String? referencePhotoUrl;
  final List<String> styleTags;
  final String notes;

  /// AI "smart booking brief" for the artist.
  final String? brief;

  /// Artist's current offer (total, before travel fee).
  final double? price;
  final double? clientCounter;
  final List<Offer> offers;
  final double travelFee;
  final double depositAmount;
  final bool depositPaid;
  final bool depositReleased;

  /// SHA-256 of the check-in secret. The secret itself lives only on the
  /// client's occasion doc (occasions/{occasionId}.qrCode), which the artist
  /// can't read; the rules check the scanned code against this hash.
  final String qrHash;
  final bool reviewed;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// When each status was reached: {'confirmed': DateTime, ...}
  final Map<String, DateTime> statusTimes;

  /// Price range from the artist's menu when the request was sent.
  final double estimateMin;
  final double estimateMax;

  /// Total working minutes for the whole group.
  final int workMinutes;

  /// Driving distance from the artist's base to the venue (OSRM).
  final double? distanceKm;

  /// Set when the artist taps "On my way": minutes to arrive, from when.
  final int? etaMinutes;
  final DateTime? etaAt;

  /// Expected arrival time while the artist is on the way.
  DateTime? get arrivesAt =>
      etaMinutes == null || etaAt == null ? null : etaAt!.add(Duration(minutes: etaMinutes!));

  /// Who acts next, for "waiting for ..." labels.
  bool get waitingForArtist =>
      status == BookingStatus.requested || status == BookingStatus.countered;
  bool get waitingForClient => status == BookingStatus.offered;

  /// The client may still cancel.
  bool get clientCanCancel => const {
        BookingStatus.requested,
        BookingStatus.offered,
        BookingStatus.countered,
        BookingStatus.confirmed,
      }.contains(status);

  /// The QR code is shown from confirmation until the artist checks in.
  bool get showsQr => status == BookingStatus.confirmed || status == BookingStatus.onTheWay;

  double get total => (price ?? 0) + travelFee;
  int get serviceCount => people.fold(0, (n, p) => n + p.serviceIds.length);

  factory Booking.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    final times = <String, DateTime>{};
    (d['statusTimes'] as Map?)?.forEach((k, v) {
      if (v is Timestamp) times[k as String] = v.toDate();
    });
    return Booking(
      id: doc.id,
      clientId: (d['clientId'] ?? '') as String,
      artistId: (d['artistId'] ?? '') as String,
      status: BookingStatus.parse(d['status'] as String?),
      occasionType: (d['occasionType'] ?? 'other') as String,
      date: (d['date'] as Timestamp?)?.toDate() ?? DateTime.now(),
      location: GeoAddress.fromMap((d['location'] as Map?)?.cast<String, dynamic>()),
      people: ((d['people'] ?? const []) as List)
          .map((e) => OccasionPerson.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      occasionId: d['occasionId'] as String?,
      clientName: (d['clientName'] ?? '') as String,
      clientPhotoUrl: d['clientPhotoUrl'] as String?,
      artistName: (d['artistName'] ?? '') as String,
      artistPhotoUrl: d['artistPhotoUrl'] as String?,
      referencePhotoUrl: d['referencePhotoUrl'] as String?,
      styleTags: List<String>.from(d['styleTags'] ?? const []),
      notes: (d['notes'] ?? '') as String,
      brief: d['brief'] as String?,
      price: (d['price'] as num?)?.toDouble(),
      clientCounter: (d['clientCounter'] as num?)?.toDouble(),
      offers: ((d['offers'] ?? const []) as List)
          .map((e) => Offer.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      travelFee: (d['travelFee'] as num? ?? 0).toDouble(),
      depositAmount: (d['depositAmount'] as num? ?? 0).toDouble(),
      depositPaid: (d['depositPaid'] ?? false) as bool,
      depositReleased: (d['depositReleased'] ?? false) as bool,
      qrHash: (d['qrHash'] ?? '') as String,
      reviewed: (d['reviewed'] ?? false) as bool,
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
      updatedAt: (d['updatedAt'] as Timestamp?)?.toDate(),
      statusTimes: times,
      estimateMin: (d['estimateMin'] as num? ?? 0).toDouble(),
      estimateMax: (d['estimateMax'] as num? ?? 0).toDouble(),
      workMinutes: (d['workMinutes'] as num? ?? 0).toInt(),
      distanceKm: (d['distanceKm'] as num?)?.toDouble(),
      etaMinutes: (d['etaMinutes'] as num?)?.toInt(),
      etaAt: (d['etaAt'] as Timestamp?)?.toDate(),
    );
  }
}
