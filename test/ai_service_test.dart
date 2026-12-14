// test/ai_service_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:zaffa/services/ai_service.dart';

void main() {
  test('parses Gemini JSON and keeps only known, unique tags', () {
    final r = AiService.parse(
      '{"isLook": true, "tags": ["soft glam", "nude lip", "made up tag", "soft glam"], '
      '"description": "Soft bridal glam with a nude lip"}',
    );
    expect(r.isLook, isTrue);
    expect(r.tags, ['soft glam', 'nude lip']);
    expect(r.description, 'Soft bridal glam with a nude lip');
  });

  test('a photo with no look gives no tags', () {
    final r = AiService.parse('{"isLook": false, "tags": []}');
    expect(r.isLook, isFalse);
    expect(r.tags, isEmpty);
  });

  test('empty or broken answers throw', () {
    expect(() => AiService.parse(''), throwsFormatException);
    expect(() => AiService.parse('not json'), throwsFormatException);
  });
}
