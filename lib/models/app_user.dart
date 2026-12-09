// lib/models/app_user.dart
import 'package:cloud_firestore/cloud_firestore.dart';

enum UserRole { client, artist, admin }

UserRole roleFromString(String? s) => UserRole.values.firstWhere(
  (r) => r.name == s,
  orElse: () => UserRole.client,
);

/// users/{uid}
class AppUser {
  const AppUser({
    required this.uid,
    required this.role,
    required this.name,
    required this.email,
    this.phone,
    this.photoUrl,
    this.city,
    this.lat,
    this.lng,
    this.createdAt,
  });

  final String uid;
  final UserRole role;
  final String name;
  final String email;
  final String? phone;
  final String? photoUrl;
  final String? city;
  final double? lat;
  final double? lng;
  final DateTime? createdAt;

  factory AppUser.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    final geo = d['location'];
    return AppUser(
      uid: doc.id,
      role: roleFromString(d['role'] as String?),
      name: (d['name'] ?? '') as String,
      email: (d['email'] ?? '') as String,
      phone: d['phone'] as String?,
      photoUrl: d['photoUrl'] as String?,
      city: d['city'] as String?,
      lat: geo is GeoPoint ? geo.latitude : (d['lat'] as num?)?.toDouble(),
      lng: geo is GeoPoint ? geo.longitude : (d['lng'] as num?)?.toDouble(),
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toMap() => {
    'role': role.name,
    'name': name,
    'email': email,
    'phone': phone,
    'photoUrl': photoUrl,
    'city': city,
    'location': lat == null || lng == null ? null : GeoPoint(lat!, lng!),
  };

  AppUser copyWith({
    String? name,
    String? phone,
    String? photoUrl,
    String? city,
    double? lat,
    double? lng,
  }) => AppUser(
    uid: uid,
    role: role,
    name: name ?? this.name,
    email: email,
    phone: phone ?? this.phone,
    photoUrl: photoUrl ?? this.photoUrl,
    city: city ?? this.city,
    lat: lat ?? this.lat,
    lng: lng ?? this.lng,
    createdAt: createdAt,
  );
}
