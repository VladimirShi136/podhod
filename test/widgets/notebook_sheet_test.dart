import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podhod/core/theme/app_metrics.dart';
import 'package:podhod/core/widgets/notebook_sheet.dart';
import 'package:podhod/features/today/rest_timer.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

void main() {
  testWidgets('окно оставляет одну клетку над содержимым под скотч', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NotebookSheetFrame(
            child: SingleChildScrollView(child: SizedBox(height: 1000)),
          ),
        ),
      ),
    );

    final padding = tester.widget<Padding>(
      find
          .descendant(
            of: find.byType(NotebookSheetFrame),
            matching: find.byType(Padding),
          )
          .first,
    );
    expect(
      padding.padding,
      const EdgeInsets.only(top: AppMetrics.notebookSheetContentTopInset),
    );
  });

  testWidgets('клетка окна прокручивается вместе с содержимым', (tester) async {
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 320,
              height: 480,
              child: NotebookSheetFrame(
                child: SingleChildScrollView(
                  controller: scrollController,
                  child: ColoredBox(
                    color: Colors.white,
                    child: SizedBox(width: 320, height: 1000),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    final grid = find.descendant(
      of: find.byType(NotebookSheetFrame),
      matching: find.byType(CustomPaint),
    );
    final before = tester.widget<CustomPaint>(grid.first);
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -120),
    );
    await tester.pumpAndSettle();
    final after = tester.widget<CustomPaint>(grid.first);

    expect(scrollController.offset, greaterThan(0));
    expect(after.painter!.shouldRepaint(before.painter!), isTrue);
  });

  testWidgets('свайп можно удержать, закрыть или отпустить с возвратом', (
    tester,
  ) async {
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showNotebookSheet<void>(
                  context: context,
                  builder: (_) => SizedBox(
                    height: 500,
                    child: SingleChildScrollView(
                      controller: scrollController,
                      child: SizedBox(height: 1000, child: Text('Содержимое')),
                    ),
                  ),
                ),
                child: const Text('Открыть'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Открыть'));
    await tester.pumpAndSettle();
    expect(find.byType(NotebookSheetFrame), findsOneWidget);

    final scrollView = find.byType(SingleChildScrollView);
    final start = tester.getCenter(scrollView);
    final gesture = await tester.startGesture(start);
    for (var i = 1; i <= 4; i++) {
      await gesture.moveTo(start + Offset(0, i * 12));
      await tester.pump(const Duration(milliseconds: 40));
    }
    expect(scrollController.offset, 0);
    for (var i = 5; i <= 10; i++) {
      await gesture.moveTo(start + Offset(0, i * 12));
      await tester.pump(const Duration(milliseconds: 40));
    }
    for (var i = 11; i <= 15; i++) {
      await gesture.moveTo(start + Offset(0, i * 12));
      await tester.pump(const Duration(milliseconds: 40));
    }
    expect(find.byType(NotebookSheetFrame), findsOneWidget);
    final heldTransform = tester.widget<Transform>(
      find.byKey(const ValueKey('notebook-sheet-drag')),
    );
    expect(heldTransform.transform.getTranslation().y, greaterThan(0));
    await gesture.moveTo(start);
    await tester.pump(const Duration(milliseconds: 40));
    final returnedTransform = tester.widget<Transform>(
      find.byKey(const ValueKey('notebook-sheet-drag')),
    );
    expect(returnedTransform.transform.getTranslation().y, 0);
    await gesture.moveTo(start - const Offset(0, 40));
    await tester.pump(const Duration(milliseconds: 40));
    expect(scrollController.offset, 0);
    await gesture.up();
    await tester.pumpAndSettle();

    expect(find.byType(NotebookSheetFrame), findsOneWidget);

    final closeStart = tester.getCenter(find.byType(SingleChildScrollView));
    final closeGesture = await tester.startGesture(closeStart);
    for (var i = 1; i <= 15; i++) {
      await closeGesture.moveTo(closeStart + Offset(0, i * 12));
      await tester.pump(const Duration(milliseconds: 40));
    }
    await closeGesture.up();
    await tester.pumpAndSettle();

    expect(find.byType(NotebookSheetFrame), findsNothing);

    await tester.tap(find.text('Открыть'));
    await tester.pumpAndSettle();
    final secondStart = tester.getCenter(find.byType(SingleChildScrollView));
    final shortGesture = await tester.startGesture(secondStart);
    for (var i = 1; i <= 4; i++) {
      await shortGesture.moveTo(secondStart + Offset(0, i * 12));
      await tester.pump(const Duration(milliseconds: 40));
    }
    await shortGesture.up();
    await tester.pumpAndSettle();

    expect(find.byType(NotebookSheetFrame), findsOneWidget);
    final resetTransform = tester.widget<Transform>(
      find.byKey(const ValueKey('notebook-sheet-drag')),
    );
    expect(resetTransform.transform.getTranslation().y, 0);
  });

  testWidgets('секундомер редактора упражнения доступен без отдыха', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: Scaffold(body: RestTimerBar())),
      ),
    );

    expect(find.text('Секундомер'), findsOneWidget);
    await tester.tap(find.byTooltip('Запустить секундомер'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('0:01'), findsOneWidget);

    await tester.tap(find.byTooltip('Сбросить секундомер'));
    await tester.pump();
    expect(find.text('0:00'), findsOneWidget);
  });
}
