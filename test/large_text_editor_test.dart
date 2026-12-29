import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:large_text_editor/large_text_editor.dart';
import 'package:large_text_editor/src/utils/paragraph_input_formatter.dart';
import 'package:large_text_editor/src/utils/platform_utils.dart';
import 'package:large_text_editor/src/utils/sentinel_utils.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('copy and paste use standard Flutter Clipboard', (
    WidgetTester tester,
  ) async {
    String? storedText;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (MethodCall call) async {
        if (call.method == 'Clipboard.setData') {
          storedText = (call.arguments as Map)['text'] as String?;
        } else if (call.method == 'Clipboard.getData') {
          return <String, dynamic>{'text': storedText};
        }
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
    });

    final controller = LargeTextEditorController(initialText: 'Line 1\nLine 2');
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LargeTextEditor(
            controller: controller,
            textDirection: TextDirection.ltr,
          ),
        ),
      ),
    );

    controller.selectAll();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();

    expect(storedText, 'Line 1\nLine 2');
    expect(controller.crossSelection, isNull);
  });

  testWidgets(
    'supports LTR and RTL textDirection with matching default labels',
    (WidgetTester tester) async {
      final controller = LargeTextEditorController(
        initialText: 'Line 1\nLine 2',
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LargeTextEditor(
              controller: controller,
              textDirection: TextDirection.ltr,
              hintText: 'Write here...',
            ),
          ),
        ),
      );

      final dir = tester.widget<Directionality>(
        find
            .descendant(
              of: find.byType(LargeTextEditor),
              matching: find.byType(Directionality),
            )
            .first,
      );
      expect(dir.textDirection, TextDirection.ltr);

      controller.selectAll();
      await tester.pumpAndSettle();

      expect(find.text('Copy'), findsOneWidget);
      expect(find.text('Cut'), findsOneWidget);
      expect(find.text('Paste'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
      expect(find.text('Select all'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LargeTextEditor(
              controller: controller,
              textDirection: TextDirection.rtl,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('نسخ'), findsOneWidget);
      expect(find.text('قص'), findsOneWidget);
      expect(find.text('لصق'), findsOneWidget);
      expect(find.text('حذف'), findsOneWidget);
      expect(find.text('تحديد الكل'), findsOneWidget);
    },
  );

  testWidgets('readOnly hides edit buttons while keeping Copy and Select all', (
    WidgetTester tester,
  ) async {
    final controller = LargeTextEditorController(initialText: 'Alpha\nBeta');
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LargeTextEditor(
            controller: controller,
            textDirection: TextDirection.ltr,
            readOnly: true,
          ),
        ),
      ),
    );

    controller.selectAll();
    await tester.pumpAndSettle();

    expect(find.text('Copy'), findsOneWidget);
    expect(find.text('Select all'), findsOneWidget);
    expect(find.text('Cut'), findsNothing);
    expect(find.text('Paste'), findsNothing);
    expect(find.text('Delete'), findsNothing);
  });

  testWidgets(
    'initialText, onChanged, onParagraphCountChanged, and custom labels work',
    (WidgetTester tester) async {
      String? latestText;
      int? latestCount;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LargeTextEditor(
              initialText: 'First\nSecond',
              textDirection: TextDirection.ltr,
              toolbarLabels: const LargeTextEditorLabels(
                copy: 'COPY!',
                cut: 'CUT!',
                paste: 'PASTE!',
                delete: 'DEL!',
                selectAll: 'ALL!',
              ),
              onChanged: (value) => latestText = value,
              onParagraphCountChanged: (count) => latestCount = count,
            ),
          ),
        ),
      );

      final fields = tester
          .widgetList<ParagraphField>(find.byType(ParagraphField))
          .toList();
      expect(fields.length, 2);
      expect(fields[0].item.text, 'First');
      expect(fields[1].item.text, 'Second');

      fields[0].controller.selectAll();
      await tester.pumpAndSettle();
      expect(find.text('COPY!'), findsOneWidget);
      expect(find.text('ALL!'), findsOneWidget);

      await tester.tap(find.text('DEL!'));
      await tester.pumpAndSettle();

      expect(latestCount, 1);
      expect(latestText, '');
    },
  );

  testWidgets(
    'custom selectionColor and selectionHandleColor propagate to theme',
    (WidgetTester tester) async {
      const customSelection = Color(0x66FF5722);
      const customHandle = Color(0xFFFF5722);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: LargeTextEditor(
              initialText: 'Colored selection',
              selectionColor: customSelection,
              selectionHandleColor: customHandle,
            ),
          ),
        ),
      );

      final themeWidget = tester.widget<TextSelectionTheme>(
        find
            .descendant(
              of: find.byType(LargeTextEditor),
              matching: find.byType(TextSelectionTheme),
            )
            .first,
      );
      expect(themeWidget.data.selectionColor, customSelection);
      expect(themeWidget.data.selectionHandleColor, customHandle);

      final field = tester.widget<ParagraphField>(find.byType(ParagraphField));
      final editable = field.item.findRenderEditable()!;
      expect(editable.selectionWidthStyle, ui.BoxWidthStyle.tight);
    },
  );

  test('mergeSelectionRects merges duplicates and touching spans without bridging disjoint runs', () {
    final merged = mergeSelectionRects(const <Rect>[
      Rect.fromLTRB(100, 5, 140, 29),
      Rect.fromLTRB(100, 5, 140, 29),
      Rect.fromLTRB(140, 5, 200, 29),
      Rect.fromLTRB(250, 5, 300, 29),
      Rect.fromLTRB(10, 35, 180, 59),
    ]);

    expect(merged.length, 3);
    expect(merged[0], const Rect.fromLTRB(100, 5, 200, 29));
    expect(merged[1], const Rect.fromLTRB(250, 5, 300, 29));
    expect(merged[2], const Rect.fromLTRB(10, 35, 180, 59));
  });

  group('autoDetectDirection (Android-native per-paragraph BiDi)', () {
    test('detectParagraphDirection follows Unicode first-strong heuristic', () {
      expect(
        detectParagraphDirection('مرحبا بالعالم', fallback: TextDirection.ltr),
        TextDirection.rtl,
      );
      expect(
        detectParagraphDirection('Hello world', fallback: TextDirection.rtl),
        TextDirection.ltr,
      );
      expect(
        detectParagraphDirection(
          '(101) قال له صديقه',
          fallback: TextDirection.ltr,
        ),
        TextDirection.rtl,
      );
      expect(
        detectParagraphDirection(
          '(101) Hello friend',
          fallback: TextDirection.rtl,
        ),
        TextDirection.ltr,
      );
      expect(
        detectParagraphDirection('١٢٣ Hello', fallback: TextDirection.rtl),
        TextDirection.ltr,
      );
      expect(
        detectParagraphDirection('🔥✨ مرحبا', fallback: TextDirection.ltr),
        TextDirection.rtl,
      );
      expect(
        detectParagraphDirection('12345 ---', fallback: TextDirection.rtl),
        TextDirection.rtl,
      );
      expect(
        detectParagraphDirection('', fallback: TextDirection.ltr),
        TextDirection.ltr,
      );
      expect(
        detectParagraphDirection('\u200BHello', fallback: TextDirection.rtl),
        TextDirection.ltr,
      );
    });

    testWidgets(
      'assigns per-paragraph RTL/LTR direction matching Android native FIRSTSTRONG_LTR without rebuilding siblings',
      (WidgetTester tester) async {
        final controller = LargeTextEditorController(
          initialText: 'مرحبا بالعالم\nHello world\n1111تبنبن\n١١١١jdjdjdj\n{\n{{}}bdbdbd\n}',
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: LargeTextEditor(
                controller: controller,
                textDirection: TextDirection.rtl,
                autoDetectDirection: true,
              ),
            ),
          ),
        );

        var textFields = tester
            .widgetList<TextField>(find.byType(TextField))
            .toList();
        expect(textFields.length, 7);
        expect(textFields[0].textDirection, TextDirection.rtl);
        expect(textFields[1].textDirection, TextDirection.ltr);
        expect(textFields[2].textDirection, TextDirection.rtl);
        expect(textFields[3].textDirection, TextDirection.ltr);
        // Symbol-only lines default to LTR like Android native FIRSTSTRONG_LTR.
        expect(textFields[4].textDirection, TextDirection.ltr);
        expect(textFields[5].textDirection, TextDirection.ltr);
        expect(textFields[6].textDirection, TextDirection.ltr);

        // Typing more Latin chars in paragraph 1 keeps direction LTR without
        // rebuilding sibling paragraph 0.
        final originalSiblingField = textFields[0];
        textFields[1].controller!.text = '\u200BHello Flutter!';
        await tester.pump();
        textFields = tester
            .widgetList<TextField>(find.byType(TextField))
            .toList();
        expect(identical(originalSiblingField, textFields[0]), isTrue);
        expect(textFields[1].textDirection, TextDirection.ltr);

        // Typing Arabic into symbol-only paragraph 4 flips it to RTL immediately.
        textFields[4].controller!.text = '\u200B{مرحبا';
        await tester.pump();
        textFields = tester
            .widgetList<TextField>(find.byType(TextField))
            .toList();
        expect(identical(originalSiblingField, textFields[0]), isTrue);
        expect(textFields[4].textDirection, TextDirection.rtl);
      },
    );

    testWidgets(
      'when autoDetectDirection is false, all paragraphs follow textDirection',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: LargeTextEditor(
                initialText: 'مرحبا\nHello world',
                textDirection: TextDirection.rtl,
                autoDetectDirection: false,
              ),
            ),
          ),
        );

        final textFields = tester
            .widgetList<TextField>(find.byType(TextField))
            .toList();
        expect(textFields[0].textDirection, TextDirection.rtl);
        expect(textFields[1].textDirection, TextDirection.rtl);
      },
    );
  });

  testWidgets(
    'continuous long-press drag across paragraphs keeps source TextField selection collapsed and transparent',
    (WidgetTester tester) async {
      final controller = LargeTextEditorController(
        initialText: 'الفقرة الأولى طويلة قليلاً لاختبار الضغط المطول والسحب\nالفقرة الثانية هنا في الوسط\nالفقرة الثالثة في الأسفل',
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LargeTextEditor(
              controller: controller,
              textDirection: TextDirection.rtl,
            ),
          ),
        ),
      );

      final fields = tester
          .widgetList<ParagraphField>(find.byType(ParagraphField))
          .toList();
      final p0 = fields[0].item;
      final p1 = fields[1].item;
      final p2 = fields[2].item;

      final r0 = p0.getGlobalEditableRect()!;
      final r1 = p1.getGlobalEditableRect()!;
      final r2 = p2.getGlobalEditableRect()!;

      // Long-press on paragraph 0 and drag continuously down through p1 into p2.
      final gesture = await tester.startGesture(
        Offset(r0.right - 40, r0.center.dy),
      );
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 80));

      await gesture.moveTo(Offset(r1.center.dx, r1.center.dy));
      await tester.pump(const Duration(milliseconds: 50));
      await gesture.moveTo(Offset(r2.centerLeft.dx + 20, r2.center.dy));
      await tester.pump(const Duration(milliseconds: 50));

      // While dragging: cross-selection is active, native selection on p0 stays
      // collapsed and transparent, and handles/toolbar stay hidden until release.
      expect(controller.crossSelection, isNotNull);
      expect(p0.selection.isCollapsed, isTrue);
      expect(p0.controller!.selection.isCollapsed, isTrue);
      expect(
        p0.findRenderEditable()!.selectionColor,
        anyOf(isNull, Colors.transparent),
      );
      expect(find.byKey(LargeTextEditorKeys.selectionToolbar), findsNothing);
      expect(find.byKey(LargeTextEditorKeys.startHandle), findsNothing);
      expect(find.byKey(LargeTextEditorKeys.endHandle), findsNothing);

      await gesture.up();
      await tester.pumpAndSettle();

      // After release: native selection remains collapsed and handles + toolbar appear.
      expect(controller.crossSelection, isNotNull);
      expect(p0.selection.isCollapsed, isTrue);
      expect(p0.controller!.selection.isCollapsed, isTrue);
      expect(
        p0.findRenderEditable()!.selectionColor,
        anyOf(isNull, Colors.transparent),
      );
      expect(find.byKey(LargeTextEditorKeys.selectionToolbar), findsOneWidget);
      expect(find.byKey(LargeTextEditorKeys.startHandle), findsOneWidget);
      expect(find.byKey(LargeTextEditorKeys.endHandle), findsOneWidget);
    },
  );

  testWidgets(
    'background lifecycle (hidden/paused) cleanly dismisses keyboard session while inactive preserves focus',
    (WidgetTester tester) async {
      final textInputCalls = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.textInput,
        (MethodCall call) async {
          textInputCalls.add(call.method);
          return null;
        },
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.textInput,
          null,
        );
      });

      final scrollController = ScrollController();
      addTearDown(scrollController.dispose);
      final controller = LargeTextEditorController(
        initialText: List<String>.generate(
          40,
          (i) => '(${i + 1}) فقرة تجريبية لاختبار دورة حياة التطبيق والكيبورد.',
        ).join('\n'),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LargeTextEditor(
              controller: controller,
              scrollController: scrollController,
              textDirection: TextDirection.rtl,
            ),
          ),
        ),
      );

      scrollController.jumpTo(120);
      await tester.pumpAndSettle();

      final targetField = tester
          .widgetList<ParagraphField>(find.byType(ParagraphField))
          .first;
      final targetItem = targetField.item;
      final targetIndex = controller.indexOfId(targetItem.id)!;
      controller.focusParagraphAt(targetItem.id, targetIndex, 5);
      await tester.pumpAndSettle();

      expect(targetItem.focusNode!.hasFocus, isTrue);
      expect(targetItem.selection.baseOffset, 5);
      final savedScrollOffset = scrollController.offset;

      // Transient inactive state (e.g. notification shade) must NOT unfocus.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(targetItem.focusNode!.hasFocus, isTrue);

      textInputCalls.clear();

      // Going Home (hidden -> paused) unfocuses cleanly, hides IME, and preserves
      // logical cursor offset and scroll position.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();

      expect(targetItem.focusNode!.hasFocus, isFalse);
      expect(textInputCalls, contains('TextInput.hide'));
      expect(targetItem.selection.baseOffset, 5);
      expect(scrollController.offset, savedScrollOffset);

      // Returning to app follows Flutter's lifecycle state machine:
      // paused -> hidden -> inactive -> resumed.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(targetItem.focusNode!.hasFocus, isFalse);
      expect(controller.crossSelection, isNull);
      expect(scrollController.offset, savedScrollOffset);
    },
  );

  group('cross-paragraph keyboard navigation (items 1-4)', () {
    testWidgets(
      'ArrowUp and ArrowDown cross paragraphs at line edges while preserving horizontal X across empty lines',
      (WidgetTester tester) async {
        final controller = LargeTextEditorController(
          initialText: 'First paragraph line\n\nThird paragraph line',
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 600,
                height: 400,
                child: LargeTextEditor(
                  controller: controller,
                  textDirection: TextDirection.ltr,
                ),
              ),
            ),
          ),
        );

        final p0 = controller.paragraphs[0];
        final p1 = controller.paragraphs[1];
        final p2 = controller.paragraphs[2];

        controller.focusParagraphAt(p0.id, 0, 12);
        await tester.pumpAndSettle();
        expect(p0.focusNode!.hasFocus, isTrue);
        expect(p0.selection.baseOffset, 12);

        // ArrowDown from p0 -> empty p1 (offset 0)
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
        expect(p1.focusNode!.hasFocus, isTrue);
        expect(p1.selection.baseOffset, 0);

        // ArrowDown from empty p1 -> p2, preserving horizontal column near offset 12
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
        expect(p2.focusNode!.hasFocus, isTrue);
        expect(p2.selection.baseOffset, inInclusiveRange(10, 14));

        // ArrowUp back through empty p1 -> p0, still preserving horizontal column
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await tester.pumpAndSettle();
        expect(p1.focusNode!.hasFocus, isTrue);

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await tester.pumpAndSettle();
        expect(p0.focusNode!.hasFocus, isTrue);
        expect(p0.selection.baseOffset, inInclusiveRange(10, 14));
      },
    );

    testWidgets(
      'ArrowDown stays inside wrapped multi-line paragraph before crossing to next paragraph',
      (WidgetTester tester) async {
        final controller = LargeTextEditorController(
          initialText: 'Alpha bravo charlie delta echo foxtrot golf hotel india juliet kilo lima\nNext paragraph',
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 240,
                height: 400,
                child: LargeTextEditor(
                  controller: controller,
                  textDirection: TextDirection.ltr,
                ),
              ),
            ),
          ),
        );

        final p0 = controller.paragraphs[0];
        final p1 = controller.paragraphs[1];

        controller.focusParagraphAt(p0.id, 0, 2);
        await tester.pumpAndSettle();
        expect(p0.isCaretOnFirstLine(), isTrue);
        expect(p0.isCaretOnLastLine(), isFalse);

        // First ArrowDown moves within p0 (does NOT jump early to p1).
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
        expect(p0.focusNode!.hasFocus, isTrue);
        expect(p0.selection.baseOffset, greaterThan(2));

        // Keep pressing ArrowDown until we reach p1.
        for (var i = 0; i < 12 && !p1.focusNode!.hasFocus; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          await tester.pumpAndSettle();
        }
        expect(p1.focusNode!.hasFocus, isTrue);

        // ArrowUp from p1 lands on the LAST visual line of p0.
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await tester.pumpAndSettle();
        expect(p0.focusNode!.hasFocus, isTrue);
        expect(p0.isCaretOnLastLine(), isTrue);
      },
    );

    testWidgets(
      'ArrowLeft and ArrowRight cross paragraph boundaries respecting LTR and RTL',
      (WidgetTester tester) async {
        // 1) LTR
        final ltrController = LargeTextEditorController(
          initialText: 'Hello\nWorld',
        );
        addTearDown(ltrController.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: LargeTextEditor(
                controller: ltrController,
                textDirection: TextDirection.ltr,
              ),
            ),
          ),
        );

        final l0 = ltrController.paragraphs[0];
        final l1 = ltrController.paragraphs[1];

        ltrController.focusParagraphAt(l0.id, 0, l0.text.length);
        await tester.pumpAndSettle();

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
        expect(l1.focusNode!.hasFocus, isTrue);
        expect(l1.selection.baseOffset, 0);

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pumpAndSettle();
        expect(l0.focusNode!.hasFocus, isTrue);
        expect(l0.selection.baseOffset, l0.text.length);

        // 2) RTL Arabic: walking continuously with ArrowRight (Flutter's logical
        // forward) from offset 0 crosses seamlessly through r0 -> r1 -> r2, and
        // ArrowLeft (Flutter's logical backward) walks cleanly back.
        final rtlController = LargeTextEditorController(
          initialText: 'مر\n\nعا',
        );
        addTearDown(rtlController.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: LargeTextEditor(
                controller: rtlController,
                textDirection: TextDirection.rtl,
                autoDetectDirection: true,
              ),
            ),
          ),
        );

        final r0 = rtlController.paragraphs[0];
        final r1 = rtlController.paragraphs[1];
        final r2 = rtlController.paragraphs[2];

        rtlController.focusParagraphAt(r0.id, 0, 0);
        await tester.pumpAndSettle();

        // Walk through r0 (length 2) then cross into r1 (empty) then r2 (offset 0).
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
        expect(r0.focusNode!.hasFocus, isTrue);
        expect(r0.selection.baseOffset, 1);

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
        expect(r0.focusNode!.hasFocus, isTrue);
        expect(r0.selection.baseOffset, 2);

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
        expect(r1.focusNode!.hasFocus, isTrue);

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
        expect(r2.focusNode!.hasFocus, isTrue);
        expect(r2.selection.baseOffset, 0);

        // Walk backward continuously with ArrowLeft: r2 -> r1 -> r0 (end).
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pumpAndSettle();
        expect(r1.focusNode!.hasFocus, isTrue);

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pumpAndSettle();
        expect(r0.focusNode!.hasFocus, isTrue);
        expect(r0.selection.baseOffset, r0.text.length);

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pumpAndSettle();
        expect(r0.focusNode!.hasFocus, isTrue);
        expect(r0.selection.baseOffset, r0.text.length - 1);
      },
    );

    testWidgets(
      'Delete key at end of paragraph merges next paragraph without leaking sentinel',
      (WidgetTester tester) async {
        final controller = LargeTextEditorController(
          initialText: 'Hello\nWorld\nEnd',
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: LargeTextEditor(
                controller: controller,
                textDirection: TextDirection.ltr,
              ),
            ),
          ),
        );

        final p0 = controller.paragraphs[0];
        controller.focusParagraphAt(p0.id, 0, p0.text.length);
        await tester.pumpAndSettle();

        await tester.sendKeyEvent(LogicalKeyboardKey.delete);
        await tester.pumpAndSettle();

        expect(controller.paragraphCount, 2);
        expect(controller.text, 'HelloWorld\nEnd');
        expect(controller.paragraphs[0].focusNode!.hasFocus, isTrue);
        expect(controller.paragraphs[0].selection.baseOffset, 5);
        expect(controller.text.contains('\u200B'), isFalse);

        // Delete at the very end of the last paragraph is a safe no-op.
        final last = controller.paragraphs.last;
        controller.focusParagraphAt(last.id, 1, last.text.length);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.delete);
        await tester.pumpAndSettle();
        expect(controller.paragraphCount, 2);
        expect(controller.text, 'HelloWorld\nEnd');
      },
    );

    testWidgets('Ctrl+End and Ctrl+Home jump to document boundaries in O(1)', (
      WidgetTester tester,
    ) async {
      final controller = LargeTextEditorController(
        initialText: List<String>.generate(
          250,
          (i) => 'Paragraph ${i + 1} content line',
        ).join('\n'),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 500,
              height: 320,
              child: LargeTextEditor(
                controller: controller,
                textDirection: TextDirection.ltr,
              ),
            ),
          ),
        ),
      );

      final first = controller.paragraphs.first;
      final last = controller.paragraphs.last;

      controller.focusParagraphAt(first.id, 0, 0);
      await tester.pumpAndSettle();
      expect(first.focusNode!.hasFocus, isTrue);

      // Ctrl+End -> jumps to end of paragraph 250.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.end);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.end);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();

      expect(last.isAttached, isTrue);
      expect(last.focusNode!.hasFocus, isTrue);
      expect(last.selection.baseOffset, last.text.length);

      // Ctrl+Home -> jumps back to start of paragraph 1.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.home);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.home);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();

      expect(first.isAttached, isTrue);
      expect(first.focusNode!.hasFocus, isTrue);
      expect(first.selection.baseOffset, 0);
    });

    testWidgets('PageDown and PageUp scroll by page and reposition caret', (
      WidgetTester tester,
    ) async {
      final scrollController = ScrollController();
      addTearDown(scrollController.dispose);
      final controller = LargeTextEditorController(
        initialText: List<String>.generate(
          80,
          (i) => 'Line ${i + 1} sample content for paging test',
        ).join('\n'),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 500,
              height: 260,
              child: LargeTextEditor(
                controller: controller,
                scrollController: scrollController,
                textDirection: TextDirection.ltr,
              ),
            ),
          ),
        ),
      );

      final first = controller.paragraphs.first;
      controller.focusParagraphAt(first.id, 0, 5);
      await tester.pumpAndSettle();
      expect(scrollController.offset, 0.0);

      // PageDown scrolls forward and focuses a paragraph further down.
      await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
      await tester.pumpAndSettle();

      final offsetAfterPageDown = scrollController.offset;
      expect(offsetAfterPageDown, greaterThan(100.0));
      final focusedAfterDown = controller.paragraphs.indexWhere(
        (p) => p.focusNode?.hasFocus ?? false,
      );
      expect(focusedAfterDown, greaterThan(0));

      // PageUp scrolls back up toward the top and moves focus upward.
      await tester.sendKeyEvent(LogicalKeyboardKey.pageUp);
      await tester.pumpAndSettle();

      expect(scrollController.offset, lessThan(offsetAfterPageDown));
      final focusedAfterUp = controller.paragraphs.indexWhere(
        (p) => p.focusNode?.hasFocus ?? false,
      );
      expect(focusedAfterUp, lessThan(focusedAfterDown));
    });
  });

  group('cross-paragraph Shift+Arrow selection (item 5)', () {
    testWidgets(
      'Shift+ArrowDown and Shift+ArrowUp promote, extend across paragraphs, reverse, and collapse cleanly',
      (WidgetTester tester) async {
        final controller = LargeTextEditorController(
          initialText: 'Line one text\nLine two text\nLine three text',
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 600,
                height: 400,
                child: LargeTextEditor(
                  controller: controller,
                  textDirection: TextDirection.ltr,
                ),
              ),
            ),
          ),
        );

        final p0 = controller.paragraphs[0];
        final p1 = controller.paragraphs[1];
        final p2 = controller.paragraphs[2];

        controller.focusParagraphAt(p0.id, 0, 5);
        await tester.pumpAndSettle();

        // Hold Shift and press ArrowDown -> promotes to cross-selection into p1.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();

        expect(controller.crossSelection, isNotNull);
        expect(
          controller.crossSelection!.base,
          DocPosition(paragraphId: p0.id, offset: 5),
        );
        expect(controller.crossSelection!.extent.paragraphId, p1.id);
        expect(controller.getSelectedText(), contains('\n'));

        // Press ArrowDown again while Shift still held -> extends into p2.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();

        expect(controller.crossSelection!.extent.paragraphId, p2.id);
        expect(controller.getSelectedText(), contains('Line two text'));

        // Press ArrowUp -> shrinks back into p1.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowUp);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowUp);
        await tester.pumpAndSettle();

        expect(controller.crossSelection!.extent.paragraphId, p1.id);

        // Press ArrowUp again -> returns to p0 at original column (collapses selection).
        await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowUp);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowUp);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pumpAndSettle();

        expect(controller.crossSelection, isNull);
        expect(p0.focusNode!.hasFocus, isTrue);
        expect(p0.selection.baseOffset, 5);
      },
    );

    testWidgets(
      'Shift+ArrowRight and Shift+ArrowLeft extend character-by-character across LTR and Arabic RTL paragraphs',
      (WidgetTester tester) async {
        final controller = LargeTextEditorController(
          initialText: 'مرحبا\nعالم',
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: LargeTextEditor(
                controller: controller,
                textDirection: TextDirection.rtl,
                autoDetectDirection: true,
              ),
            ),
          ),
        );

        final p0 = controller.paragraphs[0];
        final p1 = controller.paragraphs[1];

        // Start at offset 4 ('مرحبا' has length 5).
        controller.focusParagraphAt(p0.id, 0, 4);
        await tester.pumpAndSettle();

        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);

        // Step 1: selects last char 'ا' inside p0.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
        expect(controller.crossSelection, isNull);
        expect(
          p0.selection,
          const TextSelection(baseOffset: 4, extentOffset: 5),
        );

        // Step 2: crosses boundary into p1 offset 0 -> promotes to cross-selection ('ا\n').
        await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
        expect(controller.crossSelection, isNotNull);
        expect(controller.getSelectedText(), 'ا\n');
        expect(
          controller.crossSelection!.extent,
          DocPosition(paragraphId: p1.id, offset: 0),
        );

        // Step 3 & 4: extends into 'عا' of p1.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
        expect(controller.getSelectedText(), 'ا\nعا');

        // Reverse with Shift+ArrowLeft back to p0 offset 4 -> collapses cleanly.
        for (var i = 0; i < 4; i++) {
          await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowLeft);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowLeft);
          await tester.pumpAndSettle();
        }
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pumpAndSettle();

        expect(controller.crossSelection, isNull);
        expect(p0.focusNode!.hasFocus, isTrue);
        expect(p0.selection.baseOffset, 4);
      },
    );

    testWidgets(
      'Shift+Ctrl+End, Shift+PageDown, and plain arrow collapse work seamlessly with cross-selection',
      (WidgetTester tester) async {
        final controller = LargeTextEditorController(
          initialText: List<String>.generate(
            60,
            (i) => 'Paragraph ${i + 1} content',
          ).join('\n'),
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 500,
                height: 260,
                child: LargeTextEditor(
                  controller: controller,
                  textDirection: TextDirection.ltr,
                ),
              ),
            ),
          ),
        );

        final first = controller.paragraphs.first;
        final last = controller.paragraphs.last;

        controller.focusParagraphAt(first.id, 0, 3);
        await tester.pumpAndSettle();

        // Shift+PageDown extends selection across visible page.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.pageDown);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.pageDown);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pumpAndSettle();

        expect(controller.crossSelection, isNotNull);
        expect(
          controller.crossSelection!.base,
          DocPosition(paragraphId: first.id, offset: 3),
        );
        expect(
          controller.indexOfId(controller.crossSelection!.extent.paragraphId)!,
          greaterThan(0),
        );

        // Shift+Ctrl+End extends all the way to the end of the last paragraph.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.end);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.end);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pumpAndSettle();

        expect(
          controller.crossSelection!.extent,
          DocPosition(paragraphId: last.id, offset: last.text.length),
        );

        // Plain ArrowRight collapses cross-selection to its end and focuses last.
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();

        expect(controller.crossSelection, isNull);
        expect(last.focusNode!.hasFocus, isTrue);
        expect(last.selection.baseOffset, last.text.length);
      },
    );
  });

  group('regression tests for audit fixes', () {
    testWidgets(
      'onChanged receives exact non-duplicated text on Enter / newline split',
      (WidgetTester tester) async {
        final changes = <String>[];
        final controller = LargeTextEditorController(initialText: 'HelloWorld');
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: LargeTextEditor(
                controller: controller,
                textDirection: TextDirection.ltr,
                onChanged: changes.add,
              ),
            ),
          ),
        );

        final fieldFinder = find.byType(TextField).first;
        await tester.tap(fieldFinder);
        await tester.pumpAndSettle();

        // Simulate IME inserting a newline in the middle of "HelloWorld".
        tester.testTextInput.updateEditingValue(
          const TextEditingValue(
            text: 'Hello\nWorld',
            selection: TextSelection.collapsed(offset: 6),
          ),
        );
        await tester.pumpAndSettle();

        expect(controller.paragraphCount, 2);
        expect(controller.text, 'Hello\nWorld');
        expect(changes, isNotEmpty);
        expect(changes.last, 'Hello\nWorld');
        expect(changes, isNot(contains('HelloWorld\nWorld')));
      },
    );

    testWidgets(
      'anchor change moving mounted paragraphs between slivers keeps controllers live',
      (WidgetTester tester) async {
        final controller = LargeTextEditorController(
          initialText: List<String>.generate(30, (i) => 'Para $i').join('\n'),
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 400,
                height: 400,
                child: LargeTextEditor(
                  controller: controller,
                  textDirection: TextDirection.ltr,
                ),
              ),
            ),
          ),
        );

        // Initially anchorIndex is 0; paragraphs 0..5 are mounted in centerSliver.
        final p2 = controller.paragraphs[2];
        final p5 = controller.paragraphs[5];
        expect(p2.isAttached, isTrue);
        expect(p5.isAttached, isTrue);

        // Move anchor to p5 so p0..p4 migrate from centerSliver to the top sliver
        // within the same frame.
        controller.setAnchorId(p5.id);
        await tester.pumpAndSettle();

        // Migrated paragraph p2 must remain attached, mounted, and usable.
        expect(p2.isAttached, isTrue);
        expect(controller.mountedItems, contains(p2));
        expect(() => p2.controller!.text, returnsNormally);
        expect(() => p2.focusNode!.requestFocus(), returnsNormally);
        await tester.pumpAndSettle();
        expect(p2.focusNode!.hasFocus, isTrue);
      },
    );

    testWidgets(
      'switching controller and scrollController from null to external does not throw use-after-dispose',
      (WidgetTester tester) async {
        final externalController = LargeTextEditorController(
          initialText: 'External\nDoc',
        );
        final externalScroll = ScrollController();
        addTearDown(externalController.dispose);
        addTearDown(externalScroll.dispose);

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: LargeTextEditor(
                initialText: 'Internal\nDoc',
                textDirection: TextDirection.ltr,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: LargeTextEditor(
                controller: externalController,
                scrollController: externalScroll,
                textDirection: TextDirection.ltr,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(externalController.text, 'External\nDoc');
        expect(find.byType(ParagraphField), findsNWidgets(2));
      },
    );

    testWidgets(
      'disabling enableInteractiveSelection during cross-selection clears selection and unlocks editor',
      (WidgetTester tester) async {
        final controller = LargeTextEditorController(initialText: 'One\nTwo');
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: LargeTextEditor(
                controller: controller,
                textDirection: TextDirection.ltr,
                enableInteractiveSelection: true,
              ),
            ),
          ),
        );

        controller.selectAll();
        await tester.pumpAndSettle();
        expect(controller.isCrossSelectionActive.value, isTrue);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: LargeTextEditor(
                controller: controller,
                textDirection: TextDirection.ltr,
                enableInteractiveSelection: false,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(controller.crossSelection, isNull);
        expect(controller.isCrossSelectionActive.value, isFalse);
      },
    );

    testWidgets(
      'Clipboard PlatformException during cutCrossSelection preserves document text',
      (WidgetTester tester) async {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (MethodCall call) async {
            if (call.method == 'Clipboard.setData') {
              throw PlatformException(
                code: 'TOO_LARGE',
                message: 'TransactionTooLargeException',
              );
            }
            return null;
          },
        );
        addTearDown(() {
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          );
        });

        final controller = LargeTextEditorController(
          initialText: 'Keep me\nIntact',
        );
        addTearDown(controller.dispose);

        controller.selectAll();
        await controller.cutCrossSelection();

        expect(controller.text, 'Keep me\nIntact');
        expect(controller.crossSelection, isNotNull);
      },
    );

    testWidgets(
      'mouse right-click does not clear cross-selection or start drag selection',
      (WidgetTester tester) async {
        final controller = LargeTextEditorController(
          initialText: 'Alpha\nBeta',
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: LargeTextEditor(
                controller: controller,
                textDirection: TextDirection.ltr,
              ),
            ),
          ),
        );

        controller.selectAll();
        await tester.pumpAndSettle();
        expect(controller.crossSelection, isNotNull);

        final rect = controller.paragraphs.first.getGlobalEditableRect()!;
        final gesture = await tester.startGesture(
          rect.center,
          kind: PointerDeviceKind.mouse,
          buttons: kSecondaryMouseButton,
        );
        await gesture.up();
        await tester.pumpAndSettle();

        // Right-click must not dismiss cross-selection.
        expect(controller.crossSelection, isNotNull);
      },
    );

    testWidgets(
      'controller API guards: paragraphs is unmodifiable, unknown anchor ignored, invalid split safe, merge clears cross-selection',
      (WidgetTester tester) async {
        final controller = LargeTextEditorController(initialText: 'A\nB\nC');
        addTearDown(controller.dispose);

        expect(() => controller.paragraphs.clear(), throwsUnsupportedError);

        final initialAnchor = controller.anchorIndex;
        controller.setAnchorId(999999);
        expect(controller.anchorIndex, initialAnchor);

        controller.splitParagraph(controller.paragraphs[0], const [], 0, 0);
        expect(controller.paragraphCount, 3);

        controller.selectAll();
        expect(controller.isCrossSelectionActive.value, isTrue);
        controller.mergeWithPrevious(controller.paragraphs[1]);
        expect(controller.crossSelection, isNull);
        expect(controller.isCrossSelectionActive.value, isFalse);
        expect(controller.text, 'AB\nC');
      },
    );

    testWidgets(
      'multi-touch on editor while dragging handle does not permanently lock pointer input',
      (WidgetTester tester) async {
        final controller = LargeTextEditorController(
          initialText: 'First line\nSecond line',
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: LargeTextEditor(
                controller: controller,
                textDirection: TextDirection.ltr,
              ),
            ),
          ),
        );

        controller.selectAll();
        await tester.pumpAndSettle();

        final p0Rect = controller.paragraphs[0].getGlobalEditableRect()!;
        final endHandleCenter = tester.getCenter(
          find.byKey(LargeTextEditorKeys.endHandle),
        );

        // Finger 1 presses down on editor, Finger 2 starts dragging end handle,
        // then Finger 1 lifts while handle drag is active, then Finger 2 lifts.
        final finger1 = await tester.startGesture(p0Rect.center, pointer: 10);
        final finger2 = await tester.startGesture(endHandleCenter, pointer: 11);
        await tester.pump();
        await finger1.up();
        await tester.pump();
        await finger2.up();
        await tester.pumpAndSettle();

        // Editor must still accept a normal tap to dismiss cross-selection.
        expect(controller.crossSelection, isNotNull);
        await tester.tapAt(p0Rect.center);
        await tester.pumpAndSettle();
        expect(controller.crossSelection, isNull);
      },
    );

    testWidgets(
      'autofocus does not steal focus again when paragraph 0 scrolls out and back in',
      (WidgetTester tester) async {
        final scrollController = ScrollController();
        final otherFocus = FocusNode();
        addTearDown(scrollController.dispose);
        addTearDown(otherFocus.dispose);

        final controller = LargeTextEditorController(
          initialText: List<String>.generate(
            120,
            (i) => 'Line $i sample',
          ).join('\n'),
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  TextField(focusNode: otherFocus),
                  Expanded(
                    child: LargeTextEditor(
                      controller: controller,
                      scrollController: scrollController,
                      textDirection: TextDirection.ltr,
                      autofocus: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(controller.paragraphs[0].focusNode?.hasFocus, isTrue);

        // Focus external field, scroll far away so paragraph 0 unmounts, then
        // scroll back to top. Paragraph 0 must NOT steal focus back.
        otherFocus.requestFocus();
        await tester.pumpAndSettle();
        expect(otherFocus.hasFocus, isTrue);

        scrollController.jumpTo(2000);
        await tester.pumpAndSettle();
        expect(controller.paragraphs[0].isAttached, isFalse);

        scrollController.jumpTo(0);
        await tester.pumpAndSettle();
        expect(controller.paragraphs[0].isAttached, isTrue);
        expect(otherFocus.hasFocus, isTrue);
        expect(controller.paragraphs[0].focusNode?.hasFocus, isFalse);
      },
    );
  });

  group('customizable selection toolbar', () {
    testWidgets(
      'toolbarDisplayMode supports icons and iconsAndText with tooltips',
      (WidgetTester tester) async {
        final controller = LargeTextEditorController(initialText: 'One\nTwo');
        addTearDown(controller.dispose);

        // 1) icons only
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: LargeTextEditor(
                controller: controller,
                textDirection: TextDirection.ltr,
                toolbarDisplayMode: LargeTextToolbarDisplayMode.icons,
              ),
            ),
          ),
        );

        controller.selectAll();
        await tester.pumpAndSettle();

        expect(find.byIcon(Icons.copy), findsOneWidget);
        expect(find.byIcon(Icons.content_cut), findsOneWidget);
        expect(find.byIcon(Icons.content_paste), findsOneWidget);
        expect(find.byIcon(Icons.delete_outline), findsOneWidget);
        expect(find.byIcon(Icons.select_all), findsOneWidget);
        expect(find.text('Copy'), findsNothing);
        expect(find.byTooltip('Copy'), findsOneWidget);

        // 2) iconsAndText
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: LargeTextEditor(
                controller: controller,
                textDirection: TextDirection.ltr,
                toolbarDisplayMode: LargeTextToolbarDisplayMode.iconsAndText,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byIcon(Icons.copy), findsOneWidget);
        expect(find.text('Copy'), findsOneWidget);
        expect(find.byIcon(Icons.delete_outline), findsOneWidget);
        expect(find.text('Delete'), findsOneWidget);

        await tester.tap(find.byIcon(Icons.delete_outline));
        await tester.pumpAndSettle();
        expect(controller.text, '');
      },
    );

    testWidgets(
      'selectionToolbarBuilder caches across scroll frames, hides while dragging handle, and supports tall custom menus',
      (WidgetTester tester) async {
        var buildCount = 0;
        final scrollController = ScrollController();
        addTearDown(scrollController.dispose);
        final controller = LargeTextEditorController(
          initialText: List<String>.generate(
            40,
            (i) => 'Paragraph $i content',
          ).join('\n'),
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 360,
                height: 400,
                child: LargeTextEditor(
                  controller: controller,
                  scrollController: scrollController,
                  textDirection: TextDirection.ltr,
                  selectionToolbarBuilder: (context, ctrl) {
                    buildCount++;
                    return Material(
                      elevation: 4,
                      child: SizedBox(
                        width: 420,
                        height: 96,
                        child: Center(
                          child: Text('Custom ${ctrl.paragraphCount}'),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        );

        controller.setCrossSelection(
          DocSelection(
            base: DocPosition(
              paragraphId: controller.paragraphs[1].id,
              offset: 0,
            ),
            extent: DocPosition(
              paragraphId: controller.paragraphs[3].id,
              offset: 5,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Custom 40'), findsOneWidget);
        final countBeforeScroll = buildCount;

        // Scrolling while cross-selection is active must NOT rebuild toolbarBuilder.
        scrollController.jumpTo(40);
        await tester.pumpAndSettle();
        scrollController.jumpTo(80);
        await tester.pumpAndSettle();
        expect(buildCount, countBeforeScroll);

        // Dragging a selection handle hides the toolbar until release.
        final handleCenter = tester.getCenter(
          find.byKey(LargeTextEditorKeys.endHandle),
        );
        final gesture = await tester.startGesture(handleCenter);
        await gesture.moveBy(const Offset(10, 15));
        await tester.pumpAndSettle();
        expect(find.byKey(LargeTextEditorKeys.selectionToolbar), findsNothing);

        await gesture.up();
        await tester.pumpAndSettle();
        expect(
          find.byKey(LargeTextEditorKeys.selectionToolbar),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'onShare displays Share button in normal and readOnly modes and passes selected text',
      (WidgetTester tester) async {
        String? sharedText;
        final controller = LargeTextEditorController(
          initialText: 'مرحبا\nبالعالم',
        );
        addTearDown(controller.dispose);

        // Without onShare: Share button is hidden.
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: LargeTextEditor(
                controller: controller,
                textDirection: TextDirection.rtl,
              ),
            ),
          ),
        );
        controller.selectAll();
        await tester.pumpAndSettle();
        expect(find.text('مشاركة'), findsNothing);

        // With onShare in readOnly + iconsAndText mode: Share button is shown and works.
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: LargeTextEditor(
                controller: controller,
                textDirection: TextDirection.rtl,
                readOnly: true,
                toolbarDisplayMode: LargeTextToolbarDisplayMode.iconsAndText,
                onShare: (text) => sharedText = text,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('مشاركة'), findsOneWidget);
        expect(find.byIcon(Icons.share), findsOneWidget);

        await tester.tap(find.text('مشاركة'));
        await tester.pumpAndSettle();

        expect(sharedText, 'مرحبا\nبالعالم');
        expect(controller.crossSelection, isNull);
      },
    );

    testWidgets(
      'releasing endHandle after auto-scrolling startHandle off-screen stops auto-scroll and restores toolbar',
      (WidgetTester tester) async {
        final scrollController = ScrollController();
        addTearDown(scrollController.dispose);
        final controller = LargeTextEditorController(
          initialText: List<String>.generate(
            80,
            (i) => 'Paragraph ${i + 1} content for handle auto-scroll test',
          ).join('\n'),
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 400,
                height: 260,
                child: LargeTextEditor(
                  controller: controller,
                  scrollController: scrollController,
                  textDirection: TextDirection.ltr,
                ),
              ),
            ),
          ),
        );

        controller.setCrossSelection(
          DocSelection(
            base: DocPosition(
              paragraphId: controller.paragraphs[0].id,
              offset: 0,
            ),
            extent: DocPosition(
              paragraphId: controller.paragraphs[2].id,
              offset: 5,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(LargeTextEditorKeys.startHandle), findsOneWidget);
        expect(find.byKey(LargeTextEditorKeys.endHandle), findsOneWidget);

        // Drag endHandle to the bottom edge so auto-scroll runs until startHandle
        // scrolls off the top of the viewport.
        final endHandleCenter = tester.getCenter(
          find.byKey(LargeTextEditorKeys.endHandle),
        );
        final gesture = await tester.startGesture(endHandleCenter);
        await gesture.moveTo(const Offset(200, 240));
        await tester.pump();
        await gesture.moveTo(const Offset(200, 250));
        for (var i = 0; i < 30; i++) {
          await tester.pump(const Duration(milliseconds: 20));
        }

        expect(scrollController.offset, greaterThan(100));
        expect(find.byKey(LargeTextEditorKeys.startHandle), findsNothing);
        expect(find.byKey(LargeTextEditorKeys.selectionToolbar), findsNothing);

        // Release finger: auto-scroll must stop immediately and toolbar must return.
        await gesture.up();
        await tester.pump();
        final offsetOnRelease = scrollController.offset;

        for (var i = 0; i < 15; i++) {
          await tester.pump(const Duration(milliseconds: 20));
        }
        expect(scrollController.offset, offsetOnRelease);
        expect(
          find.byKey(LargeTextEditorKeys.selectionToolbar),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'autoScrollSpeed controls edge auto-scroll rate and 0 disables it',
      (WidgetTester tester) async {
        Future<double> measureScrollDistance(double speed) async {
          final scrollController = ScrollController();
          final controller = LargeTextEditorController(
            initialText: List<String>.generate(
              80,
              (i) => 'Line ${i + 1} auto scroll speed test',
            ).join('\n'),
          );
          try {
            await tester.pumpWidget(
              MaterialApp(
                home: Scaffold(
                  body: SizedBox(
                    width: 400,
                    height: 260,
                    child: LargeTextEditor(
                      controller: controller,
                      scrollController: scrollController,
                      textDirection: TextDirection.ltr,
                      autoScrollSpeed: speed,
                    ),
                  ),
                ),
              ),
            );

            controller.setCrossSelection(
              DocSelection(
                base: DocPosition(
                  paragraphId: controller.paragraphs[0].id,
                  offset: 0,
                ),
                extent: DocPosition(
                  paragraphId: controller.paragraphs[1].id,
                  offset: 4,
                ),
              ),
            );
            await tester.pumpAndSettle();

            final endHandleCenter = tester.getCenter(
              find.byKey(LargeTextEditorKeys.endHandle),
            );
            final gesture = await tester.startGesture(endHandleCenter);
            await gesture.moveTo(const Offset(200, 240));
            await tester.pump();
            await gesture.moveTo(const Offset(200, 250));
            for (var i = 0; i < 12; i++) {
              await tester.pump(const Duration(milliseconds: 20));
            }
            final scrolled = scrollController.offset;
            await gesture.up();
            await tester.pumpAndSettle();
            return scrolled;
          } finally {
            await tester.pumpWidget(const SizedBox.shrink());
            controller.dispose();
            scrollController.dispose();
          }
        }

        final zeroDistance = await measureScrollDistance(0);
        final slowDistance = await measureScrollDistance(6);
        final fastDistance = await measureScrollDistance(24);

        expect(zeroDistance, 0.0);
        expect(slowDistance, greaterThan(0));
        expect(fastDistance, greaterThan(slowDistance * 2));
      },
    );
  });

  group('mobile web compatibility', () {
    setUp(() {
      debugIsMobileWebOverride = true;
    });

    tearDown(() {
      debugIsMobileWebOverride = null;
    });

    testWidgets(
      'Enter on non-empty and empty sentinel paragraphs creates new lines instead of deleting them',
      (WidgetTester tester) async {
        final controller = LargeTextEditorController(initialText: 'Hello');
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: LargeTextEditor(
                controller: controller,
                textDirection: TextDirection.ltr,
              ),
            ),
          ),
        );

        // Focus first paragraph at end of "Hello".
        await tester.tap(find.byType(TextField).first);
        await tester.pumpAndSettle();
        controller.paragraphs[0].setLogicalCursor(5);

        // First Enter creates an empty sentinel paragraph.
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(controller.paragraphCount, 2);
        expect(controller.text, 'Hello\n');
        expect(controller.paragraphs[1].hasSentinel, isTrue);
        expect(controller.paragraphs[1].focusNode?.hasFocus, isTrue);

        // Second Enter on the empty sentinel paragraph must create a 3rd
        // paragraph rather than deleting the 2nd paragraph.
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(controller.paragraphCount, 3);
        expect(controller.text, 'Hello\n\n');
        expect(controller.paragraphs[2].focusNode?.hasFocus, isTrue);

        // Backspace on the empty 3rd paragraph still merges back to 2 lines.
        await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
        await tester.pumpAndSettle();
        expect(controller.paragraphCount, 2);
        expect(controller.text, 'Hello\n');
      },
    );

    test('deferred mobile web sentinel backspace avoids false delete when IME clears sentinel before newline', () async {
      final item = ParagraphItem(id: 1, hasSentinel: true, initialText: '');
      var backspaceCount = 0;
      List<String>? splitParts;

      final formatter = ParagraphInputFormatter(
        item: item,
        onSplit: (parts, _, _) => splitParts = parts,
        onBackspaceAtStart: () => backspaceCount++,
        deferEmptySentinelBackspace: true,
      );
      addTearDown(formatter.dispose);

      const oldVal = TextEditingValue(
        text: kBackspaceSentinel,
        selection: TextSelection.collapsed(offset: 1),
      );

      // Step 1: Mobile IME transiently clears lone sentinel to "".
      final afterClear = formatter.formatEditUpdate(
        oldVal,
        const TextEditingValue(
          text: '',
          selection: TextSelection.collapsed(offset: 0),
        ),
      );
      expect(afterClear.text, kBackspaceSentinel);
      expect(backspaceCount, 0);

      // Step 2: Newline arrives right after (cancelling the deferred merge).
      formatter.formatEditUpdate(
        oldVal,
        const TextEditingValue(
          text: '\n',
          selection: TextSelection.collapsed(offset: 1),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 90));
      expect(backspaceCount, 0);
      expect(splitParts, <String>['', '']);

      // Step 3: Genuine soft-keyboard backspace with no follow-up newline
      // still triggers merge after the short delay.
      formatter.formatEditUpdate(
        oldVal,
        const TextEditingValue(
          text: '',
          selection: TextSelection.collapsed(offset: 0),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 90));
      expect(backspaceCount, 1);
    });

    test('newline inserted before sentinel strips stray sentinel and composing prevents false backspace', () {
      final item = ParagraphItem(id: 2, hasSentinel: true, initialText: 'abc');
      List<String>? splitParts;
      var targetPart = -1;
      var targetCursor = -1;

      final formatter = ParagraphInputFormatter(
        item: item,
        onSplit: (parts, partIndex, cursor) {
          splitParts = parts;
          targetPart = partIndex;
          targetCursor = cursor;
        },
        onBackspaceAtStart: () {},
      );
      addTearDown(formatter.dispose);

      // Active composing on lone sentinel is not a backspace.
      expect(
        isSentinelBackspace(
          const TextEditingValue(
            text: kBackspaceSentinel,
            selection: TextSelection.collapsed(offset: 1),
            composing: TextRange(start: 0, end: 1),
          ),
          const TextEditingValue(
            text: '',
            selection: TextSelection.collapsed(offset: 0),
          ),
        ),
        isFalse,
      );

      // Enter inserted at raw offset 0 before the sentinel must not leak
      // '\u200B' into the second paragraph.
      formatter.formatEditUpdate(
        const TextEditingValue(
          text: '${kBackspaceSentinel}abc',
          selection: TextSelection.collapsed(offset: 1),
        ),
        const TextEditingValue(
          text: '\n${kBackspaceSentinel}abc',
          selection: TextSelection.collapsed(offset: 1),
        ),
      );
      expect(splitParts, <String>['', 'abc']);
      expect(targetPart, 1);
      expect(targetCursor, 0);
    });

    testWidgets(
      'delayed native selection and PointerCancelEvent promote to cross-paragraph handles that drag across paragraphs',
      (WidgetTester tester) async {
        final controller = LargeTextEditorController(
          initialText: 'First paragraph text\nSecond paragraph text',
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 400,
                height: 300,
                child: LargeTextEditor(
                  controller: controller,
                  textDirection: TextDirection.ltr,
                ),
              ),
            ),
          ),
        );

        // 1) Simulate async mobile browser DOM selectionchange updating
        // TextEditingController.selection after pointer up/cancel.
        final p0 = controller.paragraphs[0];
        p0.controller!.selection = const TextSelection(
          baseOffset: 0,
          extentOffset: 5,
        );
        await tester.pumpAndSettle();

        expect(controller.crossSelection, isNotNull);
        expect(controller.getSelectedText(), 'First');
        expect(find.byKey(LargeTextEditorKeys.startHandle), findsOneWidget);
        expect(find.byKey(LargeTextEditorKeys.endHandle), findsOneWidget);
        expect(
          find.byKey(LargeTextEditorKeys.selectionToolbar),
          findsOneWidget,
        );

        // 2) Dragging endHandle crosses smoothly into the second paragraph.
        final endHandleCenter = tester.getCenter(
          find.byKey(LargeTextEditorKeys.endHandle),
        );
        final secondFieldCenter = tester.getCenter(
          find.byType(TextField).at(1),
        );
        final drag = await tester.startGesture(endHandleCenter);
        await drag.moveTo(secondFieldCenter);
        await tester.pumpAndSettle();
        await drag.up();
        await tester.pumpAndSettle();

        expect(controller.getSelectedText(), contains('\n'));
        expect(controller.getNormalizedCrossSelection()?.endIndex, 1);

        // 3) PointerCancelEvent after touch selection also promotes cleanly.
        controller.clearCrossSelection();
        await tester.pumpAndSettle();

        final firstFieldCenter = tester.getCenter(find.byType(TextField).first);
        final touch = await tester.startGesture(
          firstFieldCenter,
          kind: PointerDeviceKind.touch,
        );
        p0.controller!.selection = const TextSelection(
          baseOffset: 6,
          extentOffset: 15,
        );
        await touch.cancel();
        await tester.pumpAndSettle();

        expect(controller.crossSelection, isNotNull);
        expect(controller.getSelectedText(), 'paragraph');
      },
    );
  });

  group('regression tests for full library audit', () {
    testWidgets(
      'clearing cross-selection while dragging a handle stops auto-scroll and keeps pointer input unlocked',
      (WidgetTester tester) async {
        final scrollController = ScrollController();
        addTearDown(scrollController.dispose);
        final controller = LargeTextEditorController(
          initialText: List<String>.generate(
            60,
            (i) => 'Paragraph ${i + 1} content for handle clear test',
          ).join('\n'),
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 400,
                height: 260,
                child: LargeTextEditor(
                  controller: controller,
                  scrollController: scrollController,
                  textDirection: TextDirection.ltr,
                ),
              ),
            ),
          ),
        );

        controller.setCrossSelection(
          DocSelection(
            base: DocPosition(
              paragraphId: controller.paragraphs[0].id,
              offset: 0,
            ),
            extent: DocPosition(
              paragraphId: controller.paragraphs[2].id,
              offset: 5,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final endHandleCenter = tester.getCenter(
          find.byKey(LargeTextEditorKeys.endHandle),
        );
        final gesture = await tester.startGesture(endHandleCenter);
        await gesture.moveTo(const Offset(200, 250));
        await tester.pump(const Duration(milliseconds: 50));

        // Clear selection externally while handle drag & auto-scroll are active.
        controller.clearCrossSelection();
        await tester.pump();
        final offsetAfterClear = scrollController.offset;

        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 20));
        }

        // Selection must stay cleared and auto-scroll must remain stopped.
        expect(controller.crossSelection, isNull);
        expect(controller.isCrossSelectionActive.value, isFalse);
        expect(scrollController.offset, offsetAfterClear);

        await gesture.up();
        await tester.pumpAndSettle();

        // Editor must still respond to normal taps (not permanently locked).
        controller.selectAll();
        await tester.pumpAndSettle();
        expect(controller.crossSelection, isNotNull);

        final visibleRect = controller.mountedItems.first
            .getGlobalEditableRect()!;
        await tester.tapAt(visibleRect.center);
        await tester.pumpAndSettle();
        expect(controller.crossSelection, isNull);
      },
    );

    testWidgets(
      'unmounting LargeTextEditor with internal controller mid-handle-drag does not throw',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 400,
                height: 300,
                child: LargeTextEditor(
                  initialText: 'First line\nSecond line',
                  textDirection: TextDirection.ltr,
                ),
              ),
            ),
          ),
        );

        final field = tester.widget<ParagraphField>(
          find.byType(ParagraphField).first,
        );
        field.controller.selectAll();
        await tester.pumpAndSettle();

        final endHandleCenter = tester.getCenter(
          find.byKey(LargeTextEditorKeys.endHandle),
        );
        final gesture = await tester.startGesture(endHandleCenter);
        // Drag end handle back to start so norm.isCollapsed becomes true.
        final startHandleCenter = tester.getCenter(
          find.byKey(LargeTextEditorKeys.startHandle),
        );
        await gesture.moveTo(startHandleCenter);
        await tester.pump();

        // Unmount editor while handle drag is still active.
        await tester.pumpWidget(const MaterialApp(home: Scaffold()));
        await gesture.up();
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'setting invalid DocSelection clears selection instead of locking editor',
      (WidgetTester tester) async {
        final controller = LargeTextEditorController(initialText: 'One\nTwo');
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: LargeTextEditor(
                controller: controller,
                textDirection: TextDirection.ltr,
              ),
            ),
          ),
        );

        controller.setCrossSelection(
          const DocSelection(
            base: DocPosition(paragraphId: 99999, offset: 0),
            extent: DocPosition(paragraphId: 99998, offset: 1),
          ),
        );
        await tester.pumpAndSettle();

        expect(controller.crossSelection, isNull);
        expect(controller.isCrossSelectionActive.value, isFalse);
      },
    );

    testWidgets(
      'releasing mouse cross-selection drag back at starting point clears collapsed selection',
      (WidgetTester tester) async {
        final controller = LargeTextEditorController(
          initialText: 'Alpha line\nBeta line',
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: LargeTextEditor(
                controller: controller,
                textDirection: TextDirection.ltr,
              ),
            ),
          ),
        );

        final p0Rect = controller.paragraphs[0].getGlobalEditableRect()!;
        final p1Rect = controller.paragraphs[1].getGlobalEditableRect()!;
        final startPoint = Offset(p0Rect.left + 20, p0Rect.center.dy);

        final gesture = await tester.startGesture(
          startPoint,
          kind: PointerDeviceKind.mouse,
          buttons: kPrimaryMouseButton,
        );
        await gesture.moveTo(Offset(p1Rect.left + 20, p1Rect.center.dy));
        await tester.pump();
        expect(controller.crossSelection, isNotNull);

        // Drag back to the exact starting point and release.
        await gesture.moveTo(startPoint);
        await tester.pump();
        await gesture.up();
        await tester.pumpAndSettle();

        expect(controller.crossSelection, isNull);
        expect(find.byKey(LargeTextEditorKeys.selectionToolbar), findsNothing);
      },
    );

    testWidgets(
      'pre-mount jumpToParagraph and controller.text replacement scroll reset work cleanly',
      (WidgetTester tester) async {
        final scrollController = ScrollController();
        addTearDown(scrollController.dispose);
        final controller = LargeTextEditorController(
          initialText: List<String>.generate(
            120,
            (i) => 'Line ${i + 1} content',
          ).join('\n'),
        );
        addTearDown(controller.dispose);

        // Call jumpToParagraph before LargeTextEditor is mounted.
        controller.jumpToParagraph(60, logicalOffset: 4);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 400,
                height: 260,
                child: LargeTextEditor(
                  controller: controller,
                  scrollController: scrollController,
                  textDirection: TextDirection.ltr,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(controller.paragraphs[60].isAttached, isTrue);
        expect(controller.paragraphs[60].focusNode?.hasFocus, isTrue);
        expect(controller.paragraphs[60].selection.baseOffset, 4);

        // Scroll away, then replace entire document via controller.text = ...
        scrollController.jumpTo(300);
        await tester.pumpAndSettle();
        expect(scrollController.offset, 300);

        controller.text = List<String>.generate(
          80,
          (i) => 'Replacement ${i + 1}',
        ).join('\n');
        await tester.pumpAndSettle();

        expect(scrollController.offset, 0.0);
        expect(controller.paragraphs.first.isAttached, isTrue);
      },
    );

    test(
      'ParagraphInputFormatter preserves IME composing range when restoring sentinel',
      () {
        final item = ParagraphItem(id: 1, hasSentinel: true, initialText: '');
        final formatter = ParagraphInputFormatter(
          item: item,
          onSplit: (_, _, _) {},
          onBackspaceAtStart: () {},
        );
        addTearDown(formatter.dispose);

        final formatted = formatter.formatEditUpdate(
          const TextEditingValue(
            text: kBackspaceSentinel,
            selection: TextSelection.collapsed(offset: 1),
          ),
          const TextEditingValue(
            text: 'hello',
            selection: TextSelection.collapsed(offset: 5),
            composing: TextRange(start: 0, end: 5),
          ),
        );

        expect(formatted.text, '${kBackspaceSentinel}hello');
        expect(formatted.selection, const TextSelection.collapsed(offset: 6));
        expect(formatted.composing, const TextRange(start: 1, end: 6));
      },
    );

    test(
      'mountedItems is unmodifiable and NormalizedDocSelection supports value equality',
      () {
        final controller = LargeTextEditorController(initialText: 'A\nB');
        addTearDown(controller.dispose);

        expect(
          () => (controller.mountedItems as Set<ParagraphItem>).clear(),
          throwsUnsupportedError,
        );

        const a = NormalizedDocSelection(
          start: DocPosition(paragraphId: 0, offset: 1),
          end: DocPosition(paragraphId: 1, offset: 2),
          startIndex: 0,
          endIndex: 1,
        );
        const b = NormalizedDocSelection(
          start: DocPosition(paragraphId: 0, offset: 1),
          end: DocPosition(paragraphId: 1, offset: 2),
          startIndex: 0,
          endIndex: 1,
        );
        expect(a, equals(b));
        expect(a.hashCode, equals(b.hashCode));
      },
    );
  });
}
