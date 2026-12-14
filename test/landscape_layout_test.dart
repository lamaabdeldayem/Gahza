// Auth screens must lay out without errors in portrait, landscape phones
// and desktop browsers (photo beside the form on wide screens).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zaffa/features/auth/auth_screens.dart';

const sizes = {
  'phone portrait': Size(390, 844),
  'phone landscape': Size(874, 402),
  'small landscape': Size(667, 375),
  'desktop': Size(1280, 800),
};

Future<void> pumpAt(WidgetTester tester, Size size, Widget screen) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  // The test font draws every glyph as a full-width square; at 0.6 it is
  // about as wide as the app's real fonts (Manrope / serif display).
  tester.platformDispatcher.textScaleFactorTestValue = 0.6;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(MaterialApp(home: screen));
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  for (final entry in sizes.entries) {
    testWidgets('welcome lays out: ${entry.key}', (tester) async {
      await pumpAt(tester, entry.value, const WelcomeScreen());
      expect(tester.takeException(), isNull);
      expect(find.text('Find my artist'), findsOneWidget);
    });
    testWidgets('sign in lays out: ${entry.key}', (tester) async {
      await pumpAt(tester, entry.value, const SignInScreen());
      expect(tester.takeException(), isNull);
      expect(find.text('Sign in'), findsWidgets);
    });
  }
}
