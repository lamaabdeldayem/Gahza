// lib/dev/dev_seed.dart
//
// DEBUG ONLY. Fills the signed-in artist's public profile with sample
// services and uploads the 3 bundled real makeup photos as her portfolio,
// so Home and the artist page look like the design before the onboarding
// and portfolio screens exist. The button that calls this is hidden in
// release builds.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/services.dart';

import '../core/constants.dart';
import '../services/db.dart';

const _photos = [
  'assets/images/onboarding_3.jpg', // bridal glam, pearl crown
  'assets/images/onboarding_1.jpg', // bridal waves, veil
  'assets/images/onboarding_2.jpg', // soft glam, glowy skin
];

const _photoTags = [
  ['full glam', 'winged liner', 'lashes heavy', 'veil styling'],
  ['soft glam', 'hollywood waves', 'nude lip', 'veil styling'],
  ['soft glam', 'glowy skin', 'pink tones', 'straight sleek'],
];

const _presets = [
  {
    'bio': 'Bridal and soft-glam makeup artist. Long-lasting looks from the entrance to the last dance.',
    'areas': ['New Cairo', 'Fifth Settlement', 'Madinaty'],
    'styleTags': ['soft glam', 'glowy skin', 'nude lip', 'hollywood waves'],
    'travelFee': 250,
    'services': [
      ['bridal_makeup', 3500, 5000],
      ['soiree_makeup', 1500, 2000],
      ['lashes', 200, 300],
    ],
  },
  {
    'bio': 'Hair stylist for brides and their families. Updos, waves and hijab styling.',
    'areas': ['Sheikh Zayed', '6th of October', 'Mohandessin'],
    'styleTags': ['low bun', 'beach waves', 'hijab styling', 'hair accessories'],
    'travelFee': 200,
    'services': [
      ['bridal_hair', 2000, 3000],
      ['updo', 800, 1200],
      ['waves', 600, 900],
      ['hijab_styling', 400, 600],
    ],
  },
  {
    'bio': 'Full-glam and arabic makeup for engagements, henna nights and graduations.',
    'areas': ['Nasr City', 'Heliopolis', 'Rehab'],
    'styleTags': ['full glam', 'arabic makeup', 'winged liner', 'bold lip'],
    'travelFee': 150,
    'services': [
      ['soiree_makeup', 1200, 1800],
      ['soft_makeup', 900, 1200],
      ['blowout', 400, 600],
    ],
  },
];

/// Uploads the sample portfolio (3 photos + cover) and fills only the profile
/// fields that are still empty with one of three sample presets (picked from
/// the uid). Safe to press again.
Future<void> seedDemoArtist(String uid) async {
  final pick = uid.hashCode.abs() % _presets.length;
  final preset = _presets[pick];
  final services = (preset['services']! as List).map((raw) {
    final row = raw as List;
    final template = ServiceTemplate.byId(row[0] as String)!;
    return {
      'id': template.id,
      'name': template.en,
      'category': template.category.name,
      'priceMin': row[1],
      'priceMax': row[2],
      'minutes': template.minutes,
    };
  }).toList();

  // Portfolio: the 3 bundled photos, starting with a different one per preset
  // so each demo artist has a different cover.
  String? cover;
  for (var i = 0; i < _photos.length; i++) {
    final index = (pick + i) % _photos.length;
    final bytes = await rootBundle.load(_photos[index]);
    final ref = FirebaseStorage.instance.ref('artists/$uid/portfolio/seed_$index.jpg');
    await ref.putData(
      bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
      SettableMetadata(contentType: 'image/jpeg'),
    );
    final url = await ref.getDownloadURL();
    cover ??= url;
    await Db.portfolio(uid).doc('seed_$index').set({
      'url': url,
      'tags': _photoTags[index],
      'caption': null,
      // Newest first in the grid: the cover gets the latest time.
      'createdAt': Timestamp.fromDate(DateTime.now().subtract(Duration(minutes: i))),
    });
  }

  // Only fill what the artist hasn't set herself (onboarding comes first),
  // so pressing this never wipes her real services, areas or bio.
  final current = (await Db.artists.doc(uid).get()).data() ?? const <String, dynamic>{};
  bool empty(String key) {
    final v = current[key];
    return v == null || (v is String && v.trim().isEmpty) || (v is List && v.isEmpty) || (v is num && v == 0);
  }

  await Db.artists.doc(uid).update({
    if (empty('bio')) 'bio': preset['bio'],
    if (empty('areas')) 'areas': preset['areas'],
    if (empty('travelFee')) 'travelFee': preset['travelFee'],
    if (empty('services')) 'services': services,
    'styleTags': preset['styleTags'],
    'coverUrl': cover,
  });
}
