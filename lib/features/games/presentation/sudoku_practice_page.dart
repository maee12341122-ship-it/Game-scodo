import 'package:flutter/material.dart';

import '../domain/sudoku_engine.dart';

class SudokuPracticePage extends StatefulWidget {
  const SudokuPracticePage({super.key});

  @override
  State<SudokuPracticePage> createState() => _SudokuPracticePageState();
}

class _SudokuPracticePageState extends State<SudokuPracticePage> {
  late final SudokuEngine _engine;
  late final SudokuSession _session;
  int? _selectedRow;
  int? _selectedColumn;
  String _status = '';

  @override
  void initState() {
    super.initState();
    _engine = SudokuEngine();
    final puzzle = SudokuPuzzle(
      size: 4,
      boxRows: 2,
      boxColumns: 2,
      givens: const <List<int>>[
        <int>[1, 0, 0, 4],
        <int>[0, 4, 1, 0],
        <int>[2, 0, 4, 0],
        <int>[0, 3, 0, 1],
      ],
      solution: const <List<int>>[
        <int>[1, 2, 3, 4],
        <int>[3, 4, 1, 2],
        <int>[2, 1, 4, 3],
        <int>[4, 3, 2, 1],
      ],
    );
    _session = _engine.createSession(puzzle);
  }

  void _enter(int value) {
    final row = _selectedRow;
    final column = _selectedColumn;
    if (row == null || column == null) {
      setState(() => _status = 'اختر خلية أولاً');
      return;
    }
    final outcome = _engine.applyMove(_session, SudokuMove(row, column, value));
    setState(() {
      _status = outcome.accepted
          ? 'تم تسجيل الحركة'
          : outcome.message == 'fixed_cell'
              ? 'هذه خلية ثابتة'
              : 'الحركة تخالف قواعد السودوكو';
      final result = _engine.validate(_session);
      if (result.isComplete) _status = 'أحسنت! أكملت اللغز.';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Sudoku 4×4'),
        actions: <Widget>[
          IconButton(
            tooltip: 'تحقق',
            onPressed: () {
              final result = _engine.validate(_session);
              setState(() => _status = result.isComplete
                  ? 'تم الحل بنجاح'
                  : result.isValid
                      ? 'ما زالت هناك خلايا'
                      : 'هناك تعارض في اللوحة');
            },
            icon: const Icon(Icons.check_circle_outline),
          ),
          IconButton(
            tooltip: 'إعادة',
            onPressed: () {
              setState(() {
                for (var row = 0; row < 4; row++) {
                  for (var column = 0; column < 4; column++) {
                    if (_session.puzzle.givens[row][column] == 0) {
                      _session.board[row][column] = 0;
                    }
                  }
                }
                _session.moves = 0;
                _session.errors = 0;
                _status = 'أعيدت المرحلة';
              });
            },
            icon: const Icon(Icons.restart_alt),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Text(
                  'اختر الخلية ثم الرقم المناسب',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 20),
                AspectRatio(
                  aspectRatio: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: Theme.of(context).colorScheme.primary,
                        width: 2,
                      ),
                    ),
                    child: GridView.builder(
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 4,
                      ),
                      itemCount: 16,
                      itemBuilder: (context, index) {
                        final row = index ~/ 4;
                        final column = index % 4;
                        final fixed = _session.puzzle.givens[row][column] != 0;
                        final selected = _selectedRow == row && _selectedColumn == column;
                        final thickRight = column == 1;
                        final thickBottom = row == 1;
                        return InkWell(
                          onTap: fixed ? null : () => setState(() {
                            _selectedRow = row;
                            _selectedColumn = column;
                          }),
                          child: Container(
                            decoration: BoxDecoration(
                              color: selected
                                  ? Theme.of(context).colorScheme.primaryContainer
                                  : null,
                              border: Border(
                                right: BorderSide(
                                  color: Theme.of(context).colorScheme.outline,
                                  width: thickRight ? 2 : 0.5,
                                ),
                                bottom: BorderSide(
                                  color: Theme.of(context).colorScheme.outline,
                                  width: thickBottom ? 2 : 0.5,
                                ),
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              _session.board[row][column] == 0
                                  ? ''
                                  : _session.board[row][column].toString(),
                              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                                    fontWeight: fixed ? FontWeight.bold : FontWeight.normal,
                                  ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: List<Widget>.generate(
                    4,
                    (index) => FilledButton.tonal(
                      onPressed: () => _enter(index + 1),
                      child: Text('${index + 1}'),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(_status, textAlign: TextAlign.center),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
