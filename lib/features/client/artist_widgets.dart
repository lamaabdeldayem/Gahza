// lib/features/client/artist_widgets.dart
//
// Pieces shared by Home, the artist profile and Favourites, styled like the
// "Gahza – App Design" canvas.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';

import '../../services/location_service.dart';
import '../../core/format.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../models/artist.dart';
import '../../services/local_store.dart';

/// Network photo that also works on web when the server blocks canvas
/// access (falls back to a plain <img> element).
Widget netImage(
  String url, {
  BoxFit fit = BoxFit.cover,
  Alignment alignment = const Alignment(0, -0.4),
  Widget? fallback,
}) {
  return Image.network(
    url,
    fit: fit,
    alignment: alignment,
    webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
    errorBuilder: (_, _, _) =>
        fallback ?? ColoredBox(color: ZColors.blush, child: Icon(Icons.broken_image_outlined)),
  );
}

String initialsOf(String name) {
  final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
  if (words.isEmpty) return '?';
  return words.take(2).map((w) => w[0].toUpperCase()).join();
}

/// Rounded photo with an initials fallback (never a fake image).
class ArtistPhoto extends StatelessWidget {
  const ArtistPhoto({
    super.key,
    required this.url,
    required this.name,
    this.size = 88,
    this.height,
    this.radius,
  });

  final String? url;
  final String name;
  final double size;
  final double? height;
  final double? radius;

  @override
  Widget build(BuildContext context) {
    final fallback = ColoredBox(
      color: ZColors.blush,
      child: Center(
        child: Text(initialsOf(name), style: ZType.display(size: size * 0.36, color: ZColors.rosewoodDark)),
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius ?? size * 0.2),
      child: SizedBox(
        width: size,
        height: height ?? size,
        child: url == null || url!.isEmpty ? fallback : netImage(url!, fallback: fallback),
      ),
    );
  }
}

/// Round initial in aubergine, as in the design ("N"); shows the photo if any.
class ArtistAvatar extends StatelessWidget {
  const ArtistAvatar({super.key, required this.url, required this.name, this.size = 52});
  final String? url;
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final letter = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: const BoxDecoration(color: ZColors.aubergine, shape: BoxShape.circle),
      child: Text(initialsOf(name).substring(0, 1),
          style: ZType.display(size: size * 0.46, color: ZColors.blushOnDark)),
    );
    if (url == null || url!.isEmpty) return letter;
    return ClipOval(child: SizedBox(width: size, height: size, child: netImage(url!, fallback: letter)));
  }
}

/// "★ 4.8 (23)" or "New" when there are no reviews yet.
class RatingLabel extends StatelessWidget {
  const RatingLabel({super.key, required this.rating, required this.count});
  final double rating;
  final int count;

  @override
  Widget build(BuildContext context) {
    final hint = Theme.of(context).hintColor;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.star_rounded, size: 17, color: ZColors.rosewood),
        const SizedBox(width: 2),
        Text(
          count == 0 ? context.tr('New', 'جديدة') : localDigits('${rating.toStringAsFixed(1)} ($count)'),
          style: ZType.ui(size: 13, weight: FontWeight.w700, color: count == 0 ? hint : null),
        ),
      ],
    );
  }
}

/// Short specialty line, e.g. "Bridal makeup · soft glam".
String specialtyOf(ArtistProfile a) {
  final parts = <String>[
    if (a.services.isNotEmpty) a.services.first.name,
    if (a.styleTags.isNotEmpty) a.styleTags.first,
  ];
  return parts.join(' · ');
}

/// Home "Top artists" card: 158 px photo with a rating pill (design 02 · Home).
class TopArtistCard extends StatelessWidget {
  const TopArtistCard({super.key, required this.artist});
  final ArtistProfile artist;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 158,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => context.push('/artist/${artist.uid}'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                ArtistPhoto(
                  url: artist.coverUrl ?? artist.photoUrl,
                  name: artist.displayName,
                  size: 158,
                  height: 148,
                  radius: 18,
                ),
                if (artist.reviewCount > 0)
                  PositionedDirectional(
                    top: 8,
                    start: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.star_rounded, size: 13, color: ZColors.rosewood),
                          const SizedBox(width: 3),
                          Text(localDigits(artist.rating.toStringAsFixed(1)),
                              style: ZType.ui(size: 11, weight: FontWeight.w700, color: ZColors.inkOnLight)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(artist.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ZType.ui(size: 14, weight: FontWeight.w700)),
            Text(specialtyOf(artist),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ZType.ui(size: 12, color: Theme.of(context).hintColor)),
            Text(context.tr('From ${egp(artist.priceFrom)}', 'من ${egp(artist.priceFrom)}'),
                style: ZType.ui(size: 12, weight: FontWeight.w600, color: ZColors.rosewoodDark)),
            DistanceLabel(artist: artist),
          ],
        ),
      ),
    );
  }
}

/// "📍 2.3 km away" from this device to the artist's studio pin. Hidden when
/// either location is unknown. Rebuilds when the device location updates.
class DistanceLabel extends StatelessWidget {
  const DistanceLabel({super.key, required this.artist, this.size = 12});
  final ArtistProfile artist;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: LocationService.current,
      builder: (context, _, _) {
        final km = LocationService.distanceKm(artist);
        if (km == null) return const SizedBox.shrink();
        final d = LocationService.formatKm(km);
        return Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.near_me_rounded, size: size + 1, color: Theme.of(context).hintColor),
              const SizedBox(width: 3),
              Flexible(
                child: Text(context.tr('$d away', 'على بعد $d'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ZType.ui(size: size, color: Theme.of(context).hintColor)),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// One artist in a vertical list (search results, "All artists").
class ArtistCard extends StatelessWidget {
  const ArtistCard({super.key, required this.artist});
  final ArtistProfile artist;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: t.colorScheme.outlineVariant),
      ),
      child: InkWell(
        onTap: () => context.push('/artist/${artist.uid}'),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              ArtistPhoto(
                url: artist.coverUrl ?? artist.photoUrl,
                name: artist.displayName,
                size: 84,
                radius: 14,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(artist.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: ZType.ui(size: 15, weight: FontWeight.w700)),
                        ),
                        if (artist.verified) ...[
                          const SizedBox(width: 4),
                          const Icon(Icons.verified, size: 16, color: ZColors.rosewood),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    RatingLabel(rating: artist.rating, count: artist.reviewCount),
                    const SizedBox(height: 3),
                    Text(
                      artist.areas.isEmpty
                          ? context.tr('Area not set', 'المنطقة مش محددة')
                          : artist.areas.take(2).join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ZType.ui(size: 12, color: t.hintColor),
                    ),
                    const SizedBox(height: 3),
                    Text(context.tr('From ${egp(artist.priceFrom)}', 'من ${egp(artist.priceFrom)}'),
                        style: ZType.ui(size: 12.5, weight: FontWeight.w700, color: ZColors.rosewoodDark)),
                    DistanceLabel(artist: artist),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: t.hintColor),
            ],
          ),
        ),
      ),
    );
  }
}

/// White 44 px circle button used on top of photos (design: back, save).
class PhotoCircleButton extends StatelessWidget {
  const PhotoCircleButton({super.key, required this.icon, required this.tooltip, this.onPressed, this.color});
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        backgroundColor: Colors.white.withValues(alpha: 0.92),
        fixedSize: const Size(44, 44),
      ),
      icon: Icon(icon, size: 20, color: color ?? ZColors.ink),
    );
  }
}

/// Heart that saves a small card of the artist in Hive
/// (requirement I: cached data that works offline).
class FavoriteButton extends StatelessWidget {
  const FavoriteButton({super.key, required this.artist, this.onPhoto = false});
  final ArtistProfile artist;

  /// White circle style for use on top of the header photo.
  final bool onPhoto;

  @override
  Widget build(BuildContext context) {
    final box = LocalStore.favorites;
    return ValueListenableBuilder<Box<dynamic>>(
      valueListenable: box.listenable(keys: [artist.uid]),
      builder: (context, box, _) {
        final saved = box.containsKey(artist.uid);
        final tooltip = saved
            ? context.tr('Remove from favourites', 'شيليها من المفضلة')
            : context.tr('Save to favourites', 'ضيفيها للمفضلة');
        void toggle() {
          if (saved) {
            box.delete(artist.uid);
          } else {
            box.put(artist.uid, <String, dynamic>{
              'name': artist.displayName,
              'photoUrl': artist.coverUrl ?? artist.photoUrl,
              'rating': artist.rating,
              'reviewCount': artist.reviewCount,
              'priceFrom': artist.priceFrom,
              'areas': artist.areas.take(3).toList(),
            });
          }
        }

        final icon = saved ? Icons.favorite : Icons.favorite_border;
        if (onPhoto) {
          return PhotoCircleButton(icon: icon, tooltip: tooltip, onPressed: toggle, color: ZColors.rosewood);
        }
        return IconButton(
          tooltip: tooltip,
          icon: Icon(icon, color: saved ? ZColors.rosewood : null),
          onPressed: toggle,
        );
      },
    );
  }
}

/// Pill-shaped choice used for occasions and areas (design chips: 40 px,
/// rosewood when selected, white with a border otherwise).
class PillChoice extends StatelessWidget {
  const PillChoice({super.key, required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? ZColors.rosewood : t.colorScheme.surface,
        shape: StadiumBorder(
          side: selected ? BorderSide.none : BorderSide(color: t.colorScheme.outlineVariant),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.center,
            child: Text(label,
                style: ZType.ui(
                  size: 13,
                  weight: FontWeight.w600,
                  color: selected ? Colors.white : t.colorScheme.onSurface,
                )),
          ),
        ),
      ),
    );
  }
}
