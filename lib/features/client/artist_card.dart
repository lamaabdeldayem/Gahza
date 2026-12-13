// lib/features/client/artist_card.dart
//
// Artist card used by Discover, the look matcher and Favorites.
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n.dart';
import '../../core/widgets.dart';
import '../../models/artist.dart';
import '../../providers/favorites_provider.dart';
import '../common/booking_widgets.dart';

class ArtistCard extends StatelessWidget {
  const ArtistCard({super.key, required this.artist, this.matchScore, this.matchedTags});
  final ArtistProfile artist;

  /// Set by the look matcher: 0–100 and the tags that matched.
  final int? matchScore;
  final List<String>? matchedTags;

  @override
  Widget build(BuildContext context) {
    final a = artist;
    final t = Theme.of(context);
    final fav = context.select<FavoritesProvider, bool>((f) => f.contains(a.uid));
    final tags = matchedTags ?? a.styleTags.take(3).toList();
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/artists/${a.uid}'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 150,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Hero(
                    tag: 'cover-${a.uid}',
                    child: a.coverUrl == null
                        ? Container(
                            color: t.colorScheme.primary.withValues(alpha: 0.08),
                            child: Icon(Icons.brush_outlined,
                                size: 48, color: t.colorScheme.primary.withValues(alpha: 0.4)),
                          )
                        : Image.network(
                            a.coverUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const ColoredBox(color: Colors.black12),
                            loadingBuilder: (_, child, p) =>
                                p == null ? child : const Skeleton(height: 150, radius: 0),
                          ),
                  ),
                  if (matchScore != null)
                    PositionedDirectional(
                      top: 10,
                      start: 10,
                      child: _Pill(
                        icon: Icons.auto_awesome,
                        text: '$matchScore% ${context.tr('match', 'تطابق')}',
                      ),
                    ),
                  PositionedDirectional(
                    top: 4,
                    end: 4,
                    child: IconButton.filledTonal(
                      tooltip: fav
                          ? context.tr('Remove from favorites', 'شيليها من المفضلة')
                          : context.tr('Add to favorites', 'ضيفيها للمفضلة'),
                      onPressed: () => context.read<FavoritesProvider>().toggle(a),
                      icon: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 250),
                        transitionBuilder: (c, anim) => ScaleTransition(scale: anim, child: c),
                        child: Icon(
                          fav ? Icons.favorite : Icons.favorite_border,
                          key: ValueKey(fav),
                          color: fav ? t.colorScheme.primary : null,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Avatar(url: a.photoUrl, name: a.displayName, radius: 18),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(a.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                      ),
                      if (a.verified) ...[const SizedBox(width: 4), const VerifiedBadge()],
                      const Spacer(),
                      RatingLabel(rating: a.rating, count: a.reviewCount),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(Icons.place_outlined, size: 16, color: t.hintColor),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          a.areas.isEmpty ? '—' : a.areas.take(3).join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: t.hintColor, fontSize: 13),
                        ),
                      ),
                      if (a.priceFrom > 0)
                        Text('${context.tr('from', 'من')} ${egp(a.priceFrom)}',
                            style: TextStyle(
                                fontWeight: FontWeight.w700, color: t.colorScheme.primary)),
                    ],
                  ),
                  if (tags.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [for (final tag in tags) TagPill(tag, highlight: matchedTags != null)],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class TagPill extends StatelessWidget {
  const TagPill(this.tag, {super.key, this.highlight = false});
  final String tag;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final p = Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: highlight ? p.withValues(alpha: 0.16) : p.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(tag,
          style: TextStyle(fontSize: 12, color: p, fontWeight: highlight ? FontWeight.w700 : null)),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: Colors.white),
            const SizedBox(width: 4),
            Text(text, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
          ],
        ),
      );
}

/// Responsive list: one column on phones, a grid on tablets.
class ResponsiveCards extends StatelessWidget {
  const ResponsiveCards({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.header,
    this.padding = const EdgeInsets.fromLTRB(16, 8, 16, 24),
  });
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final Widget? header;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final cols = (c.maxWidth / 420).floor().clamp(1, 3);
      return CustomScrollView(
        slivers: [
          if (header != null) SliverToBoxAdapter(child: header),
          SliverPadding(
            padding: padding,
            sliver: cols == 1
                ? SliverList.separated(
                    itemCount: itemCount,
                    itemBuilder: itemBuilder,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                  )
                : SliverGrid.builder(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: cols,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      mainAxisExtent: 290,
                    ),
                    itemCount: itemCount,
                    itemBuilder: itemBuilder,
                  ),
          ),
        ],
      );
    });
  }
}
