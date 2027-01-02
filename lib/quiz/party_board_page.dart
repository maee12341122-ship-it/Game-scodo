import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../core/maydan_theme.dart';
import 'question_bank.dart';
import 'quiz_models.dart';
import 'quiz_offline_database.dart';

class PartyBoardPage extends StatefulWidget {
  const PartyBoardPage({super.key});

  @override
  State<PartyBoardPage> createState() => _PartyBoardPageState();
}

class _PartyBoardPageState extends State<PartyBoardPage> {
  static const _values = [100, 200, 300, 400, 500];
  final Set<String> _used = <String>{};
  final Set<String> _usedQuestionIds = <String>{};
  final List<int> _scores = [0, 0];
  final List<String> _teamNames = ['الفريق الأول', 'الفريق الثاني'];
  int _activeTeam = 0;

  List<QuizCategory> get _boardCategories => QuizQuestionBank.categories;

  @override
  Widget build(BuildContext context) {
    final totalTiles = _boardCategories.length * _values.length;
    final finished = _used.length == totalTiles;
    return Scaffold(
      appBar: AppBar(
        title: const Text('لوحة التحدّي'),
        actions: [
          IconButton(
            tooltip: 'إعادة الجولة',
            onPressed: _resetBoard,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            Material(
              color: MaydanColors.mint,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                onTap: () => context.push('/online'),
                borderRadius: BorderRadius.circular(18),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      const Icon(Icons.public_rounded, color: MaydanColors.ink, size: 25),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('تحدّوا أصحابكم عن بُعد', style: TextStyle(color: MaydanColors.ink, fontWeight: FontWeight.w900)),
                            SizedBox(height: 3),
                            Text('أنشئ غرفة وشارك رمز الدعوة', style: TextStyle(color: MaydanColors.inkSoft, fontSize: 11)),
                          ],
                        ),
                      ),
                      const Icon(Icons.arrow_back_rounded, color: MaydanColors.ink),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 17),
            Text(
              'فريقان، لوحة واحدة، وحماس على كل سؤال.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: MaydanColors.muted),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: _TeamScoreCard(
                    name: _teamNames[0],
                    score: _scores[0],
                    onRename: () => _renameTeam(0),
                    active: _activeTeam == 0 && !finished,
                    color: MaydanColors.blue,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _TeamScoreCard(
                    name: _teamNames[1],
                    score: _scores[1],
                    onRename: () => _renameTeam(1),
                    active: _activeTeam == 1 && !finished,
                    color: MaydanColors.coral,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 17),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: MaydanColors.yellow.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(15),
              ),
              child: Row(
                children: [
                  const Icon(Icons.touch_app_rounded, color: MaydanColors.ink),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      finished
                          ? 'انتهت اللوحة! ' + _winnerLabel()
                          : 'الدور الآن: ' +
                              _teamNames[_activeTeam] +
                              ' — اختر قيمة من اللوحة.',
                      style: const TextStyle(
                        color: MaydanColors.ink,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: _boardCategories.map((category) {
                  return SizedBox(
                    width: 132,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: Column(
                        children: [
                          Container(
                            height: 74,
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: category.color,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(category.icon, color: Colors.white, size: 21),
                                const SizedBox(height: 4),
                                Text(
                                  category.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          ..._values.map((points) {
                            final key = category.id + ':' + points.toString();
                            final used = _used.contains(key);
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: SizedBox(
                                width: double.infinity,
                                height: 53,
                                child: Material(
                                  color: used ? MaydanColors.line : MaydanColors.ink,
                                  borderRadius: BorderRadius.circular(14),
                                  child: InkWell(
                                    onTap: used || finished
                                        ? null
                                        : () => _openQuestion(category, points, key),
                                    borderRadius: BorderRadius.circular(14),
                                    child: Center(
                                      child: Text(
                                        used ? '✓' : points.toString(),
                                        style: TextStyle(
                                          color: used ? MaydanColors.muted : MaydanColors.yellow,
                                          fontWeight: FontWeight.w900,
                                          fontSize: 19,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 17),
            Text('طريقة اللعب', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 5),
            Text(
              'اختاروا الفئات، ثم تناوبوا على اختيار قيمة السؤال. الإجابة الصحيحة تضيف نقاط السؤال إلى رصيد الفريق.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _renameTeam(int index) async {
    var enteredName = _teamNames[index];
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('اسم ' + (index == 0 ? 'الفريق الأول' : 'الفريق الثاني')),
        content: TextFormField(
          initialValue: enteredName,
          autofocus: true,
          maxLength: 24,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            hintText: 'اكتب اسمًا يميز فريقك',
            prefixIcon: Icon(Icons.groups_rounded),
          ),
          onChanged: (value) => enteredName = value,
          onFieldSubmitted: (value) =>
              Navigator.pop(dialogContext, value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, enteredName.trim()),
            child: const Text('حفظ الاسم'),
          ),
        ],
      ),
    );
    final normalized = name?.trim();
    if (normalized == null || normalized.isEmpty || !mounted) return;
    setState(() => _teamNames[index] = normalized);
  }

  Future<void> _openQuestion(
    QuizCategory category,
    int points,
    String key,
  ) async {
    final question = await appOfflineDatabase.drawPartyQuestion(
      categoryId: category.id,
      points: points,
      excludedIds: _usedQuestionIds,
    ) ??
        QuizQuestionBank.partyQuestion(
          category.id,
          points,
          excludedIds: _usedQuestionIds,
        );
    if (question == null) return;
    final correct = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        int? selected;
        return StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: Text(category.title + ' · ' + points.toString() + ' نقطة'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(question.prompt, style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 14),
                ...List.generate(question.options.length, (index) {
                  final isSelected = selected == index;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 7),
                    child: InkWell(
                      onTap: () => setDialogState(() => selected = index),
                      borderRadius: BorderRadius.circular(13),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? category.color.withValues(alpha: 0.15)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(
                            color: isSelected ? category.color : MaydanColors.line,
                          ),
                        ),
                        child: Text(
                          question.options[index],
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: selected == null
                    ? null
                    : () => Navigator.pop(
                          dialogContext,
                          selected == question.correctIndex,
                        ),
                child: const Text('تأكيد الإجابة'),
              ),
            ],
          ),
        );
      },
    );

    if (correct == null || !mounted) return;
    setState(() {
      _used.add(key);
      _usedQuestionIds.add(question.id);
      if (correct) _scores[_activeTeam] += points;
      _activeTeam = 1 - _activeTeam;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          correct
              ? 'إجابة صحيحة! أُضيفت ' + points.toString() + ' نقطة.'
              : 'ليست الإجابة الصحيحة. انتقل الدور للفريق الآخر.',
        ),
        backgroundColor: correct ? MaydanColors.success : MaydanColors.ink,
      ),
    );
    if (_used.length == _boardCategories.length * _values.length) {
      await Future<void>.delayed(const Duration(milliseconds: 350));
      if (mounted) await _showWinner();
    }
  }

  String _winnerLabel() {
    if (_scores[0] == _scores[1]) return 'تعادل جميل بين الفريقين!';
    return _scores[0] > _scores[1]
        ? 'فاز ' + _teamNames[0] + '!'
        : 'فاز ' + _teamNames[1] + '!';
  }

  Future<void> _showWinner() async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.emoji_events_rounded, color: MaydanColors.coral, size: 42),
        title: Text(_winnerLabel()),
        content: Text(
          _teamNames[0] + ': ' + _scores[0].toString() +
              ' نقطة\n' + _teamNames[1] + ': ' + _scores[1].toString() + ' نقطة',
          textAlign: TextAlign.center,
        ),
        actions: [
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              _resetBoard();
            },
            child: const Text('جولة جديدة'),
          ),
        ],
      ),
    );
  }

  void _resetBoard() {
    setState(() {
      _used.clear();
      _usedQuestionIds.clear();
      _scores[0] = 0;
      _scores[1] = 0;
      _activeTeam = 0;
    });
  }
}

class _TeamScoreCard extends StatelessWidget {
  const _TeamScoreCard({
    required this.name,
    required this.score,
    required this.active,
    required this.color,
    required this.onRename,
  });

  final String name;
  final int score;
  final bool active;
  final Color color;
  final VoidCallback onRename;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: active ? color : Colors.white,
        borderRadius: BorderRadius.circular(19),
        border: Border.all(
          color: active ? color : MaydanColors.line,
          width: active ? 2 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: active ? Colors.white : MaydanColors.muted,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'تغيير اسم الفريق',
                visualDensity: VisualDensity.compact,
                onPressed: onRename,
                icon: Icon(
                  Icons.edit_rounded,
                  size: 17,
                  color: active ? Colors.white : MaydanColors.muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 1),
          Text(
            score.toString(),
            style: TextStyle(
              color: active ? Colors.white : MaydanColors.ink,
              fontSize: 27,
              fontWeight: FontWeight.w900,
            ),
          ),
          if (active)
            const Text(
              'دورك الآن',
              style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800),
            ),
        ],
      ),
    );
  }
}
