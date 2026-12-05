import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podhod/core/theme/app_colors.dart';
import 'package:podhod/core/theme/app_metrics.dart';
import 'package:podhod/core/widgets/notebook_widgets.dart';
import 'package:podhod/core/widgets/paper_lines.dart';
import 'package:podhod/data/db/database.dart';
import 'package:podhod/data/providers.dart';
import 'package:podhod/data/repositories/program_repository.dart';
import 'package:podhod/features/programs/program_sheet.dart';
import 'package:podhod/features/programs/programs_page.dart';
import 'package:podhod/notebook/notebook_scope.dart';

void main() {
  late AppDatabase db;
  late int programId;
  late String exerciseName;

  setUp(() async {
    db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    final repository = ProgramRepository(db);
    final exercise = (await db.select(db.exercises).get()).first;
    exerciseName = exercise.name;
    programId = await repository.create('Программа');
    await repository.addExercise(programId, exercise.id);
  });

  tearDown(() => db.close());

  testWidgets(
    'кнопки программы стоят по клеткам и удаление оформлено единообразно',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            home: Scaffold(
              body: ProgramSheet(programId: programId, onApplied: (_) {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final itemName = find.text(exerciseName);
      final itemRow = find.ancestor(
        of: itemName,
        matching: find.byType(LineSnap),
      );
      final itemRowRect = tester.getRect(itemRow.first);
      expect(
        tester.getCenter(itemName).dy,
        closeTo(itemRowRect.top + AppMetrics.notebookLine / 2, 1),
      );
      final upArrow = tester.getCenter(find.byIcon(Icons.keyboard_arrow_up));
      final downArrow = tester.getCenter(
        find.byIcon(Icons.keyboard_arrow_down),
      );
      expect(
        (upArrow.dy + downArrow.dy) / 2,
        closeTo(tester.getCenter(itemName).dy, 1),
      );
      expect(
        tester.getCenter(find.byTooltip('Убрать')).dy,
        closeTo(tester.getCenter(itemName).dy, 1),
      );

      final buttons = find.byType(NotebookButton);
      expect(buttons, findsNWidgets(3));
      final firstButtonRect = tester.getRect(buttons.at(0));
      expect(
        firstButtonRect.top - itemRowRect.bottom,
        closeTo(AppMetrics.notebookLine, 1),
      );
      for (var index = 0; index < 2; index++) {
        final current = tester.getRect(buttons.at(index));
        final next = tester.getRect(buttons.at(index + 1));
        expect(
          next.top - current.top,
          closeTo(AppMetrics.notebookButtonHeight, 1),
        );
      }

      final deleteButton = tester.widget<NotebookButton>(buttons.at(2));
      expect(deleteButton.icon, Icons.delete_outline);
      expect(deleteButton.variant, NotebookButtonVariant.danger);
      expect(
        tester.widget<Text>(find.text('Удалить программу')).style?.color,
        AppColors.red,
      );
      final deleteMaterial = find.descendant(
        of: buttons.at(2),
        matching: find.byType(Material),
      );
      expect(tester.widget<Material>(deleteMaterial).color, AppColors.paper);
      final shape =
          tester.widget<Material>(deleteMaterial).shape!
              as RoundedRectangleBorder;
      expect(shape.side.color, AppColors.red);
      final outlineMaterial = find.descendant(
        of: buttons.at(0),
        matching: find.byType(Material),
      );
      expect(tester.widget<Material>(outlineMaterial).color, AppColors.paper);
    },
  );

  testWidgets('кнопка каталога упражнений имеет зелёный фон', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          home: NotebookScope(
            goTo: (_) {},
            goBack: () {},
            flipCurrentPage: (_) {},
            child: const Scaffold(body: ProgramsPage()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final catalogButton = find.ancestor(
      of: find.text('📖 Каталог упражнений'),
      matching: find.byType(NotebookButton),
    );
    final material = find.descendant(
      of: catalogButton,
      matching: find.byType(Material),
    );
    expect(tester.widget<Material>(material).color, AppColors.green);
  });
}
