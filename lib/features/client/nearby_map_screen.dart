// lib/features/client/nearby_map_screen.dart
//
// Map of artists' studio pins around the client. Pins are rounded to about
// 1 km so the exact studio is only shown on a confirmed booking. The client's
// own position (blue dot) comes from the device and is never saved anywhere.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../models/artist.dart';
import '../../repositories/artist_repository.dart';
import '../../services/location_service.dart';
import '../artist/studio_location_picker.dart' show kCairo;
import 'artist_widgets.dart';

class NearbyMapScreen extends StatefulWidget {
  const NearbyMapScreen({super.key});

  @override
  State<NearbyMapScreen> createState() => _NearbyMapScreenState();
}

class _NearbyMapScreenState extends State<NearbyMapScreen> {
  final _artists = ArtistRepository.watchArtists();
  GoogleMapController? _map;
  ArtistProfile? _selected;
  bool _hasLocation = false;
  bool _fitted = false;
  List<ArtistProfile> _pinned = const [];

  @override
  void initState() {
    super.initState();
    _hasLocation = LocationService.current.value != null;
    LocationService.refresh().then((p) {
      if (!mounted || p == null) return;
      setState(() => _hasLocation = true);
      _fitted = false;
      _maybeFit();
    });
  }

  /// First view: the client plus their nearest few studios, so pins are
  /// visible even when the closest artist is a long drive away. Without a
  /// location, frame every pinned studio instead.
  Future<void> _maybeFit() async {
    final map = _map;
    if (_fitted || map == null || _pinned.isEmpty) return;
    _fitted = true;
    final me = LocationService.current.value;
    final points = <LatLng>[];
    if (me != null) {
      points.add(LatLng(me.latitude, me.longitude));
      final near = [..._pinned]
        ..sort((a, b) => (LocationService.distanceKm(a) ?? double.infinity)
            .compareTo(LocationService.distanceKm(b) ?? double.infinity));
      points.addAll(near
          .where((a) => (LocationService.distanceKm(a) ?? double.infinity) < 60)
          .take(3)
          .map(approxStudio));
    } else {
      points.addAll(_pinned.map(approxStudio));
    }
    if (points.length == 1) {
      await map.animateCamera(CameraUpdate.newLatLngZoom(points.first, 12.5));
      return;
    }
    double s = 90, w = 180, n = -90, e = -180;
    for (final p in points) {
      if (p.latitude < s) s = p.latitude;
      if (p.latitude > n) n = p.latitude;
      if (p.longitude < w) w = p.longitude;
      if (p.longitude > e) e = p.longitude;
    }
    await map.animateCamera(CameraUpdate.newLatLngBounds(
      LatLngBounds(southwest: LatLng(s, w), northeast: LatLng(n, e)),
      72,
    ));
  }

  Future<void> _centerOnMe({bool ask = false}) async {
    final p = ask ? await LocationService.requestAndRefresh() : LocationService.current.value;
    if (!mounted) return;
    if (p == null) {
      if (ask) {
        showSnack(
          context,
          context.trRead('Allow location to see artists around you.', 'اسمحي بالموقع عشان تشوفي الأرتستات اللي حواليكي.'),
          error: true,
        );
      }
      return;
    }
    setState(() => _hasLocation = true);
    _fitted = true;
    await _map?.animateCamera(CameraUpdate.newLatLngZoom(LatLng(p.latitude, p.longitude), 12.5));
  }

  @override
  Widget build(BuildContext context) {
    final me = LocationService.current.value;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Artists near you', 'أرتستات قريبة منك'))),
      body: StreamBuilder<List<ArtistProfile>>(
        stream: _artists,
        builder: (context, snap) {
          final pinned = (snap.data ?? const <ArtistProfile>[])
              .where((a) => a.lat != null && a.lng != null)
              .toList();
          if (pinned.isNotEmpty && !_fitted) {
            _pinned = pinned;
            WidgetsBinding.instance.addPostFrameCallback((_) => _maybeFit());
          }

          final markers = {
            for (final a in pinned)
              Marker(
                markerId: MarkerId(a.uid),
                position: approxStudio(a),
                icon: BitmapDescriptor.defaultMarkerWithHue(
                  _selected?.uid == a.uid ? BitmapDescriptor.hueViolet : BitmapDescriptor.hueRose,
                ),
                onTap: () => setState(() => _selected = a),
              ),
          };

          final side = MediaQuery.paddingOf(context);
          return Stack(
            children: [
              GoogleMap(
                initialCameraPosition: CameraPosition(
                  target: me == null ? kCairo : LatLng(me.latitude, me.longitude),
                  zoom: me == null ? 10.5 : 12.5,
                ),
                onMapCreated: (c) {
                  _map = c;
                  _maybeFit();
                },
                markers: markers,
                myLocationEnabled: _hasLocation,
                myLocationButtonEnabled: false,
                zoomControlsEnabled: false,
                mapToolbarEnabled: false,
                onTap: (_) => setState(() => _selected = null),
              ),
              if (snap.hasData && pinned.isEmpty)
                Positioned(
                  top: 12,
                  left: 16 + side.left,
                  right: 16 + side.right,
                  child: _Note(context.tr('No artists have pinned their studio yet.',
                      'لسه مفيش أرتستات حددوا مكان الاستوديو.')),
                ),
              PositionedDirectional(
                end: 16 + (Directionality.of(context) == TextDirection.ltr ? side.right : side.left),
                bottom: _selected == null ? 24 : 150,
                child: FloatingActionButton.small(
                  heroTag: 'nearby-me',
                  tooltip: context.tr('My location', 'مكاني'),
                  backgroundColor: ZColors.surface,
                  foregroundColor: ZColors.rosewood,
                  onPressed: () => _centerOnMe(ask: true),
                  child: const Icon(Icons.my_location_rounded),
                ),
              ),
              // Kept clear of the notch / Dynamic Island in landscape and
              // card-sized (not stretched) on wide screens.
              if (_selected != null)
                Positioned(
                  left: 16 + side.left,
                  right: 16 + side.right,
                  bottom: 20,
                  child: Center(
                    child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Material(
                    color: Colors.transparent,
                    elevation: 6,
                    shadowColor: Colors.black26,
                    borderRadius: BorderRadius.circular(18),
                    child: ArtistCard(artist: _selected!),
                  ),
                  ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: ZColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: ZColors.line),
        ),
        child: Text(text, style: ZType.ui(size: 13, color: ZColors.muted)),
      );
}

/// The studio pin rounded to 2 decimals (about 1 km): enough to see who is
/// close, not enough to find the door.
LatLng approxStudio(ArtistProfile a) =>
    LatLng((a.lat! * 100).roundToDouble() / 100, (a.lng! * 100).roundToDouble() / 100);

/// Opens the map (client-only route).
void openNearbyMap(BuildContext context) => context.push('/client/nearby');
