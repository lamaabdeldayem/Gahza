// lib/services/local_store.dart
//
// Hive (requirement I): settings, booking drafts and cached favourite artists.
import 'package:hive_ce_flutter/hive_ce_flutter.dart';

class LocalStore {
  LocalStore._();

  static const _settings = 'settings';
  static const _drafts = 'drafts';
  static const _favorites = 'favorites';

  static Future<void> init() async {
    await Hive.initFlutter();
    await Future.wait([
      Hive.openBox<dynamic>(_settings),
      Hive.openBox<dynamic>(_drafts),
      Hive.openBox<dynamic>(_favorites),
    ]);
  }

  static Box<dynamic> get settings => Hive.box<dynamic>(_settings);
  static Box<dynamic> get drafts => Hive.box<dynamic>(_drafts);

  /// favourite artist uid -> small cached card {name, photoUrl, rating, priceFrom}
  static Box<dynamic> get favorites => Hive.box<dynamic>(_favorites);
}
