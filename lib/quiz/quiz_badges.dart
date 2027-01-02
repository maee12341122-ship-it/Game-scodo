class QuizBadgeDefinition {
  const QuizBadgeDefinition({
    required this.id,
    required this.title,
    required this.description,
    required this.icon,
  });

  final String id;
  final String title;
  final String description;
  final String icon;
}

/// Local-practice badges. These do not create verified online rankings or
/// server-owned awards; only results written to this device unlock them.
abstract final class QuizBadgeCatalog {
  static const badges = <QuizBadgeDefinition>[
    QuizBadgeDefinition(
      id: 'first_round',
      title: 'أول انتصار',
      description: 'أكمل أول جولة تدريبية.',
      icon: '🏅',
    ),
    QuizBadgeDefinition(
      id: 'perfect_round',
      title: 'الجولة المثالية',
      description: 'أجب عن جميع أسئلة جولة واحدة بشكل صحيح.',
      icon: '⭐',
    ),
    QuizBadgeDefinition(
      id: 'hundred_answers',
      title: 'مئة إجابة',
      description: 'أجب عن 100 سؤال في التدريب المحلي.',
      icon: '💯',
    ),
    QuizBadgeDefinition(
      id: 'ten_rounds',
      title: 'لاعب مثابر',
      description: 'أكمل 10 جولات تدريبية.',
      icon: '🔥',
    ),
    QuizBadgeDefinition(
      id: 'five_fields',
      title: 'مستكشف الميادين',
      description: 'العب في خمسة ميادين مختلفة.',
      icon: '🧭',
    ),
  ];

  static Set<String> unlocked({
    required int totalQuizzes,
    required int totalQuestions,
    required int accuracy,
    required Set<String> playedCategories,
  }) {
    final result = <String>{};
    if (totalQuizzes >= 1) result.add('first_round');
    if (accuracy == 100 && totalQuizzes >= 1) result.add('perfect_round');
    if (totalQuestions >= 100) result.add('hundred_answers');
    if (totalQuizzes >= 10) result.add('ten_rounds');
    if (playedCategories.length >= 5) result.add('five_fields');
    return result;
  }
}
