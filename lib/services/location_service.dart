// lib/services/location_service.dart
//
// The client's live location, used on the device only (sorting artists by
// distance and the "near you" map). It is never written to Firestore.
// Artists don't use this for their profile: they pin a fixed studio/visit
// spot on a map instead (see studio_location_picker.dart).

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../core/constants.dart';
import '../models/artist.dart';

class LocationService {
  LocationService._();

  /// Last known position of this device, or null if unknown/denied.
  static final ValueNotifier<Position?> current = ValueNotifier(null);

  static Future<Position?>? _pending;

  /// True if the user already allowed location (doesn't prompt).
  static Future<bool> isAllowed() async {
    final p = await Geolocator.checkPermission();
    return p == LocationPermission.whileInUse || p == LocationPermission.always;
  }

  /// Fetches the position if location is already allowed. Never shows the
  /// system dialog: that only happens from the permissions screen or a
  /// button the user taps.
  static Future<Position?> refresh() {
    return _pending ??= _fetch().whenComplete(() => _pending = null);
  }

  static Future<Position?> _fetch() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return current.value;
      if (!await isAllowed()) return current.value;

      // Not supported in browsers (it throws), so web goes straight to a
      // fresh fix instead of giving up here.
      if (!kIsWeb) {
        final last = await Geolocator.getLastKnownPosition(forceAndroidLocationManager: true);
        if (last != null && current.value == null) current.value = last;
      }

      final fresh = await Geolocator.getCurrentPosition(
        locationSettings: defaultTargetPlatform == TargetPlatform.android
            // Android's own provider: no Google "Location Accuracy" pop-up.
            ? AndroidSettings(
                accuracy: LocationAccuracy.medium,
                forceLocationManager: true,
                timeLimit: const Duration(seconds: 15),
              )
            : const LocationSettings(
                accuracy: LocationAccuracy.medium,
                timeLimit: Duration(seconds: 15),
              ),
      );
      current.value = fresh;
      return fresh;
    } catch (e) {
      debugPrint('Location unavailable: $e');
      return current.value;
    }
  }

  /// Asks for permission (system dialog), then fetches. Returns null if denied.
  static Future<Position?> requestAndRefresh() async {
    LocationPermission p;
    try {
      p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
    } catch (e) {
      // Browsers without the Permissions API: just ask for the position.
      if (!kIsWeb) rethrow;
      return refresh();
    }
    if (p != LocationPermission.whileInUse && p != LocationPermission.always) {
      return null;
    }
    return refresh();
  }

  /// Straight-line distance from this device to the artist's studio, in km.
  static double? distanceKm(ArtistProfile artist, [Position? from]) {
    final here = from ?? current.value;
    if (here == null || artist.lat == null || artist.lng == null) return null;
    return Geolocator.distanceBetween(here.latitude, here.longitude, artist.lat!, artist.lng!) / 1000;
  }

  /// The named area closest to a point (e.g. "Nasr City"), or null when
  /// nothing is within [maxKm]. Shows where a studio roughly is without
  /// revealing the exact pin.
  static String? nearestArea(double lat, double lng, {double maxKm = 25}) {
    String? best;
    var bestKm = maxKm;
    for (final e in Areas.centers.entries) {
      final km = Geolocator.distanceBetween(lat, lng, e.value.$1, e.value.$2) / 1000;
      if (km < bestKm) {
        bestKm = km;
        best = e.key;
      }
    }
    return best;
  }

  /// "800 m" / "3.2 km" / "24 km".
  static String formatKm(double km) {
    if (km < 1) return '${(km * 1000).round()} m';
    if (km < 10) return '${km.toStringAsFixed(1)} km';
    return '${km.round()} km';
  }
}
