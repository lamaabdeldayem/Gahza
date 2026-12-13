// lib/core/format.dart
import 'package:intl/intl.dart';

final _egp = NumberFormat.decimalPattern('en');

/// 3500 -> "EGP 3,500"
String egp(num amount) => 'EGP ${_egp.format(amount.round())}';

/// "EGP 3,500 – 5,000", or a single price when min == max.
String egpRange(num min, num max) =>
    max > min ? 'EGP ${_egp.format(min.round())} – ${_egp.format(max.round())}' : egp(min);
