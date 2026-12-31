import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

class GameLibraryPage extends StatelessWidget {
  const GameLibraryPage({super.key});

  static const _games = <({String id, String ar, String en, IconData icon, bool ready})>[
    (id: 'sudoku', ar: 'سودوكو', en: 'Sudoku', icon: Icons.grid_4x4, ready: true),
    (id: 'nonogram', ar: 'نونوجرام', en: 'Nonogram', icon: Icons.palette_outlined, ready: true),
    (id: 'kakuro', ar: 'كاكورو', en: 'Kakuro', icon: Icons.calculate_outlined, ready: true),
    (id: 'futoshiki', ar: 'فوتوشيكي', en: 'Futoshiki', icon: Icons.compare_arrows, ready: true),
    (id: 'shikaku', ar: 'شيكاكو', en: 'Shikaku', icon: Icons.crop_square, ready: true),
    (id: 'battleships', ar: 'السفن الحربية', en: 'Battleships', icon: Icons.directions_boat, ready: true),
    (id: 'skyscrapers', ar: 'ناطحات السحاب', en: 'Skyscrapers', icon: Icons.location_city, ready: true),
    (id: 'sokoban', ar: 'سوكوبان', en: 'Sokoban', icon: Icons.inventory_2_outlined, ready: true),
    (id: 'rush_hour', ar: 'ساعة الذروة', en: 'Rush Hour', icon: Icons.directions_car, ready: true),
    (id: 'laser_lab', ar: 'مختبر الليزر', en: 'Laser Lab', icon: Icons.bolt, ready: true),
    (id: 'tangram', ar: 'تانغرام', en: 'Tangram', icon: Icons.change_history, ready: true),
    (id: 'memory_match', ar: 'تطابق الذاكرة', en: 'Memory Match', icon: Icons.extension, ready: true),
  ];

  @override
  Widget build(BuildContext context) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    return Directionality(
      textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('MIND ORBIT'),
          actions: <Widget>[
            IconButton(
              tooltip: isArabic ? 'الإعدادات' : 'Settings',
              onPressed: () => context.go('/settings'),
              icon: const Icon(Icons.settings_outlined),
            ),
            IconButton(
              tooltip: isArabic ? 'الحساب' : 'Account',
              onPressed: () => context.go('/player'),
              icon: const Icon(Icons.account_circle_outlined),
            ),
          ],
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
                              ? 'اختر لعبتك. لكل لعبة تقدم مستقل.'
                              : 'Choose a game. Every game keeps independent progress.',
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
                          child: InkWell(
                            onTap: game.ready
                                ? () => context.go('/stages/${game.id}')
                                : null,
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
                                  Row(
                                    children: <Widget>[
                                      Icon(
                                        game.ready ? Icons.check_circle : Icons.lock_clock,
                                        size: 14,
                                        color: game.ready
                                            ? Theme.of(context).colorScheme.primary
                                            : Theme.of(context).colorScheme.outline,
                                      ),
                                      const SizedBox(width: 5),
                                      Expanded(
                                        child: Text(
                                          game.ready
                                              ? (isArabic ? '500 مرحلة متاحة' : '500 stages available')
                                              : (isArabic ? 'قيد التطوير' : 'In development'),
                                          style: Theme.of(context).textTheme.bodySmall,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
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
