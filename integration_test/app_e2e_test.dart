// End-to-end: the real app on a device, against the local Firebase
// emulators (never the shared project). Walks the main paths a client and an
// artist take, from Welcome to a confirmed, paid booking and a chat.
//
// Run (see integration_test/README.md):
//   firebase emulators:start --project demo-zaffa --only auth,firestore,storage --config firebase.e2e.json
//   FIRESTORE_EMULATOR_HOST=127.0.0.1:8085 FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099 \
//     node tool/seed/seed.js --yes --with-auth --project demo-zaffa
//   flutter test integration_test -d <device> \
//     --dart-define=USE_FIREBASE_EMULATORS=true --dart-define=FIRESTORE_EMULATOR_PORT=8085
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:zaffa/core/firebase_environment.dart';
import 'package:zaffa/features/auth/auth_screens.dart';
import 'package:zaffa/features/client/artist_widgets.dart';
import 'package:zaffa/main.dart' as app;
import 'package:zaffa/services/local_store.dart';

const demoArtistEmail = 'demo.artist@gahza.test';
const demoArtistName = 'Demo Artist Studio';
const password = 'Gahza2026!';

final _latinDigit = RegExp(r'[0-9]');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // A new client every run, so the run never depends on the last one.
  final stamp = DateTime.now().millisecondsSinceEpoch;
  final clientEmail = 'e2e.$stamp@gahza.test';
  final clientName = 'Nour ${stamp % 100000}';
  final artistEmail = 'e2e.artist.$stamp@gahza.test';

  testWidgets('client and artist paths, end to end', (tester) async {
    expect(FirebaseEnvironment.useEmulators, isTrue,
        reason: 'run with --dart-define=USE_FIREBASE_EMULATORS=true so it never touches real data');

    final t = _Driver(tester);
    await app.main();
    // Start every run from a clean device: no saved language, drafts or role.
    await LocalStore.settings.clear();
    await LocalStore.drafts.clear();
    await t.signOutIfNeeded();

    // ------------------------------------------------ 1. welcome
    await t.step('Welcome: no Skip button, "I\'m an artist" wording', () async {
      await t.waitFor(find.text('Find my artist'));
      expect(find.textContaining('Skip'), findsNothing);
      expect(find.text("I'm an artist"), findsOneWidget);
    });

    // ------------------------------------------------ 2. new artist sign up
    await t.step('New artist: role is not asked again, goes to studio setup', () async {
      await t.tap(find.text("I'm an artist"));
      await t.waitFor(find.text('Create account'));
      expect(find.byType(RolePicker), findsNothing);
      await t.fillSignUp(name: 'E2E Studio', email: artistEmail, phone: '01012345678');
      await t.tap(find.text('Create account'));
      await t.passPermissions();
      // Artists without services are sent to set up their studio first.
      await t.waitFor(find.textContaining('studio', findRichText: true), timeout: 40);
      await t.signOutFromAnywhere();
    });

    // ------------------------------------------------ 3. new client sign up
    await t.step('New client: "Find my artist" then sign up, no role picker', () async {
      await t.toWelcome();
      await t.tap(find.text('Find my artist'));
      await t.waitFor(find.text('Create account'));
      expect(find.byType(RolePicker), findsNothing);
      await t.fillSignUp(name: clientName, email: clientEmail, phone: '01098765432');
      await t.tap(find.text('Create account'));
      await t.passPermissions();
      await t.waitFor(find.byType(NavigationBar), timeout: 40);
      await t.scrollTo(find.text('Top artists'));
    });

    // ------------------------------------------------ 4. home: sort + search
    await t.step('Home: sort by top rated, closest asks for location, recommended', () async {
      await t.scrollTo(find.text('Top rated'));
      await t.tap(find.text('Top rated'));
      final cards = find.byType(ArtistCard);
      expect(cards, findsWidgets);
      // Ratings on the cards (one decimal) go down the list.
      final ratings = <double>[];
      for (final e in find.descendant(of: cards, matching: find.byType(Text)).evaluate()) {
        final s = (e.widget as Text).data ?? '';
        final m = RegExp(r'^(\d\.\d) \(\d+\)$').firstMatch(s);
        if (m != null) ratings.add(double.parse(m[1]!));
      }
      expect(ratings, isNotEmpty, reason: 'seeded artists have reviews');
      for (var i = 1; i < ratings.length; i++) {
        expect(ratings[i], lessThanOrEqualTo(ratings[i - 1]), reason: 'top rated first: $ratings');
      }
      await t.tap(find.text('Recommended'));
    });

    await t.step('Home: search finds the demo artist and opens the profile', () async {
      await t.scrollUpToTop();
      await tester.enterText(find.byType(TextField).first, 'Demo Artist');
      await t.settle();
      await t.tap(find.text(demoArtistName).first);
      await t.waitFor(find.text('Request booking'));
      // Services tab: per-area travel fees are listed.
      await t.tap(find.text('Services').last);
      await t.scrollTo(find.textContaining('Travel to'));
      await t.scrollUpToTop();
    });

    // ------------------------------------------------ 5. booking request
    await t.step('Booking request: date, time, area, address, services, send', () async {
      await t.tap(find.text('Request booking'));
      await t.waitFor(find.text('Build your occasion'));
      if (find.text('Start over').evaluate().isNotEmpty) await t.tap(find.text('Start over'));

      // Occasion is required: sending without it shows "Choose the occasion."
      await t.tap(find.text('Wedding'));

      // Date then start time: accept the first free day and the default time.
      await t.tap(find.text('Pick a date'));
      await t.tap(find.text('OK'));
      await t.tap(find.text('OK'));

      // Where: home, the first area, an address.
      await t.tap(find.text('Add the address'));
      await t.waitFor(find.text('Where?'));
      await t.tap(find.text('Area').last);
      await t.tap(find.textContaining(' · ').last);
      await tester.enterText(find.widgetWithText(TextField, 'Home address'), '12 Abu El Feda St');
      await t.tap(find.text('Save'));

      // Who: the first person gets the first service at 3 pm.
      await t.scrollTo(find.text('Tap to choose services'));
      await t.tap(find.text('Tap to choose services'));
      await t.waitFor(find.text('Who is she?'));
      // A service chip ("Bridal makeup · EGP 4,750+").
      await t.tap(find.textContaining(RegExp(r'^[^·]+ · EGP')).first);
      // The getting-ready time defaults from the start time; pick one only if empty.
      await t.scrollTo(find.text('Getting ready at'), inLast: true);
      if (find.text('Pick a time').evaluate().isNotEmpty) {
        await t.tap(find.text('Pick a time'));
        await t.tap(find.text('OK'));
      }
      await t.scrollTo(find.text('Save').last, inLast: true);
      await t.tap(find.text('Save').last);

      await t.tap(find.textContaining('Send request to'));
      await t.waitFor(find.text('View booking'), timeout: 30);
      await t.tap(find.text('Back to Home'));
    });

    await t.step('Client signs out', () => t.signOutFromAnywhere());

    // ------------------------------------------------ 6. artist replies
    await t.step('Artist: sees the request with the right area and sends an offer', () async {
      await t.signIn(demoArtistEmail);
      await t.waitFor(find.textContaining(clientName), timeout: 40);
      // The request card shows the area only, not the whole "Area · street" address.
      expect(find.textContaining('12 Abu El Feda St'), findsNothing);
      expect(find.textContaining('· North Coast'), findsWidgets);
      await t.tap(find.textContaining(clientName).first);
      await t.waitFor(find.text('Send offer'));
      // Header: date, time and the area; the full address is in the details.
      expect(find.textContaining(RegExp(r'PM · North Coast$')), findsOneWidget);
      await t.tap(find.text('Send offer'));
      await t.confirmIfAsked();
      // Back on Requests: the request moved from New to Upcoming as an offer.
      await t.waitFor(find.text('Upcoming'), timeout: 30);
      await t.tap(find.text('Upcoming'));
      await t.waitFor(find.textContaining(clientName), timeout: 20);
      await t.tap(find.textContaining(clientName).first);
      // Booking page (the list cards also say "Offer sent").
      await t.waitFor(find.text('Waiting for the client to accept.'), timeout: 30);
    });

    await t.step('Artist: messages the client', () async {
      await t.tap(find.byTooltip('Chat'));
      await t.waitFor(find.textContaining('Message $clientName'));
      await tester.enterText(find.byType(TextField).last, 'Hi Nour, see you then 💕');
      await t.tap(find.byTooltip('Send'));
      await t.waitFor(find.text('Hi Nour, see you then 💕'));
      await t.back();
    });

    await t.step('Artist signs out', () => t.signOutFromAnywhere());

    // ------------------------------------------------ 7. client pays
    await t.step('Client: accepts the offer and pays the deposit with a card', () async {
      await t.signIn(clientEmail);
      await t.tab('Bookings');
      await t.waitFor(find.textContaining(demoArtistName), timeout: 30);
      await t.tap(find.textContaining(demoArtistName).first);
      await t.waitFor(find.textContaining('sent an offer'), timeout: 30);
      await t.tap(find.textContaining('Accept & pay'));
      await t.waitFor(find.text('Pay deposit'));

      await tester.enterText(find.widgetWithText(TextFormField, 'Name on card'), clientName);
      await tester.enterText(find.widgetWithText(TextFormField, 'Card number'), '4242424242424242');
      await tester.enterText(find.widgetWithText(TextFormField, 'Expiry'), '1229');
      await tester.enterText(find.widgetWithText(TextFormField, 'CVV'), '123');
      await t.settle();
      // The card formats like a real card.
      expect(find.text('4242 4242 4242 4242'), findsOneWidget);
      expect(find.text('12/29'), findsOneWidget);

      await t.tap(find.textContaining('and confirm'));
      await t.waitFor(find.text('CHECK-IN CODE'), timeout: 30);
      expect(find.text('Confirmed · deposit paid'), findsOneWidget);
      // 20% of EGP 9,000 (EGP 6,500 offer + EGP 2,500 North Coast travel).
      await t.scrollTo(find.text('Deposit paid'));
      expect(find.text('EGP 1,800'), findsOneWidget);
      expect(find.text('EGP 7,200'), findsOneWidget);
      await t.scrollUpToTop();
    });

    await t.step('Client: reads the artist message and replies', () async {
      await t.tap(find.byTooltip('Chat'));
      await t.waitFor(find.text('Hi Nour, see you then 💕'), timeout: 30);
      await tester.enterText(find.byType(TextField).last, 'Thank you!');
      await t.tap(find.byTooltip('Send'));
      await t.waitFor(find.text('Thank you!'));
      await t.back();
    });

    // ------------------------------------------------ 8. Arabic mode
    await t.step('Arabic: tabs, dates and numbers are all Arabic', () async {
      await t.tab('Profile');
      await t.waitFor(find.text('Language'));
      expect(find.text('Profile'), findsWidgets, reason: 'serif page title');
      await t.tap(find.text('ع'));
      await t.waitFor(find.text('حسابي'));
      await t.tab('الرئيسية');
      await t.waitFor(find.text('مناسبتك الجاية'), timeout: 20);
      final card = find.ancestor(of: find.text('مناسبتك الجاية'), matching: find.byType(Card)).evaluate().isEmpty
          ? find.ancestor(of: find.text('مناسبتك الجاية'), matching: find.byType(Material)).first
          : find.ancestor(of: find.text('مناسبتك الجاية'), matching: find.byType(Card)).first;
      for (final e in find.descendant(of: card, matching: find.byType(Text)).evaluate()) {
        final s = (e.widget as Text).data ?? '';
        // Names typed in English may keep their own characters; numbers may not.
        final numbers = s.replaceAll(RegExp(r'[A-Za-z][A-Za-z0-9]*'), '');
        expect(numbers, isNot(contains(_latinDigit)), reason: 'Arabic mode shows "$s"');
      }
      await t.scrollTo(find.text('الأعلى تقييماً'));
      expect(find.text('المقترحين'), findsOneWidget);
      await t.tab('حسابي');
      await t.tap(find.text('EN'));
      await t.waitFor(find.text('Language'));
    });

    await t.step('Client signs out', () => t.signOutFromAnywhere());

    // ------------------------------------------------ 9. wrong password
    await t.step('Sign in with a wrong password shows an error and stays', () async {
      if (find.textContaining('Welcome back', findRichText: true).evaluate().isEmpty) await t.tap(find.text('Sign in').first);
      await t.waitFor(find.widgetWithText(TextFormField, 'Email'));
      await tester.enterText(find.widgetWithText(TextFormField, 'Email'), clientEmail);
      await tester.enterText(find.widgetWithText(TextFormField, 'Password'), 'wrong-password');
      await t.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await t.waitFor(find.byType(SnackBar), timeout: 20);
      expect(find.text('Top artists'), findsNothing);
    });

    // Summary for the run log.
    debugPrint('E2E: ${t.passed.length} steps passed');
    for (final s in t.passed) {
      debugPrint('  ✓ $s');
    }
  }, timeout: const Timeout(Duration(minutes: 15)));
}

/// Small helpers that wait for the real app (network, animations) instead of
/// pumpAndSettle, which never settles while spinners and streams run.
class _Driver {
  _Driver(this.tester);
  final WidgetTester tester;
  final passed = <String>[];

  Future<void> step(String name, Future<void> Function() body) async {
    debugPrint('E2E ▶ $name');
    await body();
    passed.add(name);
  }

  Future<void> settle([int ms = 600]) async {
    for (var i = 0; i < ms ~/ 100; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> waitFor(Finder f, {int timeout = 15}) async {
    final end = DateTime.now().add(Duration(seconds: timeout));
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 200));
      if (_found(f)) return;
      // The one-time permissions explainer can show up at any point.
      if (_onPermissions) {
        await tester.tap(find.text('Continue').last, warnIfMissed: false);
        await settle();
      }
    }
    String what;
    try {
      what = '$f';
    } on StateError {
      what = 'a widget';
    }
    throw TestFailure('Timed out after ${timeout}s waiting for $what\nOn screen: ${screenText()}');
  }

  /// .first / .last finders throw while nothing matches yet.
  bool _found(Finder f) {
    try {
      return f.evaluate().isNotEmpty;
    } on StateError {
      return false;
    }
  }

  bool get _onPermissions =>
      find.text('Notifications').evaluate().isNotEmpty &&
      find.text('Camera').evaluate().isNotEmpty &&
      find.text('Continue').evaluate().isNotEmpty;

  /// Every text on screen, for failure messages.
  String screenText() => find
      .byType(Text)
      .evaluate()
      .map((e) => (e.widget as Text).data ?? (e.widget as Text).textSpan?.toPlainText() ?? '')
      .where((s) => s.trim().isNotEmpty)
      .take(60)
      .join(' | ');

  Future<void> tap(Finder f) async {
    await waitFor(f);
    final target = f.first;
    await tester.ensureVisible(target);
    await settle(300);
    await tester.tap(target, warnIfMissed: false);
    await settle();
  }

  /// Scrolls the page (or, with [inLast], the top-most sheet) until [f] shows.
  Future<void> scrollTo(Finder f, {bool inLast = false}) async {
    final scrollable = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
    for (var i = 0; i < 30 && f.hitTestable().evaluate().isEmpty; i++) {
      await tester.drag(inLast ? scrollable.last : scrollable.first, const Offset(0, -300), warnIfMissed: false);
      await settle(300);
    }
    await waitFor(f);
    await tester.ensureVisible(f.first);
    await settle(300);
  }

  Future<void> scrollUpToTop() async {
    for (var i = 0; i < 10; i++) {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 600), warnIfMissed: false);
      await settle(200);
    }
  }

  Future<void> tab(String label) async {
    // Full-screen pages (booking, chat) hide the tab bar: go back to it.
    for (var i = 0; i < 5 && find.byType(NavigationBar).evaluate().isEmpty; i++) {
      await tester.binding.handlePopRoute();
      await settle(800);
    }
    final nav = find.byType(NavigationBar).evaluate().isNotEmpty
        ? find.byType(NavigationBar)
        : find.byType(NavigationRail);
    await tap(find.descendant(of: nav, matching: find.text(label)));
  }

  Future<void> back() async {
    final b = find.byType(BackButton).evaluate().isNotEmpty
        ? find.byType(BackButton)
        : find.byTooltip('Back');
    if (b.evaluate().isNotEmpty) {
      await tap(b);
    } else {
      await tester.binding.handlePopRoute(); // the phone's Back
      await settle();
    }
  }

  Future<void> fillSignUp({required String name, required String email, required String phone}) async {
    final nameField = find.byWidgetPredicate((w) =>
        w is TextField &&
        (w.decoration?.labelText == 'Full name' || w.decoration?.labelText == 'Name or brand name'));
    await tester.enterText(nameField, name);
    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), email);
    final phoneField = find.widgetWithText(TextFormField, 'Phone number');
    if (phoneField.evaluate().isNotEmpty) await tester.enterText(phoneField, phone);
    await tester.enterText(find.widgetWithText(TextFormField, 'Password'), password);
    await tester.enterText(find.widgetWithText(TextFormField, 'Confirm password'), password);
    await settle();
    await tester.ensureVisible(find.text('Create account'));
  }

  /// The one-time permissions explainer, if this device has not seen it.
  Future<void> passPermissions() async {
    final end = DateTime.now().add(const Duration(seconds: 30));
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 300));
      if (find.text('Notifications').evaluate().isNotEmpty && find.text('Continue').evaluate().isNotEmpty) {
        await tap(find.text('Continue'));
        return;
      }
      if (find.byType(NavigationBar).evaluate().isNotEmpty) return;
      if (find.textContaining('studio', findRichText: true).evaluate().isNotEmpty) return;
    }
  }

  Future<void> signIn(String email) async {
    await waitFor(_signedOut, timeout: 20);
    if (!_onSignIn) await tap(find.text('Sign in').first);
    await waitFor(find.widgetWithText(TextFormField, 'Email'));
    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), email);
    await tester.enterText(find.widgetWithText(TextFormField, 'Password'), password);
    await tap(find.widgetWithText(FilledButton, 'Sign in'));
    await passPermissions();
    await waitFor(find.byType(NavigationBar), timeout: 40);
  }

  Future<void> signOutFromAnywhere() async {
    if (find.byType(NavigationBar).evaluate().isEmpty) {
      // Studio setup has no tab bar: leave through its own sign out / back.
      for (var i = 0; i < 4 && find.byType(NavigationBar).evaluate().isEmpty; i++) {
        if (find.text('Sign out').evaluate().isNotEmpty) break;
        // Studio setup: its back arrow signs an unfinished artist out.
        // Any other full-screen page: back to the tabs.
        final studioSetup = find.textContaining('studio', findRichText: true).evaluate().isNotEmpty &&
            find.byType(NavigationBar).evaluate().isEmpty &&
            find.text('Offers').evaluate().isEmpty;
        final back = find.byIcon(Icons.arrow_back_ios_new_rounded);
        final backTip = find.byTooltip('Back');
        if (studioSetup && back.evaluate().isNotEmpty) {
          await tap(back);
          break;
        } else if (backTip.evaluate().isNotEmpty) {
          await tap(backTip.first);
        } else if (back.evaluate().isNotEmpty) {
          await tap(back.first);
        } else {
          await tester.binding.handlePopRoute(); // the phone's Back
          await settle(1000);
        }
      }
    }
    if (find.byType(NavigationBar).evaluate().isNotEmpty) {
      await tab('Profile');
      await scrollTo(find.text('Sign out'));
      await tap(find.text('Sign out'));
    } else if (find.text('Sign out').evaluate().isNotEmpty) {
      await tap(find.text('Sign out'));
    }
    await confirmIfAsked();
    await waitFor(_signedOut, timeout: 20);
  }

  /// Signed out: Welcome, or Sign in ("Welcome back.").
  Finder get _signedOut => find.byWidgetPredicate((w) {
        if (w is! Text) return false;
        final s = w.data ?? w.textSpan?.toPlainText() ?? '';
        return s == 'Find my artist' || s.startsWith('Welcome back');
      });

  bool get _onSignIn => find.textContaining('Welcome back', findRichText: true).evaluate().isNotEmpty;

  /// To Welcome from either signed-out screen.
  Future<void> toWelcome() async {
    await waitFor(_signedOut, timeout: 20);
    if (find.text('Find my artist').evaluate().isEmpty) {
      await tap(find.text('Create an account'));
    }
    await waitFor(find.text('Find my artist'));
  }

  Future<void> signOutIfNeeded() async {
    await settle(3000);
    for (var i = 0; i < 40; i++) {
      if (_signedOut.evaluate().isNotEmpty) break;
      if (find.byType(NavigationBar).evaluate().isNotEmpty) break;
      await tester.pump(const Duration(milliseconds: 250));
    }
    if (find.byType(NavigationBar).evaluate().isNotEmpty) await signOutFromAnywhere();
    await toWelcome();
  }

  /// Taps the confirm button of a dialog, if one opened.
  Future<void> confirmIfAsked() async {
    await settle();
    final dialog = find.byType(AlertDialog);
    if (dialog.evaluate().isEmpty) return;
    final confirm = find.descendant(of: dialog, matching: find.byType(FilledButton));
    if (confirm.evaluate().isNotEmpty) await tap(confirm.last);
  }
}
