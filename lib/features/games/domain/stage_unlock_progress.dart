/// Progress state used by the stage map.
///
/// [currentStageNumber] is the next stage made available by verified progress.
/// The range includes 501 to represent completion of all 500 generated stages.
class StageUnlockProgress {
  const StageUnlockProgress._({
    required this.currentStageNumber,
    required this.completedStages,
  });

  factory StageUnlockProgress({
    int currentStageNumber = 1,
    int completedStages = 0,
  }) {
    return StageUnlockProgress._(
      currentStageNumber: currentStageNumber.clamp(1, 501).toInt(),
      completedStages: completedStages.clamp(0, 500).toInt(),
    );
  }

  final int currentStageNumber;
  final int completedStages;

  int get unlockedThrough => currentStageNumber.clamp(1, 500).toInt();

  bool isUnlocked(int stageNumber) {
    return stageNumber >= 1 &&
        stageNumber <= 500 &&
        stageNumber <= currentStageNumber;
  }
}
