// lib/services/route_service.dart
//
// REST API integration (requirement C), using two free OpenStreetMap
// services that need no API key:
//  * OSRM  – driving distance and time from the artist to the venue
//            (travel fee estimate, "arriving in ~25 min")
//  * Nominatim – turns the client's GPS position into a street address
// Both fail soft: callers fall back to straight-line distance or let the
// user type the address.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'location_service.dart';

class RouteInfo {
  const RouteInfo({required this.km, required this.minutes, this.estimated = false});
  final double km;
  final int minutes;

  /// True when OSRM was unreachable and this is a straight-line guess.
  final bool estimated;

  Map<String, dynamic> toMap() => {'km': km, 'minutes': minutes, 'estimated': estimated};
}

class RouteService {
  RouteService._();

  static http.Client client = http.Client();

  static const _osrm = 'https://router.project-osrm.org';
  static const _nominatim = 'https://nominatim.openstreetmap.org';
  // Browsers don't allow setting User-Agent; they send their own.
  static const _headers = kIsWeb
      ? <String, String>{}
      : {'User-Agent': 'Zaffa-student-app/1.0 (Flutter)'};
  static const _timeout = Duration(seconds: 8);

  /// Driving route between two points. Never throws: on any failure it
  /// returns a straight-line estimate (×1.3 for roads, 30 km/h in Cairo).
  static Future<RouteInfo> drive(double fromLat, double fromLng, double toLat, double toLng) async {
    try {
      final uri = Uri.parse(
          '$_osrm/route/v1/driving/$fromLng,$fromLat;$toLng,$toLat?overview=false');
      final res = await client.get(uri, headers: _headers).timeout(_timeout);
      if (res.statusCode != 200) throw http.ClientException('OSRM ${res.statusCode}');
      return parseOsrm(res.body);
    } catch (e) {
      debugPrint('OSRM failed, using straight line: $e');
      return straightLine(fromLat, fromLng, toLat, toLng);
    }
  }

  static RouteInfo straightLine(double fromLat, double fromLng, double toLat, double toLng) {
    final km = LocationService.distanceKm(fromLat, fromLng, toLat, toLng) * 1.3;
    return RouteInfo(
      km: double.parse(km.toStringAsFixed(1)),
      minutes: (km / 30 * 60).round().clamp(5, 600),
      estimated: true,
    );
  }

  @visibleForTesting
  static RouteInfo parseOsrm(String body) {
    final json = jsonDecode(body) as Map<String, dynamic>;
    if (json['code'] != 'Ok') throw FormatException('OSRM: ${json['code']}');
    final route = (json['routes'] as List).first as Map<String, dynamic>;
    final meters = (route['distance'] as num).toDouble();
    final seconds = (route['duration'] as num).toDouble();
    return RouteInfo(
      km: double.parse((meters / 1000).toStringAsFixed(1)),
      // OSRM assumes empty roads; Cairo traffic is closer to 1.5×.
      minutes: (seconds / 60 * 1.5).round(),
    );
  }

  /// Short street address for a GPS point, or null if it can't be found.
  static Future<String?> addressFor(double lat, double lng) async {
    try {
      final uri = Uri.parse(
          '$_nominatim/reverse?format=jsonv2&lat=$lat&lon=$lng&zoom=17&accept-language=en');
      final res = await client.get(uri, headers: _headers).timeout(_timeout);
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
