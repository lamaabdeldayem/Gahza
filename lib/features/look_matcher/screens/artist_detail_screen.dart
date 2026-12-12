import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../core/constants.dart';
import '../../../core/widgets.dart';
import '../../../models/artist.dart';
import '../../../services/db.dart';

/// Public artist profile opened from Look Matcher results.
class ArtistDetailScreen extends StatelessWidget {
  const ArtistDetailScreen({super.key, required this.artistId});

  final String artistId;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Artist profile')),
    body: FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      future: Db.artists.doc(artistId).get(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SkeletonList();
        }
        if (snapshot.hasError || !snapshot.hasData || !snapshot.data!.exists) {
          return const Center(child: Text('Artist profile is unavailable.'));
        }

        final artist = ArtistProfile.fromDoc(snapshot.data!);
        return _ArtistProfileBody(artist: artist);
      },
    ),
  );
}

class _ArtistProfileBody extends StatelessWidget {
  const _ArtistProfileBody({required this.artist});

  final ArtistProfile artist;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Avatar(url: artist.photoUrl, name: artist.displayName, radius: 42),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  artist.displayName,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                if (artist.verified)
                  const Row(
                    children: [
                      Icon(Icons.verified, size: 18),
                      SizedBox(width: 4),
                      Text('Verified artist'),
                    ],
                  ),
                const SizedBox(height: 4),
                Text(
                  '${artist.rating.toStringAsFixed(1)} rating · ${artist.reviewCount} reviews',
                ),
              ],
            ),
          ),
        ],
      ),
      if (artist.bio.trim().isNotEmpty) ...[
        const SizedBox(height: 20),
        Text(artist.bio),
      ],
      if (artist.reviewSummary?.trim().isNotEmpty == true) ...[
        const SizedBox(height: 20),
        Text(
          'AI review summary',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 6),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(artist.reviewSummary!),
          ),
        ),
      ],
      if (artist.styleTags.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text('Styles', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          children: artist.styleTags
              .map((tag) => Chip(label: Text(StyleTags.displayName(tag))))
              .toList(),
        ),
      ],
      if (artist.services.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text('Services', style: Theme.of(context).textTheme.titleMedium),
        ...artist.services.map(
          (service) => ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(service.name),
            subtitle: Text('${service.minutes} minutes'),
            trailing: Text(
              '${service.priceMin.toStringAsFixed(0)}–${service.priceMax.toStringAsFixed(0)} EGP',
            ),
          ),
        ),
      ],
      const SizedBox(height: 12),
      Text('Portfolio', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: Db.artists
            .doc(artist.uid)
            .collection('portfolio')
            .orderBy('createdAt', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const SizedBox(
              height: 100,
              child: Center(child: CircularProgressIndicator()),
            );
          }
          final items =
              snapshot.data?.docs
                  .map(PortfolioItem.fromDoc)
                  .where((item) => item.url.isNotEmpty)
                  .toList() ??
              const <PortfolioItem>[];
          if (items.isEmpty) return const Text('No portfolio photos yet.');
          return GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: items.length,
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 220,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
            ),
            itemBuilder: (context, index) => ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.network(items[index].url, fit: BoxFit.cover),
            ),
          );
        },
      ),
    ],
  );
}
