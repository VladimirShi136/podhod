import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podhod/core/theme/app_colors.dart';
import 'package:podhod/core/widgets/notebook_widgets.dart';
import 'package:podhod/core/widgets/paper_lines.dart';
import 'package:podhod/data/db/database.dart';
import 'package:podhod/data/providers.dart';
import 'package:podhod/data/repositories/workout_repository.dart';
import 'package:podhod/features/catalog/catalog_sheet.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
  });

  tearDown(() => db.close());

  testWidgets('ошибка добавления упражнения в каталоге показывается', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final exercise = (await db.select(db.exercises).get()).first;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          workoutRepositoryProvider.overrideWithValue(
            _FailingAddExerciseRepository(db),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(body: CatalogSheet(onAddedToday: () {})),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final exerciseName = find.text(exercise.name);
    await tester.scrollUntilVisible(
      exerciseName,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(exerciseName);
    await tester.pumpAndSettle();
    await tester.tap(find.text('В сегодня'));
    await tester.pumpAndSettle();

    expect(find.text('Не удалось добавить упражнение'), findsOneWidget);
    expect(
      find.text('Упражнение не добавлено в тренировку. Попробуйте ещё раз.'),
      findsOneWidget,
    );
  });

  testWidgets('каталог выровнен по разметке без строки-подсказки', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          home: Scaffold(body: CatalogSheet(onAddedToday: () {})),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Нажмите для описания, удерживайте, чтобы выбрать несколько.'),
      findsNothing,
    );

    final searchField = tester.widget<TextField>(find.byType(TextField));
    expect(searchField.decoration!.border, InputBorder.none);
    expect(
      (tester.getCenter(find.text('Поиск')).dy -
              tester.getCenter(find.byIcon(Icons.search)).dy)
          .abs(),
      lessThan(1),
    );

    final exercise = (await db.select(db.exercises).get()).first;
    final exerciseName = find.text(exercise.name);
    await tester.scrollUntilVisible(
      exerciseName,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    final originalLeft = tester.getTopLeft(exerciseName).dx;
    await tester.longPress(exerciseName);
    await tester.pumpAndSettle();

    expect(find.byType(HandCheckbox), findsNothing);
    expect(tester.getTopLeft(exerciseName).dx, originalLeft);
    final selectedRow = tester.widget<Container>(
      find.byKey(ValueKey('catalog-exercise-${exercise.id}')),
    );
    expect(
      (selectedRow.decoration! as BoxDecoration).color,
      AppColors.sticker.withValues(alpha: 0.55),
    );

    final customExercise = find.text('Своё упражнение…');
    await tester.scrollUntilVisible(
      customExercise,
      400,
      scrollable: find.byType(Scrollable).first,
    );
    final customRow = find.ancestor(
      of: customExercise,
      matching: find.byType(InkWell),
    );
    final customRowRect = tester.getRect(customRow);
    expect(
      tester.getCenter(customExercise).dy,
      closeTo(customRowRect.top + 1.5 * kLine, 1),
    );
    expect(
      tester.getCenter(find.byIcon(Icons.add)).dy,
      closeTo(tester.getCenter(customExercise).dy, 1),
    );
  });
}

class _FailingAddExerciseRepository extends WorkoutRepository {
  _FailingAddExerciseRepository(super.db);

  @override
  Future<int> addExercise({
    required int workoutId,
    required int exerciseId,
  }) async {
    throw StateError('write failed');
  }
}
