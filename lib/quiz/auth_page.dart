import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/maydan_theme.dart';

class AuthPage extends StatefulWidget {
  const AuthPage({required this.cloudReady, super.key});
  final bool cloudReady;

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _displayName = TextEditingController();
  bool _createAccount = false;
  bool _confirmationPending = false;
  bool _busy = false;
  bool _obscure = true;
  String? _message;
  bool _error = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _displayName.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _email.text.trim();
    final password = _password.text;
    if (!email.contains('@') || password.length < 8) {
      setState(() {
        _error = true;
        _message = 'تحقق من البريد الإلكتروني. كلمة المرور يجب ألا تقل عن 8 أحرف.';
      });
      return;
    }

    if (!widget.cloudReady) {
      setState(() {
        _error = true;
        _message = 'خدمة الحسابات غير مهيأة بعد. يمكنك متابعة اللعب كضيف.';
      });
      return;
    }

    setState(() {
      _busy = true;
      _message = null;
    });

    try {
      final client = Supabase.instance.client;
      if (_createAccount) {
        final response = await client.auth.signUp(
          email: email,
          password: password,
          emailRedirectTo: _authRedirect,
          data: {
            if (_displayName.text.trim().isNotEmpty)
              'display_name': _displayName.text.trim(),
          },
        );
        if (response.session == null) {
          if (!mounted) return;
          setState(() {
            _error = false;
            _confirmationPending = true;
            _message = 'تم إنشاء الحساب. افتح رسالة التأكيد في بريدك، ثم سجّل الدخول.';
          });
          return;
        }
      } else {
        await client.auth.signInWithPassword(email: email, password: password);
      }
      if (!mounted) return;
      context.go('/');
    } on AuthException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = true;
        _message = _friendlyError(error.message);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = true;
        _message = 'تعذر إكمال العملية. تحقق من الاتصال وحاول مجددًا.';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String get _authRedirect => kIsWeb
      ? Uri.base.resolve('/').toString()
      : 'maydan://auth';

  String get _recoveryRedirect => kIsWeb
      ? Uri.base.resolve('/account/recovery').toString()
      : 'maydan://auth';

  Future<void> _resendConfirmation() async {
    final email = _email.text.trim();
    if (!widget.cloudReady || email.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await Supabase.instance.client.auth.resend(
        type: OtpType.signup,
        email: email,
        emailRedirectTo: _authRedirect,
      );
      if (!mounted) return;
      setState(() {
        _error = false;
        _confirmationPending = true;
        _message = 'أُرسل رابط تأكيد جديد إن كان الطلب متاحًا. تحقق من بريدك.';
      });
    } on AuthException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = true;
        _message = _friendlyError(error.message);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = true;
        _message = 'تعذر إعادة إرسال الرابط. تحقق من الاتصال وحاول مجددًا.';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _requestPasswordReset() async {
    final email = _email.text.trim();
    if (!widget.cloudReady || !email.contains('@') || _busy) {
      setState(() {
        _error = true;
        _message = 'أدخل بريدك الإلكتروني أولًا.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await Supabase.instance.client.auth.resetPasswordForEmail(
        email,
        redirectTo: _recoveryRedirect,
      );
      if (!mounted) return;
      setState(() {
        _error = false;
        _message = 'إن كان البريد مسجلًا، فسيصلك رابط لإعادة تعيين كلمة المرور.';
      });
    } on AuthException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = true;
        _message = _friendlyError(error.message);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = true;
        _message = 'تعذر إرسال طلب الاستعادة. تحقق من الاتصال وحاول مجددًا.';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _friendlyError(String message) {
    final normalized = message.toLowerCase();
    if (normalized.contains('invalid login credentials')) {
      return 'البريد الإلكتروني أو كلمة المرور غير صحيحة.';
    }
    if (normalized.contains('already registered')) {
      return 'هذا البريد مسجل من قبل. جرّب تسجيل الدخول.';
    }
    if (normalized.contains('password')) {
      return 'كلمة المرور لا تحقق متطلبات الأمان.';
    }
    return 'لم نتمكن من تسجيل الدخول. حاول مرة أخرى.';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_forward_rounded),
        ),
        title: const Text('حساب ميدان'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 30),
          children: [
            Container(
              width: 62,
              height: 62,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: MaydanColors.ink,
                borderRadius: BorderRadius.circular(21),
              ),
              child: const Icon(Icons.bolt_rounded, color: MaydanColors.yellow, size: 34),
            ),
            const SizedBox(height: 22),
            Text(
              _createAccount ? 'انضم إلى ميدان' : 'مرحبًا بعودتك',
              style: Theme.of(context).textTheme.displayMedium?.copyWith(fontSize: 32),
            ),
            const SizedBox(height: 8),
            Text(
              'احفظ نتائجك وشارك في المنافسات العربية من أكثر من جهاز.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: MaydanColors.muted),
            ),
            const SizedBox(height: 25),
            if (_createAccount) ...[
              TextField(
                controller: _displayName,
                textCapitalization: TextCapitalization.words,
                maxLength: 24,
                decoration: const InputDecoration(
                  labelText: 'الاسم المعروض (اختياري)',
                  prefixIcon: Icon(Icons.badge_outlined),
                ),
              ),
              const SizedBox(height: 9),
            ],
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(
                labelText: 'البريد الإلكتروني',
                prefixIcon: Icon(Icons.alternate_email_rounded),
              ),
            ),
            const SizedBox(height: 13),
            TextField(
              controller: _password,
              obscureText: _obscure,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: 'كلمة المرور',
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                suffixIcon: IconButton(
                  onPressed: () => setState(() => _obscure = !_obscure),
                  icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                ),
              ),
            ),
            const SizedBox(height: 17),
            if (!_createAccount)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: _busy ? null : _requestPasswordReset,
                  child: const Text('نسيت كلمة المرور؟'),
                ),
              ),
            if (_createAccount && _confirmationPending)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: _busy ? null : _resendConfirmation,
                  icon: const Icon(Icons.mark_email_unread_outlined),
                  label: const Text('إعادة إرسال رسالة التأكيد'),
                ),
              ),
            if (_message != null)
              Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: _error ? const Color(0xFFFFE9E3) : const Color(0xFFE3F5EE),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  _message!,
                  style: TextStyle(
                    color: _error ? MaydanColors.danger : MaydanColors.success,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            const SizedBox(height: 11),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      width: 21,
                      height: 21,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : Text(_createAccount ? 'إنشاء الحساب' : 'تسجيل الدخول'),
            ),
            TextButton(
              onPressed: _busy
                  ? null
                  : () => setState(() {
                        _createAccount = !_createAccount;
                        _confirmationPending = false;
                        _message = null;
                      }),
              child: Text(
                _createAccount
                    ? 'لديك حساب بالفعل؟ سجّل الدخول'
                    : 'مستخدم جديد؟ أنشئ حسابًا',
              ),
            ),
            OutlinedButton(
              onPressed: () => context.go('/'),
              child: const Text('المتابعة كضيف'),
            ),
          ],
        ),
      ),
    );
  }
}
