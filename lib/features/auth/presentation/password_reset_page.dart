import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class PasswordResetPage extends StatefulWidget {
  const PasswordResetPage({super.key});

  @override
  State<PasswordResetPage> createState() => _PasswordResetPageState();
}

class _PasswordResetPageState extends State<PasswordResetPage> {
  final formKey = GlobalKey<FormState>();
  final passwordController = TextEditingController();
  final confirmController = TextEditingController();
  bool busy = false;
  bool obscure = true;
  String? message;

  @override
  void dispose() {
    passwordController.dispose();
    confirmController.dispose();
    super.dispose();
  }

  String? validatePassword(String? value) {
    final password = value ?? '';
    if (password.length < 8) return 'كلمة المرور يجب ألا تقل عن 8 أحرف';
    return null;
  }

  String? validateConfirmation(String? value) {
    if (value != passwordController.text) return 'كلمتا المرور غير متطابقتين';
    return null;
  }

  Future<void> updatePassword() async {
    if (busy || !formKey.currentState!.validate()) return;
    if (Supabase.instance.client.auth.currentSession == null) {
      setState(() => message =
          'رابط الاستعادة غير صالح أو انتهت صلاحيته. اطلب رابطاً جديداً.');
      return;
    }

    setState(() { busy = true; message = null; });
    try {
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(password: passwordController.text),
      );
      if (!mounted) return;
      setState(() => message = 'تم تحديث كلمة المرور بنجاح.');
      await Future<void>.delayed(const Duration(milliseconds: 450));
      if (mounted) context.go('/player');
    } catch (_) {
      if (mounted) {
        setState(() => message =
            'تعذر تحديث كلمة المرور. قد يكون رابط الاستعادة منتهياً؛ اطلب رابطاً جديداً.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('تعيين كلمة مرور جديدة'),
      leading: IconButton(
        onPressed: () => context.go('/account'),
        icon: const Icon(Icons.arrow_back),
        tooltip: 'العودة إلى الحساب',
      ),
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: ListView(
          padding: const EdgeInsets.all(24),
          shrinkWrap: true,
          children: [
            const Icon(Icons.lock_reset, size: 62),
            const SizedBox(height: 12),
            Text(
              'اختر كلمة مرور جديدة لحسابك',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 20),
            Form(
              key: formKey,
              child: Column(children: [
                TextFormField(
                  controller: passwordController,
                  obscureText: obscure,
                  validator: validatePassword,
                  decoration: InputDecoration(
                    labelText: 'كلمة المرور الجديدة',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      onPressed: () => setState(() => obscure = !obscure),
                      icon: Icon(obscure ? Icons.visibility : Icons.visibility_off),
                    ),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: confirmController,
                  obscureText: obscure,
                  validator: validateConfirmation,
                  decoration: const InputDecoration(
                    labelText: 'تأكيد كلمة المرور',
                    prefixIcon: Icon(Icons.lock_reset),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: busy ? null : updatePassword,
                  child: busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('حفظ كلمة المرور'),
                ),
              ]),
            ),
            if (message != null) ...[
              const SizedBox(height: 14),
              Text(message!, textAlign: TextAlign.center),
            ],
          ],
        ),
      ),
    ),
  );
}
