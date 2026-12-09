import 'package:flutter/material.dart';

import '../../../services/ai_service.dart';
import 'review_summary_service.dart';

class ReviewSummaryScreen extends StatefulWidget {
  const ReviewSummaryScreen({super.key, this.artistId});
  final String? artistId;
  @override
  State<ReviewSummaryScreen> createState() => _ReviewSummaryScreenState();
}

class _ReviewSummaryScreenState extends State<ReviewSummaryScreen> {
  final _artist = TextEditingController();
  String? _summary;
  String? _error;
  bool _busy = false;
  @override
  void initState() {
    super.initState();
    _artist.text = widget.artistId ?? '';
  }

  @override
  void dispose() {
    _artist.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_artist.text.trim().isEmpty) {
      setState(() => _error = 'Enter an artist ID.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await FirebaseReviewSummaryService(
        ai: AIService(),
      ).refreshAfterReview(artistId: _artist.text.trim());
      if (mounted) setState(() => _summary = result);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Review summary refresh failed. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('AI Review Summary')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          'Refresh this explicitly after a new review. Artist profiles should read the stored aiReviewSummary field.',
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _artist,
          decoration: const InputDecoration(labelText: 'Artist ID'),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _busy ? null : _refresh,
          icon: const Icon(Icons.refresh),
          label: Text(_busy ? 'Refreshing…' : 'Refresh summary'),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (_summary != null)
          Card(
            margin: const EdgeInsets.only(top: 20),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(_summary!),
            ),
          ),
      ],
    ),
  );
}
