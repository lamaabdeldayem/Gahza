import 'package:flutter/material.dart';

import '../services/ai_service.dart';

class GeminiTestScreen extends StatefulWidget {
  const GeminiTestScreen({super.key});
  @override
  State<GeminiTestScreen> createState() => _GeminiTestScreenState();
}

class _GeminiTestScreenState extends State<GeminiTestScreen> {
  String? _result;
  bool _busy = false;
  Future<void> _test() async {
    setState(() => _busy = true);
    try {
      final text = await AIService().generateText(
        'Reply with the word connected.',
      );
      if (mounted) setState(() => _result = text);
    } catch (error) {
      if (mounted) {
        setState(() => _result = '${AIService.fallbackMessage}\n$error');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Gemini connection test')),
    body: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'This test uses the official Firebase AI Logic configuration. It does not enable billing.',
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _test,
            child: Text(_busy ? 'Testing…' : 'Test Gemini'),
          ),
          if (_result != null)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: SelectableText(_result!),
            ),
        ],
      ),
    ),
  );
}
