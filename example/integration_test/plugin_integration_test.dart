import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:large_text_editor/large_text_editor.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('LargeTextEditor renders and selects paragraphs',
      (WidgetTester tester) async {
    final controller = LargeTextEditorController(initialText: 'Line 1\nLine 2');
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LargeTextEditor(controller: controller),
        ),
      ),
    );

    controller.selectAll();
    await tester.pumpAndSettle();
    expect(controller.getSelectedText(), 'Line 1\nLine 2');
  });
}
