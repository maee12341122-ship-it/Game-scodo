import 'dart:convert';
import 'dart:io';

import '../lib/features/games/content/battleships_stage_generator.dart';
import '../lib/features/games/content/futoshiki_stage_generator.dart';
import '../lib/features/games/content/kakuro_stage_generator.dart';
import '../lib/features/games/content/laser_lab_stage_generator.dart';
import '../lib/features/games/content/memory_match_stage_generator.dart';
import '../lib/features/games/content/nonogram_stage_generator.dart';
import '../lib/features/games/content/rush_hour_stage_generator.dart';
import '../lib/features/games/content/shikaku_stage_generator.dart';
import '../lib/features/games/content/skyscrapers_stage_generator.dart';
import '../lib/features/games/content/sokoban_stage_generator.dart';
import '../lib/features/games/content/sudoku_stage_generator.dart';
import '../lib/features/games/content/tangram_stage_generator.dart';

const _difficultyOrder = <String>[
  'beginner',
  'easy',
  'medium',
  'advanced',
  'expert',
];
const _expectedDifficultyCount = 100;
const _expectedPackSize = 500;
const _forbiddenPublicKeys = <String>{
  'solution',
  'solutionreference',
  'solutionkey',
  'solutionmoves',
  'solutionpath',
  'solutionpushes',
  'solutionboard',
  'solvedboard',
  'answer',
  'answerkey',
  'correctanswer',
  'placements',
  'winningmoves',
  'winningpath',
  'correctpath',
  'targetlayout',
};

void main(List<String> arguments) {
  final strictDifficulty = arguments.contains('--strict-difficulty');
  final jsonArgument = arguments.where((arg) => arg.startsWith('--json='));
  final jsonPath =
      jsonArgument.isEmpty ? null : jsonArgument.first.substring('--json='.length);

  if (jsonPath != null && jsonPath.trim().isEmpty) {
    stderr.writeln('The --json option needs a non-empty output path.');
    exitCode = 64;
    return;
  }

  final packs = <_StagePack>[
    _fromStages(
      'sudoku',
      const SudokuStageGenerator().generatePack(),
      stageNumber: (stage) => stage.stageNumber,
      stageId: (stage) => stage.stageId,
      difficulty: (stage) => stage.difficulty,
      seed: (stage) => stage.seed,
      publicPayload: (stage) => stage.toPublicPayload(),
    ),
    _fromStages(
      'nonogram',
      const NonogramStageGenerator().generatePack(),
      stageNumber: (stage) => stage.stageNumber,
      stageId: (stage) => stage.stageId,
      difficulty: (stage) => stage.difficulty,
      seed: (stage) => stage.seed,
      publicPayload: (stage) => stage.toPublicPayload(),
    ),
    _fromStages(
      'kakuro',
      const KakuroStageGenerator().generatePack(),
      stageNumber: (stage) => stage.stageNumber,
      stageId: (stage) => stage.stageId,
      difficulty: (stage) => stage.difficulty,
      seed: (stage) => stage.seed,
      publicPayload: (stage) => stage.toPublicPayload(),
    ),
    _fromStages(
      'futoshiki',
      const FutoshikiStageGenerator().generatePack(),
      stageNumber: (stage) => stage.stageNumber,
      stageId: (stage) => stage.stageId,
      difficulty: (stage) => stage.difficulty,
      seed: (stage) => stage.seed,
      publicPayload: (stage) => stage.toPublicPayload(),
    ),
    _fromStages(
      'shikaku',
      const ShikakuStageGenerator().generatePack(),
      stageNumber: (stage) => stage.stageNumber,
      stageId: (stage) => stage.stageId,
      difficulty: (stage) => stage.difficulty,
      seed: (stage) => stage.seed,
      publicPayload: (stage) => stage.toPublicPayload(),
    ),
    _fromStages(
      'battleships',
      const BattleshipsStageGenerator().generatePack(),
      stageNumber: (stage) => stage.stageNumber,
      stageId: (stage) => stage.stageId,
      difficulty: (stage) => stage.difficulty,
      seed: (stage) => stage.seed,
      publicPayload: (stage) => stage.toPublicPayload(),
    ),
    _fromStages(
      'skyscrapers',
      const SkyscrapersStageGenerator().generatePack(),
      stageNumber: (stage) => stage.stageNumber,
      stageId: (stage) => stage.stageId,
      difficulty: (stage) => stage.difficulty,
      seed: (stage) => stage.seed,
      publicPayload: (stage) => stage.toPublicPayload(),
    ),
    _fromStages(
      'sokoban',
      const SokobanStageGenerator().generatePack(),
      stageNumber: (stage) => stage.stageNumber,
      stageId: (stage) => stage.stageId,
      difficulty: (stage) => stage.difficulty,
      seed: (stage) => stage.seed,
      publicPayload: (stage) => stage.toPublicPayload(),
    ),
    _fromStages(
      'rush_hour',
      const RushHourStageGenerator().generatePack(),
      stageNumber: (stage) => stage.stageNumber,
      stageId: (stage) => stage.stageId,
      difficulty: (stage) => stage.difficulty,
      seed: (stage) => stage.seed,
      publicPayload: (stage) => stage.toPublicPayload(),
    ),
    _fromStages(
      'laser_lab',
      const LaserLabStageGenerator().generatePack(),
      stageNumber: (stage) => stage.stageNumber,
      stageId: (stage) => stage.stageId,
      difficulty: (stage) => stage.difficulty,
      seed: (stage) => stage.seed,
      publicPayload: (stage) => stage.toPublicPayload(),
    ),
    _fromStages(
      'tangram',
      const TangramStageGenerator().generatePack(),
      stageNumber: (stage) => stage.stageNumber,
      stageId: (stage) => stage.stageId,
      difficulty: (stage) => stage.difficulty,
      seed: (stage) => stage.seed,
      publicPayload: (stage) => stage.toPublicPayload(),
    ),
    _fromStages(
      'memory_match',
      const MemoryMatchStageGenerator().generatePack(),
      stageNumber: (stage) => stage.stageNumber,
      stageId: (stage) => stage.stageId,
      difficulty: (stage) => stage.difficulty,
      seed: (stage) => stage.seed,
      publicPayload: (stage) => stage.toPublicPayload(),
    ),
  ];

  final reports = packs.map(_auditPack).toList(growable: false);
  final errorCount =
      reports.fold<int>(0, (sum, item) => sum + item.errors.length);
  final warningCount =
      reports.fold<int>(0, (sum, item) => sum + item.warnings.length);
  final generatedCount =
      reports.fold<int>(0, (sum, item) => sum + item.stageCount);
  final report = <String, Object?>{
    'generated_at': DateTime.now().toUtc().toIso8601String(),
    'expected_games': 12,
    'expected_stages_per_game': _expectedPackSize,
    'generated_stages': generatedCount,
    'errors': errorCount,
    'warnings': warningCount,
    'strict_difficulty': strictDifficulty,
    'status': errorCount > 0
        ? 'fail'
        : warningCount > 0
            ? 'warn'
            : 'pass',
    'packs': reports.map((item) => item.toJson()).toList(),
  };

  stdout.writeln('MIND ORBIT — generated stage-pack audit');
  stdout.writeln('Status: ' + report['status'].toString());
  stdout.writeln('Games: ' + reports.length.toString() + '/12');
  stdout.writeln('Generated stages: ' + generatedCount.toString() + '/6000');
  stdout.writeln('Structural errors: ' + errorCount.toString());
  stdout.writeln('Difficulty warnings: ' + warningCount.toString());
  stdout.writeln('');
  stdout.writeln(
    '| Game | Stages | Unique payloads | Beginner | Easy | Medium | Advanced | Expert |',
  );
  stdout.writeln('|---|---:|---:|---:|---:|---:|---:|---:|');
  for (final item in reports) {
    stdout.writeln(
      '| ' + item.gameId +
      ' | ' + item.stageCount.toString() +
      ' | ' + item.uniquePayloads.toString() +
      ' | ' + (item.difficultyCounts['beginner'] ?? 0).toString() +
      ' | ' + (item.difficultyCounts['easy'] ?? 0).toString() +
      ' | ' + (item.difficultyCounts['medium'] ?? 0).toString() +
      ' | ' + (item.difficultyCounts['advanced'] ?? 0).toString() +
      ' | ' + (item.difficultyCounts['expert'] ?? 0).toString() +
      ' |',
    );
    for (final issue in item.errors) {
      stderr.writeln('ERROR ' + item.gameId + ': ' + issue);
    }
    for (final warning in item.warnings) {
      stderr.writeln('WARNING ' + item.gameId + ': ' + warning);
    }
  }

  if (jsonPath != null) {
    final output = File(jsonPath);
    output.parent.createSync(recursive: true);
    output.writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(report),
    );
    stdout.writeln('');
    stdout.writeln('JSON report: ' + output.path);
  }

  if (errorCount > 0 || (strictDifficulty && warningCount > 0)) {
    exitCode = 1;
  }
}

_StagePack _fromStages<T>(
  String gameId,
  List<T> stages, {
  required int Function(T) stageNumber,
  required String Function(T) stageId,
  required String Function(T) difficulty,
  required int Function(T) seed,
  required Map<String, Object?> Function(T) publicPayload,
}) {
  return _StagePack(
    gameId,
    stages
        .map(
          (stage) => _AuditStage(
            stageNumber: stageNumber(stage),
            stageId: stageId(stage),
            difficulty: difficulty(stage).toLowerCase(),
            seed: seed(stage),
            publicPayload: publicPayload(stage),
          ),
        )
        .toList(growable: false),
  );
}

_StagePackReport _auditPack(_StagePack pack) {
  final errors = <String>[];
  final warnings = <String>[];
  final stages = pack.stages;
  final stageNumbers = stages.map((stage) => stage.stageNumber).toSet();
  final stageIds = stages.map((stage) => stage.stageId).toList();
  final seeds = stages.map((stage) => stage.seed).toList();
  final payloadSignatures = <String>[];
  final difficultyCounts = <String, int>{};
  var emptyPayloads = 0;
  var publicSolutionLeaks = 0;
  var invalidPayloads = 0;

  if (stages.length != _expectedPackSize) {
    errors.add(
      'Expected ' + _expectedPackSize.toString() +
      ' stages, found ' + stages.length.toString() + '.',
    );
  }
  if (stageNumbers.length != stages.length ||
      !List<int>.generate(_expectedPackSize, (index) => index + 1)
          .every(stageNumbers.contains)) {
    errors.add('Stage numbers must cover 1 through 500 once.');
  }
  if (stageIds.toSet().length != stageIds.length ||
      stageIds.any((id) => id.trim().isEmpty)) {
    errors.add('Stage IDs must be non-empty and unique.');
  }
  if (seeds.toSet().length != seeds.length) {
    errors.add('Stage seeds must be unique within the pack.');
  }

  for (final stage in stages) {
    difficultyCounts.update(
      stage.difficulty,
      (count) => count + 1,
      ifAbsent: () => 1,
    );
    if (stage.publicPayload.isEmpty) emptyPayloads++;
    if (_containsForbiddenPublicKey(stage.publicPayload)) {
      publicSolutionLeaks++;
    }
    try {
      payloadSignatures.add(
        jsonEncode(_canonicalize(stage.publicPayload)),
      );
    } on Object catch (error) {
      invalidPayloads++;
      errors.add(
        'Stage ' + stage.stageId +
        ' has a non-JSON public payload: ' + error.toString(),
      );
    }
  }

  if (emptyPayloads > 0) {
    errors.add(emptyPayloads.toString() + ' stages have empty public payloads.');
  }
  if (publicSolutionLeaks > 0) {
    errors.add(
      publicSolutionLeaks.toString() +
      ' public payloads contain answer/solution keys.',
    );
  }
  if (invalidPayloads > 0) {
    errors.add(
      invalidPayloads.toString() +
      ' public payloads are not JSON serializable.',
    );
  }

  final uniquePayloads = payloadSignatures.toSet().length;
  if (uniquePayloads != stages.length) {
    errors.add(
      'Found ' + (stages.length - uniquePayloads).toString() +
      ' duplicate public payload(s).',
    );
  }

  for (final difficulty in _difficultyOrder) {
    final actual = difficultyCounts[difficulty] ?? 0;
    if (actual != _expectedDifficultyCount) {
      warnings.add(
        difficulty + ' has ' + actual.toString() +
        ' stages; expected ' + _expectedDifficultyCount.toString() + '.',
      );
    }
  }
  final unexpectedDifficulties = difficultyCounts.keys
      .where((key) => !_difficultyOrder.contains(key))
      .toList()
    ..sort();
  if (unexpectedDifficulties.isNotEmpty) {
    warnings.add(
      'Unexpected difficulty labels: ' +
      unexpectedDifficulties.join(', ') + '.',
    );
  }

  return _StagePackReport(
    gameId: pack.gameId,
    stageCount: stages.length,
    uniquePayloads: uniquePayloads,
    difficultyCounts: difficultyCounts,
    errors: errors,
    warnings: warnings,
    emptyPayloads: emptyPayloads,
    publicSolutionLeaks: publicSolutionLeaks,
    invalidPayloads: invalidPayloads,
  );
}

bool _containsForbiddenPublicKey(Object? value) {
  if (value is Map) {
    for (final entry in value.entries) {
      final normalizedKey = entry.key
          .toString()
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]'), '');
      if (_forbiddenPublicKeys.contains(normalizedKey) ||
          _containsForbiddenPublicKey(entry.value)) {
        return true;
      }
    }
  } else if (value is Iterable) {
    for (final item in value) {
      if (_containsForbiddenPublicKey(item)) return true;
    }
  }
  return false;
}

Object? _canonicalize(Object? value) {
  if (value is Map) {
    final keys = value.keys.map((key) => key.toString()).toList()..sort();
    return <String, Object?>{
      for (final key in keys) key: _canonicalize(value[key]),
    };
  }
  if (value is Iterable) {
    return value.map(_canonicalize).toList(growable: false);
  }
  return value;
}

class _StagePack {
  const _StagePack(this.gameId, this.stages);

  final String gameId;
  final List<_AuditStage> stages;
}

class _AuditStage {
  const _AuditStage({
    required this.stageNumber,
    required this.stageId,
    required this.difficulty,
    required this.seed,
    required this.publicPayload,
  });

  final int stageNumber;
  final String stageId;
  final String difficulty;
  final int seed;
  final Map<String, Object?> publicPayload;
}

class _StagePackReport {
  const _StagePackReport({
    required this.gameId,
    required this.stageCount,
    required this.uniquePayloads,
    required this.difficultyCounts,
    required this.errors,
    required this.warnings,
    required this.emptyPayloads,
    required this.publicSolutionLeaks,
    required this.invalidPayloads,
  });

  final String gameId;
  final int stageCount;
  final int uniquePayloads;
  final Map<String, int> difficultyCounts;
  final List<String> errors;
  final List<String> warnings;
  final int emptyPayloads;
  final int publicSolutionLeaks;
  final int invalidPayloads;

  Map<String, Object?> toJson() => <String, Object?>{
        'game_id': gameId,
        'stage_count': stageCount,
        'unique_public_payloads': uniquePayloads,
        'difficulty_counts': difficultyCounts,
        'empty_payloads': emptyPayloads,
        'public_solution_leaks': publicSolutionLeaks,
        'invalid_payloads': invalidPayloads,
        'errors': errors,
        'warnings': warnings,
        'structural_status': errors.isEmpty ? 'pass' : 'fail',
        'difficulty_status': warnings.isEmpty ? 'pass' : 'warn',
      };
}
