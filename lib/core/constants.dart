// lib/core/constants.dart
//
// Fixed catalogues shared by the UI, the AI prompts and Firestore.
import 'package:flutter/material.dart';

class OccasionType {
  const OccasionType(this.id, this.en, this.ar, this.emoji);
  final String id;
  final String en;
  final String ar;
  final String emoji;

  String label(bool arabic) => arabic ? ar : en;

  static const all = [
    OccasionType('wedding', 'Wedding', 'فرح', '💍'),
    OccasionType('engagement', 'Engagement', 'خطوبة', '💐'),
    OccasionType('katb_ketab', 'Katb Ketab', 'كتب كتاب', '📜'),
    OccasionType('henna', 'Henna night', 'حنة', '🌿'),
    OccasionType('graduation', 'Graduation', 'تخرج', '🎓'),
    OccasionType('other', 'Other occasion', 'مناسبة تانية', '✨'),
  ];

  static OccasionType byId(String? id) =>
      all.firstWhere((o) => o.id == id, orElse: () => all.last);
}

enum ServiceCategory { makeup, hair }

/// Default services an artist can offer (prices are set per artist).
class ServiceTemplate {
  const ServiceTemplate(this.id, this.category, this.en, this.ar, this.minutes);
  final String id;
  final ServiceCategory category;
  final String en;
  final String ar;
  final int minutes;

  String label(bool arabic) => arabic ? ar : en;

  static const all = [
    ServiceTemplate(
      'bridal_makeup',
      ServiceCategory.makeup,
      'Bridal makeup',
      'ميكب عروسة',
      120,
    ),
    ServiceTemplate(
      'soiree_makeup',
      ServiceCategory.makeup,
      'Soirée makeup',
      'ميكب سواريه',
      60,
    ),
    ServiceTemplate(
      'soft_makeup',
      ServiceCategory.makeup,
      'Soft / natural makeup',
      'ميكب ناعم',
      45,
    ),
    ServiceTemplate('lashes', ServiceCategory.makeup, 'Lashes', 'رموش', 15),
    ServiceTemplate(
      'bridal_hair',
      ServiceCategory.hair,
      'Bridal hairstyle',
      'تسريحة عروسة',
      90,
    ),
    ServiceTemplate('updo', ServiceCategory.hair, 'Updo / bun', 'كعكة', 45),
    ServiceTemplate('waves', ServiceCategory.hair, 'Waves / curls', 'ويفي', 40),
    ServiceTemplate('blowout', ServiceCategory.hair, 'Blow-dry', 'سشوار', 30),
    ServiceTemplate(
      'hijab_styling',
      ServiceCategory.hair,
      'Hijab styling',
      'لفة طرحة',
      20,
    ),
  ];

  static ServiceTemplate? byId(String id) {
    for (final s in all) {
      if (s.id == id) return s;
    }
    return null;
  }
}

/// Who a person in a group booking is.
class PersonRole {
  const PersonRole(this.id, this.en, this.ar);
  final String id;
  final String en;
  final String ar;
  String label(bool arabic) => arabic ? ar : en;

  static const all = [
    PersonRole('bride', 'Bride', 'العروسة'),
    PersonRole('mother', 'Mother', 'الأم'),
    PersonRole('sister', 'Sister', 'الأخت'),
    PersonRole('bridesmaid', 'Bridesmaid', 'صاحبة العروسة'),
    PersonRole('guest', 'Guest', 'ضيفة'),
    PersonRole('me', 'Me', 'أنا'),
  ];

  static PersonRole byId(String? id) =>
      all.firstWhere((r) => r.id == id, orElse: () => all.last);
}

/// Closed vocabulary of style tags. The AI must answer with these tags only,
/// so client looks and artist portfolios can be compared (look matcher).
class StyleTags {
  static const makeup = [
    'soft glam',
    'full glam',
    'natural',
    'smokey eye',
    'cut crease',
    'winged liner',
    'graphic liner',
    'glitter',
    'bold lip',
    'nude lip',
    'red lip',
    'glowy skin',
    'matte skin',
    'bronzed',
    'pink tones',
    'arabic makeup',
    'korean makeup',
    'lashes heavy',
  ];
  static const hair = [
    'low bun',
    'high bun',
    'messy bun',
    'braided',
    'half up',
    'hollywood waves',
    'beach waves',
    'straight sleek',
    'curly',
    'veil styling',
    'hijab styling',
    'hair accessories',
  ];
  static const all = [...makeup, ...hair];

  /// Normalizes current and legacy tag spellings to the canonical vocabulary.
  ///
  /// The official app stores the human-readable, space-separated tags. The
  /// underscore form was used by the independent Part 3 prototype, so it is
  /// accepted on input to keep existing prototype data usable but is never
  /// returned or persisted as a canonical tag.
  static List<String> validateTags(List<String> tags) => tags
      .map((tag) => tag.trim().toLowerCase().replaceAll('_', ' '))
      .where((tag) => all.contains(tag))
      .toSet()
      .toList();

  static String get promptTags => all.join(', ');

  static String displayName(String tag) => tag
      .trim()
      .split(RegExp(r'[_\s]+'))
      .map(
        (part) => part.isEmpty
            ? part
            : '${part[0].toUpperCase()}${part.substring(1)}',
      )
      .join(' ');
}

/// Areas served (Cairo, Giza, Alexandria).
class Areas {
  static const all = [
    'Maadi',
    'Nasr City',
    'Heliopolis',
    'New Cairo',
    'Fifth Settlement',
    'Zamalek',
    'Downtown',
    'Mohandessin',
    'Dokki',
    'Sheikh Zayed',
    '6th of October',
    'Shorouk',
    'Rehab',
    'Madinaty',
    'Haram',
    'Alexandria',
    'North Coast',
  ];

  /// Rough centre of each area (lat, lng). Used to name the general area of
  /// an artist's studio without showing the exact pin before a booking.
  static const centers = <String, (double, double)>{
    'Maadi': (29.9602, 31.2569),
    'Nasr City': (30.0566, 31.3301),
    'Heliopolis': (30.0911, 31.3225),
    'New Cairo': (30.0300, 31.4700),
    'Fifth Settlement': (30.0084, 31.4285),
    'Zamalek': (30.0609, 31.2197),
    'Downtown': (30.0478, 31.2400),
    'Mohandessin': (30.0566, 31.2003),
    'Dokki': (30.0384, 31.2109),
    'Sheikh Zayed': (30.0444, 30.9800),
    '6th of October': (29.9381, 30.9138),
    'Shorouk': (30.1290, 31.6100),
    'Rehab': (30.0600, 31.4920),
    'Madinaty': (30.1070, 31.6380),
    'Haram': (29.9930, 31.1600),
    'Alexandria': (31.2001, 29.9187),
    'North Coast': (30.9500, 28.8000),
  };
}

class AppConst {
  /// Deposit share of the agreed price (simulated payment).
  static const depositRate = 0.20;

  /// Platform commission taken from the deposit (business model).
  static const commissionRate = 0.12;

  static const brand = Color(0xFFB5446E);
}
