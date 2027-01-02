import 'package:flutter_test/flutter_test.dart';
import 'package:maydan_quiz/quiz/quiz_models.dart';

void main() {

  group('QuizRunConfig offline mode', () {
    test('defaults to cloud-eligible configuration for existing callers', () {
      const config = QuizRunConfig(categoryId: 'culture');
      expect(config.offline, isFalse);
    });

    test('can explicitly force offline mode for a signed-in player', () {
      const config = QuizRunConfig(categoryId: 'culture', offline: true);
      expect(config.offline, isTrue);
    });
  });

  group('PlayerStats progression', () {
    test('starts at level one and calculates progress toward the next level', () {
      const stats = PlayerStats(totalXp: 0);
      expect(stats.playerLevel, 1);
      expect(stats.levelXp, 0);
      expect(stats.xpToNextLevel, 500);
      expect(stats.levelProgress, 0);
    });

    test('advances a level at every 500 earned XP', () {
      const stats = PlayerStats(totalXp: 1250);
      expect(stats.playerLevel, 3);
      expect(stats.levelXp, 250);
      expect(stats.xpToNextLevel, 250);
      expect(stats.levelProgress, 0.5);
    });

    test('does not advance before the next threshold', () {
      const stats = PlayerStats(totalXp: 999);
      expect(stats.playerLevel, 2);
      expect(stats.levelXp, 499);
      expect(stats.xpToNextLevel, 1);
    });
  });
}
