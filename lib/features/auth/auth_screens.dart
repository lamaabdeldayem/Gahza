// lib/features/auth/auth_screens.dart
//
// Splash, welcome, sign-in, sign-up and role selection (requirement B).
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../models/app_user.dart';
import '../../providers/session_provider.dart';
import '../../services/auth_service.dart';
import '../../core/validators.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _Logo(size: 84),
            SizedBox(height: 24),
            SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(strokeWidth: 3),
            ),
          ],
        ),
      ),
    );
  }
}

class _Logo extends StatelessWidget {
  const _Logo({this.size = 64});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset('assets/images/logo.png', width: size, height: size),
        const SizedBox(height: 10),
        Text(
          'Zaffa',
          style: TextStyle(
            fontSize: size * 0.42,
            fontWeight: FontWeight.w900,
            color: Theme.of(context).colorScheme.primary,
            letterSpacing: 0.5,
          ),
        ),
      ],
    );
  }
}

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, c) => SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: c.maxHeight - 48),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const _Logo(size: 96),
                      const SizedBox(height: 16),
                      Text(
                        context.tr(
                          'Book makeup artists and hairstylists for your occasion – at home or at the venue.',
                          'احجزي ميكب أرتست وكوافيرة لمناسبتك – في البيت أو في القاعة.',
                        ),
                        textAlign: TextAlign.center,
                        style: t.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 28),
                      const _Feature(
                        Icons.groups_rounded,
                        'One booking for the whole group',
                        'حجز واحد لكل البنات',
                      ),
                      const _Feature(
                        Icons.auto_awesome,
                        'AI matches your dream look to the right artist',
                        'الذكاء الاصطناعي يلاقيلك الأرتست المناسبة',
                      ),
                      const _Feature(
                        Icons.qr_code_2_rounded,
                        'Live status, chat and QR check-in',
                        'متابعة مباشرة وشات وتسجيل وصول بـ QR',
                      ),
                      const SizedBox(height: 32),
                      FilledButton(
                        onPressed: () => context.push('/sign-up'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                        ),
                        child: Text(
                          context.tr('Create an account', 'إنشاء حساب'),
                        ),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: () => context.push('/sign-in'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                        ),
                        child: Text(
                          context.tr('I already have an account', 'عندي حساب'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Feature extends StatelessWidget {
  const _Feature(this.icon, this.en, this.ar);
  final IconData icon;
  final String en;
  final String ar;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, color: ZColors.gold),
          const SizedBox(width: 12),
          Expanded(child: Text(context.tr(en, ar))),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- sign in
class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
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
      if (mounted) showSnack(context, AuthService.messageFor(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgot() async {
    if (_busy) return;

    if (!Validators.isValidEmail(_email.text)) {
      showSnack(
        context,
        context.trRead('Enter a valid email first.', 'اكتبي إيميل صحيح الأول.'),
        error: true,
      );
      return;
    }

    await _run(() async {
      await AuthService.sendPasswordReset(_email.text.trim());

      if (mounted) {
        showSnack(
          context,
          context.trRead(
            'If an account exists, a reset link will be sent to your email.',
            'لو عندك حساب، هيوصلك لينك لتغيير كلمة السر.',
          ),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return _AuthScaffold(
      title: context.tr('Welcome back', 'أهلاً بيكي تاني'),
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
                  icon: Icon(
                    _obscure ? Icons.visibility : Icons.visibility_off,
                  ),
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
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _busy
                  ? null
                  : () {
                      if (_form.currentState!.validate()) {
                        _run(
                          () => AuthService.signInWithEmail(
                            _email.text,
                            _password.text,
                          ),
                        );
                      }
                    },
              child: _busy
                  ? const _ButtonSpinner()
                  : Text(context.tr('Sign in', 'دخول')),
            ),
            const _OrDivider(),
            _GoogleButton(
              onPressed: _busy
                  ? null
                  : () => _run(AuthService.signInWithGoogle),
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: () => context.pushReplacement('/sign-up'),
              child: Text(
                context.tr("New here? Create an account", 'جديدة؟ اعملي حساب'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- sign up
class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});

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
  UserRole _role = UserRole.client;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _email, _phone, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) {
      return;
    }

    final name = _name.text.trim();
    final email = _email.text.trim();
    final phone = _phone.text.trim();
    final password = _password.text;
    final role = _role;

    final session = context.read<SessionProvider>();

    setState(() => _busy = true);

    try {
      await session.registerWithEmail(
        email: email,
        password: password,
        name: name,
        phone: phone,
        role: role,
      );
    } catch (e) {
      if (mounted) {
        showSnack(context, AuthService.messageFor(e), error: true);
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return _AuthScaffold(
      title: context.tr('Create your account', 'اعملي حسابك'),
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RolePicker(
              value: _role,
              onChanged: (r) => setState(() => _role = r),
            ),
            const SizedBox(height: 18),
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
            TextFormField(
              controller: _phone,
              enabled: !_busy,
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
                  : context.trRead(
                      'Enter a valid Egyptian phone number',
                      'اكتبي رقم موبايل مصري صحيح',
                    ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _password,
              obscureText: true,
              decoration: InputDecoration(
                labelText: context.tr('Password', 'كلمة السر'),
                prefixIcon: const Icon(Icons.lock_outline),
                helperText: context.tr(
                  'At least 8 characters and one number',
                  '٨ حروف على الأقل ورقم واحده',
                ),
              ),
              validator: (v) => Validators.isValidPassword(v)
                  ? null
                  : context.trRead(
                      'Use at least 8 characters and one number',
                      'استخدمي ٨ حروف على الأقل ورقم واحد',
                    ),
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
                  : context.trRead(
                      "Passwords don't match",
                      'كلمتين السر مش زي بعض',
                    ),
            ),
            const SizedBox(height: 22),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const _ButtonSpinner()
                  : Text(context.tr('Sign up', 'تسجيل')),
            ),
            const _OrDivider(),
            _GoogleButton(
              onPressed: _busy
                  ? null
                  : () async {
                      // Google accounts pick their role on the next screen.
                      setState(() => _busy = true);
                      try {
                        await AuthService.signInWithGoogle();
                      } catch (e) {
                        if (context.mounted) {
                          showSnack(
                            context,
                            AuthService.messageFor(e),
                            error: true,
                          );
                        }
                      } finally {
                        if (mounted) setState(() => _busy = false);
                      }
                    },
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: () => context.pushReplacement('/sign-in'),
              child: Text(
                context.tr(
                  'Already have an account? Sign in',
                  'عندك حساب؟ ادخلي',
                ),
              ),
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

  @override
  State<ChooseRoleScreen> createState() => _ChooseRoleScreenState();
}

class _ChooseRoleScreenState extends State<ChooseRoleScreen> {
  UserRole _role = UserRole.client;
  late final TextEditingController _name = TextEditingController(
    text: context.read<User?>()?.displayName ?? '',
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
      title: context.tr('One last step', 'خطوة أخيرة'),
      showBack: false,
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(context.tr('How will you use Zaffa?', 'هتستخدمي زفة إزاي؟')),
            const SizedBox(height: 12),
            RolePicker(
              value: _role,
              onChanged: (r) => setState(() => _role = r),
            ),
            const SizedBox(height: 18),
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

            // New phone number field
            const SizedBox(height: 14),
            TextFormField(
              controller: _phone,
              enabled: !_busy,
              keyboardType: TextInputType.phone,
              maxLength: 11,
              decoration: InputDecoration(
                labelText: context.tr('Phone number', 'رقم الموبايل'),
                hintText: '01XXXXXXXXX',
                prefixIcon: const Icon(Icons.phone_outlined),
                counterText: '',
              ),
              validator: (v) => Validators.isValidPhone(v)
                  ? null
                  : context.trRead(
                      'Enter a valid Egyptian phone number',
                      'اكتبي رقم موبايل مصري صحيح',
                    ),
            ),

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
                      } catch (e) {
                        if (context.mounted) {
                          showSnack(
                            context,
                            AuthService.messageFor(e),
                            error: true,
                          );
                        }
                      } finally {
                        if (mounted) setState(() => _busy = false);
                      }
                    },
              child: _busy
                  ? const _ButtonSpinner()
                  : Text(context.tr('Continue', 'كمّلي')),
            ),
            TextButton(
              onPressed: session.signOut,
              child: Text(
                context.tr('Use another account', 'استخدمي حساب تاني'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Client / artist toggle cards.
class RolePicker extends StatelessWidget {
  const RolePicker({super.key, required this.value, required this.onChanged});
  final UserRole value;
  final ValueChanged<UserRole> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget card(UserRole role, IconData icon, String title, String subtitle) {
      final selected = value == role;
      final scheme = Theme.of(context).colorScheme;
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => onChanged(role),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              color: selected
                  ? scheme.primary.withValues(alpha: 0.10)
                  : scheme.surface,
              border: Border.all(
                color: selected ? scheme.primary : scheme.outlineVariant,
                width: selected ? 2 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: selected ? scheme.primary : null),
                const SizedBox(height: 8),
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).hintColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        card(
          UserRole.client,
          Icons.favorite_rounded,
          context.tr("I'm booking", 'عايزة أحجز'),
          context.tr('For my occasion', 'لمناسبتي'),
        ),
        const SizedBox(width: 12),
        card(
          UserRole.artist,
          Icons.brush_rounded,
          context.tr("I'm an artist", 'أنا أرتست'),
          context.tr('Makeup / hair', 'ميكب / شعر'),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- shared bits
FormFieldValidator<String> _validateEmail(BuildContext context) =>
    (v) => Validators.isValidEmail(v)
    ? null
    : context.trRead('Enter a valid email', 'اكتبي إيميل صحيح');

class _AuthScaffold extends StatelessWidget {
  const _AuthScaffold({
    required this.title,
    required this.child,
    this.showBack = true,
  });
  final String title;
  final Widget child;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(automaticallyImplyLeading: showBack),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 20),
                  child,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OrDivider extends StatelessWidget {
  const _OrDivider();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Row(
        children: [
          const Expanded(child: Divider()),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              context.tr('or', 'أو'),
              style: TextStyle(color: Theme.of(context).hintColor),
            ),
          ),
          const Expanded(child: Divider()),
        ],
      ),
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
      icon: const Text(
        'G',
        style: TextStyle(
          fontWeight: FontWeight.w900,
          fontSize: 18,
          color: Color(0xFF4285F4),
        ),
      ),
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
