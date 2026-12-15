import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:zaffa/core/format.dart';
import 'package:zaffa/core/l10n.dart';

void main() {
  tearDown(() => Intl.defaultLocale = null);

  test('numbers become Arabic numerals with Arabic separators', () {
    expect(arabicDigits('بعد 2 أيام'), 'بعد ٢ أيام');
    expect(arabicDigits('3,500.5'), '٣٬٥٠٠٫٥');
    expect(arabicDigits('4.0 (12)'), '٤٫٠ (١٢)');
    expect(arabicDigits('الساعة 3:30 م'), 'الساعة ٣:٣٠ م');
  });

  test('numbers inside emails or Latin words are left alone', () {
    expect(arabicDigits('nada37@gmail.com متسجل'), 'nada37@gmail.com متسجل');
    expect(arabicDigits('Studio 2B'), 'Studio 2B');
    expect(arabicDigits('Studio 2'), 'Studio ٢');
  });

  test('prices follow the app language', () async {
    await initializeDateFormatting('ar');
    expect(egp(3500), 'EGP 3,500');
    expect(egpRange(800, 1200), 'EGP 800 – 1,200');
    Intl.defaultLocale = 'ar';
    expect(egp(3500), '٣٬٥٠٠ ج.م');
    expect(egpRange(800, 1200), '٨٠٠ – ١٬٢٠٠ ج.م');
    expect(DateFormat('d MMM').formatL(DateTime(2026, 12, 17)), '١٧ ديسمبر');
  });
}
