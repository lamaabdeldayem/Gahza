// lib/core/payment.dart
//
// Card checks for the simulated deposit payment (no money is charged).
// Pure functions, unit-tested.

/// Luhn checksum, 13–19 digits.
bool luhnValid(String digits) {
  if (!RegExp(r'^\d{13,19}$').hasMatch(digits)) return false;
  var sum = 0;
  var alt = false;
  for (var i = digits.length - 1; i >= 0; i--) {
    var n = digits.codeUnitAt(i) - 48;
    if (alt) {
      n *= 2;
      if (n > 9) n -= 9;
    }
    sum += n;
    alt = !alt;
  }
  return sum % 10 == 0;
}

/// "MM/YY", not in the past.
bool expiryValid(String v, DateTime now) {
  final m = RegExp(r'^(\d{2})/(\d{2})$').firstMatch(v);
  if (m == null) return false;
  final month = int.parse(m[1]!);
  final year = 2000 + int.parse(m[2]!);
  if (month < 1 || month > 12) return false;
  return !DateTime(year, month + 1).isBefore(DateTime(now.year, now.month + 1));
}
