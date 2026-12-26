import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podhod/core/widgets/load_error_view.dart';
import 'package:podhod/data/db/database.dart';
import 'package:podhod/data/db/enums.dart';
import 'package:podhod/data/providers.dart';
import 'package:podhod/features/catalog/catalog_providers.dart';
import 'package:podhod/features/catalog/exercise_info_sheet.dart';
import 'package:podhod/features/progress/exercise_progress_sheet.dart';
import 'package:podhod/features/progress/progress_logic.dart';
import 'package:podhod/features/progress/progress_providers.dart';

void main() {
  late AppDatabase db;
  late Exercise exercise;

  setUp(() async {
    db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    exercise = (await db.select(db.exercises).get()).first;
  });

  tearDown(() => db.close());

  testWidgets('карточка упражнения показывает ошибку и повторяет загрузку', (
    tester,
  ) async {
    var attempts = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          exerciseInfoProvider(exercise.id).overrideWith((ref) async {
            attempts++;
            if (attempts == 1) throw StateError('database unavailable');
            return ExerciseInfo(exercise: exercise, easier: [], harder: []);
          }),
        ],
        child: MaterialApp(
          home: Scaffold(body: ExerciseInfoSheet(exerciseId: exercise.id)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(LoadErrorView), findsOneWidget);
    await tester.tap(find.text('Повторить'));
    await tester.pumpAndSettle();

    expect(attempts, 2);
    expect(find.byType(LoadErrorView), findsNothing);
    expect(find.text(exercise.name), findsOneWidget);
  });

  testWidgets('карточка упражнения сообщает о сбое загрузки истории', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          exerciseInfoProvider(exercise.id).overrideWith(
            (ref) async =>
                ExerciseInfo(exercise: exercise, easier: [], harder: []),
          ),
          progressProvider.overrideWith(
            (ref) =>
                Stream<ProgressData>.error(StateError('database unavailable')),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(body: ExerciseInfoSheet(exerciseId: exercise.id)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Не удалось загрузить историю упражнения.'),
      findsOneWidget,
    );
    expect(find.text('Вы пока не выполняли это упражнение.'), findsNothing);
  });

  testWidgets('экран прогресса упражнения показывает ошибку и повторяет', (
    tester,
  ) async {
    var attempts = 0;
    const data = ProgressData(
      exercises: [
        ExerciseProgress(
          exerciseId: 1,
          name: 'Тестовое упражнение',
          kind: ExerciseKind.reps,
          points: [DayPoint(day: '2024-01-01', best: 10, total: 10, sets: 1)],
        ),
      ],
      totals: ProgressTotals(workouts: 1, sets: 1, reps: 10),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          progressProvider.overrideWith((ref) {
            attempts++;
            if (attempts == 1) {
              return Stream<ProgressData>.error(
                StateError('database unavailable'),
              );
            }
            return Stream.value(data);
          }),
        ],
        child: const MaterialApp(
          home: Scaffold(body: ExerciseProgressSheet(exerciseId: 1)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(LoadErrorView), findsOneWidget);
    await tester.tap(find.text('Повторить'));
    await tester.pumpAndSettle();

    expect(attempts, 2);
    expect(find.byType(LoadErrorView), findsNothing);
    expect(find.text('Тестовое упражнение'), findsOneWidget);
  });
}
