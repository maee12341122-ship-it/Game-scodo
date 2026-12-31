import 'package:flutter_test/flutter_test.dart';
import 'package:mind_orbit/features/games/domain/stage_unlock_progress.dart';

void main() {
  group('StageUnlockProgress', () {
    test('starts with only the first stage unlocked', () {
      final progress = StageUnlockProgress();

      expect(progress.currentStageNumber, 1);
      expect(progress.completedStages, 0);
      expect(progress.isUnlocked(1), isTrue);
      expect(progress.isUnlocked(2), isFalse);
      expect(progress.isUnlocked(500), isFalse);
    });

    test('unlocks the next stage while keeping later stages locked', () {
      final progress = StageUnlockProgress(
        currentStageNumber: 24,
        completedStages: 23,
      );

      expect(progress.unlockedThrough, 24);
      expect(progress.isUnlocked(23), isTrue);
      expect(progress.isUnlocked(24), isTrue);
      expect(progress.isUnlocked(25), isFalse);
    });

    test('represents full completion and bounds invalid server values', () {
      final complete = StageUnlockProgress(
        currentStageNumber: 501,
        completedStages: 500,
      );
      expect(complete.unlockedThrough, 500);
      expect(complete.isUnlocked(500), isTrue);
      expect(complete.isUnlocked(501), isFalse);

      final bounded = StageUnlockProgress(
        currentStageNumber: 900,
        completedStages: -10,
      );
      expect(bounded.currentStageNumber, 501);
      expect(bounded.completedStages, 0);

      final minimum = StageUnlockProgress(
        currentStageNumber: -10,
        completedStages: 900,
      );
      expect(minimum.currentStageNumber, 1);
      expect(minimum.completedStages, 500);
    });

    test('never unlocks non-stage numbers', () {
      final progress = StageUnlockProgress(currentStageNumber: 5);

      expect(progress.isUnlocked(0), isFalse);
      expect(progress.isUnlocked(-1), isFalse);
      expect(progress.isUnlocked(501), isFalse);
    });
  });
}
