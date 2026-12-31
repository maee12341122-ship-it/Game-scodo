import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: MindOrbitApp()));
}

final _router = GoRouter(
  routes: <RouteBase>[
    GoRoute(
      path: '/',
      builder: (context, state) => const GameLibraryPage(),
    ),
  ],
);

class MindOrbitApp extends StatelessWidget {
  const MindOrbitApp({super.key});

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF5267E8);
    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      title: 'MIND ORBIT',
      routerConfig: _router,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF5F7FC),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.dark,
        ),
      ),
      themeMode: ThemeMode.system,
      locale: const Locale('ar'),
      supportedLocales: const <Locale>[
        Locale('ar'),
        Locale('en'),
      ],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
    );
  }
}

class GameLibraryPage extends StatelessWidget {
  const GameLibraryPage({super.key});

  static const _games = <({String id, String ar, String en, IconData icon})>[
    (id: 'sudoku', ar: 'سودوكو', en: 'Sudoku', icon: Icons.grid_4x4),
    (id: 'nonogram', ar: 'نونوجرام', en: 'Nonogram', icon: Icons.palette_outlined),
    (id: 'kakuro', ar: 'كاكورو', en: 'Kakuro', icon: Icons.calculate_outlined),
    (id: 'futoshiki', ar: 'فوتوشيكي', en: 'Futoshiki', icon: Icons.compare_arrows),
    (id: 'shikaku', ar: 'شيكاكو', en: 'Shikaku', icon: Icons.crop_square),
    (id: 'battleships', ar: 'السفن الحربية', en: 'Battleships', icon: Icons.directions_boat),
    (id: 'skyscrapers', ar: 'ناطحات السحاب', en: 'Skyscrapers', icon: Icons.location_city),
    (id: 'sokoban', ar: 'سوكوبان', en: 'Sokoban', icon: Icons.inventory_2_outlined),
    (id: 'rush_hour', ar: 'ساعة الذروة', en: 'Rush Hour', icon: Icons.directions_car),
    (id: 'laser_lab', ar: 'مختبر الليزر', en: 'Laser Lab', icon: Icons.bolt),
    (id: 'tangram', ar: 'تانغرام', en: 'Tangram', icon: Icons.change_history),
    (id: 'memory_match', ar: 'تطابق الذاكرة', en: 'Memory Match', icon: Icons.extension),
  ];

  @override
  Widget build(BuildContext context) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    return Directionality(
      textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('MIND ORBIT'),
          centerTitle: false,
        ),
        body: LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 1100
                ? 4
                : constraints.maxWidth >= 700
                    ? 3
                    : 2;
            return CustomScrollView(
              slivers: <Widget>[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          isArabic ? 'مرحباً بك في عالم الألغاز' : 'Welcome to the puzzle universe',
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          isArabic
                              ? 'اختر لعبتك. تقدم كل لعبة مستقل ومحفوظ.'
                              : 'Choose a game. Each game keeps its own progress.',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.all(16),
                  sliver: SliverGrid(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: 1.18,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final game = _games[index];
                        return Card(
                          clipBehavior: Clip.antiAlias,
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Icon(game.icon, size: 30),
                                const Spacer(),
                                Text(
                                  isArabic ? game.ar : game.en,
                                  style: Theme.of(context).textTheme.titleMedium,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  isArabic ? 'قيد تجهيز محرك اللعبة' : 'Engine in implementation',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                      childCount: _games.length,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
