// lib/features/client/favorites_screen.dart
//
// Favourite artists from the Hive cache (requirement I): opens instantly,
// even offline.
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n.dart';
import '../../core/widgets.dart';
import '../../providers/favorites_provider.dart';
import '../common/booking_widgets.dart';

class FavoritesScreen extends StatelessWidget {
  const FavoritesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final favs = context.watch<FavoritesProvider>().all;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Favorites', 'المفضلة'))),
      body: favs.isEmpty
          ? EmptyState(
              icon: Icons.favorite_border,
              title: context.tr('No favorites yet', 'مفيش مفضلة لسه'),
              message: context.tr('Tap ♡ on an artist to keep her here.', 'دوسي ♡ على أي أرتست عشان تحفظيها هنا.'),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: favs.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final f = favs[i];
                return Dismissible(
                  key: ValueKey(f.uid),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    alignment: AlignmentDirectional.centerEnd,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.error,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Icon(Icons.delete_outline, color: Colors.white),
                  ),
                  onDismissed: (_) => context.read<FavoritesProvider>().remove(f.uid),
                  child: Card(
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      onTap: () => context.push('/artists/${f.uid}'),
                      leading: Avatar(url: f.photoUrl, name: f.name, radius: 26),
                      title: Row(children: [
                        Flexible(
                          child: Text(f.name,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w800)),
                        ),
                        if (f.verified) ...[const SizedBox(width: 4), const VerifiedBadge(size: 16)],
                      ]),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Row(children: [
                          RatingLabel(rating: f.rating, count: f.reviewCount),
                          const Spacer(),
                          if (f.priceFrom > 0) Text('${context.tr('from', 'من')} ${egp(f.priceFrom)}'),
                        ]),
                      ),
                      trailing: const Icon(Icons.chevron_right),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
