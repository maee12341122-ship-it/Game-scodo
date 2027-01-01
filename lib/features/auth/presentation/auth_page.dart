import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/bootstrap/app_bootstrap.dart';
import '../../games/presentation/game_text.dart';
import '../data/auth_repository.dart';
import '../data/local_guest_repository.dart';

class AuthPage extends StatefulWidget {
  const AuthPage({super.key});

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _displayNameController = TextEditingController();
  final _authRepository = AuthRepository();

  bool _isSignUp = false;
  bool _busy = false;
  bool _obscurePassword = true;
  String? _message;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _displayNameController.dispose();
    super.dispose();
  }

  String? _validateEmail(String? value) {
    final email = value?.trim() ?? '';
    if (email.isEmpty || !email.contains('@') || email.startsWith('@')) {
      return gameText(context, 'أدخل بريداً إلكترونياً صحيحاً', 'Enter a valid email address.');
    }
    return null;
  }

  String? _validatePassword(String? value) {
    final password = value ?? '';
    if (password.length < 8) {
      return gameText(context, 'كلمة المرور يجب ألا تقل عن 8 أحرف', 'Password must be at least 8 characters.');
    }
    return null;
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _message = null;
    });

    try {
      if (_isSignUp) {
        await _authRepository.signUp(
          email: _emailController.text,
          password: _passwordController.text,
          displayName: _displayNameController.text,
        );
        if (!mounted) return;
        setState(() {
          _message =
              gameText(context, 'تم إرسال طلب إنشاء الحساب. راجع بريدك إذا وصلتك رسالة تأكيد.', 'Your sign-up request was sent. Check your email for a confirmation message.');
        });
      } else {
        await _authRepository.signIn(
          email: _emailController.text,
          password: _passwordController.text,
        );
        if (!mounted) return;
        context.go('/');
      }
    } catch (_) {
      if (!mounted) return;
      // Do not disclose whether a particular email address is registered.
      setState(() {
        _message = _isSignUp
            ? gameText(context, 'تعذر إنشاء الحساب. تحقق من البيانات والاتصال ثم أعد المحاولة.', 'Could not create the account. Check your details and connection, then try again.')
            : gameText(context, 'تعذر تسجيل الدخول. تحقق من البريد وكلمة المرور والاتصال.', 'Could not sign in. Check your email, password, and connection.');
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _recoverPassword() async {
    final emailError = _validateEmail(_emailController.text);
    if (emailError != null) {
      setState(() => _message = emailError);
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await _authRepository.requestPasswordRecovery(_emailController.text);
      if (!mounted) return;
      setState(() {
        _message =
            gameText(context, 'تم تنفيذ طلب الاستعادة إن كان العنوان مسجلاً. افحص البريد والرسائل غير المرغوبة.', 'If the address is registered, a recovery request has been sent. Check your inbox and spam folder.');
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _message = gameText(context, 'تعذر إرسال طلب الاستعادة. تحقق من الاتصال وحاول مجدداً.', 'Could not send the recovery request. Check your connection and try again.');
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _continueAsGuest() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await LocalGuestRepository(AppBootstrap.database).getOrCreate();
      if (!mounted) return;
      context.go('/');
    } catch (_) {
      if (!mounted) return;
      setState(() => _message = gameText(context, 'تعذر إنشاء ملف اللعب المحلي على هذا الجهاز.', 'Could not create a local player profile on this device.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cloudReady = AppBootstrap.isSupabaseInitialized;
    return Scaffold(
      appBar: AppBar(
        title: Text(gameText(context, 'الحساب', 'Account')),
        leading: IconButton(
          tooltip: gameText(context, 'العودة', 'Back'),
          onPressed: () => context.go('/'),
          icon: const Icon(Icons.arrow_back),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: ListView(
            padding: const EdgeInsets.all(24),
            shrinkWrap: true,
            children: <Widget>[
              Icon(
                Icons.all_inclusive,
                size: 64,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 12),
              Text(
                _isSignUp ? gameText(context, 'إنشاء حساب جديد', 'Create a new account') : gameText(context, 'تسجيل الدخول', 'Sign in'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(
                gameText(context, 'يمكنك اللعب كضيف وحفظ تقدمك على هذا الجهاز دون اتصال.', 'You can play as a guest and save your progress on this device offline.'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 24),
              if (!cloudReady)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      gameText(context, 'خدمة الحساب السحابي غير مهيأة في هذا البناء. ما زال اللعب المحلي متاحاً.', 'Cloud account service is not configured in this build. Local play is still available.'),
                    ),
                  ),
                ),
              Form(
                key: _formKey,
                child: Column(
                  children: <Widget>[
                    if (_isSignUp) ...<Widget>[
                      TextFormField(
                        controller: _displayNameController,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: gameText(context, 'اسم اللاعب', 'Player name'),
                          prefixIcon: Icon(Icons.person_outline),
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) {
                          final name = value?.trim() ?? '';
                          if (name.isEmpty || name.length > 32) {
                            return gameText(context, 'أدخل اسماً من 1 إلى 32 حرفاً', 'Enter a name between 1 and 32 characters.');
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextFormField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autofillHints: const <String>[AutofillHints.email],
                      decoration: InputDecoration(
                        labelText: gameText(context, 'البريد الإلكتروني', 'Email'),
                        prefixIcon: Icon(Icons.mail_outline),
                        border: OutlineInputBorder(),
                      ),
                      validator: _validateEmail,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      autofillHints: _isSignUp
                          ? const <String>[AutofillHints.newPassword]
                          : const <String>[AutofillHints.password],
                      decoration: InputDecoration(
                        labelText: gameText(context, 'كلمة المرور', 'Password'),
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          onPressed: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                        border: const OutlineInputBorder(),
                      ),
                      validator: _validatePassword,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: !cloudReady || _busy ? null : _submit,
                child: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(_isSignUp ? 'إنشاء الحساب' : gameText(context, 'دخول', 'Sign in')),
              ),
              if (!_isSignUp)
                TextButton(
                  onPressed: !cloudReady || _busy ? null : _recoverPassword,
                  child: Text(gameText(context, 'نسيت كلمة المرور؟', 'Forgot password?')),
                ),
              TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                          _isSignUp = !_isSignUp;
                          _message = null;
                        }),
                child: Text(
                  _isSignUp
                      ? gameText(context, 'لديك حساب؟ سجل الدخول', 'Already have an account? Sign in')
                      : gameText(context, 'إنشاء حساب جديد', 'Create a new account'),
                ),
              ),
              const Divider(height: 32),
              OutlinedButton.icon(
                onPressed: _busy ? null : _continueAsGuest,
                icon: const Icon(Icons.person_outline),
                label: Text(gameText(context, 'المتابعة كضيف على هذا الجهاز', 'Continue as a guest on this device')),
              ),
              if (_message != null) ...<Widget>[
                const SizedBox(height: 16),
                Text(
                  _message!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.secondary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
