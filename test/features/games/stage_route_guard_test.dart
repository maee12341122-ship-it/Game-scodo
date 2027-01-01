import 'package:flutter_test/flutter_test.dart';
import 'package:mind_orbit/features/games/domain/stage_route_guard.dart';

void main() {
  group('StageRouteGuard.redirectPath', () {
    test('allows the initial stage', () {
      expect(
        StageRouteGuard.redirectPath(
          gameId: 'sudoku',
          requestedStage: 1,
          unlockedStage: 1,
        ),
        isNull,
      );
    });

    test('allows any stage up to the current unlock', () {
      expect(
        StageRouteGuard.redirectPath(
          gameId: 'sudoku',
          requestedStage: 8,
          unlockedStage: 12,
        ),
        isNull,
      );
    });

    test('redirects a locked deep link to the stage map', () {
      expect(
        StageRouteGuard.redirectPath(
          gameId: 'sudoku',
          requestedStage: 9,
          unlockedStage: 8,
        ),
        '/stages/sudoku',
      );
    });

    test('supports the completed-pack sentinel without opening stage 501', () {
      expect(
        StageRouteGuard.redirectPath(
          gameId: 'sudoku',
          requestedStage: 500,
          unlockedStage: 501,
        ),
        isNull,
      );
    });

    test('bounds malformed stage numbers to the generated pack', () {
      expect(
        StageRouteGuard.redirectPath(
          gameId: 'sudoku',
          requestedStage: 900,
          unlockedStage: 2,
        ),
        '/stages/sudoku',
      );
    });
  });
}
