// lib/features/booking/qr_scan_screen.dart
//
// /booking/:id/scan – QR check-in (requirement G, extra capability). The
// artist scans the code on the client's phone on arrival; a match moves the
// booking to "arrived", proving the visit happened. A typed code works too,
// for phones whose camera can't focus on a screen.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/l10n.dart';
import '../../core/widgets.dart';
import '../../models/booking.dart';
import '../../repositories/booking_repository.dart';

class QrScanScreen extends StatefulWidget {
  const QrScanScreen({super.key, required this.bookingId});
  final String bookingId;

  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> {
  final _controller = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  bool _checking = false;
  String? _lastBad;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _check(String code) async {
    if (_checking || code == _lastBad) return;
    setState(() => _checking = true);
    try {
      final booking = await BookingRepository.watchBooking(widget.bookingId).first;
      if (booking == null) throw StateError('Booking not found');
      if (!mounted) return;
      if (!checkInCodeMatches(code, booking.qrCode)) {
        throw StateError(context.trRead('This QR is not for this booking', 'الـ QR ده مش بتاع الحجز ده'));
      }
      if (booking.status != BookingStatus.onTheWay) {
        throw StateError(context.trRead('Tap "On my way" first', 'دوسي "في الطريق" الأول'));
      }
      await BookingRepository.markArrived(booking);
      if (!mounted) return;
      showSnack(context, context.trRead('Checked in ✅', 'تم الـ check-in ✅'));
      context.pop();
    } catch (e) {
      _lastBad = code;
      final msg = e is StateError ? e.message : e.toString();
      if (mounted) showSnack(context, msg, error: true);
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _typeCode() async {
    final c = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('Type the code', 'اكتبي الكود')),
        content: TextField(
          controller: c,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: InputDecoration(helperText: ctx.tr('Shown under the client\'s QR', 'مكتوب تحت الـ QR عند العميلة')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.tr('Back', 'رجوع'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: Text(ctx.tr('Check', 'تأكيد'))),
        ],
      ),
    );
    if (code != null && code.isNotEmpty) {
      _lastBad = null;
      await _check(code);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(context.tr('Scan client\'s QR', 'سكان للـ QR'), style: const TextStyle(color: Colors.white)),
        actions: [
          IconButton(
            tooltip: context.tr('Flash', 'الفلاش'),
            onPressed: _controller.toggleTorch,
            icon: const Icon(Icons.flash_on),
          ),
        ],
      ),
      body: Stack(
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: (capture) {
              final v = capture.barcodes.firstOrNull?.rawValue;
              if (v != null) _check(v);
            },
            errorBuilder: (context, error) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  context.tr('Camera not available. Type the code instead.', 'الكاميرا مش متاحة. اكتبي الكود.'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ),
          ),
          Center(
            child: Container(
              width: 250,
              height: 250,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white, width: 3),
                borderRadius: BorderRadius.circular(24),
              ),
              child: _checking ? const Center(child: CircularProgressIndicator(color: Colors.white)) : null,
            ),
          ),
          Positioned(
            left: 24,
            right: 24,
            bottom: 32,
            child: SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    context.tr('Point the camera at the QR code on the client\'s phone',
                        'وجّهي الكاميرا على الـ QR اللي على موبايل العميلة'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white54),
                    ),
                    onPressed: _checking ? null : _typeCode,
                    icon: const Icon(Icons.keyboard),
                    label: Text(context.tr('Type the code instead', 'اكتبي الكود بدل كده')),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The client's code is shown as a QR and as text in groups of 4
/// ("ABCD EFGH ..."); spaces, dashes and case don't matter when typed.
bool checkInCodeMatches(String scanned, String expected) {
  String norm(String s) => s.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
  return expected.isNotEmpty && norm(scanned) == norm(expected);
}
