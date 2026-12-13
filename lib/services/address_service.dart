// lib/services/address_service.dart
//
// REST API integration (requirement C): Nominatim, OpenStreetMap's free
// geocoder (no API key). The client taps "Use my current location" in the
// booking form; the phone's GPS position (geolocator, requirement G) is sent
// to Nominatim's /reverse endpoint, which returns the street address.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

class AddressService {
  AddressService._();

  static http.Client client = http.Client();

  static const _nominatim = 'https://nominatim.openstreetmap.org';
  // Nominatim asks apps to identify themselves; browsers send their own
  // User-Agent and don't allow setting it.
  static const _headers =
      kIsWeb ? <String, String>{} : {'User-Agent': 'Zaffa-student-app/1.0 (Flutter)'};

  /// GPS position, asking for permission if needed. Throws a readable
  /// [StateError] when location is off or refused.
  static Future<Position> currentPosition() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw StateError('Please turn on location services.');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
      throw StateError('Location permission is needed to fill the address.');
    }
    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 20),
      ),
    );
  }

  /// Short street address for a GPS point (GET /reverse), or null if
  /// Nominatim can't find one or is unreachable.
  static Future<String?> addressFor(double lat, double lng, {bool arabic = false}) async {
    try {
      final uri = Uri.parse('$_nominatim/reverse').replace(queryParameters: {
        'format': 'jsonv2',
        'lat': '$lat',
        'lon': '$lng',
        'zoom': '18',
        'accept-language': arabic ? 'ar' : 'en',
      });
      final res = await client.get(uri, headers: _headers).timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return null;
      return parseNominatim(res.body);
    } catch (e) {
      debugPrint('Nominatim failed: $e');
      return null;
    }
  }

  @visibleForTesting
  static String? parseNominatim(String body) {
    final json = jsonDecode(body) as Map<String, dynamic>;
    final a = (json['address'] as Map?)?.cast<String, dynamic>();
    if (a == null) return json['display_name'] as String?;
    final parts = <String>[
      for (final k in ['house_number', 'road', 'suburb', 'city_district', 'city', 'state'])
        if (a[k] is String && (a[k] as String).isNotEmpty) a[k] as String,
    ];
    // drop repeats such as "Cairo, Cairo"
    final seen = <String>{};
    final unique = [for (final p in parts) if (seen.add(p)) p];
    return unique.isEmpty ? json['display_name'] as String? : unique.join(', ');
  }
}
