import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podhod/core/theme/app_colors.dart';
import 'package:podhod/core/theme/app_metrics.dart';
import 'package:podhod/core/utils/day_key.dart';
import 'package:podhod/core/widgets/load_error_view.dart';
import 'package:podhod/data/db/database.dart';
import 'package:podhod/data/providers.dart';
import 'package:podhod/data/repositories/workout_repository.dart';
import 'package:podhod/features/calendar/calendar_page.dart';
import 'package:podhod/features/calendar/calendar_providers.dart';
import 'package:podhod/notebook/notebook_scope.dart';

void main() {
  late AppDatabase db;
  late WorkoutRepository workouts;

  setUp(() {
    db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    workouts = WorkoutRepository(db);
  });

  tearDown(() => db.close());

  testWidgets('ошибка загрузки календаря позволяет повторить', (tester) async {
    final now = DateTime.now();
    final month = DateTime(now.year, now.month);
    var attempts = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          monthWorkoutDaysProvider(month).overrideWith((ref) {
            attempts++;
            if (attempts == 1) {
              return Stream<Set<String>>.error(
                StateError('database unavailable'),
              );
            }
            return Stream.value(<String>{});
          }),
        ],
        child: MaterialApp(
          home: NotebookScope(
            goTo: (_) {},
            goBack: () {},
            flipCurrentPage: (_) {},
            child: const Scaffold(body: CalendarPage()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(LoadErrorView), findsOneWidget);
    await tester.tap(find.text('Повторить'));
    await tester.pumpAndSettle();

    expect(attempts, 2);
    expect(find.byType(LoadErrorView), findsNothing);
    expect(find.byTooltip('Предыдущий месяц'), findsOneWidget);
  });

  testWidgets('календарь различает пропуск, запланированный день и сегодня', (
    tester,
  ) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final exercises = await db.select(db.exercises).get();
    final exerciseId = exercises.first.id;
    final past = today.subtract(const Duration(days: 1));
    final pastIsInMonth = past.month == today.month;
    if (pastIsInMonth) {
      final workoutId = await workouts.ensureWorkout(dayKey(past));
      await workouts.addExercise(workoutId: workoutId, exerciseId: exerciseId);
    }

    final lastDay = DateTime(today.year, today.month + 1, 0).day;
    final futureIsInMonth = today.day < lastDay;
    if (futureIsInMonth) {
      final future = today.add(const Duration(days: 1));
      final workoutId = await workouts.ensureWorkout(dayKey(future));
      await workouts.addExercise(workoutId: workoutId, exerciseId: exerciseId);
    }

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          home: NotebookScope(
            goTo: (_) {},
            goBack: () {},
            flipCurrentPage: (_) {},
            child: const Scaffold(body: CalendarPage()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    BoxDecoration markerFor(DateTime date) {
      final cell = find
          .ancestor(
            of: find.text('${date.day}').first,
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is SizedBox &&
                  widget.width == AppMetrics.calendarDaySize &&
                  widget.height == AppMetrics.calendarDaySize,
            ),
          )
          .first;
      final marker = find.descendant(
        of: cell,
        matching: find.byType(DecoratedBox),
      );
      return tester.widget<DecoratedBox>(marker.first).decoration
          as BoxDecoration;
    }

    final todayMarker = markerFor(today);
    expect(todayMarker.border!.top.color, AppColors.ink);
    final todayNumbers = find.text('${today.day}');
    expect(todayNumbers, findsNWidgets(2));
    expect(
      tester.widget<Text>(todayNumbers.last).style!.decorationColor,
      AppColors.accent,
    );

    if (pastIsInMonth) {
      final missedMarker = markerFor(past);
      expect(missedMarker.color, AppColors.red);
      expect(missedMarker.border!.top.color, AppColors.ink);
    }

    if (futureIsInMonth) {
      final future = today.add(const Duration(days: 1));
      final plannedMarker = markerFor(future);
      expect(plannedMarker.color, isNull);
      expect(plannedMarker.border!.top.color, AppColors.green);
    }
  });

  testWidgets(
    'календарь засчитывает только завершённую тренировку со всеми подходами',
    (tester) async {
      final now = DateTime.now();
      final completeDate = DateTime(now.year, now.month, now.day == 1 ? 2 : 1);
      final incompleteDate = DateTime(
        now.year,
        now.month,
        now.day == 1 ? 3 : 2,
      );
      final partialDate = DateTime(now.year, now.month, now.day == 1 ? 4 : 3);
      final exerciseId = (await db.select(db.exercises).get()).first.id;

      Future<void> addWorkout(
        DateTime date, {
        required int completedSetCount,
        required bool finish,
      }) async {
        final workoutId = await workouts.ensureWorkout(dayKey(date));
        final entryId = await workouts.addExercise(
          workoutId: workoutId,
          exerciseId: exerciseId,
        );
        await workouts.startWorkout(workoutId);
        final sets = await (db.select(
          db.workoutSets,
        )..where((set) => set.workoutExerciseId.equals(entryId))).get();
        for (final set in sets.take(completedSetCount)) {
          await (db.update(db.workoutSets)
                ..where((row) => row.id.equals(set.id)))
              .write(const WorkoutSetsCompanion(done: Value(true)));
        }
        if (finish) await workouts.finishWorkout(workoutId);
      }

      await addWorkout(
        completeDate,
        completedSetCount: 3,
        finish: completeDate.isAfter(DateTime(now.year, now.month, now.day)),
      );
      await addWorkout(incompleteDate, completedSetCount: 0, finish: true);
      await addWorkout(partialDate, completedSetCount: 1, finish: false);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            home: NotebookScope(
              goTo: (_) {},
              goBack: () {},
              flipCurrentPage: (_) {},
              child: const Scaffold(body: CalendarPage()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      BoxDecoration markerFor(DateTime date) {
        final cell = find
            .ancestor(
              of: find.text('${date.day}').first,
              matching: find.byWidgetPredicate(
                (widget) =>
                    widget is SizedBox &&
                    widget.width == AppMetrics.calendarDaySize &&
                    widget.height == AppMetrics.calendarDaySize,
              ),
            )
            .first;
        final marker = find.descendant(
          of: cell,
          matching: find.byType(DecoratedBox),
        );
        return tester.widget<DecoratedBox>(marker.first).decoration
            as BoxDecoration;
      }

      expect(markerFor(completeDate).color, AppColors.green);
      expect(markerFor(completeDate).border!.top.color, AppColors.ink);
      expect(markerFor(incompleteDate).color, isNot(AppColors.green));
      final partialMarker = markerFor(partialDate);
      expect(partialMarker.border!.top.color, AppColors.ink);
      final partialGradient = partialMarker.gradient! as LinearGradient;
      expect(partialGradient.colors, [AppColors.green, AppColors.red]);
      expect(partialGradient.stops, [0.5, 0.5]);
      expect(find.text('не завершено'), findsOneWidget);
      expect(find.text('В месяце: 3 тренировки'), findsOneWidget);
      expect(find.text('Выполнено: 1'), findsOneWidget);
      expect(find.text('Не выполнено: 1'), findsOneWidget);
      expect(find.text('Не завершено: 1'), findsOneWidget);
      expect(find.textContaining('Серия:'), findsOneWidget);
    },
  );
}
