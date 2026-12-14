// lib/features/artist/portfolio_screen.dart
//
// The artist's portfolio (requirements F + G):
//  * add a photo from the camera or gallery -> uploaded to Firebase Storage
//    while Gemini tags its style (portfolio auto-tagging)
//  * the tags feed the client's AI look matcher
//  * tap a photo to fix its tags or delete it
// The grid listens to a StreamProvider, so it updates live.
// Fills the Portfolio tab that main left as "coming soon".
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/layout.dart';
import '../../core/constants.dart';
import '../../core/l10n.dart';
import '../../core/live_data.dart';
import '../../core/widgets.dart';
import '../../models/artist.dart';
import '../../providers/session_provider.dart';
import '../../repositories/artist_repository.dart';
import '../../services/storage_service.dart';

class PortfolioScreen extends StatefulWidget {
  const PortfolioScreen({super.key});

  @override
  State<PortfolioScreen> createState() => _PortfolioScreenState();
}

class _PortfolioScreenState extends State<PortfolioScreen> {
  /// Photos being uploaded + tagged right now (shown as placeholder tiles).
  int _pending = 0;

  String get _uid => context.read<SessionProvider>().uid!;

  Future<void> _add() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(ctx.tr('Take a photo', 'صوّري')),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(ctx.tr('Choose from gallery', 'اختاري من المعرض')),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    final file = await StorageService.pick(source);
    if (file == null || !mounted) return;

    setState(() => _pending++);
    try {
      final r = await ArtistRepository.addPortfolioPhoto(_uid, file);
      if (!mounted) return;
      if (r.aiError != null) {
        showSnack(context,
            context.trRead('Photo added. AI couldn\'t tag it – tap it to add tags.',
                'الصورة اتضافت. الذكاء الاصطناعي ماعرفش يصنفها – دوسي عليها وضيفي التاجز.'));
      } else if (r.notALook) {
        showSnack(context,
            context.trRead('Photo added, but no makeup or hair look was found in it.',
                'الصورة اتضافت، بس مفيش ميكب أو تسريحة واضحة فيها.'));
      } else {
        showSnack(context, '✨ ${r.item.tags.join(' · ')}');
      }
    } catch (e) {
      if (mounted) showSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _pending--);
    }
  }

  int _attempt = 0;

  @override
  Widget build(BuildContext context) {
    final uid = context.select<SessionProvider, String?>((s) => s.uid) ?? '';
    return MultiProvider(
      key: ValueKey('$uid#$_attempt'),
      providers: [
        StreamProvider<LiveData<List<PortfolioItem>>>(
          create: (_) => ArtistRepository.watchPortfolio(uid).asLive(),
          initialData: const LiveData.loading(),
          catchError: (_, e) => LiveData.failed(e),
        ),
        StreamProvider<LiveData<ArtistProfile?>>(
          create: (_) => ArtistRepository.watchArtist(uid).asLive(),
          initialData: const LiveData.loading(),
          catchError: (_, e) => LiveData.failed(e),
        ),
      ],
      child: Builder(builder: _page),
    );
  }

  Widget _page(BuildContext context) {
    final live = context.watch<LiveData<List<PortfolioItem>>>();
    final profile = context.watch<LiveData<ArtistProfile?>>().data;

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Portfolio', 'أعمالي'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add_a_photo_outlined),
        label: Text(context.tr('Add photo', 'إضافة صورة')),
      ),
      body: switch (live.status) {
        LiveStatus.loading => const _GridSkeleton(),
        LiveStatus.failed => ErrorState(
            error: live.error ?? 'Unknown error',
            onRetry: () => setState(() => _attempt++),
          ),
        LiveStatus.ready => ContentWidth(maxWidth: 960, child: _grid(context, live.data ?? const [], profile)),
      },
    );
  }

  Widget _grid(BuildContext context, List<PortfolioItem> items, ArtistProfile? profile) {
    {
          if (items.isEmpty && _pending == 0) {
            return EmptyState(
              icon: Icons.photo_library_outlined,
              title: context.tr('Show clients your work', 'وري العميلات شغلك'),
              message: context.tr(
                  'Add photos of looks you did. AI tags each style, so brides looking for that look find you.',
                  'ضيفي صور لوكات عملتيها. الذكاء الاصطناعي بيصنف كل ستايل، فالعرايس اللي بيدوروا عليه يلاقوكي.'),
              action: FilledButton.icon(
                onPressed: _add,
                icon: const Icon(Icons.add_a_photo_outlined),
                label: Text(context.tr('Add first photo', 'ضيفي أول صورة')),
              ),
            );
          }
          return CustomScrollView(
            slivers: [
              if (profile != null && profile.styleTags.isNotEmpty)
                SliverToBoxAdapter(child: _StyleSummary(tags: profile.styleTags)),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 180,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (context, i) {
                      if (i < _pending) return const _TaggingTile();
                      final item = items[i - _pending];
                      return _PhotoTile(
                        item: item,
                        onTap: () => showModalBottomSheet(
                          context: context,
                          isScrollControlled: true,
                          showDragHandle: true,
                          builder: (_) => _PhotoSheet(uid: _uid, item: item),
                        ),
                      );
                    },
                    childCount: items.length + _pending,
                  ),
                ),
              ),
            ],
          );
    }
  }
}

class _StyleSummary extends StatelessWidget {
  const _StyleSummary({required this.tags});
  final List<String> tags;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(Icons.auto_awesome, size: 18, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 6),
              Text(context.tr('Your styles (AI)', 'ستايلاتك (ذكاء اصطناعي)'),
                  style: const TextStyle(fontWeight: FontWeight.w800)),
            ]),
            const SizedBox(height: 4),
            Text(
              context.tr('Clients\' looks are matched against these tags.',
                  'لوكات العميلات بتتقارن بالتاجز دي.'),
              style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [for (final t in tags.take(12)) _TagChip(t)],
            ),
          ],
        ),
      ),
    );
  }
}

class _TagChip extends StatelessWidget {
  const _TagChip(this.tag);
  final String tag;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: c.primary.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(tag, style: TextStyle(fontSize: 12, color: c.primary, fontWeight: FontWeight.w600)),
    );
  }
}

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({required this.item, required this.onTap});
  final PortfolioItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: item.tags.isEmpty ? 'Untagged photo' : item.tags.join(', '),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.network(
                item.url,
                fit: BoxFit.cover,
                loadingBuilder: (_, child, p) => p == null ? child : const Skeleton(radius: 0),
                errorBuilder: (_, _, _) => const ColoredBox(
                  color: Colors.black12,
                  child: Icon(Icons.broken_image_outlined),
                ),
              ),
              PositionedDirectional(
                start: 6,
                bottom: 6,
                end: 6,
                child: item.tags.isEmpty
                    ? const Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: _Badge(icon: Icons.label_off_outlined, text: 'No tags'),
                      )
                    : Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: _Badge(icon: Icons.auto_awesome, text: item.tags.first),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: Colors.white),
          const SizedBox(width: 4),
          Flexible(
            child: Text(text,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 11)),
          ),
        ],
      ),
    );
  }
}

/// Placeholder while a photo uploads and Gemini tags it.
class _TaggingTile extends StatelessWidget {
  const _TaggingTile();

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const Skeleton(radius: 14),
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(
                  width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)),
              const SizedBox(height: 8),
              Text(context.tr('AI is tagging…', 'بنصنف الستايل…'),
                  style: const TextStyle(fontSize: 12)),
            ],
          ),
        ),
      ],
    );
  }
}

class _GridSkeleton extends StatelessWidget {
  const _GridSkeleton();

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      padding: const EdgeInsets.all(12),
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 180,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
      ),
      itemCount: 9,
      itemBuilder: (_, _) => const Skeleton(radius: 14),
    );
  }
}

/// Photo details: edit tags or delete.
class _PhotoSheet extends StatefulWidget {
  const _PhotoSheet({required this.uid, required this.item});
  final String uid;
  final PortfolioItem item;

  @override
  State<_PhotoSheet> createState() => _PhotoSheetState();
}

class _PhotoSheetState extends State<_PhotoSheet> {
  late final Set<String> _tags = {...widget.item.tags};
  bool _busy = false;

  bool get _changed =>
      _tags.length != widget.item.tags.length || !_tags.containsAll(widget.item.tags);

  Future<void> _run(Future<void> Function() action, String done) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      Navigator.pop(context);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(done)));
    } catch (e) {
      if (mounted) showSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('Delete photo?', 'تمسحي الصورة؟')),
        content: Text(ctx.tr('It will be removed from your portfolio.', 'هتتشال من أعمالك.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.tr('Cancel', 'إلغاء'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.tr('Delete', 'مسح'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _run(() => ArtistRepository.deletePhoto(widget.uid, widget.item),
        context.trRead('Photo deleted', 'الصورة اتمسحت'));
  }

  Widget _group(String title, List<String> tags) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 6),
          child: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
        Wrap(
          spacing: 6,
          runSpacing: 2,
          children: [
            for (final t in tags)
              FilterChip(
                label: Text(t),
                visualDensity: VisualDensity.compact,
                selected: _tags.contains(t),
                onSelected: _busy
                    ? null
                    : (on) => setState(() => on ? _tags.add(t) : _tags.remove(t)),
              ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (context, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: AspectRatio(
              aspectRatio: 1,
              child: Image.network(item.url, fit: BoxFit.cover),
            ),
          ),
          if ((item.caption ?? '').isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.auto_awesome, size: 16, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 6),
                Expanded(child: Text(item.caption!, style: const TextStyle(fontStyle: FontStyle.italic))),
              ],
            ),
          ],
          _group(context.tr('Makeup', 'ميكب'), StyleTags.makeup),
          _group(context.tr('Hair', 'شعر'), StyleTags.hair),
          const SizedBox(height: 20),
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: _busy ? null : _delete,
                icon: const Icon(Icons.delete_outline),
                label: Text(context.tr('Delete', 'مسح')),
              ),
              const Spacer(),
              FilledButton(
                onPressed: _busy || !_changed
                    ? null
                    : () => _run(
                          () => ArtistRepository.setPhotoTags(widget.uid, item.id, _tags.toList()),
                          context.trRead('Tags saved', 'التاجز اتحفظت'),
                        ),
                child: Text(context.tr('Save tags', 'حفظ التاجز')),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
