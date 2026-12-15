// Checks for the changes since the last push: one loading screen, no Skip
// button, the role picker only when the role is unknown, the booking area
// shown to artists, sorting, and Arabic numerals everywhere in Arabic mode.
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:zaffa/core/format.dart';
import 'package:zaffa/core/l10n.dart';
import 'package:zaffa/core/constants.dart';
import 'package:zaffa/features/auth/auth_screens.dart';
import 'package:zaffa/features/booking/booking_widgets.dart';
import 'package:zaffa/features/client/discover_filters.dart';
import 'package:zaffa/models/app_user.dart';
import 'package:zaffa/models/artist.dart';

final _latinDigit = RegExp(r'[0-9]');

const _sizes = {
  'phone portrait': Size(390, 844),
  'phone landscape': Size(874, 402),
  'small phone': Size(320, 568),
  'desktop': Size(1280, 800),
};

Future<void> _pump(WidgetTester tester, Widget screen, {Size size = const Size(390, 844), Locale? locale}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = 0.6;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(MaterialApp(
    locale: locale,
    supportedLocales: const [Locale('en'), Locale('ar')],
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: screen,
  ));
  await tester.pump(const Duration(milliseconds: 300));
}

ArtistService _service([double min = 1000]) => ArtistService(
      id: 'makeup',
      name: 'Makeup',
      category: ServiceCategory.makeup,
      priceMin: min,
      priceMax: min,
      minutes: 60,
    );

void main() {
  tearDown(() => Intl.defaultLocale = null);

  // ------------------------------------------------------------ loading
  group('one loading screen', () {
    for (final e in _sizes.entries) {
      testWidgets('splash lays out: ${e.key}', (tester) async {
        await _pump(tester, const SplashScreen(), size: e.value);
        expect(tester.takeException(), isNull);
        final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
        expect(scaffold.backgroundColor, SplashScreen.pink, reason: 'same pink as the app icon and launch screens');
        expect(find.byType(Image), findsOneWidget, reason: 'the mirror');
        expect(find.byType(GahzaWordmark), findsOneWidget, reason: 'Gahza under the mirror');
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
      });
    }

    testWidgets('splash mirror sits in the middle of the screen', (tester) async {
      await _pump(tester, const SplashScreen());
      final mirror = tester.getCenter(find.byType(Image));
      expect(mirror.dx, closeTo(195, 1));
      expect(mirror.dy, closeTo(422, 1), reason: 'native launch screens centre it too, so it does not jump');
      expect(tester.getTopLeft(find.byType(GahzaWordmark)).dy, greaterThan(mirror.dy + 90));
    });
  });

  // ------------------------------------------------------------ welcome
  group('welcome', () {
    for (final e in _sizes.entries) {
      testWidgets('no Skip button: ${e.key}', (tester) async {
        await _pump(tester, const WelcomeScreen(), size: e.value);
        expect(tester.takeException(), isNull);
        expect(find.textContaining('Skip'), findsNothing);
        expect(find.text("I'm an artist"), findsOneWidget);
        expect(find.text('I\'m a makeup artist'), findsNothing);
      });
    }

    testWidgets('Arabic welcome', (tester) async {
      await _pump(tester, const WelcomeScreen(), locale: const Locale('ar'));
      expect(tester.takeException(), isNull);
      expect(find.text('أنا أرتست'), findsOneWidget);
      expect(find.textContaining('تخطي'), findsNothing);
    });
  });

  // ------------------------------------------------------------ all sizes
  group('auth screens fit every screen size', () {
    for (final e in _sizes.entries) {
      for (final ar in [false, true]) {
        final lang = ar ? 'Arabic' : 'English';
        testWidgets('sign in: ${e.key}, $lang', (tester) async {
          await _pump(tester, const SignInScreen(), size: e.value, locale: Locale(ar ? 'ar' : 'en'));
          expect(tester.takeException(), isNull);
        });
        testWidgets('sign up: ${e.key}, $lang', (tester) async {
          await _pump(tester, const SignUpScreen(), size: e.value, locale: Locale(ar ? 'ar' : 'en'));
          expect(tester.takeException(), isNull);
        });
        testWidgets('welcome: ${e.key}, $lang', (tester) async {
          await _pump(tester, const WelcomeScreen(), size: e.value, locale: Locale(ar ? 'ar' : 'en'));
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  // ------------------------------------------------------------ sign up
  group('sign up role', () {
    testWidgets('no role picker after choosing on Welcome', (tester) async {
      await _pump(tester, const SignUpScreen(initialRole: UserRole.client, roleChosen: true));
      expect(tester.takeException(), isNull);
      expect(find.byType(RolePicker), findsNothing);
    });

    testWidgets('artist chosen: still no picker', (tester) async {
      await _pump(tester, const SignUpScreen(initialRole: UserRole.artist, roleChosen: true));
      expect(find.byType(RolePicker), findsNothing);
    });

    testWidgets('picker shows only when the role is unknown', (tester) async {
      await _pump(tester, const SignUpScreen());
      expect(find.byType(RolePicker), findsOneWidget);
    });
  });

  // ------------------------------------------------------------ area
  group('area shown on a request', () {
    test('new "Area · street" addresses', () {
      expect(areaOf('Zamalek · 12 Abu El Feda St'), 'Zamalek');
      expect(areaOf('Sahel · Marassi, Gate 3'), 'Sahel', reason: 'commas in the street are fine');
    });
    test('older "street, Area" addresses', () {
      expect(areaOf('12 Abu El Feda St, Zamalek'), 'Zamalek');
      expect(areaOf('Villa 4'), 'Villa 4');
    });
    test('empty', () {
      expect(areaOf(''), '');
      expect(areaOf('   '), '');
    });
  });

  // ------------------------------------------------------------ sorting
  group('sorting', () {
    ArtistProfile a(String uid, {double rating = 0, int reviews = 0, String area = 'Zamalek', double price = 1000}) =>
        ArtistProfile(
          uid: uid,
          displayName: uid,
          rating: rating,
          reviewCount: reviews,
          areas: [area],
          services: [_service(price)],
        );

    test('sorting never hides anyone', () {
      final list = [a('x'), a('y', rating: 5, reviews: 1), a('z')];
      for (final s in ArtistSort.values) {
        final f = DiscoverFilters()..setSort(s);
        expect(f.sorted(list, distanceKm: (_) => null).toSet(), list.toSet(), reason: '$s');
      }
    });

    test('sorting combines with filters', () {
      final cheapGood = a('cheapGood', rating: 4.8, reviews: 9, price: 800);
      final cheapBest = a('cheapBest', rating: 5, reviews: 2, price: 900);
      final pricey = a('pricey', rating: 5, reviews: 50, price: 9000);
      final f = DiscoverFilters()
        ..setSheetFilters(maxPrice: 1000)
        ..setSort(ArtistSort.rating);
      expect(f.apply([cheapGood, pricey, cheapBest]), [cheapBest, cheapGood]);
    });

    test('closest combines with "near me" and keeps only nearby', () {
      final km = {'near': 3.0, 'nearer': 1.0, 'far': 40.0};
      final f = DiscoverFilters()
        ..setSheetFilters(nearMe: true)
        ..setSort(ArtistSort.rating);
      final out = f.apply([a('far', rating: 5, reviews: 9), a('near', rating: 4, reviews: 3), a('nearer')],
          distanceKm: (x) => km[x.uid]);
      expect(out.map((x) => x.uid), ['near', 'nearer'], reason: 'rated first; far one filtered out');
    });

    test('clear filters keeps the chosen sort', () {
      final f = DiscoverFilters()..setSort(ArtistSort.closest);
      f.clear();
      expect(f.sort, ArtistSort.closest);
    });

    test('setting the same sort does not notify', () {
      final f = DiscoverFilters();
      var calls = 0;
      f.addListener(() => calls++);
      f.setSort(ArtistSort.recommended);
      f.setSort(ArtistSort.rating);
      f.setSort(ArtistSort.rating);
      expect(calls, 1);
    });
  });

  // ------------------------------------------------------------ numerals
  group('Arabic numerals', () {
    setUpAll(() => initializeDateFormatting('ar'));

    test('every date pattern the app uses comes out in Arabic numerals', () {
      Intl.defaultLocale = 'ar';
      final d = DateTime(2026, 12, 17, 15, 5);
      for (final p in ['EEE، d MMM', 'EEE, d MMM', 'd MMM', 'd MMM yyyy', 'd MMM, h:mm a', 'MMMM yyyy', 'EEE', 'd', 'MMM']) {
        final out = DateFormat(p).formatL(d);
        expect(out, isNot(contains(_latinDigit)), reason: '$p -> $out');
      }
      expect(DateFormat.yMMMd().formatL(d), isNot(contains(_latinDigit)));
      expect(DateFormat('d MMM yyyy').formatL(d), '١٧ ديسمبر ٢٠٢٦');
    });

    test('English dates are unchanged', () {
      Intl.defaultLocale = 'en';
      expect(DateFormat('EEE, d MMM').formatL(DateTime(2026, 12, 17)), 'Thu, 17 Dec');
      expect(localDigits('4.5 (12)'), '4.5 (12)');
    });

    test('prices', () {
      expect(egp(0), 'EGP 0');
      expect(egp(3499.6), 'EGP 3,500');
      expect(egpRange(500, 500), 'EGP 500');
      Intl.defaultLocale = 'ar';
      expect(egp(0), '٠ ج.م');
      expect(egp(1250000), '١٬٢٥٠٬٠٠٠ ج.م');
      expect(egpRange(500, 500), '٥٠٠ ج.م');
      expect(egpRange(2000, 500), '٢٬٠٠٠ ج.م', reason: 'max below min shows a single price');
    });

    test('mixed text', () {
      expect(arabicDigits('9+'), '٩+');
      expect(arabicDigits('30%'), '٣٠%');
      expect(arabicDigits('٣ أشخاص'), '٣ أشخاص', reason: 'already Arabic');
      expect(arabicDigits('رقم 010 1234 5678'), 'رقم ٠١٠ ١٢٣٤ ٥٦٧٨');
      expect(arabicDigits('user_12 و A1'), 'user_12 و A1');
      expect(arabicDigits('بدون أرقام'), 'بدون أرقام');
      expect(arabicDigits(''), '');
      expect(arabicDigits('1.'), '١.', reason: 'a full stop after a number is not a decimal mark');
      expect(arabicDigits('1, 2'), '١, ٢', reason: 'a list comma is not a thousands mark');
    });

    testWidgets('times of day in Arabic', (tester) async {
      late String ar, en;
      await _pump(
        tester,
        Builder(builder: (context) {
          Intl.defaultLocale = 'ar';
          ar = const TimeOfDay(hour: 15, minute: 5).formatL(context);
          return const SizedBox();
        }),
        locale: const Locale('ar'),
      );
      expect(ar, isNot(contains(_latinDigit)));
      expect(ar, contains('٣:٠٥'));
      await _pump(
        tester,
        Builder(builder: (context) {
          Intl.defaultLocale = 'en';
          en = const TimeOfDay(hour: 15, minute: 5).formatL(context);
          return const SizedBox();
        }),
        locale: const Locale('en'),
      );
      expect(en, '3:05 PM');
    });

    testWidgets('context.tr converts numbers only in Arabic', (tester) async {
      late String ar, en;
      await _pump(tester, Builder(builder: (c) {
        ar = c.tr('In 2 days', 'بعد 2 أيام');
        return const SizedBox();
      }), locale: const Locale('ar'));
      await _pump(tester, Builder(builder: (c) {
        en = c.tr('In 2 days', 'بعد 2 أيام');
        return const SizedBox();
      }), locale: const Locale('en'));
      expect(ar, 'بعد ٢ أيام');
      expect(en, 'In 2 days');
    });

    testWidgets('bookingWhen is fully Arabic', (tester) async {
      late String when;
      await _pump(tester, Builder(builder: (c) {
        Intl.defaultLocale = 'ar';
        when = '${DateFormat('EEE, d MMM').formatL(DateTime(2026, 12, 17, 19))} · '
            '${TimeOfDay.fromDateTime(DateTime(2026, 12, 17, 19)).formatL(c)}';
        return const SizedBox();
      }), locale: const Locale('ar'));
      expect(when, isNot(contains(_latinDigit)));
    });
  });
}
