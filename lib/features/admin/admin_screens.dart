// lib/features/admin/admin_screens.dart
//
// Admin role: verify artists (the ✓ badge clients filter on) and moderate
// reported reviews. Admin accounts are made in the Firebase console (set
// users/{uid}.role = "admin"); the rules let only admins change
// `verified` and hide reviews. Each screen reads a StreamProvider<LiveData>.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/layout.dart';
import '../../core/l10n.dart';
import '../../core/live_data.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../models/artist.dart';
import '../../models/review.dart';
import '../../repositories/artist_repository.dart';
import '../../repositories/review_repository.dart';

/// Wraps the builder in a `StreamProvider<LiveData<T>>` and switches on its status.
class _Live<T> extends StatefulWidget {
  const _Live({required this.stream, required this.builder});
  final Stream<T> Function() stream;
  final Widget Function(BuildContext context, T data) builder;

  @override
  State<_Live<T>> createState() => _LiveState<T>();
}

class _LiveState<T> extends State<_Live<T>> {
  int _attempt = 0;

  @override
  Widget build(BuildContext context) {
    return StreamProvider<LiveData<T>>(
      key: ValueKey(_attempt),
      create: (_) => widget.stream().asLive(),
      initialData: const LiveData.loading(),
      catchError: (_, e) => LiveData.failed(e),
      child: Builder(builder: (context) {
        final live = context.watch<LiveData<T>>();
        return switch (live.status) {
          LiveStatus.loading => const SkeletonList(),
          LiveStatus.failed => ErrorState(
              error: live.error ?? 'Unknown error',
              onRetry: () => setState(() => _attempt++),
            ),
          LiveStatus.ready => widget.builder(context, live.data as T),
        };
      }),
    );
  }
}

class AdminArtistsScreen extends StatefulWidget {
  const AdminArtistsScreen({super.key});

  @override
  State<AdminArtistsScreen> createState() => _AdminArtistsScreenState();
}

class _AdminArtistsScreenState extends State<AdminArtistsScreen> {
  bool _pendingOnly = true;

  Future<void> _set(ArtistProfile a, bool v) async {
    try {
      await ArtistRepository.setVerified(a.uid, v);
      if (mounted) {
        showSnack(context, v
            ? context.trRead('${a.displayName} is verified', '${a.displayName} اتوثّقت')
            : context.trRead('Verification removed', 'التوثيق اتشال'));
      }
    } catch (e) {
      if (mounted) showSnack(context, e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Verify artists', 'توثيق الأرتستس')),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(52),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SegmentedButton<bool>(
              segments: [
                ButtonSegment(value: true, label: Text(context.tr('Waiting', 'مستنية'))),
                ButtonSegment(value: false, label: Text(context.tr('All', 'الكل'))),
              ],
              selected: {_pendingOnly},
              onSelectionChanged: (s) => setState(() => _pendingOnly = s.first),
            ),
          ),
        ),
      ),
      body: ContentWidth(child: _Live<List<ArtistProfile>>(
          stream: ArtistRepository.watchAllArtists,
          builder: (context, all) {
        final list = (_pendingOnly ? all.where((a) => !a.verified).toList() : [...all])
          ..sort((a, b) => b.styleTags.length.compareTo(a.styleTags.length));
        if (list.isEmpty) {
          return EmptyState(
            icon: Icons.verified_outlined,
            title: context.tr('Nobody is waiting', 'مفيش حد مستني'),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: list.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (_, i) {
            final a = list[i];
            final ready = a.services.isNotEmpty && a.coverUrl != null && a.bio.isNotEmpty;
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Avatar(url: a.photoUrl, name: a.displayName),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(children: [
                              Flexible(
                                child: Text(a.displayName.isEmpty ? '—' : a.displayName,
                                    style: const TextStyle(fontWeight: FontWeight.w800)),
                              ),
                              if (a.verified) ...[
                                const SizedBox(width: 4),
                                const Icon(Icons.verified, size: 16, color: ZColors.rosewood),
                              ],
                            ]),
                            Text(
                              '${a.services.length} ${context.tr('services', 'خدمات')} · '
                              '${a.styleTags.length} ${context.tr('styles', 'ستايل')} · '
                              '${a.areas.take(2).join(', ')}',
                              style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                      Switch(value: a.verified, onChanged: (v) => _set(a, v)),
                    ]),
                    if (!ready && !a.verified)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          context.tr('Profile incomplete (needs bio, services and portfolio photos)',
                              'البروفايل ناقص (محتاج نبذة وخدمات وصور أعمال)'),
                          style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 12),
                        ),
                      ),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: TextButton(
                        onPressed: () => context.push('/artist/${a.uid}'),
                        child: Text(context.tr('View profile', 'شوفي البروفايل')),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      })),
    );
  }
}

class AdminReviewsScreen extends StatelessWidget {
  const AdminReviewsScreen({super.key});

  Future<void> _do(BuildContext context, Future<void> Function() f, String done) async {
    try {
      await f();
      if (context.mounted) showSnack(context, done);
    } catch (e) {
      if (context.mounted) showSnack(context, e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Reported reviews', 'تقييمات متبلّغ عنها'))),
      body: ContentWidth(child: _Live<List<Review>>(
          stream: ReviewRepository.watchReported,
          builder: (context, list) {
        if (list.isEmpty) {
          return EmptyState(
            icon: Icons.flag_outlined,
            title: context.tr('No reports 🎉', 'مفيش بلاغات 🎉'),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: list.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (_, i) {
            final r = list[i];
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Expanded(
                        child: Text(r.clientName, style: const TextStyle(fontWeight: FontWeight.w800)),
                      ),
                      Text('★' * r.rating,
                          style: ZType.ui(size: 13, weight: FontWeight.w700, color: ZColors.star)),
                    ]),
                    const SizedBox(height: 6),
                    Text(r.text.isEmpty ? '—' : r.text),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.error.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(children: [
                        Icon(Icons.flag, size: 16, color: Theme.of(context).colorScheme.error),
                        const SizedBox(width: 6),
                        Expanded(child: Text(r.reportReason ?? context.tr('No reason given', 'من غير سبب'))),
                      ]),
                    ),
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, children: [
                      TextButton(
                        onPressed: () => context.push('/artist/${r.artistId}'),
                        child: Text(context.tr('Artist', 'الأرتست')),
                      ),
                      OutlinedButton(
                        onPressed: () => _do(context, () => ReviewRepository.dismissReport(r.id),
                            context.trRead('Report dismissed', 'البلاغ اترفض')),
                        child: Text(context.tr('Keep review', 'سيبي التقييم')),
                      ),
                      FilledButton(
                        onPressed: () => _do(context, () => ReviewRepository.hide(r.id),
                            context.trRead('Review hidden – rating updated', 'التقييم اتخفى – الريتنج اتحدث')),
                        child: Text(context.tr('Hide review', 'اخفي التقييم')),
                      ),
                    ]),
                  ],
                ),
              ),
            );
          },
        );
      })),
    );
  }
}
