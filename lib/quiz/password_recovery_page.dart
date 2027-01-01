import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/maydan_theme.dart';

class PasswordRecoveryPage extends StatefulWidget {
  const PasswordRecoveryPage({super.key});

  @override
  State<PasswordRecoveryPage> createState() => _PasswordRecoveryPageState();
}

class _PasswordRecoveryPageState extends State<PasswordRecoveryPage> {
  final _password = TextEditingController();
  final _confirmPassword = TextEditingController();
  bool _busy = false;
  bool _obscurePassword = true;
  bool _obscureConfirmation = true;
  String? _message;
  bool _error = false;

  @override
  void dispose() {
    _password.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  Future<void> _savePassword() async {
    final password = _password.text;
    if (password.length < 8) {
      _showError('كلمة المرور يجب ألا تقل عن 8 أحرف.');
      return;
    }
    if (password != _confirmPassword.text) {
      _showError('كلمتا المرور غير متطابقتين.');
      return;
    }

    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(password: password),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم تحديث كلمة المرور بنجاح.')),
      );
      context.go('/');
    } on AuthException catch (error) {
      if (!mounted) return;
      _showError(_friendlyError(error.message));
    } catch (_) {
      if (!mounted) return;
      _showError('تعذر تحديث كلمة المرور. افتح رابط الاستعادة مجددًا وحاول.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    setState(() {
      _error = true;
      _message = message;
    });
  }

  String _friendlyError(String message) {
    final value = message.toLowerCase();
    if (value.contains('same password')) {
      return 'اختر كلمة مرور مختلفة عن السابقة.';
    }
    if (value.contains('expired') || value.contains('invalid')) {
      return 'انتهت صلاحية رابط الاستعادة. اطلب رابطًا جديدًا من صفحة الحساب.';
    }
    if (value.contains('password')) {
      return 'كلمة المرور لا تحقق متطلبات الأمان.';
    }
    return 'تعذر تحديث كلمة المرور. حاول مجددًا.';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('تعيين كلمة مرور جديدة'),
        leading: IconButton(
          onPressed: _busy ? null : () => context.go('/account'),
          icon: const Icon(Icons.arrow_forward_rounded),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 24, 22, 32),
          children: [
            Container(
              width: 66,
              height: 66,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: MaydanColors.ink,
                borderRadius: BorderRadius.circular(21),
              ),
              child: const Icon(
                Icons.lock_reset_rounded,
                color: MaydanColors.yellow,
                size: 35,
              ),
            ),
            const SizedBox(height: 22),
            Text(
              'أمّن حسابك من جديد',
              style: Theme.of(context).textTheme.displayMedium?.copyWith(fontSize: 30),
            ),
            const SizedBox(height: 8),
            Text(
              'اختر كلمة مرور جديدة، ثم أكدها لإكمال استعادة حسابك.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: MaydanColors.muted,
                  ),
            ),
            const SizedBox(height: 25),
            TextField(
              controller: _password,
              obscureText: _obscurePassword,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: 'كلمة المرور الجديدة',
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                suffixIcon: IconButton(
                  onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 13),
            TextField(
              controller: _confirmPassword,
              obscureText: _obscureConfirmation,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: 'تأكيد كلمة المرور',
                prefixIcon: const Icon(Icons.verified_user_outlined),
                suffixIcon: IconButton(
                  onPressed: () => setState(
                    () => _obscureConfirmation = !_obscureConfirmation,
                  ),
                  icon: Icon(
                    _obscureConfirmation
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
            ),
            if (_message != null) ...[
              const SizedBox(height: 15),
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
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _busy ? null : _savePassword,
              child: _busy
                  ? const SizedBox(
                      width: 21,
                      height: 21,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('حفظ كلمة المرور الجديدة'),
            ),
          ],
        ),
      ),
    );
  }
}
