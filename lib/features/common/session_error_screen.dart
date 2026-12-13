// lib/features/common/session_error_screen.dart
//
// Shown by the router when the account can't be loaded (Rola's session
// recovery), in the Gahza style.
import 'package:flutter/material.dart';

import '../../core/gahza_ui.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../providers/session_provider.dart';

class SessionErrorScreen extends StatelessWidget {
  const SessionErrorScreen({super.key, required this.session});
  final SessionProvider session;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ZColors.porcelain,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 76,
                      height: 76,
                      decoration: const BoxDecoration(color: ZColors.blush, shape: BoxShape.circle),
                      child: const Icon(Icons.cloud_off_rounded, size: 34, color: ZColors.rosewood),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Center(
                    child: GahzaTitle(
                      parts: context.isAr
                          ? const ['مش قادرين ', 'نفتح', ' حسابك.']
                          : const ["We couldn't ", 'load', ' your account.'],
                      size: 30,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    session.errorMessage ??
                        context.tr('Please check your connection and try again.', 'اتأكدي من النت وجربي تاني.'),
                    textAlign: TextAlign.center,
                    style: ZType.ui(size: 14, color: ZColors.muted).copyWith(height: 1.45),
                  ),
                  const SizedBox(height: 28),
                  GahzaPrimaryButton(
                    label: context.tr('Try again', 'جربي تاني'),
                    onPressed: session.retrySession,
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: () async {
                      try {
                        await session.signOut();
                      } catch (_) {
                        if (context.mounted) {
                          showSnack(
                            context,
                            context.trRead('Unable to sign out. Please try again.', 'مش قادرين نخرج. جربي تاني.'),
                            error: true,
                          );
                        }
                      }
                    },
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      side: const BorderSide(color: ZColors.lineStrong),
                      foregroundColor: ZColors.ink,
                    ),
                    child: Text(context.tr('Sign out', 'تسجيل خروج')),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
