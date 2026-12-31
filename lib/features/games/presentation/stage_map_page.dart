import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

class StageMapPage extends StatelessWidget {
  const StageMapPage({super.key, required this.gameId});

  final String gameId;

  static const Map<String, ({String ar, String en, IconData icon})> _games = {
    'sudoku': (ar: 'سودوكو', en: 'Sudoku', icon: Icons.grid_4x4),
    'nonogram': (ar: 'نونوجرام', en: 'Nonogram', icon: Icons.palette_outlined),
    'memory_match': (ar: 'تطابق الذاكرة', en: 'Memory Match', icon: Icons.extension),
    'sokoban': (ar: 'سوكوبان', en: 'Sokoban', icon: Icons.inventory_2_outlined),
    'futoshiki': (ar: 'فوتوشيكي', en: 'Futoshiki', icon: Icons.compare_arrows),
    'kakuro': (ar: 'كاكورو', en: 'Kakuro', icon: Icons.calculate_outlined),
    'shikaku': (ar: 'شيكاكو', en: 'Shikaku', icon: Icons.crop_square),
    'battleships': (ar: 'السفن الحربية', en: 'Battleships', icon: Icons.directions_boat),
    'skyscrapers': (ar: 'ناطحات السحاب', en: 'Skyscrapers', icon: Icons.location_city),
    'rush_hour': (ar: 'ساعة الذروة', en: 'Rush Hour', icon: Icons.directions_car),
    'laser_lab': (ar: 'مختبر الليزر', en: 'Laser Lab', icon: Icons.bolt),
    'tangram': (ar: 'تانغرام', en: 'Tangram', icon: Icons.change_history),
  };

  String _difficulty(int stage) {
    if (stage <= 100) return 'مبتدئ';
    if (stage <= 200) return 'سهل';
    if (stage <= 300) return 'متوسط';
    if (stage <= 400) return 'متقدم';
    return 'خبير';
  }

  @override
  Widget build(BuildContext context) {
    final game = _games[gameId];
    if (game == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('المراحل')),
        body: const Center(child: Text('اللعبة غير موجودة.')),
      );
    }

    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    return Directionality(
      textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: Text(isArabic ? game.ar : game.en),
          actions: <Widget>[
            IconButton(
              tooltip: 'العودة للألعاب',
              onPressed: () => context.go('/'),
              icon: const Icon(Icons.grid_view_rounded),
            ),
          ],
        ),
        body: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: <Widget>[
                      CircleAvatar(
                        radius: 24,
                        child: Icon(game.icon),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text('500 مرحلة'),
                            SizedBox(height: 4),
                            Text('اختر رقماً لبدء المرحلة أو استكمالها.'),
                          ],
                        ),
                      ),
                      const Text('1–500'),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 900
                      ? 10
                      : constraints.maxWidth >= 600
                          ? 8
                          : 5;
                  return GridView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    itemCount: 500,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      childAspectRatio: 1,
                    ),
                    itemBuilder: (context, index) {
                      final stage = index + 1;
                      return Material(
                        color: Theme.of(context).colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => context.go(
                            '/games/$gameId?stage=$stage',
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: <Widget>[
                              Text(
                                stage.toString(),
                                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _difficulty(stage),
                                style: Theme.of(context).textTheme.labelSmall,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
