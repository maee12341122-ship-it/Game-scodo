import 'package:flutter_test/flutter_test.dart';
import 'package:mind_orbit/main.dart';

void main() {
  testWidgets('renders the MIND ORBIT game library', (tester) async {
    await tester.pumpWidget(const MindOrbitApp());
    await tester.pumpAndSettle();

    expect(find.text('MIND ORBIT'), findsOneWidget);
    expect(find.text('سودوكو'), findsOneWidget);
  });
}
