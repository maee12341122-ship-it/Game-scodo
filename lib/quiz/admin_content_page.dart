import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/maydan_theme.dart';

class AdminContentPage extends StatefulWidget {
  const AdminContentPage({required this.cloudReady, super.key});
  final bool cloudReady;

  @override
  State<AdminContentPage> createState() => _AdminContentPageState();
}

class _AdminContentPageState extends State<AdminContentPage> {
  bool _loading = true;
  bool _working = false;
  String? _error;
  String? _role;
  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _questions = [];

  bool get _canReview =>
      _role == 'super_admin' || _role == 'content_reviewer';

  bool get _canCreate =>
      _role == 'super_admin' || _role == 'content_manager';

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    if (!widget.cloudReady) {
      setState(() {
        _loading = false;
        _error = 'قاعدة المسابقات غير موصولة بعد. هذه الشاشة تحتاج بيئة Supabase مطبّقًا عليها ترحيل مِيدان.';
      });
      return;
    }

    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) {
        setState(() {
          _loading = false;
          _error = 'سجّل الدخول بحساب إداري للوصول إلى لوحة المحتوى.';
        });
        return;
      }

      final roleRow = await client
          .from('quiz_admin_roles')
          .select('role')
          .eq('user_id', user.id)
          .maybeSingle();

      if (roleRow == null) {
        setState(() {
          _loading = false;
          _error = 'لا توجد صلاحية إدارية لهذا الحساب.';
        });
        return;
      }

      final categoryRows = await client
          .from('quiz_categories')
          .select('category_id,title_ar,sort_order')
          .eq('is_active', true)
          .order('sort_order');

      final questionRows = await client
          .from('quiz_questions')
          .select('question_id,question_code,category_id,question_ar,content_status,difficulty,created_at,created_by')
          .order('created_at', ascending: false)
          .limit(80);

      if (!mounted) return;
      setState(() {
        _role = roleRow['role'] as String?;
        _categories = List<Map<String, dynamic>>.from(categoryRows);
        _questions = List<Map<String, dynamic>>.from(questionRows);
        _loading = false;
        _error = null;
      });
    } on PostgrestException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = _messageFor(error.message);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'تعذر تحميل لوحة المحتوى. تحقق من إعدادات المشروع وصلاحيات قاعدة البيانات.';
      });
    }
  }

  String _messageFor(String message) {
    final value = message.toLowerCase();
    if (value.contains('relation') || value.contains('does not exist')) {
      return 'جداول مِيدان غير موجودة في قاعدة البيانات. طبّق ترحيلات مِيدان على بيئة تطوير أولًا.';
    }
    if (value.contains('permission') || value.contains('policy')) {
      return 'حسابك لا يملك صلاحية الوصول إلى هذا الجزء.';
    }
    return 'تعذر تحميل المحتوى. راجع إعدادات قاعدة البيانات.';
  }

  Future<void> _openQuestionEditor() async {
    if (!_canCreate || _categories.isEmpty) return;
    final code = TextEditingController();
    final prompt = TextEditingController();
    final explanation = TextEditingController();
    final sourceTitle = TextEditingController();
    final sourceUrl = TextEditingController();
    final publisher = TextEditingController();
    final options = List.generate(4, (_) => TextEditingController());
    var categoryId = _categories.first['category_id'] as String;
    var difficulty = 1;
    var correctKey = 'A';

    final created = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('إضافة سؤال جديد'),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: code,
                    decoration: const InputDecoration(
                      labelText: 'رمز السؤال الفريد',
                      hintText: 'sports_00041',
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: categoryId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'الفئة'),
                    items: _categories.map((item) {
                      return DropdownMenuItem<String>(
                        value: item['category_id'] as String,
                        child: Text(item['title_ar'] as String),
                      );
                    }).toList(),
                    onChanged: (value) {
                      if (value != null) setDialogState(() => categoryId = value);
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: prompt,
                    minLines: 2,
                    maxLines: 4,
                    decoration: const InputDecoration(labelText: 'نص السؤال'),
                  ),
                  const SizedBox(height: 10),
                  RadioGroup<String>(
                    groupValue: correctKey,
                    onChanged: (value) {
                      if (value != null) {
                        setDialogState(() => correctKey = value);
                      }
                    },
                    child: Column(
                      children: List.generate(4, (index) {
                        final key = String.fromCharCode(65 + index);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: options[index],
                                  decoration: InputDecoration(labelText: 'الخيار ' + key),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Radio<String>(value: key),
                            ],
                          ),
                        );
                      }),
                    ),
                  ),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      'حدد الدائرة بجانب الإجابة الصحيحة.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int>(
                    initialValue: difficulty,
                    decoration: const InputDecoration(labelText: 'مستوى الصعوبة'),
                    items: const [
                      DropdownMenuItem(value: 1, child: Text('سهل')),
                      DropdownMenuItem(value: 2, child: Text('متوسط')),
                      DropdownMenuItem(value: 3, child: Text('صعب')),
                      DropdownMenuItem(value: 4, child: Text('خبير')),
                    ],
                    onChanged: (value) {
                      if (value != null) setDialogState(() => difficulty = value);
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: explanation,
                    minLines: 2,
                    maxLines: 3,
                    decoration: const InputDecoration(labelText: 'شرح الإجابة'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: sourceTitle,
                    decoration: const InputDecoration(labelText: 'اسم المصدر'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: sourceUrl,
                    keyboardType: TextInputType.url,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(labelText: 'رابط المصدر HTTPS'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: publisher,
                    decoration: const InputDecoration(labelText: 'الناشر (اختياري)'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () async {
                final labels = options.map((item) => item.text.trim()).toList();
                if (code.text.trim().isEmpty ||
                    prompt.text.trim().length < 8 ||
                    labels.any((item) => item.isEmpty) ||
                    sourceTitle.text.trim().isEmpty ||
                    !sourceUrl.text.trim().startsWith('https://')) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('أكمل الحقول وتأكد من رابط المصدر.')),
                  );
                  return;
                }

                try {
                  await Supabase.instance.client.rpc<dynamic>(
                    'admin_create_quiz_question',
                    params: {
                      'p_question_code': code.text.trim(),
                      'p_category_id': categoryId,
                      'p_question_ar': prompt.text.trim(),
                      'p_options': List.generate(
                        4,
                        (index) => {
                          'key': String.fromCharCode(65 + index),
                          'label': labels[index],
                        },
                      ),
                      'p_correct_option_key': correctKey,
                      'p_difficulty': difficulty,
                      'p_explanation_ar': explanation.text.trim(),
                      'p_source_title': sourceTitle.text.trim(),
                      'p_source_url': sourceUrl.text.trim(),
                      'p_publisher': publisher.text.trim(),
                    },
                  );
                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext, true);
                  }
                } catch (_) {
                  if (!dialogContext.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('لم يُحفظ السؤال. تحقق من الرمز الفريد وصلاحية المحتوى.')),
                  );
                }
              },
              child: const Text('حفظ كمسودة'),
            ),
          ],
        ),
      ),
    );

    code.dispose();
    prompt.dispose();
    explanation.dispose();
    sourceTitle.dispose();
    sourceUrl.dispose();
    publisher.dispose();
    for (final item in options) {
      item.dispose();
    }
    if (created == true) await _load();
  }

  Future<void> _review(Map<String, dynamic> item, String decision) async {
    await _runAction(
      'admin_review_quiz_question',
      {
        'p_question_id': item['question_id'],
        'p_decision': decision,
        'p_notes': '',
      },
    );
  }

  Future<void> _publish(Map<String, dynamic> item) async {
    await _runAction(
      'admin_publish_quiz_question',
      {'p_question_id': item['question_id']},
    );
  }

  Future<void> _runAction(String name, Map<String, dynamic> params) async {
    if (_working) return;
    setState(() => _working = true);
    try {
      await Supabase.instance.client.rpc<dynamic>(name, params: params);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم تحديث حالة السؤال.')),
      );
      await _load();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لم تنجح العملية. راجع صلاحيات الدور وحالة السؤال.')),
      );
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('إدارة المحتوى'),
        actions: [
          IconButton(
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      floatingActionButton: _canCreate
          ? FloatingActionButton.extended(
              onPressed: _working ? null : _openQuestionEditor,
              backgroundColor: MaydanColors.ink,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: const Text('إضافة سؤال'),
            )
          : null,
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? _StateMessage(message: _error!, onRetry: _load)
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(18, 8, 18, 90),
                      children: [
                        Container(
                          padding: const EdgeInsets.all(17),
                          decoration: BoxDecoration(
                            color: MaydanColors.ink,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.fact_check_outlined,
                                color: MaydanColors.yellow,
                                size: 29,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'سير مراجعة الأسئلة',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'دورك: ' + (_role ?? '') +
                                          ' · ' + _questions.length.toString() +
                                          ' سؤالًا في آخر قائمة',
                                      style: const TextStyle(
                                        color: Color(0xFFD4DAE5),
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          'الأسئلة الأخيرة',
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        const SizedBox(height: 10),
                        if (_questions.isEmpty)
                          const _StateMessage(
                            message: 'لا توجد أسئلة حتى الآن. أضف السؤال الأول بمصدر موثوق.',
                          ),
                        ..._questions.map(_questionCard),
                      ],
                    ),
                  ),
      ),
    );
  }

  Widget _questionCard(Map<String, dynamic> item) {
    final status = item['content_status'] as String? ?? 'draft';
    final category = _categories.cast<Map<String, dynamic>?>().firstWhere(
          (value) => value?['category_id'] == item['category_id'],
          orElse: () => null,
        );
    final categoryName = category?['title_ar'] as String? ?? 'فئة غير معروفة';
    final authoredByMe =
        item['created_by'] == Supabase.instance.client.auth.currentUser?.id;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: MaydanColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  categoryName,
                  style: const TextStyle(
                    color: MaydanColors.coral,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                status,
                style: const TextStyle(
                  color: MaydanColors.muted,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            item['question_ar'] as String? ?? '',
            style: const TextStyle(
              color: MaydanColors.ink,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            (item['question_code'] ?? '').toString() +
                ' · مستوى ' + (item['difficulty'] ?? '').toString(),
            style: const TextStyle(color: MaydanColors.muted, fontSize: 10),
          ),
          if (_canReview && status == 'draft' && authoredByMe) ...[
            const SizedBox(height: 9),
            const Text(
              'هذا السؤال من إنشائك. يجب أن يراجعه مستخدم آخر قبل اعتماده.',
              style: TextStyle(
                color: MaydanColors.muted,
                fontSize: 11,
                height: 1.4,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (_canReview && status == 'draft' && !authoredByMe) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _working ? null : () => _review(item, 'needs_changes'),
                    child: const Text('يحتاج تعديل'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed: _working ? null : () => _review(item, 'approved'),
                    child: const Text('اعتماد'),
                  ),
                ),
              ],
            ),
          ],
          if (_canReview && status == 'approved') ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _working ? null : () => _publish(item),
                child: const Text('نشر السؤال'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StateMessage extends StatelessWidget {
  const _StateMessage({required this.message, this.onRetry});
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 38, horizontal: 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.info_outline_rounded, color: MaydanColors.muted, size: 34),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: MaydanColors.muted,
                  fontWeight: FontWeight.w600,
                ),
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 14),
            OutlinedButton(onPressed: onRetry, child: const Text('إعادة المحاولة')),
          ],
        ],
      ),
    );
  }
}
