// lib/features/artist/studio_location_picker.dart
//
// Full-screen map where an artist pins the place clients can visit (studio,
// salon...). The pin stays in the centre; the artist moves the map under it.
// This is a fixed spot, not the artist's live location.

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../core/layout.dart';
import '../../core/gahza_ui.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../services/location_service.dart';

/// Downtown Cairo, used when there's no saved pin and no device location.
const kCairo = LatLng(30.0444, 31.2357);

class StudioLocationPicker extends StatefulWidget {
  const StudioLocationPicker({super.key, this.initial});

  final LatLng? initial;

  /// Opens the picker; returns the chosen point, or null if cancelled.
  static Future<LatLng?> open(BuildContext context, {LatLng? initial}) {
    return Navigator.of(context).push<LatLng>(
      MaterialPageRoute(builder: (_) => StudioLocationPicker(initial: initial)),
    );
  }

  @override
  State<StudioLocationPicker> createState() => _StudioLocationPickerState();
}

class _StudioLocationPickerState extends State<StudioLocationPicker> {
  GoogleMapController? _map;
  late LatLng _center = widget.initial ?? kCairo;
  bool _locating = false;

  @override
  void initState() {
    super.initState();
    // No saved pin yet: start near the artist if location is already allowed.
    if (widget.initial == null) _goToMe(ask: false);
  }

  Future<void> _goToMe({bool ask = true}) async {
    setState(() => _locating = true);
    Position? pos;
    try {
      pos = await (ask ? LocationService.requestAndRefresh() : LocationService.refresh())
          .timeout(const Duration(seconds: 20), onTimeout: () => null);
    } catch (e) {
      debugPrint('Locating failed: $e');
    }
    if (!mounted) return;
    setState(() => _locating = false);
    if (pos == null) {
      if (ask) {
        showSnack(
          context,
          context.trRead('Allow location to jump to where you are, or move the map yourself.',
              'اسمحي بالموقع عشان نروح لمكانك، أو حركي الخريطة بنفسك.'),
          error: true,
        );
      }
      return;
    }
    final here = LatLng(pos.latitude, pos.longitude);
    // A map that failed to load (e.g. a refused web key) never finishes
    // animating, so don't wait on it forever.
    await _map
        ?.animateCamera(CameraUpdate.newLatLngZoom(here, 16))
        .timeout(const Duration(seconds: 3), onTimeout: () {});
  }

  @override
  Widget build(BuildContext context) {
    final header = GahzaHeader(
      title: context.isAr ? const ['فين ', 'الاستوديو', '؟'] : const ['Where can clients ', 'visit', ' you?'],
      subtitle: context.tr(
        'Move the map so the pin sits on your studio or salon. Clients see this spot, not your live location.',
        'حركي الخريطة لحد ما الدبوس ييجي على الاستوديو. العملاء بيشوفوا المكان ده، مش مكانك اللحظي.',
      ),
      onBack: () => Navigator.pop(context),
    );
    final map = Stack(
      alignment: Alignment.center,
      children: [
        GoogleMap(
          initialCameraPosition: CameraPosition(target: _center, zoom: widget.initial == null ? 12 : 16),
          onMapCreated: (c) => _map = c,
          onCameraMove: (p) => _center = p.target,
          myLocationEnabled: false,
          myLocationButtonEnabled: false,
          zoomControlsEnabled: false,
          mapToolbarEnabled: false,
        ),
        // Fixed centre pin; its tip marks the spot.
        const IgnorePointer(
          child: Padding(
            padding: EdgeInsets.only(bottom: 44),
            child: Icon(Icons.location_on_rounded, size: 48, color: ZColors.rosewood),
          ),
        ),
        PositionedDirectional(
          end: 16,
          bottom: 16,
          child: SafeArea(
            top: false,
            child: FloatingActionButton.small(
              heroTag: 'studio-me',
              tooltip: context.tr('Go to my location', 'روحي لمكاني'),
              onPressed: _locating ? null : _goToMe,
              backgroundColor: ZColors.surface,
              foregroundColor: ZColors.rosewood,
              child: _locating
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.my_location_rounded),
            ),
          ),
        ),
      ],
    );
    final button = GahzaBottomBar(
      child: GahzaPrimaryButton(
        label: context.tr('Use this spot', 'استخدمي المكان ده'),
        onPressed: () => Navigator.pop(context, _center),
      ),
    );

    // Landscape / web: explanation and button on the side, map beside them.
    if (Layout.isWide(context)) {
      return Scaffold(
        body: Row(
          children: [
            SizedBox(
              width: 360,
              child: MediaQuery.removePadding(
                context: context,
                removeRight: true,
                child: Column(
                  children: [
                    Expanded(child: SingleChildScrollView(child: header)),
                    button,
                  ],
                ),
              ),
            ),
            Expanded(child: MediaQuery.removePadding(context: context, removeLeft: true, child: map)),
          ],
        ),
      );
    }
    return Scaffold(
      body: Column(
        children: [header, Expanded(child: map), button],
      ),
    );
  }
}

/// Small non-interactive map showing one pin (profile previews).
class PinPreviewMap extends StatelessWidget {
  const PinPreviewMap({super.key, required this.point, this.height = 150, this.onTap, this.directions = false});

  final LatLng point;
  final double height;
  final VoidCallback? onTap;

  /// Shows Google's "open in Maps / directions" buttons (Android).
  final bool directions;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: height,
        child: Stack(
          children: [
            GoogleMap(
              initialCameraPosition: CameraPosition(target: point, zoom: 15),
              liteModeEnabled: true,
              zoomControlsEnabled: false,
              mapToolbarEnabled: directions,
              myLocationButtonEnabled: false,
              scrollGesturesEnabled: false,
              zoomGesturesEnabled: false,
              rotateGesturesEnabled: false,
              tiltGesturesEnabled: false,
              markers: {Marker(markerId: const MarkerId('pin'), position: point)},
            ),
            if (onTap != null)
              Positioned.fill(child: Material(color: Colors.transparent, child: InkWell(onTap: onTap))),
          ],
        ),
      ),
    );
  }
}
