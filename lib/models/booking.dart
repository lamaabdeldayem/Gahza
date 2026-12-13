// lib/models/booking.dart
import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/constants.dart';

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

  static BookingStatus parse(String? v) => BookingStatus.values.firstWhere(
    (s) => s.value == v,
    orElse: () => BookingStatus.requested,
  );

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

  Map<String, dynamic> toMap() => {
    'name': name,
    'role': roleId,
    'services': serviceIds,
    'time': time,
  };

  OccasionPerson copyWith({
    String? name,
    String? roleId,
    List<String>? serviceIds,
    String? time,
  }) => OccasionPerson(
    name: name ?? this.name,
    roleId: roleId ?? this.roleId,
    serviceIds: serviceIds ?? this.serviceIds,
    time: time ?? this.time,
  );
}

/// One offer in the negotiation history.
class Offer {
  const Offer({
    required this.by,
    required this.amount,
    required this.at,
    this.note,
  });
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

  Map<String, dynamic> toMap() => {
    'by': by,
    'amount': amount,
    'at': Timestamp.fromDate(at),
    'note': note,
  };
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
    this.aiBrief,
    this.price,
    this.clientCounter,
    this.offers = const [],
    this.travelFee = 0,
    this.depositAmount = 0,
    this.depositPaid = false,
    this.depositReleased = false,
    this.qrCode = '',
    this.reviewed = false,
    this.createdAt,
    this.updatedAt,
    this.statusTimes = const {},
    this.place = 'home',
    this.estimateMin = 0,
    this.estimateMax = 0,
    this.cancelReason,
    this.declineReason,
    this.lastMessageText,
    this.lastMessageSenderId,
    this.lastMessageAt,
    this.chatRead = const {},
    this.artistReplied = false,
    this.clientMsgsBeforeReply = 0,
    this.studioLat,
    this.studioLng,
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

  /// Structured Part 3 brief persisted for the artist request screen.
  final Map<String, dynamic>? aiBrief;

  /// Artist's current offer (total, before travel fee).
  final double? price;
  final double? clientCounter;
  final List<Offer> offers;
  final double travelFee;
  final double depositAmount;
  final bool depositPaid;
  final bool depositReleased;

  /// Secret shown as a QR code on the client's phone; the artist scans it.
  final String qrCode;
  final bool reviewed;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// When each status was reached: {'confirmed': DateTime, ...}
  final Map<String, DateTime> statusTimes;

  /// 'home' or 'venue' (location.place).
  final String place;

  /// Price range the client saw when sending the request.
  final double estimateMin;
  final double estimateMax;
  final String? cancelReason;
  final String? declineReason;

  // Chat summary, written together with each message (see ChatRepository).
  final String? lastMessageText;
  final String? lastMessageSenderId;
  final DateTime? lastMessageAt;

  /// uid -> when that person last opened the chat.
  final Map<String, DateTime> chatRead;

  /// The artist has written in the chat (lifts the client's message limit).
  final bool artistReplied;

  /// Messages the client sent before the artist's first reply (the rules
  /// allow at most 3 while the request is new).
  final int clientMsgsBeforeReply;

  /// The artist's exact studio, copied onto the booking by a Cloud Function
  /// once it is confirmed. Null before that.
  final double? studioLat;
  final double? studioLng;

  bool get hasMessages => lastMessageSenderId != null;

  /// True when the other person wrote after [uid] last opened the chat.
  bool hasUnreadFor(String? uid) {
    if (uid == null || lastMessageSenderId == null || lastMessageSenderId == uid) return false;
    final at = lastMessageAt;
    if (at == null) return false;
    final read = chatRead[uid];
    return read == null || read.isBefore(at);
  }

  /// The artist's latest offer note, if any.
  String? get lastArtistNote {
    for (final o in offers.reversed) {
      if (o.by == 'artist') return o.note;
    }
    return null;
  }

  double get total => (price ?? 0) + travelFee;
  int get serviceCount => people.fold(0, (n, p) => n + p.serviceIds.length);

  factory Booking.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    final times = <String, DateTime>{};
    final read = <String, DateTime>{};
    (d['chatRead'] as Map?)?.forEach((k, v) {
      if (v is Timestamp) read[k as String] = v.toDate();
    });
    final last = (d['lastMessage'] as Map?)?.cast<String, dynamic>();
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
      location: GeoAddress.fromMap(
        (d['location'] as Map?)?.cast<String, dynamic>(),
      ),
      people: ((d['people'] ?? const []) as List)
          .map(
            (e) => OccasionPerson.fromMap(Map<String, dynamic>.from(e as Map)),
          )
          .toList(),
      occasionId: d['occasionId'] as String?,
      clientName: (d['clientName'] ?? '') as String,
      clientPhotoUrl: d['clientPhotoUrl'] as String?,
      artistName: (d['artistName'] ?? '') as String,
      artistPhotoUrl: d['artistPhotoUrl'] as String?,
      referencePhotoUrl: d['referencePhotoUrl'] as String?,
      styleTags: StyleTags.validateTags(
        List<String>.from(d['styleTags'] ?? const []),
      ),
      notes: (d['notes'] ?? '') as String,
      brief: d['brief'] as String?,
      aiBrief: (d['aiBrief'] as Map?)?.cast<String, dynamic>(),
      price: (d['price'] as num?)?.toDouble(),
      clientCounter: (d['clientCounter'] as num?)?.toDouble(),
      offers: ((d['offers'] ?? const []) as List)
          .map((e) => Offer.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      travelFee: (d['travelFee'] as num? ?? 0).toDouble(),
      depositAmount: (d['depositAmount'] as num? ?? 0).toDouble(),
      depositPaid: (d['depositPaid'] ?? false) as bool,
      depositReleased: (d['depositReleased'] ?? false) as bool,
      qrCode: (d['qrCode'] ?? '') as String,
      reviewed: (d['reviewed'] ?? false) as bool,
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
      updatedAt: (d['updatedAt'] as Timestamp?)?.toDate(),
      statusTimes: times,
      place: ((d['location'] as Map?)?['place'] ?? 'home') as String,
      estimateMin: (d['estimateMin'] as num? ?? 0).toDouble(),
      estimateMax: (d['estimateMax'] as num? ?? 0).toDouble(),
      cancelReason: d['cancelReason'] as String?,
      declineReason: d['declineReason'] as String?,
      lastMessageText: last?['text'] as String?,
      lastMessageSenderId: last?['senderId'] as String?,
      lastMessageAt: (d['lastMessageAt'] as Timestamp?)?.toDate(),
      chatRead: read,
      artistReplied: (d['artistReplied'] ?? false) as bool,
      clientMsgsBeforeReply: (d['clientMsgsBeforeReply'] as num? ?? 0).toInt(),
      studioLat: d['studioLocation'] is GeoPoint ? (d['studioLocation'] as GeoPoint).latitude : null,
      studioLng: d['studioLocation'] is GeoPoint ? (d['studioLocation'] as GeoPoint).longitude : null,
    );
  }
}
