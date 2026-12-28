import 'package:flutter_test/flutter_test.dart';
import 'package:large_text_editor/large_text_editor.dart';
import 'package:large_text_editor_example/comparison_page.dart';
import 'package:large_text_editor_example/main.dart';

void main() {
  testWidgets(
    'Example app cycles direction modes, toolbar presets, and seeds 5,000 paragraphs',
    (WidgetTester tester) async {
      await tester.pumpWidget(const LargeTextEditorExampleApp());

      expect(find.byType(LargeTextEditor), findsOneWidget);
      expect(find.text('Auto BiDi'), findsOneWidget);
      expect(find.text('Toolbar: Icons+Text'), findsOneWidget);
      expect(find.text('4 paragraphs'), findsOneWidget);

      await tester.tap(find.text('Auto BiDi'));
      await tester.pumpAndSettle();
      expect(find.text('LTR'), findsOneWidget);

      await tester.tap(find.text('LTR'));
      await tester.pumpAndSettle();
      expect(find.text('RTL'), findsOneWidget);

      await tester.tap(find.text('Toolbar: Icons+Text'));
      await tester.pumpAndSettle();
      expect(find.text('Toolbar: Custom'), findsOneWidget);

      await tester.tap(find.text('Seed 5,000'));
      await tester.pumpAndSettle();
      expect(find.text('5000 paragraphs'), findsOneWidget);

      await tester.tap(find.text('vs TextField'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('LargeTextEditor vs TextField'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(EditorComparisonPage),
          matching: find.byType(LargeTextEditor),
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Standard TextField').first);
      await tester.pump();
      expect(find.text('Load in Standard TextField'), findsOneWidget);
    },
  );
}
