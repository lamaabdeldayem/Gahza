// lib/features/booking/booking_sheets.dart
//
// Bottom sheets and dialogs for booking actions:
//  • DepositSheet  — simulated card payment of the 20% deposit (advanced
//    feature "simulated payments"); validates the card like a real form.
//  • AmountSheet   — a price with an optional note (client counter-offer,
//    and the artist's offer in the debug panel / Part 4).
//  • askReason     — confirm a cancel / decline with an optional reason.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/format.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

// ------------------------------------------------------------------ deposit
/// Opens the demo payment sheet. Returns true when "paid" and [onPay] succeeded.
Future<bool> showDepositSheet(
  BuildContext context, {
  required double amount,
  required double total,
  required Future<void> Function() onPay,
}) async {
  final paid = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _DepositSheet(amount: amount, total: total, onPay: onPay),
  );
  return paid ?? false;
}

class _DepositSheet extends StatefulWidget {
  const _DepositSheet({required this.amount, required this.total, required this.onPay});
  final double amount;
  final double total;
  final Future<void> Function() onPay;

  @override
  State<_DepositSheet> createState() => _DepositSheetState();
}

class _DepositSheetState extends State<_DepositSheet> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _number = TextEditingController();
  final _expiry = TextEditingController();
  final _cvc = TextEditingController();
  bool _paying = false;

  @override
  void dispose() {
    for (final c in [_name, _number, _expiry, _cvc]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pay() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _paying = true);
    try {
      await widget.onPay();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _paying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(context.tr('Pay deposit', 'ادفعي العربون'),
                    style: ZType.display(size: 28, color: t.colorScheme.onSurface)),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: ZColors.aubergine, borderRadius: BorderRadius.circular(18)),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(context.tr('DEPOSIT (20%)', 'العربون (٢٠٪)'),
                                style: ZType.ui(size: 11, weight: FontWeight.w700, color: ZColors.pinkLight)
                                    .copyWith(letterSpacing: 1.2)),
                            const SizedBox(height: 4),
                            Text(egp(widget.amount), style: ZType.display(size: 30, color: Colors.white)),
                          ],
                        ),
                      ),
                      Text(context.tr('of ${egp(widget.total)}', 'من ${egp(widget.total)}'),
                          style: ZType.ui(size: 13, color: const Color(0xFFDCCFDD))),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(Icons.info_outline, size: 16, color: ZColors.rosewoodDark),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        context.tr('Demo payment — no real money is charged. Test card: 4242 4242 4242 4242.',
                            'دفع تجريبي — مفيش فلوس حقيقية. كارت تجربة: 4242 4242 4242 4242.'),
                        style: ZType.ui(size: 12, color: ZColors.rosewoodDark, weight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.characters,
                  autofillHints: const [AutofillHints.creditCardName],
                  decoration: InputDecoration(labelText: context.tr('Name on card', 'الاسم على الكارت')),
                  validator: (v) => (v == null || v.trim().length < 3)
                      ? context.trRead('Enter the name on the card', 'اكتبي الاسم على الكارت')
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _number,
                  keyboardType: TextInputType.number,
                  autofillHints: const [AutofillHints.creditCardNumber],
                  autocorrect: false,
                  enableSuggestions: false,
                  inputFormatters: [CardNumberFormatter()],
                  onChanged: (_) => setState(() {}), // card brand
                  decoration: InputDecoration(
                    labelText: context.tr('Card number', 'رقم الكارت'),
                    hintText: '1234 5678 9012 3456',
                    prefixIcon: const Icon(Icons.credit_card),
                    suffixText: cardBrand(_number.text),
                  ),
                  validator: (v) => isValidCardNumber((v ?? '').replaceAll(' ', ''))
                      ? null
                      : context.trRead('Card number is not valid', 'رقم الكارت مش صحيح'),
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _expiry,
                        keyboardType: TextInputType.number,
                        autofillHints: const [AutofillHints.creditCardExpirationDate],
                        inputFormatters: [ExpiryFormatter()],
                        decoration: InputDecoration(
                          labelText: context.tr('Expiry', 'تاريخ الانتهاء'),
                          hintText: 'MM/YY',
                          prefixIcon: const Icon(Icons.event_outlined),
                        ),
                        validator: (v) => isValidExpiry(v ?? '', DateTime.now())
                            ? null
                            : context.trRead('Use a future date, MM/YY', 'تاريخ جاي بصيغة MM/YY'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _cvc,
                        keyboardType: TextInputType.number,
                        // Hidden like a password, never suggested or saved.
                        obscureText: true,
                        obscuringCharacter: '•',
                        autocorrect: false,
                        enableSuggestions: false,
                        autofillHints: const [AutofillHints.creditCardSecurityCode],
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
                        decoration: InputDecoration(
                          labelText: 'CVV',
                          hintText: '•••',
                          prefixIcon: const Icon(Icons.lock_outline),
                          helperText: context.tr('3 digits on the back', '٣ أرقام ورا الكارت'),
                        ),
                        validator: (v) => (v == null || v.length < 3)
                            ? context.trRead('3 or 4 digits', '٣ أو ٤ أرقام')
                            : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: _paying ? null : _pay,
                  child: _paying
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                        )
                      : Text(context.tr('Pay ${egp(widget.amount)} and confirm', 'ادفعي ${egp(widget.amount)} وأكدي')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Card number as it is printed: groups of 4 ("4242 4242 4242 4242").
class CardNumberFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    final capped = digits.length > 16 ? digits.substring(0, 16) : digits;
    final out = StringBuffer();
    for (var i = 0; i < capped.length; i++) {
      if (i > 0 && i % 4 == 0) out.write(' ');
      out.write(capped[i]);
    }
    final text = out.toString();
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}

/// Expiry as MM/YY: the slash is added for you, and "4" becomes "04/".
class ExpiryFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    final deleting = newValue.text.length < oldValue.text.length;
    if (digits.length == 1 && int.parse(digits) > 1) digits = '0$digits';
    if (digits.length > 4) digits = digits.substring(0, 4);
    var text = digits;
    if (digits.length > 2) {
      text = '${digits.substring(0, 2)}/${digits.substring(2)}';
    } else if (digits.length == 2 && !deleting) {
      text = '$digits/';
    }
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}

/// "Visa" / "Mastercard" / "Meeza" from the first digits, or null.
String? cardBrand(String number) {
  final d = number.replaceAll(' ', '');
  if (d.startsWith('4')) return 'Visa';
  if (d.startsWith('507803') || d.startsWith('507808') || d.startsWith('507809') || d.startsWith('507810')) {
    return 'Meeza';
  }
  if (d.length >= 2) {
    final two = int.parse(d.substring(0, 2));
    if (two >= 51 && two <= 55) return 'Mastercard';
    if (d.length >= 4) {
      final four = int.parse(d.substring(0, 4));
      if (four >= 2221 && four <= 2720) return 'Mastercard';
    }
  }
  return null;
}

/// Luhn check, 13–16 digits.
bool isValidCardNumber(String digits) {
  if (!RegExp(r'^\d{13,16}$').hasMatch(digits)) return false;
  var sum = 0;
  var doubleIt = false;
  for (var i = digits.length - 1; i >= 0; i--) {
    var n = int.parse(digits[i]);
    if (doubleIt) {
      n *= 2;
      if (n > 9) n -= 9;
    }
    sum += n;
    doubleIt = !doubleIt;
  }
  return sum % 10 == 0;
}

/// "MM/YY" that is this month or later.
bool isValidExpiry(String text, DateTime now) {
  final m = RegExp(r'^(\d{2})/(\d{2})$').firstMatch(text.trim());
  if (m == null) return false;
  final month = int.parse(m.group(1)!);
  final year = 2000 + int.parse(m.group(2)!);
  if (month < 1 || month > 12) return false;
  return year > now.year || (year == now.year && month >= now.month);
}

// ------------------------------------------------------------------- amount
/// Asks for a price and an optional note. Returns null when dismissed.
Future<({double amount, String note})?> showAmountSheet(
  BuildContext context, {
  required String title,
  required String subtitle,
  required String action,
  double? initial,
}) {
  return showModalBottomSheet<({double amount, String note})>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _AmountSheet(title: title, subtitle: subtitle, action: action, initial: initial),
  );
}

class _AmountSheet extends StatefulWidget {
  const _AmountSheet({required this.title, required this.subtitle, required this.action, this.initial});
  final String title;
  final String subtitle;
  final String action;
  final double? initial;

  @override
  State<_AmountSheet> createState() => _AmountSheetState();
}

class _AmountSheetState extends State<_AmountSheet> {
  final _form = GlobalKey<FormState>();
  late final _amount = TextEditingController(text: widget.initial == null ? '' : widget.initial!.round().toString());
  final _note = TextEditingController();

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.title, style: ZType.display(size: 28, color: t.colorScheme.onSurface)),
              const SizedBox(height: 4),
              Text(widget.subtitle, style: ZType.ui(size: 13.5, color: t.hintColor)),
              const SizedBox(height: 14),
              TextFormField(
                controller: _amount,
                autofocus: true,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                decoration: InputDecoration(
                  labelText: context.tr('Total price (EGP)', 'السعر الكلي (جنيه)'),
                  prefixIcon: const Icon(Icons.payments_outlined),
                ),
                validator: (v) {
                  final n = int.tryParse(v ?? '');
                  if (n == null || n < 100) return context.trRead('Enter at least EGP 100', 'اكتبي ١٠٠ جنيه على الأقل');
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _note,
                maxLength: 200,
                decoration: InputDecoration(labelText: context.tr('Note (optional)', 'ملاحظة (اختياري)')),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: () {
                  if (!_form.currentState!.validate()) return;
                  Navigator.pop<({double amount, String note})>(
                    context,
                    (amount: double.parse(_amount.text), note: _note.text.trim()),
                  );
                },
                child: Text(widget.action),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------- reason
/// Confirmation dialog with an optional reason. Returns null when the user
/// keeps the booking, otherwise the (possibly empty) reason.
Future<String?> askReason(
  BuildContext context, {
  required String title,
  required String message,
  required String confirm,
}) {
  final controller = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(message),
          const SizedBox(height: 12),
          TextField(
            controller: controller,
            decoration: InputDecoration(labelText: context.tr('Reason (optional)', 'السبب (اختياري)')),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.tr('Keep it', 'خليه')),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: ZColors.danger, minimumSize: const Size(64, 44)),
          onPressed: () => Navigator.pop(context, controller.text.trim()),
          child: Text(confirm),
        ),
      ],
    ),
  );
  // The controller is left to the garbage collector: disposing it here would
  // run while the dialog's closing animation still uses it.
}
