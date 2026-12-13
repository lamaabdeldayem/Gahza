// lib/features/admin/admin_screens.dart
//
// Admin role: verify artists (the ✓ badge clients filter on) and moderate
// reported reviews. Admin accounts are made in the Firebase console (set
// users/{uid}.role = "admin"); the rules let only admins change
// `verified` and hide reviews. Data comes from AdminScope's StreamProviders.
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n.dart';
import '../../core/live.dart';
import '../../core/widgets.dart';
import '../../models/artist.dart';
import '../../models/review.dart';
import '../../services/artist_repo.dart';
import '../../services/review_repo.dart';
import '../common/booking_widgets.dart';

class AdminArtistsScreen extends StatefulWidget {
  const AdminArtistsScreen({super.key});

  @override
  State<AdminArtistsScreen> createState() => _AdminArtistsScreenState();
}

class _AdminArtistsScreenState extends State<AdminArtistsScreen> {
  bool _pendingOnly = true;

  Future<void> _set(ArtistProfile a, bool v) async {
    try {
      await ArtistRepo.setVerified(a.uid, v);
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
    final live = context.watch<Live<List<ArtistProfile>>>();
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
      body: live.when(data: (all) {
        final list = (_pendingOnly ? all.where((a) => !a.verified).toList() : [...all])
          ..sort((a, b) => b.portfolioCount.compareTo(a.portfolioCount));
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
            final ready = a.services.isNotEmpty && a.portfolioCount >= 3 && a.bio.isNotEmpty;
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
                              if (a.verified) ...[const SizedBox(width: 4), const VerifiedBadge(size: 16)],
                            ]),
                            Text(
                              '${a.services.length} ${context.tr('services', 'خدمات')} · '
                              '${a.portfolioCount} ${context.tr('photos', 'صور')} · '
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
                          context.tr('Profile incomplete (needs bio, services, 3+ photos)',
                              'البروفايل ناقص (محتاج نبذة وخدمات و٣ صور)'),
                          style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 12),
                        ),
                      ),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: TextButton(
                        onPressed: () => context.push('/artists/${a.uid}'),
                        child: Text(context.tr('View profile', 'شوفي البروفايل')),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      }),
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
    final live = context.watch<Live<List<Review>>>();
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Reported reviews', 'تقييمات متبلّغ عنها'))),
      body: live.when(data: (list) {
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
                      Stars(rating: r.rating.toDouble()),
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
                        onPressed: () => context.push('/artists/${r.artistId}'),
                        child: Text(context.tr('Artist', 'الأرتست')),
                      ),
                      OutlinedButton(
                        onPressed: () => _do(context, () => ReviewRepo.dismissReport(r.id),
                            context.trRead('Report dismissed', 'البلاغ اترفض')),
                        child: Text(context.tr('Keep review', 'سيبي التقييم')),
                      ),
                      FilledButton(
                        onPressed: () => _do(context, () => ReviewRepo.hide(r.id),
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
      }),
    );
  }
}
