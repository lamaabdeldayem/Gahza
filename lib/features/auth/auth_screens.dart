// lib/features/auth/auth_screens.dart
//
// Splash, welcome, sign-in, sign-up and role selection (requirement B).
// The Welcome screen follows the "Gahza – App Design" canvas (01 · Welcome);
// the form screens use the same design system.
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../core/app_routes.dart';
import 'package:provider/provider.dart';

import '../../core/l10n.dart';
import '../../core/layout.dart';
import '../../core/validators.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../models/app_user.dart';
import '../../providers/session_provider.dart';
import '../../services/auth_service.dart';

// ---------------------------------------------------------------- wordmark
/// "Gahza جاهزة" — the brand wordmark used on Splash, Welcome and forms.
class GahzaWordmark extends StatelessWidget {
  const GahzaWordmark({
    super.key,
    this.size = 30,
    this.color = Colors.white,
    this.arabicColor = ZColors.blushOnDark,
  });

  final double size;
  final Color color;
  final Color arabicColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text('Gahza', style: ZType.display(size: size, color: color)),
        SizedBox(width: size * 0.25),
        Text('جاهزة', style: ZType.arabic(size: size * 0.95, color: arabicColor)),
      ],
    );
  }
}

// ------------------------------------------------------------------ splash
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  /// The app icon's pink. The phone's own launch screen (Android
  /// launch_background.xml, iOS LaunchScreen.storyboard, web index.html) is
  /// this colour with the same 180-point mirror in the middle, so this
  /// screen continues it seamlessly and only adds the name underneath.
  static const pink = Color(0xFFC98BA6);

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: pink,
        body: Stack(
          children: [
            Center(
              child: Image.asset('assets/images/splash_mirror.png', width: 180, height: 180),
            ),
            Align(
              alignment: Alignment.center,
              child: Padding(
                padding: const EdgeInsets.only(top: 290),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const GahzaWordmark(
                      size: 40,
                      color: ZColors.aubergine,
                      arabicColor: Colors.white,
                    ),
                    const SizedBox(height: 22),
                    SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: ZColors.aubergine.withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ----------------------------------------------------------------- welcome
class _Slide {
  const _Slide({
    required this.image,
    required this.alignment,
    required this.en,
    required this.ar,
    required this.bodyEn,
    required this.bodyAr,
  });

  final String image;
  final Alignment alignment;

  /// Headline in three parts: normal, *italic pink*, normal.
  final List<String> en;
  final List<String> ar;
  final String bodyEn;
  final String bodyAr;
}

const _slides = [
  _Slide(
    image: 'assets/images/onboarding_1.jpg',
    alignment: Alignment(0, -0.6),
    en: ['Your occasion,\n', 'beautifully', ' booked.'],
    ar: ['مناسبتك\n', 'جاهزة', ' من غير تعب.'],
    bodyEn: 'Trusted makeup artists and hairstylists for weddings, engagements, '
        'katb ketab and every big day — at home or at the venue.',
    bodyAr: 'ميكب أرتستات وكوافيرات موثوقين للفرح والخطوبة وكتب الكتاب وكل مناسبة — في البيت أو في القاعة.',
  ),
  _Slide(
    image: 'assets/images/onboarding_2.jpg',
    alignment: Alignment(0, -0.5),
    en: ['Any look you love,\n', 'matched', ' with AI.'],
    ar: ['أي لوك بتحبيه\n', 'نلاقيه', ' بالذكاء الاصطناعي.'],
    bodyEn: 'Upload a photo for inspiration and Gahza finds the artists who have done it before.',
    bodyAr: 'ارفعي صورة اللوك اللي عاجبك وجاهزة تلاقيلك الأرتستات اللي عملوه قبل كده.',
  ),
  _Slide(
    image: 'assets/images/onboarding_3.jpg',
    alignment: Alignment(0, -0.55),
    en: ['One booking for\n', 'the whole', ' family.'],
    ar: ['حجز واحد\n', 'لكل', ' العيلة.'],
    bodyEn: 'Bride, mum and sisters — each with her own service and time slot, '
        'with live status on the day.',
    bodyAr: 'العروسة والماما والأخوات — كل واحدة بخدمتها وميعادها، ومتابعة مباشرة يوم المناسبة.',
  ),
];

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final _pages = PageController();
  int _index = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  /// Dots, headline, text and the three actions.
  Widget _story(BuildContext context, {required double headlineSize, bool compact = false}) {
    final slide = _slides[_index];
    final arabic = context.isAr;
    final headline = arabic ? slide.ar : slide.en;
    return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _Dots(count: _slides.length, index: _index),
          SizedBox(height: compact ? 14 : 22),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: Column(
              key: ValueKey(_index),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text.rich(
                  TextSpan(
                    style: ZType.display(size: headlineSize, color: Colors.white)
                        .copyWith(height: 1.04, letterSpacing: -0.5),
                    children: [
                      TextSpan(text: headline[0]),
                      TextSpan(
                        text: headline[1],
                        style: ZType.display(
                          size: headlineSize,
                          color: ZColors.pinkLight,
                          italic: true,
                        ).copyWith(height: 1.04, letterSpacing: -0.5),
                      ),
                      TextSpan(text: headline[2]),
                    ],
                  ),
                ),
                SizedBox(height: compact ? 10 : 16),
                Text(
                  arabic ? slide.bodyAr : slide.bodyEn,
                  style: ZType.ui(size: compact ? 14 : 15, color: const Color(0xFFE9DEE6))
                      .copyWith(height: 1.55),
                ),
              ],
            ),
          ),
          SizedBox(height: compact ? 16 : 26),
          FilledButton(
            onPressed: () => context.push('/sign-up?role=client'),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: ZColors.inkOnLight,
            ),
            child: Text(context.tr('Find my artist', 'لاقيلي أرتست')),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: () => context.push('/sign-up?role=artist'),
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.transparent,
              foregroundColor: Colors.white,
              side: const BorderSide(color: Color(0x73FFFFFF)),
            ),
            child: Text(context.tr("I'm an artist", 'أنا أرتست')),
          ),
          const SizedBox(height: 10),
          // Wraps onto two lines on very narrow phones instead of overflowing.
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                context.tr('Already have an account?', 'عندك حساب؟'),
                style: ZType.ui(size: 13, color: const Color(0xFFCDBFCB)),
              ),
              TextButton(
                onPressed: () => context.push('/sign-in'),
                style: TextButton.styleFrom(foregroundColor: Colors.white),
                child: Text(context.tr('Sign in', 'ادخلي')),
              ),
            ],
          ),
        ],
      );
  }

  /// Landscape phones, tablets and the web: photos on the left, the story
  /// on a dark panel on the right (scrolls if the screen is short).
  Widget _wide(BuildContext context) {
    final short = Layout.isShort(context);
    return Scaffold(
      backgroundColor: ZColors.night,
      body: Row(
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                PageView.builder(
                  controller: _pages,
                  itemCount: _slides.length,
                  onPageChanged: (i) => setState(() => _index = i),
                  itemBuilder: (_, i) => Image.asset(
                    _slides[i].image,
                    fit: BoxFit.cover,
                    alignment: _slides[i].alignment,
                    semanticLabel: 'Look by a Gahza artist',
                  ),
                ),
                const IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: [Color(0x001A0F1C), Color(0x001A0F1C), ZColors.night],
                        stops: [0, 0.7, 1],
                      ),
                    ),
                  ),
                ),
                SafeArea(
                  right: false,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Align(
                      alignment: AlignmentDirectional.topStart,
                      child: GahzaWordmark(size: short ? 24 : 30),
                    ),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            width: (MediaQuery.sizeOf(context).width * 0.46).clamp(340.0, 520.0),
            child: SafeArea(
              left: false,
              child: Stack(
                children: [
                  LayoutBuilder(
                    builder: (context, box) => SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(28, short ? 16 : 56, 28, short ? 12 : 20),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: box.maxHeight - (short ? 28 : 76)),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [_story(context, headlineSize: short ? 30 : 40, compact: short)],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (Layout.isWide(context)) return _wide(context);
    final height = MediaQuery.sizeOf(context).height;

    return Scaffold(
      backgroundColor: ZColors.night,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Swipeable real photos.
          PageView.builder(
            controller: _pages,
            itemCount: _slides.length,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (_, i) => Image.asset(
              _slides[i].image,
              fit: BoxFit.cover,
              alignment: _slides[i].alignment,
              semanticLabel: 'Look by a Gahza artist',
            ),
          ),
          // Dark fade so the text is readable (as in the design).
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: height * 0.66,
            child: const IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x001A0F1C), Color(0xC71A0F1C), ZColors.night],
                    stops: [0, 0.38, 0.72],
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: GahzaWordmark(size: 30),
                  ),
                  const Spacer(),
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: _story(context, headlineSize: 44),
                    ),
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

class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.index});
  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            margin: const EdgeInsetsDirectional.only(end: 6),
            width: i == index ? 22 : 8,
            height: 4,
            decoration: BoxDecoration(
              color: i == index ? Colors.white : Colors.white.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------- sign in
class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, this.initialEmail});

  /// Prefilled when sign-up sends an existing account here.
  final String? initialEmail;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.initialEmail);
  final _password = TextEditingController();
  bool _busy = false;
  bool _obscure = true;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      // the router redirects automatically when the session changes
    } catch (e) {
      debugPrint('Sign-in failed: $e');
      if (mounted) showSnack(context, AuthService.messageFor(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgot() async {
    if (_busy) return;
    if (!Validators.isValidEmail(_email.text)) {
      showSnack(context, context.trRead('Enter a valid email first.', 'اكتبي إيميل صحيح الأول.'), error: true);
      return;
    }
    await _run(() async {
      await AuthService.sendPasswordReset(_email.text.trim());
      if (mounted) {
        showSnack(
          context,
          context.trRead('If an account exists, a reset link will be sent to your email.',
              'لو عندك حساب، هيوصلك لينك لتغيير كلمة السر.'),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return _AuthScaffold(
      image: 'assets/images/onboarding_2.jpg',
      title: context.isAr ? const ['أهلاً بيكي ', 'تاني', ''] : const ['Welcome ', 'back', '.'],
      subtitle: context.tr('Sign in to book artists and follow your occasions.',
          'ادخلي عشان تحجزي وتتابعي مناسباتك.'),
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              decoration: InputDecoration(
                labelText: context.tr('Email', 'الإيميل'),
                prefixIcon: const Icon(Icons.mail_outline),
              ),
              validator: _validateEmail(context),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _password,
              obscureText: _obscure,
              autofillHints: const [AutofillHints.password],
              decoration: InputDecoration(
                labelText: context.tr('Password', 'كلمة السر'),
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  tooltip: _obscure
                      ? context.tr('Show password', 'اظهري كلمة السر')
                      : context.tr('Hide password', 'اخفي كلمة السر'),
                  icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
              validator: (v) => (v == null || v.isEmpty)
                  ? context.trRead('Enter your password', 'اكتبي كلمة السر')
                  : null,
            ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                onPressed: _busy ? null : _forgot,
                child: Text(context.tr('Forgot password?', 'نسيتي كلمة السر؟')),
              ),
            ),
            const SizedBox(height: 6),
            FilledButton(
              onPressed: _busy
                  ? null
                  : () {
                      if (_form.currentState!.validate()) {
                        _run(() => AuthService.signInWithEmail(_email.text, _password.text));
                      }
                    },
              child: _busy ? const _ButtonSpinner() : Text(context.tr('Sign in', 'دخول')),
            ),
            const _OrDivider(),
            _GoogleButton(
              onPressed: _busy
                  ? null
                  : () {
                      ChooseRoleScreen.pendingRole = null; // a new account asks
                      _run(AuthService.signInWithGoogle);
                    },
            ),
            const SizedBox(height: 12),
            _SwitchLink(
              text: context.tr('New to Gahza?', 'جديدة على جاهزة؟'),
              action: context.tr('Create an account', 'اعملي حساب'),
              // Back to Welcome, where "Find my artist" / "I'm an artist"
              // decides the role, so sign-up never has to ask it.
              onPressed: () => context.go(AppRoutes.welcome),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- sign up
class SignUpScreen extends StatefulWidget {
  const SignUpScreen({
    super.key,
    this.initialRole = UserRole.client,
    this.roleChosen = false,
  });

  /// "I'm an artist" on Welcome opens this with [UserRole.artist].
  final UserRole initialRole;

  /// True when the role was already picked on Welcome, so the role picker is
  /// hidden instead of asking a second time.
  final bool roleChosen;

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  late UserRole _role = widget.initialRole;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _email, _phone, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    final session = context.read<SessionProvider>();
    setState(() => _busy = true);
    try {
      // Rola's flow: creates the auth user + profile together; the router
      // keeps this screen open until it finishes.
      await session.registerWithEmail(
        email: _email.text.trim(),
        password: _password.text,
        name: _name.text.trim(),
        phone: _phone.text.trim(),
        role: _role,
      );
    } on FirebaseAuthException catch (e) {
      debugPrint('Sign-up failed: $e');
      if (!mounted) return;
      if (e.code == 'email-already-in-use') {
        await _offerSignIn();
      } else {
        showSnack(context, AuthService.messageFor(e), error: true);
      }
    } catch (e) {
      debugPrint('Sign-up failed: $e');
      if (mounted) showSnack(context, AuthService.messageFor(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The email has an account but the password didn't match it.
  Future<void> _offerSignIn() async {
    final email = _email.text.trim();
    final signIn = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('You already have an account', 'عندك حساب بالفعل')),
        content: Text(ctx.tr(
          '$email is already registered. Sign in instead?',
          '$email متسجل قبل كده. تحبي تدخلي بيه؟',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.tr('Cancel', 'إلغاء')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tr('Sign in', 'ادخلي')),
          ),
        ],
      ),
    );
    if (signIn == true && mounted) {
      context.pushReplacement(
        Uri(path: '/sign-in', queryParameters: {'email': email}).toString(),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return _AuthScaffold(
      image: 'assets/images/onboarding_1.jpg',
      title: context.isAr ? const ['يلا نخليكي ', 'جاهزة', '.'] : const ["Let's get you ", 'ready', '.'],
      subtitle: context.tr('Create your account — it takes a minute.',
          'اعملي حسابك — مش هياخد دقيقة.'),
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!widget.roleChosen) ...[
              RolePicker(value: _role, onChanged: (r) => setState(() => _role = r)),
              const SizedBox(height: 18),
            ],
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: _role == UserRole.artist
                    ? context.tr('Name or brand name', 'الاسم أو اسم البراند')
                    : context.tr('Full name', 'الاسم'),
                prefixIcon: const Icon(Icons.person_outline),
              ),
              validator: (v) => (v == null || v.trim().length < 2)
                  ? context.trRead('Enter your name', 'اكتبي اسمك')
                  : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(
                labelText: context.tr('Email', 'الإيميل'),
                prefixIcon: const Icon(Icons.mail_outline),
              ),
              validator: _validateEmail(context),
            ),
            const SizedBox(height: 14),
            _PhoneField(controller: _phone, enabled: !_busy),
            const SizedBox(height: 14),
            TextFormField(
              controller: _password,
              obscureText: true,
              decoration: InputDecoration(
                labelText: context.tr('Password', 'كلمة السر'),
                prefixIcon: const Icon(Icons.lock_outline),
                helperText: context.tr('At least 8 characters and one number', '٨ حروف على الأقل ورقم واحد'),
              ),
              validator: (v) => Validators.isValidPassword(v)
                  ? null
                  : context.trRead('Use at least 8 characters and one number', 'استخدمي ٨ حروف على الأقل ورقم واحد'),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _confirm,
              obscureText: true,
              decoration: InputDecoration(
                labelText: context.tr('Confirm password', 'تأكيد كلمة السر'),
                prefixIcon: const Icon(Icons.lock_outline),
              ),
              validator: (v) => Validators.passwordsMatch(_password.text, v)
                  ? null
                  : context.trRead("Passwords don't match", 'كلمتين السر مش زي بعض'),
            ),
            const SizedBox(height: 22),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy ? const _ButtonSpinner() : Text(context.tr('Create account', 'اعملي الحساب')),
            ),
            const _OrDivider(),
            _GoogleButton(
              onPressed: _busy
                  ? null
                  : () async {
                      // Google accounts finish on the next screen; it skips
                      // the role question when Welcome already answered it.
                      ChooseRoleScreen.pendingRole = widget.roleChosen ? _role : null;
                      setState(() => _busy = true);
                      try {
                        await AuthService.signInWithGoogle();
                      } catch (e) {
                        if (context.mounted) {
                          showSnack(context, AuthService.messageFor(e), error: true);
                        }
                      } finally {
                        if (mounted) setState(() => _busy = false);
                      }
                    },
            ),
            const SizedBox(height: 12),
            _SwitchLink(
              text: context.tr('Already have an account?', 'عندك حساب؟'),
              action: context.tr('Sign in', 'ادخلي'),
              onPressed: () => context.pushReplacement('/sign-in'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shown after the first Google sign-in, before a users/{uid} doc exists.
class ChooseRoleScreen extends StatefulWidget {
  const ChooseRoleScreen({super.key});

  /// The role picked on Welcome before "Continue with Google", so this
  /// screen doesn't ask it again. Null when it wasn't picked yet.
  static UserRole? pendingRole;

  @override
  State<ChooseRoleScreen> createState() => _ChooseRoleScreenState();
}

class _ChooseRoleScreenState extends State<ChooseRoleScreen> {
  final UserRole? _chosen = ChooseRoleScreen.pendingRole;
  late UserRole _role = _chosen ?? UserRole.client;
  late final TextEditingController _name = TextEditingController(
    text: context.read<SessionProvider>().firebaseUser?.displayName ?? '',
  );
  final _phone = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = context.read<SessionProvider>();
    return _AuthScaffold(
      image: 'assets/images/onboarding_3.jpg',
      title: context.isAr ? const ['خطوة ', 'أخيرة', '.'] : const ['One ', 'last', ' step.'],
      subtitle: _chosen == null
          ? context.tr('How will you use Gahza?', 'هتستخدمي جاهزة إزاي؟')
          : context.tr('Just your name and number.', 'بس اسمك ورقمك.'),
      // Signed in but no profile yet: going back means leaving this account.
      onBack: session.signOut,
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_chosen == null) ...[
              RolePicker(value: _role, onChanged: (r) => setState(() => _role = r)),
              const SizedBox(height: 18),
            ],
            TextFormField(
              controller: _name,
              decoration: InputDecoration(
                labelText: context.tr('Name', 'الاسم'),
                prefixIcon: const Icon(Icons.person_outline),
              ),
              validator: (v) => (v == null || v.trim().length < 2)
                  ? context.trRead('Enter your name', 'اكتبي اسمك')
                  : null,
            ),
            const SizedBox(height: 14),
            _PhoneField(controller: _phone, enabled: !_busy),
            const SizedBox(height: 22),
            FilledButton(
              onPressed: _busy
                  ? null
                  : () async {
                      if (!_form.currentState!.validate()) return;
                      setState(() => _busy = true);
                      try {
                        await session.completeProfile(
                          role: _role,
                          name: _name.text.trim(),
                          phone: _phone.text.trim(),
                        );
                        ChooseRoleScreen.pendingRole = null;
                      } catch (e) {
                        debugPrint('Profile setup failed: $e');
                        if (context.mounted) showSnack(context, AuthService.messageFor(e), error: true);
                      } finally {
                        if (mounted) setState(() => _busy = false);
                      }
                    },
              child: _busy ? const _ButtonSpinner() : Text(context.tr('Continue', 'كمّلي')),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: session.signOut,
              child: Text(context.tr('Use another account', 'استخدمي حساب تاني')),
            ),
          ],
        ),
      ),
    );
  }
}

/// Client / artist choice cards.
class RolePicker extends StatelessWidget {
  const RolePicker({super.key, required this.value, required this.onChanged});
  final UserRole value;
  final ValueChanged<UserRole> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    Widget card(UserRole role, IconData icon, String title, String subtitle) {
      final selected = value == role;
      return Expanded(
        child: Semantics(
          selected: selected,
          button: true,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => onChanged(role),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                color: selected ? ZColors.blush : scheme.surface,
                border: Border.all(
                  color: selected ? scheme.primary : scheme.outlineVariant,
                  width: selected ? 1.6 : 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected ? scheme.primary : ZColors.blush,
                    ),
                    child: Icon(icon, size: 20, color: selected ? Colors.white : ZColors.rosewoodDark),
                  ),
                  const SizedBox(height: 10),
                  Text(title,
                      style: ZType.ui(
                        size: 15,
                        weight: FontWeight.w800,
                        color: selected ? ZColors.ink : scheme.onSurface,
                      )),
                  const SizedBox(height: 2),
                  Text(subtitle,
                      style: ZType.ui(
                        size: 12,
                        color: selected ? ZColors.muted : scheme.onSurfaceVariant,
                      )),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        card(UserRole.client, Icons.favorite_rounded, context.tr("I'm booking", 'عايزة أحجز'),
            context.tr('For my occasion', 'لمناسبتي')),
        const SizedBox(width: 12),
        card(UserRole.artist, Icons.brush_rounded, context.tr("I'm an artist", 'أنا أرتست'),
            context.tr('Makeup / hair', 'ميكب / شعر')),
      ],
    );
  }
}

// ---------------------------------------------------------------- shared bits
FormFieldValidator<String> _validateEmail(BuildContext context) => (v) =>
    Validators.isValidEmail(v) ? null : context.trRead('Enter a valid email', 'اكتبي إيميل صحيح');

/// Egyptian mobile number (Rola's validator): 01XXXXXXXXX.
class _PhoneField extends StatelessWidget {
  const _PhoneField({required this.controller, required this.enabled});
  final TextEditingController controller;
  final bool enabled;

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: controller,
        enabled: enabled,
        keyboardType: TextInputType.phone,
        autofillHints: const [AutofillHints.telephoneNumber],
        maxLength: 11,
        decoration: InputDecoration(
          labelText: context.tr('Phone number', 'رقم الموبايل'),
          hintText: '01XXXXXXXXX',
          prefixIcon: const Icon(Icons.phone_outlined),
          counterText: '',
        ),
        validator: (v) => Validators.isValidPhone(v)
            ? null
            : context.trRead('Enter a valid Egyptian phone number', 'اكتبي رقم موبايل مصري صحيح'),
      );
}

/// Form-screen layout of the Gahza design system: a real photo header with an
/// aubergine fade, the wordmark, a white serif title with one pink italic
/// word, and the form on a rounded porcelain sheet over the photo (like the
/// artist profile in the design).
class _AuthScaffold extends StatelessWidget {
  const _AuthScaffold({
    required this.image,
    required this.title,
    required this.child,
    this.subtitle,
    this.onBack,
  });

  final String image;

  /// Title in three parts: normal, *italic pink*, normal.
  final List<String> title;
  final String? subtitle;
  final Widget child;

  /// Replaces the default back action (pop, or go to Welcome).
  final VoidCallback? onBack;

  Widget _backButton(BuildContext context) => IconButton(
        tooltip: context.tr('Back', 'رجوع'),
        onPressed: onBack ?? () => context.canPop() ? context.pop() : context.go('/welcome'),
        style: IconButton.styleFrom(
          backgroundColor: Colors.white.withValues(alpha: 0.92),
          foregroundColor: ZColors.inkOnLight,
          fixedSize: const Size(44, 44),
        ),
        icon: const Icon(Icons.chevron_left),
      );

  Widget _heading(BuildContext context, double size) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(TextSpan(
            style: ZType.display(size: size, color: Colors.white).copyWith(height: 1.05),
            children: [
              TextSpan(text: title[0]),
              TextSpan(
                text: title[1],
                style: ZType.display(size: size, color: ZColors.pinkLight, italic: true).copyWith(height: 1.05),
              ),
              TextSpan(text: title[2]),
            ],
          )),
          if (subtitle != null) ...[
            const SizedBox(height: 6),
            Text(subtitle!, style: ZType.ui(size: 14, color: const Color(0xFFE9DEE6)).copyWith(height: 1.45)),
          ],
        ],
      );

  /// Landscape phones, tablets and the web: photo with the title on the
  /// left, the form on the right.
  Widget _wide(BuildContext context) {
    final t = Theme.of(context);
    final short = Layout.isShort(context);
    return Scaffold(
      body: Row(
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(image, fit: BoxFit.cover, alignment: const Alignment(0, -0.5)),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x553B1D3F), Color(0x993B1D3F), Color(0xF23B1D3F)],
                      stops: [0, 0.45, 1],
                    ),
                  ),
                ),
                SafeArea(
                  right: false,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(16, 8, 24, short ? 20 : 40),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            _backButton(context),
                            const Spacer(),
                            GahzaWordmark(size: short ? 20 : 24, arabicColor: ZColors.pinkLight),
                          ],
                        ),
                        const Spacer(),
                        Padding(
                          padding: const EdgeInsetsDirectional.only(start: 8),
                          child: _heading(context, short ? 30 : 38),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            width: (MediaQuery.sizeOf(context).width * 0.5).clamp(360.0, 560.0),
            child: ColoredBox(
              color: t.scaffoldBackgroundColor,
              child: SafeArea(
                left: false,
                child: LayoutBuilder(
                  builder: (context, box) => SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(28, 20, 28, 20),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: box.maxHeight - 40),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 440),
                          child: child,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (Layout.isWide(context)) return _wide(context);
    final t = Theme.of(context);

    return Scaffold(
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 300,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.asset(image, fit: BoxFit.cover, alignment: const Alignment(0, -0.5)),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x553B1D3F), Color(0x993B1D3F), Color(0xF23B1D3F)],
                        stops: [0, 0.45, 1],
                      ),
                    ),
                  ),
                  SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 24, 48),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              _backButton(context),
                              const Spacer(),
                              const GahzaWordmark(size: 24, arabicColor: ZColors.pinkLight),
                            ],
                          ),
                          const Spacer(),
                          Padding(
                            padding: const EdgeInsetsDirectional.only(start: 8),
                            child: _heading(context, 38),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Transform.translate(
              offset: const Offset(0, -28),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: t.scaffoldBackgroundColor,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                ),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        24,
                        26,
                        24,
                        24 + MediaQuery.paddingOf(context).bottom,
                      ),
                      child: child,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SwitchLink extends StatelessWidget {
  const _SwitchLink({required this.text, required this.action, required this.onPressed});
  final String text;
  final String action;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(text, style: ZType.ui(size: 14, color: Theme.of(context).hintColor)),
        TextButton(onPressed: onPressed, child: Text(action)),
      ],
    );
  }
}

class _OrDivider extends StatelessWidget {
  const _OrDivider();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 18),
      child: Row(children: [
        const Expanded(child: Divider()),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(context.tr('or', 'أو'), style: TextStyle(color: Theme.of(context).hintColor)),
        ),
        const Expanded(child: Divider()),
      ]),
    );
  }
}

class _GoogleButton extends StatelessWidget {
  const _GoogleButton({required this.onPressed});
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: const Text('G',
          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: Color(0xFF4285F4))),
      label: Text(context.tr('Continue with Google', 'كمّلي بجوجل')),
    );
  }
}

class _ButtonSpinner extends StatelessWidget {
  const _ButtonSpinner();

  @override
  Widget build(BuildContext context) => const SizedBox(
        width: 22,
        height: 22,
        child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
      );
}
