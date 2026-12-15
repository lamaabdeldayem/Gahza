// lib/features/client/favorites_screen.dart
//
// Saved artists, read straight from Hive (requirement I): opens instantly and
// still shows the list with no internet.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';

import '../../core/layout.dart';
import '../../core/format.dart';
import '../../core/l10n.dart';
import '../../core/widgets.dart';
import '../../services/local_store.dart';
import 'artist_widgets.dart';

class FavoritesScreen extends StatelessWidget {
  const FavoritesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Favourites', 'المفضلة'))),
      body: ContentWidth(child: ValueListenableBuilder<Box<dynamic>>(
        valueListenable: LocalStore.favorites.listenable(),
        builder: (context, box, _) {
          if (box.isEmpty) {
            return EmptyState(
              icon: Icons.favorite_border,
              title: context.tr('No favourites yet', 'لسه مفيش مفضلة'),
              message: context.tr('Tap ♥ on an artist to save her here.',
                  'دوسي ♥ على أي أرتست عشان تتحفظ هنا.'),
              action: FilledButton(
                onPressed: () => context.go('/client/discover'),
                child: Text(context.tr('Discover artists', 'اكتشفي الأرتستات')),
              ),
            );
          }
          final ids = box.keys.cast<String>().toList();
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: ids.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final id = ids[i];
              final card = Map<String, dynamic>.from(box.get(id) as Map);
              final name = (card['name'] ?? '') as String;
              final rating = (card['rating'] as num? ?? 0).toDouble();
              final count = (card['reviewCount'] as num? ?? 0).toInt();
              final priceFrom = (card['priceFrom'] as num? ?? 0);
              return Card(
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  contentPadding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                  leading: ArtistPhoto(url: card['photoUrl'] as String?, name: name, size: 52),
                  title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(
                    '${count == 0 ? context.tr('New', 'جديدة') : '★ ${localDigits(rating.toStringAsFixed(1))}'}'
                    ' · ${context.tr('from ${egp(priceFrom)}', 'من ${egp(priceFrom)}')}',
                  ),
                  trailing: IconButton(
                    tooltip: context.tr('Remove', 'شيلي'),
                    icon: const Icon(Icons.favorite),
                    color: Theme.of(context).colorScheme.primary,
                    onPressed: () => box.delete(id),
                  ),
                  onTap: () => context.push('/artist/$id'),
                ),
              );
            },
          );
        },
      )),
    );
  }
}
