// lib/services/local_store.dart
//
// Hive (requirement I): settings, booking drafts and cached favourite artists.
import 'package:hive_ce_flutter/hive_ce_flutter.dart';

class LocalStore {
  LocalStore._();

  static const _settings = 'settings';
  static const _drafts = 'drafts';
  static const _favorites = 'favorites';
  static const _cache = 'cache';

  static Future<void> init() async {
    await Hive.initFlutter();
    await Future.wait([
      Hive.openBox<dynamic>(_settings),
      Hive.openBox<dynamic>(_drafts),
      Hive.openBox<dynamic>(_favorites),
      Hive.openBox<dynamic>(_cache),
    ]);
  }

  /// Cached AI answers (review summaries), so they aren't paid for twice.
  static Box<dynamic> get cache => Hive.box<dynamic>(_cache);

  static Box<dynamic> get settings => Hive.box<dynamic>(_settings);
  static Box<dynamic> get drafts => Hive.box<dynamic>(_drafts);

  /// favourite artist uid -> small cached card {name, photoUrl, rating, priceFrom}
  static Box<dynamic> get favorites => Hive.box<dynamic>(_favorites);
}
