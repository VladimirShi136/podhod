import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podhod/core/utils/day_key.dart';
import 'package:podhod/data/db/database.dart';
import 'package:podhod/data/repositories/workout_repository.dart';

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

  Future<int> firstExerciseId() async =>
      (await db.select(db.exercises).get()).first.id;

  Future<Workout> workoutOf(int id) =>
      (db.select(db.workouts)..where((w) => w.id.equals(id))).getSingle();

  Future<int> finishedWorkout(String day) async {
    final w = await workouts.ensureWorkout(day);
    await workouts.addExercise(
      workoutId: w,
      exerciseId: await firstExerciseId(),
    );
    await workouts.startWorkout(w);
    await workouts.finishWorkout(w);
    expect((await workoutOf(w)).finishedAt, isNotNull);
    return w;
  }

  test('отметка подхода в завершённой тренировке возобновляет её', () async {
    final w = await finishedWorkout('2026-11-15');
    final entry = (await db.select(db.workoutExercises).get()).single;
    final set = (await db.select(db.workoutSets).get()).first;
    expect(entry.workoutId, w);

    await workouts.toggleSet(set.id);

    final after = await workoutOf(w);
    expect(after.finishedAt, isNull);
    expect(after.startedAt, isNotNull);
  });

  test('добавление подхода и упражнения возобновляет тренировку', () async {
    final w = await finishedWorkout('2026-11-15');
    final entry = (await db.select(db.workoutExercises).get()).single;

    await workouts.addSet(entry.id, reps: 10);
    expect((await workoutOf(w)).finishedAt, isNull);

    await workouts.finishWorkout(w);
    final other = (await db.select(db.exercises).get())[1].id;
    await workouts.addExercise(workoutId: w, exerciseId: other);
    expect((await workoutOf(w)).finishedAt, isNull);
  });

  test('ограничивает упражнение десятью подходами', () async {
    final workoutId = await workouts.ensureWorkout('2026-11-15');
    final entryId = await workouts.addExercise(
      workoutId: workoutId,
      exerciseId: await firstExerciseId(),
    );

    for (
      var i = WorkoutRepository.defaultSetCount;
      i < WorkoutRepository.maxSetCount;
      i++
    ) {
      await workouts.addSet(entryId, reps: 10);
    }

    await expectLater(
      workouts.addSet(entryId, reps: 10),
      throwsA(isA<StateError>()),
    );
    final sets = await (db.select(
      db.workoutSets,
    )..where((set) => set.workoutExerciseId.equals(entryId))).get();
    expect(sets, hasLength(WorkoutRepository.maxSetCount));
  });

  test(
    'ограничивает выполнение подходов сегодняшним/будущим стартом',
    () async {
      final exerciseId = await firstExerciseId();
      final futureDay = dayKey(DateTime.now().add(const Duration(days: 1)));
      final futureWorkoutId = await workouts.ensureWorkout(futureDay);
      final futureEntryId = await workouts.addExercise(
        workoutId: futureWorkoutId,
        exerciseId: exerciseId,
      );
      final futureSet =
          (await (db.select(db.workoutSets)..where(
                    (set) => set.workoutExerciseId.equals(futureEntryId),
                  ))
                  .get())
              .first;

      await workouts.toggleSet(futureSet.id);
      await workouts.setExerciseDone(futureEntryId, true);

      expect((await workoutOf(futureWorkoutId)).startedAt, isNull);
      expect(
        (await (db.select(
          db.workoutSets,
        )..where((set) => set.id.equals(futureSet.id))).getSingle()).done,
        isFalse,
      );
      expect(
        (await (db.select(
          db.workoutExercises,
        )..where((entry) => entry.id.equals(futureEntryId))).getSingle()).done,
        isFalse,
      );

      final pastDay = dayKey(DateTime.now().subtract(const Duration(days: 1)));
      final pastWorkoutId = await workouts.ensureWorkout(pastDay);
      final pastEntryId = await workouts.addExercise(
        workoutId: pastWorkoutId,
        exerciseId: exerciseId,
      );
      final pastSet =
          (await (db.select(db.workoutSets)
                    ..where((set) => set.workoutExerciseId.equals(pastEntryId)))
                  .get())
              .first;
      await workouts.toggleSet(pastSet.id);

      expect(
        (await (db.select(
          db.workoutSets,
        )..where((set) => set.id.equals(pastSet.id))).getSingle()).done,
        isTrue,
      );
    },
  );

  test(
    'удаление последнего упражнения сбрасывает сегодняшнее начало',
    () async {
      final workoutId = await workouts.ensureWorkout(dayKey(DateTime.now()));
      final entryId = await workouts.addExercise(
        workoutId: workoutId,
        exerciseId: await firstExerciseId(),
      );
      await workouts.startWorkout(workoutId);
      await workouts.finishWorkout(workoutId);

      await workouts.removeExercise(entryId);

      final workout = await workoutOf(workoutId);
      expect(workout.startedAt, isNull);
      expect(workout.finishedAt, isNull);
    },
  );

  test('не переносит из прошлой тренировки больше десяти подходов', () async {
    final exerciseId = await firstExerciseId();
    final previousWorkoutId = await workouts.ensureWorkout('2026-11-14');
    final previousEntryId = await workouts.addExercise(
      workoutId: previousWorkoutId,
      exerciseId: exerciseId,
    );
    final previousSets = await (db.select(
      db.workoutSets,
    )..where((set) => set.workoutExerciseId.equals(previousEntryId))).get();
    for (final set in previousSets) {
      await workouts.toggleSet(set.id);
    }
    for (var index = previousSets.length; index < 12; index++) {
      await db
          .into(db.workoutSets)
          .insert(
            WorkoutSetsCompanion.insert(
              workoutExerciseId: previousEntryId,
              setIndex: index,
              reps: const Value(10),
              done: const Value(true),
            ),
          );
    }

    final workoutId = await workouts.ensureWorkout('2026-11-15');
    final entryId = await workouts.addExercise(
      workoutId: workoutId,
      exerciseId: exerciseId,
    );
    final sets = await (db.select(
      db.workoutSets,
    )..where((set) => set.workoutExerciseId.equals(entryId))).get();
    expect(sets, hasLength(WorkoutRepository.maxSetCount));
  });

  test('изменение или удаление завершенного упражнения/подхода возобновляет тренировку', () async {
    final w = await finishedWorkout('2026-11-15');
    final entry = (await db.select(db.workoutExercises).get()).single;
    final set = (await db.select(db.workoutSets).get()).first;

    Future<void> expectReopened() async {
      final workout = await workoutOf(w);
      expect(workout.finishedAt, isNull);
      expect(workout.startedAt, isNotNull);
    }

    await workouts.setExerciseDone(entry.id, true);
    await expectReopened();

    await workouts.finishWorkout(w);
    await workouts.updateSet(set.id, reps: 12);
    await expectReopened();

    await workouts.finishWorkout(w);
    await workouts.removeSet(set.id);
    await expectReopened();

    await workouts.finishWorkout(w);
    await workouts.removeExercise(entry.id);
    await expectReopened();
  });

  test('watchActiveDays и bestBefore', () async {
    final id = await firstExerciseId();
    for (final day in ['2026-11-10', '2026-11-12']) {
      final w = await workouts.ensureWorkout(day);
      final entry = await workouts.addExercise(workoutId: w, exerciseId: id);
      final sets = await (db.select(
        db.workoutSets,
      )..where((s) => s.workoutExerciseId.equals(entry))).get();
      await workouts.updateSet(
        sets.first.id,
        reps: day == '2026-11-10' ? 15 : 20,
      );
      await workouts.toggleSet(sets.first.id);
    }
    // день без выполненных подходов не считается
    final empty = await workouts.ensureWorkout('2026-11-13');
    await workouts.addExercise(workoutId: empty, exerciseId: id);

    expect(await workouts.watchActiveDays().first, [
      '2026-11-12',
      '2026-11-10',
    ]);
    expect((await workouts.bestBefore(id, '2026-11-12')).reps, 15);
    expect((await workouts.bestBefore(id, '2026-11-10')).reps, isNull);
  });

  test('календарь учитывает только полностью завершённые тренировки', () async {
    final exerciseId = await firstExerciseId();
    final today = DateTime.now();
    final completeDay = dayKey(today.subtract(const Duration(days: 4)));
    final emptyDay = dayKey(today.subtract(const Duration(days: 3)));
    final historicalDay = dayKey(today.subtract(const Duration(days: 2)));
    final partialDay = dayKey(today.subtract(const Duration(days: 1)));
    final unfinishedDay = dayKey(today);

    Future<int> addEntry(String day) async {
      final workoutId = await workouts.ensureWorkout(day);
      return workouts.addExercise(workoutId: workoutId, exerciseId: exerciseId);
    }

    final completeId = await addEntry(completeDay);
    final completeSets = await (db.select(
      db.workoutSets,
    )..where((set) => set.workoutExerciseId.equals(completeId))).get();
    await workouts.startWorkout(
      (await workouts.getDay(completeDay))!.workout.id,
    );
    for (final set in completeSets) {
      await workouts.toggleSet(set.id);
    }
    await workouts.finishWorkout(
      (await workouts.getDay(completeDay))!.workout.id,
    );

    final historicalId = await addEntry(historicalDay);
    final historicalSets = await (db.select(
      db.workoutSets,
    )..where((set) => set.workoutExerciseId.equals(historicalId))).get();
    final historicalWorkout = (await workouts.getDay(historicalDay))!.workout;
    await workouts.startWorkout(historicalWorkout.id);
    for (final set in historicalSets) {
      await workouts.toggleSet(set.id);
    }

    final partialId = await addEntry(partialDay);
    final partialWorkout = (await workouts.getDay(partialDay))!.workout;
    await workouts.startWorkout(partialWorkout.id);
    final partialSet = (await (db.select(
      db.workoutSets,
    )..where((set) => set.workoutExerciseId.equals(partialId))).get()).first;
    await workouts.toggleSet(partialSet.id);
    await workouts.finishWorkout(partialWorkout.id);

    final unfinishedId = await addEntry(unfinishedDay);
    final unfinishedWorkout = (await workouts.getDay(unfinishedDay))!.workout;
    await workouts.startWorkout(unfinishedWorkout.id);
    final unfinishedSets = await (db.select(
      db.workoutSets,
    )..where((set) => set.workoutExerciseId.equals(unfinishedId))).get();
    for (final set in unfinishedSets) {
      await workouts.toggleSet(set.id);
    }

    final emptyId = await addEntry(emptyDay);
    final emptyWorkout = (await workouts.getDay(emptyDay))!.workout;
    await workouts.startWorkout(emptyWorkout.id);
    final emptySets = await (db.select(
      db.workoutSets,
    )..where((set) => set.workoutExerciseId.equals(emptyId))).get();
    for (final set in emptySets) {
      await workouts.removeSet(set.id);
    }
    await workouts.finishWorkout(emptyWorkout.id);

    expect(await workouts.watchCompletedWorkoutDays().first, {
      completeDay,
      historicalDay,
    });
  });
}
