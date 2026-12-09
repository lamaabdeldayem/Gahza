import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class Part3Dashboard extends StatelessWidget {
  const Part3Dashboard({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Part 3 test dashboard')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          'Temporary integration test access. Runtime Firebase and Gemini checks remain pending.',
        ),
        const SizedBox(height: 16),
        _Entry(
          'Portfolio',
          Icons.photo_library,
          () => context.push('/artist/portfolio'),
        ),
        _Entry(
          'AI Look Matcher',
          Icons.auto_awesome,
          () => context.push('/client/look-matcher'),
        ),
        _Entry(
          'Smart Booking Brief',
          Icons.description_outlined,
          () => context.push('/booking/test'),
        ),
        _Entry(
          'AI Review Summary',
          Icons.rate_review_outlined,
          () => context.push('/part3/review-summary'),
        ),
        _Entry(
          'Gemini connection test',
          Icons.cloud_outlined,
          () => context.push('/part3/gemini-test'),
        ),
      ],
    ),
  );
}

class _Entry extends StatelessWidget {
  const _Entry(this.label, this.icon, this.onTap);
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: Icon(icon),
      title: Text(label),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    ),
  );
}
