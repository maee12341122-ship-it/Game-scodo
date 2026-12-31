import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../core/bootstrap/app_bootstrap.dart';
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
      return 'أدخل بريداً إلكترونياً صحيحاً';
    }
    return null;
  }

  String? _validatePassword(String? value) {
    final password = value ?? '';
    if (password.length < 8) {
      return 'كلمة المرور يجب ألا تقل عن 8 أحرف';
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
              'تم إرسال طلب إنشاء الحساب. راجع بريدك إذا وصلتك رسالة تأكيد.';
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
            ? 'تعذر إنشاء الحساب. تحقق من البيانات والاتصال ثم أعد المحاولة.'
            : 'تعذر تسجيل الدخول. تحقق من البريد وكلمة المرور والاتصال.';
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
            'تم تنفيذ طلب الاستعادة إن كان العنوان مسجلاً. افحص البريد والرسائل غير المرغوبة.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _message = 'تعذر إرسال طلب الاستعادة. تحقق من الاتصال وحاول مجدداً.';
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
      setState(() => _message = 'تعذر إنشاء ملف اللعب المحلي على هذا الجهاز.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cloudReady = AppBootstrap.isSupabaseInitialized;
    return Scaffold(
      appBar: AppBar(
        title: const Text('الحساب'),
        leading: IconButton(
          tooltip: 'العودة',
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
                _isSignUp ? 'إنشاء حساب جديد' : 'تسجيل الدخول',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(
                'يمكنك اللعب كضيف وحفظ تقدمك على هذا الجهاز دون اتصال.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 24),
              if (!cloudReady)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                      'خدمة الحساب السحابي غير مهيأة في هذا البناء. ما زال اللعب المحلي متاحاً.',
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
                        decoration: const InputDecoration(
                          labelText: 'اسم اللاعب',
                          prefixIcon: Icon(Icons.person_outline),
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) {
                          final name = value?.trim() ?? '';
                          if (name.isEmpty || name.length > 32) {
                            return 'أدخل اسماً من 1 إلى 32 حرفاً';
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
                      decoration: const InputDecoration(
                        labelText: 'البريد الإلكتروني',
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
                        labelText: 'كلمة المرور',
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
                    : Text(_isSignUp ? 'إنشاء الحساب' : 'دخول'),
              ),
              if (!_isSignUp)
                TextButton(
                  onPressed: !cloudReady || _busy ? null : _recoverPassword,
                  child: const Text('نسيت كلمة المرور؟'),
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
                      ? 'لديك حساب؟ سجل الدخول'
                      : 'إنشاء حساب جديد',
                ),
              ),
              const Divider(height: 32),
              OutlinedButton.icon(
                onPressed: _busy ? null : _continueAsGuest,
                icon: const Icon(Icons.person_outline),
                label: const Text('المتابعة كضيف على هذا الجهاز'),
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
