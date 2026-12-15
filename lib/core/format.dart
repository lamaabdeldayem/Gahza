// lib/core/format.dart
import 'package:intl/intl.dart';

import 'l10n.dart';

final _egp = NumberFormat.decimalPattern('en');

/// 3500 -> "EGP 3,500"
/// In Arabic: "٣٬٥٠٠ ج.م".
String egp(num amount) => appIsArabic
    ? '${arabicDigits(_egp.format(amount.round()))} ج.م'
    : 'EGP ${_egp.format(amount.round())}';

/// "EGP 3,500 – 5,000", or a single price when min == max.
String egpRange(num min, num max) {
  if (max <= min) return egp(min);
  final lo = _egp.format(min.round()), hi = _egp.format(max.round());
  return appIsArabic ? '${arabicDigits(lo)} – ${arabicDigits(hi)} ج.م' : 'EGP $lo – $hi';
}
