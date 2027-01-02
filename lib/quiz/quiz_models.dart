import 'package:material_ui/material_ui.dart';

class QuizCategory {
  const QuizCategory({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.darkColor,
    required this.questionCount,
  });

  final String id;
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final Color darkColor;
  final int questionCount;
}

class QuizQuestion {
  const QuizQuestion({
    required this.id,
    required this.categoryId,
    required this.prompt,
    required this.options,
    required this.correctIndex,
    required this.explanation,
    required this.sourceLabel,
    this.difficulty = 1,
    this.sourceUrl,
  });

  final String id;
  final String categoryId;
  final String prompt;
  final List<String> options;
  final int correctIndex;
  final String explanation;
  final String sourceLabel;
  final int difficulty;
  final String? sourceUrl;

  bool get hasValidAnswer =>
      options.length >= 2 && correctIndex >= 0 && correctIndex < options.length;
}

class QuizRunConfig {
  const QuizRunConfig({
    required this.categoryId,
    this.questionCount = 5,
    this.dailyChallenge = false,
    this.tournamentId,
    this.trainingDifficulty = 0,
    this.offline = false,
  });

  final String categoryId;
  final int questionCount;
  final bool dailyChallenge;
  final String? tournamentId;
  /// Local training preset: 0 mixed, 1 beginner, 2 advanced, 3 expert.
  final int trainingDifficulty;
  /// Forces local play even when the player is signed in and cloud is ready.
  final bool offline;
}

class QuizAnswerRecord {
  const QuizAnswerRecord({
    required this.question,
    required this.selectedIndex,
    required this.isCorrect,
    required this.points,
    required this.elapsedSeconds,
    this.hintUsed = false,
  });

  final QuizQuestion question;
  final int selectedIndex;
  final bool isCorrect;
  final int points;
  final int elapsedSeconds;
  final bool hintUsed;
}

class QuizRunSummary {
  const QuizRunSummary({
    required this.categoryId,
    required this.answers,
    required this.score,
    required this.elapsedSeconds,
    this.serverVerified = false,
    this.bonusXp = 0,
    this.isDailyChallenge = false,
    this.isTournament = false,
  });

  final String categoryId;
  final List<QuizAnswerRecord> answers;
  final int score;
  final int elapsedSeconds;
  final bool serverVerified;
  final int bonusXp;
  final bool isDailyChallenge;
  final bool isTournament;

  int get correctCount => answers.where((item) => item.isCorrect).length;
  int get totalCount => answers.length;
  int get accuracy => totalCount == 0
      ? 0
      : ((correctCount / totalCount) * 100).round();
  int get xpEarned => serverVerified
      ? score + bonusXp
      : correctCount * 12 + (accuracy == 100 ? 20 : 0);
}

class PlayerStats {
  const PlayerStats({
    this.displayName = 'لاعب ميدان',
    this.totalQuizzes = 0,
    this.totalCorrect = 0,
    this.totalQuestions = 0,
    this.totalXp = 0,
    this.bestScore = 0,
    this.currentStreak = 0,
  });

  final String displayName;
  final int totalQuizzes;
  final int totalCorrect;
  final int totalQuestions;
  final int totalXp;
  final int bestScore;
  final int currentStreak;

  int get accuracy => totalQuestions == 0
      ? 0
      : ((totalCorrect / totalQuestions) * 100).round();

  int get playerLevel => (totalXp ~/ 500) + 1;
  int get levelXp => totalXp % 500;
  int get xpToNextLevel => 500 - levelXp;
  double get levelProgress => levelXp / 500;

  factory PlayerStats.fromJson(Map<String, Object?> json) => PlayerStats(
        displayName: json['displayName'] as String? ?? 'لاعب ميدان',
        totalQuizzes: (json['totalQuizzes'] as num?)?.toInt() ?? 0,
        totalCorrect: (json['totalCorrect'] as num?)?.toInt() ?? 0,
        totalQuestions: (json['totalQuestions'] as num?)?.toInt() ?? 0,
        totalXp: (json['totalXp'] as num?)?.toInt() ?? 0,
        bestScore: (json['bestScore'] as num?)?.toInt() ?? 0,
        currentStreak: (json['currentStreak'] as num?)?.toInt() ?? 0,
      );

  Map<String, Object?> toJson() => <String, Object?>{
        'displayName': displayName,
        'totalQuizzes': totalQuizzes,
        'totalCorrect': totalCorrect,
        'totalQuestions': totalQuestions,
        'totalXp': totalXp,
        'bestScore': bestScore,
        'currentStreak': currentStreak,
      };

  PlayerStats copyWith({
    String? displayName,
    int? totalQuizzes,
    int? totalCorrect,
    int? totalQuestions,
    int? totalXp,
    int? bestScore,
    int? currentStreak,
  }) =>
      PlayerStats(
        displayName: displayName ?? this.displayName,
        totalQuizzes: totalQuizzes ?? this.totalQuizzes,
        totalCorrect: totalCorrect ?? this.totalCorrect,
        totalQuestions: totalQuestions ?? this.totalQuestions,
        totalXp: totalXp ?? this.totalXp,
        bestScore: bestScore ?? this.bestScore,
        currentStreak: currentStreak ?? this.currentStreak,
      );
}
