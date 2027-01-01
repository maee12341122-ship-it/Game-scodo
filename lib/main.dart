import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/bootstrap/app_bootstrap.dart';
import 'core/settings/app_settings_controller.dart';
import 'features/auth/presentation/auth_page.dart';
import 'features/auth/presentation/password_reset_page.dart';
import 'features/player/presentation/player_dashboard_page.dart';
import 'features/shop/presentation/shop_page.dart';
import 'features/social/presentation/social_page.dart';
import 'features/notifications/presentation/notifications_page.dart';
import 'features/settings/presentation/settings_page.dart';
import 'features/games/presentation/game_library_page.dart';
import 'features/games/presentation/stage_map_page.dart';
import 'features/games/domain/stage_route_guard.dart';
import 'features/games/presentation/memory_match_page.dart';
import 'features/games/presentation/nonogram_page.dart';
import 'features/games/presentation/sudoku_practice_page.dart';
import 'features/games/presentation/sokoban_page.dart';
import 'features/games/presentation/futoshiki_page.dart';
import 'features/games/presentation/kakuro_page.dart';
import 'features/games/presentation/shikaku_page.dart';
import 'features/games/presentation/battleships_page.dart';
import 'features/games/presentation/skyscrapers_page.dart';
import 'features/games/presentation/rush_hour_page.dart';
import 'features/games/presentation/laser_lab_page.dart';
import 'features/games/presentation/tangram_page.dart';

late final AppSettingsController appSettings;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppBootstrap.initialize();
  appSettings = AppSettingsController(
    AppBootstrap.database,
    supabase: AppBootstrap.isSupabaseInitialized
        ? Supabase.instance.client
        : null,
  );
  await appSettings.load();
  runApp(ProviderScope(child: MindOrbitApp(settings: appSettings)));
}

final GoRouter _router = GoRouter(
  routes: <RouteBase>[
    GoRoute(
      path: '/',
      builder: (context, state) => const GameLibraryPage(),
      routes: <RouteBase>[
        GoRoute(
          path: 'games/sudoku',
          redirect: (context, state) =>
              StageRouteGuard.redirectToStageMap('sudoku', state.uri),
          builder: (context, state) => SudokuPracticePage(
            key: ValueKey(
              'sudoku-stage-${state.uri.queryParameters['stage'] ?? '1'}',
            ),
            stageNumber:
                (int.tryParse(state.uri.queryParameters['stage'] ?? '1') ?? 1)
                    .clamp(1, 500),
          ),
        ),
        GoRoute(
          path: 'games/sokoban',
          redirect: (context, state) =>
              StageRouteGuard.redirectToStageMap('sokoban', state.uri),
          builder: (context, state) => SokobanPage(
            key: ValueKey(
              'sokoban-stage-${state.uri.queryParameters['stage'] ?? '1'}',
            ),
            stageNumber:
                (int.tryParse(state.uri.queryParameters['stage'] ?? '1') ?? 1)
                    .clamp(1, 500),
          ),
        ),
        GoRoute(
          path: 'games/nonogram',
          redirect: (context, state) =>
              StageRouteGuard.redirectToStageMap('nonogram', state.uri),
          builder: (context, state) => NonogramPage(
            key: ValueKey(
              'nonogram-stage-${state.uri.queryParameters['stage'] ?? '1'}',
            ),
            stageNumber:
                (int.tryParse(state.uri.queryParameters['stage'] ?? '1') ?? 1)
                    .clamp(1, 500),
          ),
        ),
        GoRoute(
          path: 'games/memory_match',
          redirect: (context, state) =>
              StageRouteGuard.redirectToStageMap('memory_match', state.uri),
          builder: (context, state) => MemoryMatchPage(
            key: ValueKey(
              'memory_match-stage-${state.uri.queryParameters['stage'] ?? '1'}',
            ),
            stageNumber:
                (int.tryParse(state.uri.queryParameters['stage'] ?? '1') ?? 1)
                    .clamp(1, 500),
          ),
        ),
        GoRoute(
          path: 'games/futoshiki',
          redirect: (context, state) =>
              StageRouteGuard.redirectToStageMap('futoshiki', state.uri),
          builder: (context, state) => FutoshikiPage(
            key: ValueKey(
              'futoshiki-stage-${state.uri.queryParameters['stage'] ?? '1'}',
            ),
            stageNumber:
                (int.tryParse(state.uri.queryParameters['stage'] ?? '1') ?? 1)
                    .clamp(1, 500),
          ),
        ),
        GoRoute(
          path: 'games/kakuro',
          redirect: (context, state) =>
              StageRouteGuard.redirectToStageMap('kakuro', state.uri),
          builder: (context, state) => KakuroPage(
            key: ValueKey(
              'kakuro-stage-${state.uri.queryParameters['stage'] ?? '1'}',
            ),
            stageNumber:
                (int.tryParse(state.uri.queryParameters['stage'] ?? '1') ?? 1)
                    .clamp(1, 500),
          ),
        ),
        GoRoute(
          path: 'games/shikaku',
          redirect: (context, state) =>
              StageRouteGuard.redirectToStageMap('shikaku', state.uri),
          builder: (context, state) => ShikakuPage(
            key: ValueKey(
              'shikaku-stage-${state.uri.queryParameters['stage'] ?? '1'}',
            ),
            stageNumber:
                (int.tryParse(state.uri.queryParameters['stage'] ?? '1') ?? 1)
                    .clamp(1, 500),
          ),
        ),
        GoRoute(
          path: 'games/battleships',
          redirect: (context, state) =>
              StageRouteGuard.redirectToStageMap('battleships', state.uri),
          builder: (context, state) => BattleshipsPage(
            key: ValueKey(
              'battleships-stage-${state.uri.queryParameters['stage'] ?? '1'}',
            ),
            stageNumber:
                (int.tryParse(state.uri.queryParameters['stage'] ?? '1') ?? 1)
                    .clamp(1, 500),
          ),
        ),
        GoRoute(
          path: 'games/skyscrapers',
          redirect: (context, state) =>
              StageRouteGuard.redirectToStageMap('skyscrapers', state.uri),
          builder: (context, state) => SkyscrapersPage(
            key: ValueKey(
              'skyscrapers-stage-${state.uri.queryParameters['stage'] ?? '1'}',
            ),
            stageNumber:
                (int.tryParse(state.uri.queryParameters['stage'] ?? '1') ?? 1)
                    .clamp(1, 500),
          ),
        ),
        GoRoute(
          path: 'games/rush_hour',
          redirect: (context, state) =>
              StageRouteGuard.redirectToStageMap('rush_hour', state.uri),
          builder: (context, state) => RushHourPage(
            key: ValueKey(
              'rush_hour-stage-${state.uri.queryParameters['stage'] ?? '1'}',
            ),
            stageNumber:
                (int.tryParse(state.uri.queryParameters['stage'] ?? '1') ?? 1)
                    .clamp(1, 500),
          ),
        ),
        GoRoute(
          path: 'games/laser_lab',
          redirect: (context, state) =>
              StageRouteGuard.redirectToStageMap('laser_lab', state.uri),
          builder: (context, state) => LaserLabPage(
            key: ValueKey(
              'laser_lab-stage-${state.uri.queryParameters['stage'] ?? '1'}',
            ),
            stageNumber:
                (int.tryParse(state.uri.queryParameters['stage'] ?? '1') ?? 1)
                    .clamp(1, 500),
          ),
        ),
        GoRoute(
          path: 'games/tangram',
          redirect: (context, state) =>
              StageRouteGuard.redirectToStageMap('tangram', state.uri),
          builder: (context, state) => TangramPage(
            key: ValueKey(
              'tangram-stage-${state.uri.queryParameters['stage'] ?? '1'}',
            ),
            stageNumber:
                (int.tryParse(state.uri.queryParameters['stage'] ?? '1') ?? 1)
                    .clamp(1, 500),
          ),
        ),
      ],
    ),
    GoRoute(
      path: '/stages/:gameId',
      builder: (context, state) => StageMapPage(
        gameId: state.pathParameters['gameId'] ?? '',
      ),
    ),
    GoRoute(
      path: '/account',
      builder: (context, state) => const AuthPage(),
    ),
    GoRoute(
      path: '/reset-password',
      builder: (context, state) => const PasswordResetPage(),
    ),
    GoRoute(
      path: '/player',
      builder: (context, state) => const PlayerDashboardPage(),
    ),
    GoRoute(
      path: '/shop',
      builder: (context, state) => const ShopPage(),
    ),
    GoRoute(
      path: '/social',
      builder: (context, state) => const SocialPage(),
    ),
    GoRoute(
      path: '/notifications',
      builder: (context, state) => const NotificationsPage(),
    ),
    GoRoute(
      path: '/settings',
      builder: (context, state) => SettingsPage(settings: appSettings),
    ),
  ],
);

class MindOrbitApp extends StatelessWidget {
  const MindOrbitApp({required this.settings, super.key});

  final AppSettingsController settings;

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF5267E8);
    return AnimatedBuilder(
      animation: settings,
      builder: (context, _) => MaterialApp.router(
        debugShowCheckedModeBanner: false,
        title: 'MIND ORBIT',
        routerConfig: _router,
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(seedColor: seed),
          scaffoldBackgroundColor: const Color(0xFFF5F7FC),
        ),
        darkTheme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(
            seedColor: seed,
            brightness: Brightness.dark,
          ),
        ),
        themeMode: settings.themeMode,
        locale: settings.locale,
        supportedLocales: const <Locale>[Locale('ar'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(settings.textScale),
          ),
          child: child ?? const SizedBox.shrink(),
        ),
      ),
    );
  }
}
