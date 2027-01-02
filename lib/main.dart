import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/app_config.dart';
import 'core/maydan_cloud.dart';
import 'core/maydan_theme.dart';
import 'quiz/admin_content_page.dart';
import 'quiz/auth_page.dart';
import 'quiz/leaderboard_page.dart';
import 'quiz/online_rooms_page.dart';
import 'quiz/party_board_page.dart';
import 'quiz/profile_page.dart';
import 'quiz/password_recovery_page.dart';
import 'quiz/quiz_home_page.dart';
import 'quiz/quiz_local_store.dart';
import 'quiz/quiz_offline_database.dart';
import 'quiz/quiz_models.dart';
import 'quiz/quiz_play_page.dart';
import 'quiz/quiz_result_page.dart';
import 'quiz/question_bank.dart';
import 'quiz/quiz_settings_page.dart';
import 'quiz/quiz_setup_page.dart';
import 'quiz/tournaments_page.dart';


Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = await SharedPreferences.getInstance();
  appLocalStore = QuizLocalStore(preferences);
  appOfflineDatabase = QuizOfflineDatabase();
  try {
    await appOfflineDatabase.initialize(QuizQuestionBank.questions);
    debugPrint(
      'Maydan local SQLite question cache: ${await appOfflineDatabase.questionCount()} questions',
    );
  } catch (error, stackTrace) {
    debugPrint('Maydan local SQLite is unavailable; using preference fallback: $error');
    debugPrintStack(stackTrace: stackTrace);
  }

  if (AppConfig.hasSupabaseConfiguration) {
    try {
      await Supabase.initialize(
        url: AppConfig.supabaseUrl,
        publishableKey: AppConfig.supabasePublishableKey,
      );
      maydanCloudReady = true;
      Supabase.instance.client.auth.onAuthStateChange.listen(
        (state) {
          if (state.event == AuthChangeEvent.passwordRecovery) {
            _router.go('/account/recovery');
          }
        },
        onError: (Object error, StackTrace stackTrace) {
          debugPrint('Maydan auth stream error: $error');
          debugPrintStack(stackTrace: stackTrace);
        },
      );
    } catch (error, stackTrace) {
      debugPrint('Maydan cloud startup deferred: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  runApp(const MaydanApp());
}

final GoRouter _router = GoRouter(
  routes: <RouteBase>[
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) =>
          MaydanShell(navigationShell: navigationShell),
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/',
              builder: (context, state) => const QuizHomePage(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/arena',
              builder: (context, state) => const PartyBoardPage(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/leaderboard',
              builder: (context, state) => LeaderboardPage(cloudReady: maydanCloudReady),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/profile',
              builder: (context, state) => ProfilePage(cloudReady: maydanCloudReady),
            ),
          ],
        ),
      ],
    ),
    GoRoute(
      path: '/quiz/setup/:categoryId',
      builder: (context, state) => QuizSetupPage(
        categoryId: state.pathParameters['categoryId'] ?? 'culture',
      ),
    ),
    GoRoute(
      path: '/quiz/play',
      builder: (context, state) => QuizPlayPage(
        config: state.extra is QuizRunConfig
            ? state.extra! as QuizRunConfig
            : const QuizRunConfig(categoryId: 'culture'),
      ),
    ),
    GoRoute(
      path: '/quiz/result',
      builder: (context, state) {
        final result = state.extra;
        if (result is QuizRunSummary) return QuizResultPage(result: result);
        return const _MissingResultPage();
      },
    ),
    GoRoute(
      path: '/tournaments',
      builder: (context, state) => TournamentsPage(cloudReady: maydanCloudReady),
    ),
    GoRoute(
      path: '/online',
      builder: (context, state) => OnlineRoomsPage(cloudReady: maydanCloudReady),
    ),
    GoRoute(
      path: '/online/room/:roomId',
      builder: (context, state) => OnlineRoomPage(
        roomId: state.pathParameters['roomId'] ?? '',
        cloudReady: maydanCloudReady,
      ),
    ),
    GoRoute(
      path: '/account',
      builder: (context, state) => AuthPage(cloudReady: maydanCloudReady),
    ),
    GoRoute(
      path: '/account/recovery',
      builder: (context, state) => const PasswordRecoveryPage(),
    ),
    GoRoute(
      path: '/admin',
      builder: (context, state) => AdminContentPage(cloudReady: maydanCloudReady),
    ),
    GoRoute(
      path: '/settings',
      builder: (context, state) => const QuizSettingsPage(),
    ),
  ],
);

class MaydanApp extends StatelessWidget {
  const MaydanApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'مِيدان',
      debugShowCheckedModeBanner: false,
      theme: MaydanTheme.light,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: _router,
    );
  }
}

class MaydanShell extends StatelessWidget {
  const MaydanShell({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigationShell.currentIndex,
        onDestinationSelected: (index) => navigationShell.goBranch(
          index,
          initialLocation: index == navigationShell.currentIndex,
        ),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'الرئيسية',
          ),
          NavigationDestination(
            icon: Icon(Icons.groups_outlined),
            selectedIcon: Icon(Icons.groups_rounded),
            label: 'ساحة اللعب',
          ),
          NavigationDestination(
            icon: Icon(Icons.emoji_events_outlined),
            selectedIcon: Icon(Icons.emoji_events_rounded),
            label: 'الترتيب',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: Icon(Icons.person_rounded),
            label: 'حسابي',
          ),
        ],
      ),
    );
  }
}

class _MissingResultPage extends StatelessWidget {
  const _MissingResultPage();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: FilledButton(
          onPressed: () => context.go('/'),
          child: const Text('العودة إلى ميدان'),
        ),
      ),
    );
  }
}
