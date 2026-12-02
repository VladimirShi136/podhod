import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podhod/core/theme/app_colors.dart';
import 'package:podhod/core/theme/app_metrics.dart';
import 'package:podhod/core/utils/day_key.dart';
import 'package:podhod/data/db/database.dart';
import 'package:podhod/data/providers.dart';
import 'package:podhod/data/repositories/workout_repository.dart';
import 'package:podhod/features/calendar/calendar_page.dart';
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

  testWidgets(
    'календарь выделяет пропуск и использует зеленые отметки сегодня',
    (tester) async {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final exercises = await db.select(db.exercises).get();
      final exerciseId = exercises.first.id;
      final past = today.subtract(const Duration(days: 1));
      final pastIsInMonth = past.month == today.month;
      if (pastIsInMonth) {
        final workoutId = await workouts.ensureWorkout(dayKey(past));
        await workouts.addExercise(
          workoutId: workoutId,
          exerciseId: exerciseId,
        );
      }

      final lastDay = DateTime(today.year, today.month + 1, 0).day;
      final futureIsInMonth = today.day < lastDay;
      if (futureIsInMonth) {
        final future = today.add(const Duration(days: 1));
        final workoutId = await workouts.ensureWorkout(dayKey(future));
        await workouts.addExercise(
          workoutId: workoutId,
          exerciseId: exerciseId,
        );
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
      expect(todayMarker.border!.top.color, AppColors.green);
      final todayNumbers = find.text('${today.day}');
      expect(todayNumbers, findsNWidgets(2));
      expect(
        tester.widget<Text>(todayNumbers.last).style!.decorationColor,
        AppColors.green,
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
        expect(plannedMarker.border!.top.color, AppColors.ink);
      }
    },
  );
}
