import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/maydan_theme.dart';
import 'question_bank.dart';
import 'quiz_models.dart';
import 'quiz_local_store.dart';

class QuizPlayPage extends StatefulWidget {
  const QuizPlayPage({required this.config, super.key});
  final QuizRunConfig config;

  @override
  State<QuizPlayPage> createState() => _QuizPlayPageState();
}

class _QuizPlayPageState extends State<QuizPlayPage> {
  static const _secondsPerQuestion = 20;
  late final List<QuizQuestion> _questions;
  final List<QuizAnswerRecord> _records = [];
  Timer? _timer;
  int _index = 0;
  int _secondsLeft = _secondsPerQuestion;
  int _score = 0;
  int? _selectedIndex;
  bool _locked = false;
  DateTime? _startedAt;

  QuizQuestion get _current => _questions[_index];

  @override
  void initState() {
    super.initState();
    final pool = QuizQuestionBank.byCategory(widget.config.categoryId).toList()
      ..shuffle(Random());
    final count = widget.config.questionCount.clamp(1, pool.length).toInt();
    _questions = pool.take(count).toList(growable: false);
    _startedAt = DateTime.now();
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _locked) {
        timer.cancel();
        return;
      }
      if (_secondsLeft <= 1) {
        timer.cancel();
        _submitAnswer(-1);
      } else {
        setState(() => _secondsLeft--);
      }
    });
  }

  void _submitAnswer(int index) {
    if (_locked || !mounted) return;
    _timer?.cancel();
    final correct = index == _current.correctIndex;
    final elapsed = _secondsPerQuestion - _secondsLeft;
    final points = correct ? 100 + max(0, _secondsLeft * 3) : 0;
    setState(() {
      _locked = true;
      _selectedIndex = index;
      if (correct) _score += points;
      _records.add(
        QuizAnswerRecord(
          question: _current,
          selectedIndex: index,
          isCorrect: correct,
          points: points,
          elapsedSeconds: elapsed,
        ),
      );
    });
    Future<void>.delayed(const Duration(milliseconds: 1050), _nextQuestion);
  }

  Future<void> _nextQuestion() async {
    if (!mounted) return;
    if (_index + 1 >= _questions.length) {
      final elapsed = DateTime.now().difference(_startedAt!).inSeconds;
      final result = QuizRunSummary(
        categoryId: widget.config.categoryId,
        answers: List<QuizAnswerRecord>.unmodifiable(_records),
        score: _score,
        elapsedSeconds: elapsed,
      );
      await appLocalStore.recordResult(result);
      if (!mounted) return;
      context.go('/quiz/result', extra: result);
      return;
    }
    setState(() {
      _index++;
      _secondsLeft = _secondsPerQuestion;
      _selectedIndex = null;
      _locked = false;
    });
    _startTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final category = QuizQuestionBank.categoryById(widget.config.categoryId);
    final progress = (_index + 1) / _questions.length;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _confirmExit(context);
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(category.title),
          actions: [
            TextButton(
              onPressed: () => _confirmExit(context),
              child: const Text('إنهاء'),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'السؤال ' + (_index + 1).toString() + ' من ' + _questions.length.toString(),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Row(
                      children: [
                        const Icon(Icons.bolt_rounded, color: MaydanColors.coral, size: 19),
                        const SizedBox(width: 4),
                        Text(
                          _score.toString(),
                          style: const TextStyle(
                            color: MaydanColors.ink,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 7,
                    backgroundColor: MaydanColors.line,
                    color: category.color,
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: _secondsLeft <= 5
                            ? MaydanColors.coral.withOpacity(0.12)
                            : Colors.white,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.timer_outlined,
                            size: 17,
                            color: _secondsLeft <= 5
                                ? MaydanColors.coral
                                : MaydanColors.muted,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '$_secondsLeft ثانية',
                            style: TextStyle(
                              color: _secondsLeft <= 5
                                  ? MaydanColors.coral
                                  : MaydanColors.ink,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '20 ثانية لكل سؤال',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _current.prompt,
                          style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                                fontSize: 26,
                                height: 1.35,
                              ),
                        ),
                        const SizedBox(height: 24),
                        ...List.generate(_current.options.length, (index) {
                          final isCorrect = index == _current.correctIndex;
                          final isSelected = index == _selectedIndex;
                          var background = Colors.white;
                          var border = MaydanColors.line;
                          var foreground = MaydanColors.ink;
                          IconData? trailing;
                          if (_locked && isCorrect) {
                            background = const Color(0xFFE3F5EE);
                            border = MaydanColors.success;
                            foreground = MaydanColors.success;
                            trailing = Icons.check_circle_rounded;
                          } else if (_locked && isSelected && !isCorrect) {
                            background = const Color(0xFFFFE9E3);
                            border = MaydanColors.coral;
                            foreground = MaydanColors.danger;
                            trailing = Icons.cancel_rounded;
                          }

                          return Padding(
                            padding: const EdgeInsets.only(bottom: 11),
                            child: Material(
                              color: background,
                              borderRadius: BorderRadius.circular(18),
                              child: InkWell(
                                onTap: _locked ? null : () => _submitAnswer(index),
                                borderRadius: BorderRadius.circular(18),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 160),
                                  constraints: const BoxConstraints(minHeight: 61),
                                  padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(color: border, width: 1.2),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 31,
                                        height: 31,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: category.color.withOpacity(0.14),
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: Text(
                                          String.fromCharCode(65 + index),
                                          style: TextStyle(
                                            color: category.darkColor,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Text(
                                          _current.options[index],
                                          style: TextStyle(
                                            color: foreground,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 15,
                                          ),
                                        ),
                                      ),
                                      if (trailing != null)
                                        Icon(trailing, color: foreground, size: 21),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                        if (_locked) ...[
                          const SizedBox(height: 5),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: _selectedIndex == _current.correctIndex
                                  ? const Color(0xFFE3F5EE)
                                  : const Color(0xFFFFF2DA),
                              borderRadius: BorderRadius.circular(17),
                            ),
                            child: Text(
                              _current.explanation,
                              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  _locked ? 'تم تسجيل إجابتك' : 'اختر إجابة واحدة فقط',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmExit(BuildContext context) async {
    final shouldExit = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تنهي المسابقة؟'),
        content: const Text('لن تُحتسب هذه الجولة ضمن نتائجك.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('أكمل اللعب'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('إنهاء'),
          ),
        ],
      ),
    );
    if (shouldExit == true && mounted) context.go('/');
  }
}
