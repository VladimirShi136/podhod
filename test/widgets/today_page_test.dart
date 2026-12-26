import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podhod/core/theme/app_colors.dart';
import 'package:podhod/core/utils/date_format.dart';
import 'package:podhod/core/utils/day_key.dart';
import 'package:podhod/core/widgets/load_error_view.dart';
import 'package:podhod/core/widgets/notebook_sheet.dart';
import 'package:podhod/core/widgets/notebook_widgets.dart';
import 'package:podhod/core/widgets/paper_lines.dart';
import 'package:podhod/data/db/database.dart';
import 'package:podhod/data/providers.dart';
import 'package:podhod/data/repositories/models.dart';
import 'package:podhod/data/repositories/workout_repository.dart';
import 'package:podhod/features/today/exercise_row.dart';
import 'package:podhod/features/today/exercise_sheet.dart';
import 'package:podhod/features/today/rest_timer.dart';
import 'package:podhod/features/today/set_bubble.dart';
import 'package:podhod/features/today/today_page.dart';
import 'package:podhod/features/today/today_providers.dart';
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

  testWidgets('длинная кнопка подстраивает текст под ширину', (tester) async {
    const label = 'Вернуться к сегодняшнему дню';
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(
          child: SizedBox(
            width: 220,
            child: NotebookButton(label: label, onPressed: null),
          ),
        ),
      ),
    );

    final text = find.text(label);
    expect(text, findsOneWidget);
    final textRect = tester.getRect(text);
    final buttonRect = tester.getRect(find.byType(NotebookButton));
    expect(textRect.width, lessThanOrEqualTo(buttonRect.width - 32));
  });

  Future<int> prepareWorkout({
    required bool completeSets,
    int exerciseCount = 1,
    bool started = true,
  }) async {
    final workoutId = await workouts.ensureWorkout(dayKey(DateTime.now()));
    final exercise = (await db.select(db.exercises).get()).first;
    if (started) await workouts.startWorkout(workoutId);
    for (var i = 0; i < exerciseCount; i++) {
      final entryId = await workouts.addExercise(
        workoutId: workoutId,
        exerciseId: exercise.id,
      );
      if (completeSets) {
        final sets = await (db.select(
          db.workoutSets,
        )..where((set) => set.workoutExerciseId.equals(entryId))).get();
        for (final set in sets) {
          await workouts.toggleSet(set.id);
        }
      }
    }
    return workoutId;
  }

  Future<void> pumpTodayPage(
    WidgetTester tester, {
    String? selectedDay,
    ValueChanged<int>? onNavigate,
    ScrollController? scrollController,
    RestTimer Function()? restTimerFactory,
    Stream<WorkoutDetails?> Function()? workoutDayStream,
    WorkoutRepository Function()? workoutRepositoryFactory,
  }) async {
    final todayPage = scrollController == null
        ? const TodayPage()
        : PrimaryScrollController(
            controller: scrollController,
            child: const TodayPage(),
          );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          if (workoutRepositoryFactory != null)
            workoutRepositoryProvider.overrideWithValue(
              workoutRepositoryFactory(),
            ),
          if (workoutDayStream != null)
            workoutDayProvider.overrideWith((ref) => workoutDayStream()),
          if (selectedDay != null)
            selectedDayProvider.overrideWith(
              () => _FixedSelectedDay(selectedDay),
            ),
          if (restTimerFactory != null)
            restTimerProvider.overrideWith(restTimerFactory),
        ],
        child: MaterialApp(
          home: NotebookScope(
            goTo: onNavigate ?? (_) {},
            goBack: () {},
            flipCurrentPage: (onTurn) => onTurn(),
            child: Scaffold(body: todayPage),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('ошибка загрузки тренировки позволяет повторить', (tester) async {
    var attempts = 0;
    await pumpTodayPage(
      tester,
      workoutDayStream: () {
        attempts++;
        if (attempts == 1) {
          return Stream<WorkoutDetails?>.error(
            StateError('database unavailable'),
          );
        }
        return Stream.value(null);
      },
    );

    expect(find.byType(LoadErrorView), findsOneWidget);
    await tester.tap(find.text('Повторить'));
    await tester.pumpAndSettle();

    expect(attempts, 2);
    expect(find.byType(LoadErrorView), findsNothing);
    expect(find.text('Сегодня'), findsOneWidget);
  });

  testWidgets('редактор упражнения не закрывается при ошибке загрузки', (
    tester,
  ) async {
    final day = dayKey(DateTime.now().subtract(const Duration(days: 1)));
    final workoutId = await workouts.ensureWorkout(day);
    final exercise = (await db.select(db.exercises).get()).first;
    final entryId = await workouts.addExercise(
      workoutId: workoutId,
      exerciseId: exercise.id,
    );
    final details = await workouts.getDay(day);
    var attempts = 0;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          selectedDayProvider.overrideWith(() => _FixedSelectedDay(day)),
          workoutDayProvider.overrideWith((ref) {
            attempts++;
            if (attempts == 1) {
              return Stream<WorkoutDetails?>.error(
                StateError('database unavailable'),
              );
            }
            return Stream.value(details);
          }),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: ExerciseSheet(entryId: entryId, day: day),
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
    expect(find.text(exercise.name), findsOneWidget);
  });

  testWidgets('ошибка удаления упражнения показывается пользователю', (
    tester,
  ) async {
    final exercise = (await db.select(db.exercises).get()).first;
    await prepareWorkout(completeSets: false);
    await pumpTodayPage(
      tester,
      workoutRepositoryFactory: () => _FailingRemovalRepository(db),
    );

    await tester.tap(find.text(exercise.name));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Убрать из тренировки'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Убрать и сбросить'));
    await tester.pumpAndSettle();

    expect(find.text('Не удалось убрать упражнение'), findsOneWidget);
    expect(
      find.text('Изменения не сохранены. Попробуйте ещё раз.'),
      findsOneWidget,
    );
  });

  testWidgets('ошибка добавления подхода показывается пользователю', (
    tester,
  ) async {
    final day = dayKey(DateTime.now().subtract(const Duration(days: 1)));
    final workoutId = await workouts.ensureWorkout(day);
    final exercise = (await db.select(db.exercises).get()).first;
    final entryId = await workouts.addExercise(
      workoutId: workoutId,
      exerciseId: exercise.id,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          workoutRepositoryProvider.overrideWithValue(
            _FailingAddSetRepository(db),
          ),
          selectedDayProvider.overrideWith(() => _FixedSelectedDay(day)),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: ExerciseSheet(entryId: entryId, day: day),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('+ подход'));
    await tester.pumpAndSettle();

    expect(find.text('Не удалось добавить подход'), findsOneWidget);
    expect(
      find.text('Подход не был сохранён. Попробуйте ещё раз.'),
      findsOneWidget,
    );
  });

  testWidgets('ошибка начала тренировки показывается пользователю', (
    tester,
  ) async {
    await prepareWorkout(completeSets: false, started: false);
    await pumpTodayPage(
      tester,
      workoutRepositoryFactory: () => _FailingStartRepository(db),
    );

    await tester.tap(find.text('Начать тренировку'));
    await tester.pumpAndSettle();

    expect(find.text('Не удалось начать тренировку'), findsOneWidget);
    expect(
      find.text('Тренировка не начата. Попробуйте ещё раз.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'ошибка завершения не останавливает таймер и видна пользователю',
    (tester) async {
      await prepareWorkout(completeSets: false);
      await pumpTodayPage(
        tester,
        restTimerFactory: _TestRestTimer.new,
        workoutRepositoryFactory: () => _FailingFinishRepository(db),
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(TodayPage)),
      );
      container.read(restTimerProvider.notifier).start(60);

      await tester.tap(find.text('Завершить тренировку'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Завершить'));
      await tester.pumpAndSettle();

      expect(find.text('Не удалось завершить тренировку'), findsOneWidget);
      expect(container.read(restTimerProvider), isNotNull);
    },
  );

  testWidgets('предупреждает о невыполненных подходах и дает отменить', (
    tester,
  ) async {
    final workoutId = await prepareWorkout(completeSets: false);
    await pumpTodayPage(tester);

    await tester.tap(find.text('Завершить тренировку'));
    await tester.pumpAndSettle();

    expect(find.text('Есть невыполненные подходы'), findsOneWidget);
    expect(
      find.text('Осталось 3 подхода. Завершить тренировку всё равно?'),
      findsOneWidget,
    );

    await tester.tap(find.text('Продолжить'));
    await tester.pumpAndSettle();

    final workout = await (db.select(
      db.workouts,
    )..where((w) => w.id.equals(workoutId))).getSingle();
    expect(workout.finishedAt, isNull);
  });

  testWidgets('после подтверждения завершает тренировку', (tester) async {
    final workoutId = await prepareWorkout(completeSets: false);
    await pumpTodayPage(tester, restTimerFactory: _TestRestTimer.new);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(TodayPage)),
    );
    container.read(restTimerProvider.notifier).start(60);
    expect(container.read(restTimerProvider), isNotNull);

    await tester.tap(find.text('Завершить тренировку'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Завершить'));
    await tester.pumpAndSettle();

    final workout = await (db.select(
      db.workouts,
    )..where((w) => w.id.equals(workoutId))).getSingle();
    expect(workout.finishedAt, isNotNull);
    expect(container.read(restTimerProvider), isNull);
    expect(find.byTooltip('Пропустить отдых'), findsNothing);
  });

  testWidgets('длинная заметка переносится на следующие строки', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final note = List.filled(20, 'длинная заметка').join(' ');
    final workoutId = await prepareWorkout(completeSets: false);
    await workouts.setNote(workoutId, note);
    await pumpTodayPage(tester);

    final noteText = find.text('✎ $note');
    await tester.ensureVisible(noteText);

    final lineText = tester.widget<LineText>(
      find.ancestor(of: noteText, matching: find.byType(LineText)),
    );
    expect(lineText.maxLines, isNull);
    expect(lineText.overflow, isNull);
    expect(tester.getSize(noteText).height, greaterThan(kLine));
  });

  testWidgets('не показывает предупреждение, когда все подходы выполнены', (
    tester,
  ) async {
    final workoutId = await prepareWorkout(completeSets: true);
    await pumpTodayPage(tester);

    await tester.tap(find.text('Завершить тренировку'));
    await tester.pumpAndSettle();

    expect(find.text('Есть невыполненные подходы'), findsNothing);
    final workout = await (db.select(
      db.workouts,
    )..where((w) => w.id.equals(workoutId))).getSingle();
    expect(workout.finishedAt, isNotNull);
  });

  testWidgets('отметка упражнения зачёркивает его название', (tester) async {
    await prepareWorkout(completeSets: false);
    final exercise = (await db.select(db.exercises).get()).first;
    await pumpTodayPage(tester);

    await tester.tap(find.byType(HandCheckbox).first);
    await tester.pumpAndSettle();

    final title = tester.widget<Text>(find.text(exercise.name));
    expect(title.style?.decoration, TextDecoration.lineThrough);
    expect((await db.select(db.workoutExercises).get()).single.done, isTrue);
  });

  testWidgets('сегодня нельзя выполнить подход до начала тренировки', (
    tester,
  ) async {
    await prepareWorkout(completeSets: false, started: false);
    await pumpTodayPage(tester);

    final rowSetBubble = find.byType(SetBubble).first;
    expect(tester.widget<SetBubble>(rowSetBubble).enabled, isFalse);
    expect(
      tester.widget<HandCheckbox>(find.byType(HandCheckbox)).onChanged,
      isNull,
    );

    await tester.tap(rowSetBubble);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    final sheetSetBubble = find
        .descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(SetBubble),
        )
        .first;
    expect(tester.widget<SetBubble>(sheetSetBubble).enabled, isFalse);
    await tester.tap(sheetSetBubble);
    await tester.pumpAndSettle();

    expect(
      (await db.select(db.workoutSets).get()).every((set) => !set.done),
      isTrue,
    );
  });

  testWidgets('в будущем дне нельзя выполнить подход без начала тренировки', (
    tester,
  ) async {
    final now = DateTime.now();
    final futureDay = dayKey(DateTime(now.year, now.month, now.day + 1));
    final workoutId = await workouts.ensureWorkout(futureDay);
    final exerciseId = (await db.select(db.exercises).get()).first.id;
    await workouts.addExercise(workoutId: workoutId, exerciseId: exerciseId);
    await pumpTodayPage(tester, selectedDay: futureDay);

    final rowSetBubble = find.byType(SetBubble).first;
    expect(tester.widget<SetBubble>(rowSetBubble).enabled, isFalse);
    expect(
      tester.widget<HandCheckbox>(find.byType(HandCheckbox)).onChanged,
      isNull,
    );
    await tester.tap(rowSetBubble);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    final sheetSetBubble = find
        .descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(SetBubble),
        )
        .first;
    expect(tester.widget<SetBubble>(sheetSetBubble).enabled, isFalse);
    await tester.tap(sheetSetBubble);
    await tester.pumpAndSettle();

    expect(
      (await db.select(db.workoutSets).get()).every((set) => !set.done),
      isTrue,
    );
  });

  testWidgets('можно отменить начало тренировки, не теряя упражнения', (
    tester,
  ) async {
    final workoutId = await prepareWorkout(completeSets: false, started: false);
    await pumpTodayPage(tester);
    final workoutAction = find.byKey(const ValueKey('today-workout-action'));
    final workoutActionElement = tester.element(workoutAction);

    await tester.tap(find.text('Начать тренировку'));
    await tester.pumpAndSettle();

    expect(find.text('Завершить тренировку'), findsOneWidget);
    expect(
      identical(tester.element(workoutAction), workoutActionElement),
      isTrue,
    );
    expect(find.text('Отменить начало'), findsOneWidget);
    expect(find.textContaining('Начало:'), findsOneWidget);

    await tester.tap(find.text('Отменить начало'));
    await tester.pumpAndSettle();

    expect(find.text('Начать тренировку'), findsOneWidget);
    expect(find.text('Отменить начало'), findsNothing);
    expect(find.textContaining('Начало:'), findsNothing);
    final workout = await (db.select(
      db.workouts,
    )..where((w) => w.id.equals(workoutId))).getSingle();
    expect(workout.startedAt, isNull);
    expect(workout.finishedAt, isNull);
    expect(await db.select(db.workoutExercises).get(), hasLength(1));
  });

  testWidgets('оставляет пустую строку перед добавлением упражнения', (
    tester,
  ) async {
    await pumpTodayPage(tester);

    final todayBottom = tester.getBottomLeft(find.text('Сегодня')).dy;
    final addExerciseTop = tester
        .getTopLeft(find.text('+ добавить упражнение'))
        .dy;

    expect(addExerciseTop - todayBottom, greaterThan(0));
  });

  testWidgets('перед выбором упражнений предупреждает о пустой тренировке', (
    tester,
  ) async {
    await pumpTodayPage(tester);

    await tester.tap(find.text('Начать тренировку'));
    await tester.pumpAndSettle();

    expect(find.text('Добавьте упражнения'), findsOneWidget);
    expect(
      find.text('Перед началом тренировки нужно добавить упражнения.'),
      findsOneWidget,
    );
    expect(find.text('Добавить упражнение'), findsNothing);

    await tester.tap(find.text('Добавить'));
    await tester.pumpAndSettle();

    expect(find.text('Добавить упражнение'), findsOneWidget);
  });

  testWidgets('отключает добавление после десятого подхода', (tester) async {
    await prepareWorkout(completeSets: false);
    final entry = (await db.select(db.workoutExercises).get()).single;
    for (
      var i = WorkoutRepository.defaultSetCount;
      i < WorkoutRepository.maxSetCount;
      i++
    ) {
      await workouts.addSet(entry.id, reps: 10);
    }
    final exercise = (await db.select(db.exercises).get()).first;
    await pumpTodayPage(tester);

    await tester.tap(find.text(exercise.name));
    await tester.pumpAndSettle();

    final maxSetsButton = find.text(
      'Максимум ${WorkoutRepository.maxSetCount} подходов',
    );
    expect(maxSetsButton, findsOneWidget);
    final button = find.ancestor(
      of: maxSetsButton,
      matching: find.byType(NotebookButton),
    );
    expect(tester.widget<NotebookButton>(button).onPressed, isNull);
  });

  testWidgets('кнопки редактора следуют за подходами', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await prepareWorkout(completeSets: false);
    final exercise = (await db.select(db.exercises).get()).first;
    await pumpTodayPage(tester);
    await tester.tap(find.text(exercise.name));
    await tester.pumpAndSettle();

    final addButton = find.text('+ подход');
    final scrollView = find.ancestor(
      of: addButton,
      matching: find.byType(SingleChildScrollView),
    );
    final scrollable = tester.state<ScrollableState>(
      find.descendant(of: scrollView, matching: find.byType(Scrollable)).first,
    );
    final initialScrollExtent = scrollable.position.maxScrollExtent;
    for (var i = 0; i < 4; i++) {
      await tester.ensureVisible(addButton);
      await tester.pumpAndSettle();
      await tester.tap(addButton);
      await tester.pumpAndSettle();
    }

    expect(find.text('+ подход'), findsOneWidget);
    expect(
      scrollable.position.maxScrollExtent,
      greaterThan(initialScrollExtent),
    );
    expect(find.text('Убрать из тренировки'), findsOneWidget);
  });

  testWidgets('для прошлого дня доступно редактирование без секундомера', (
    tester,
  ) async {
    final now = DateTime.now();
    final pastDay = dayKey(DateTime(now.year, now.month, now.day - 1));
    final workoutId = await workouts.ensureWorkout(pastDay);
    final exerciseId = (await db.select(db.exercises).get()).first.id;
    final entryId = await workouts.addExercise(
      workoutId: workoutId,
      exerciseId: exerciseId,
    );
    var navigatedTo = -1;

    await pumpTodayPage(
      tester,
      selectedDay: pastDay,
      onNavigate: (index) => navigatedTo = index,
    );

    expect(find.text(formatDayNumeric(parseDayKey(pastDay))), findsOneWidget);
    expect(find.text('Записать тренировку'), findsNothing);
    expect(find.text('Запланировать тренировку'), findsNothing);
    expect(find.byIcon(Icons.settings_outlined), findsNothing);
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    expect(navigatedTo, 1);

    final exercise = (await db.select(db.exercises).get()).first;
    await tester.tap(find.text(exercise.name));
    await tester.pumpAndSettle();

    expect(find.text('Секундомер'), findsNothing);
    expect(find.byTooltip('Запустить секундомер'), findsNothing);
    final bottomSheet = find.byType(BottomSheet);
    final sheetSetBubble = find
        .descendant(of: bottomSheet, matching: find.byType(SetBubble))
        .first;
    await tester.tap(sheetSetBubble);
    await tester.pumpAndSettle();

    final sets = await (db.select(
      db.workoutSets,
    )..where((set) => set.workoutExerciseId.equals(entryId))).get();
    expect(sets.first.done, isTrue);
    expect(find.text('Секундомер'), findsNothing);
  });

  testWidgets('в будущем дне нет кнопки записи или планирования', (
    tester,
  ) async {
    final now = DateTime.now();
    final futureDay = dayKey(DateTime(now.year, now.month, now.day + 1));
    await pumpTodayPage(tester, selectedDay: futureDay);

    expect(find.text('Записать тренировку'), findsNothing);
    expect(find.text('Запланировать тренировку'), findsNothing);
    expect(find.byIcon(Icons.arrow_back), findsOneWidget);
    expect(find.text('+ добавить упражнение'), findsOneWidget);
    final returnButton = find.ancestor(
      of: find.text('Вернуться к сегодняшнему дню'),
      matching: find.byType(NotebookButton),
    );
    expect(
      tester.widget<NotebookButton>(returnButton).variant,
      NotebookButtonVariant.primary,
    );
  });

  testWidgets('в будущем дне есть пустая строка перед добавлением', (
    tester,
  ) async {
    final now = DateTime.now();
    final day = dayKey(DateTime(now.year, now.month, now.day + 1));
    await pumpTodayPage(tester, selectedDay: day);

    final workoutDate = find.text(formatDayNumeric(parseDayKey(day)));
    final addExercise = find.text('+ добавить упражнение');
    expect(
      tester.getTopLeft(addExercise).dy - tester.getBottomLeft(workoutDate).dy,
      greaterThan(0),
    );
  });

  testWidgets('в прошлом дне есть пустая строка перед добавлением', (
    tester,
  ) async {
    final now = DateTime.now();
    final day = dayKey(DateTime(now.year, now.month, now.day - 1));
    await pumpTodayPage(tester, selectedDay: day);

    final workoutDate = find.text(formatDayNumeric(parseDayKey(day)));
    final addExercise = find.text('+ добавить упражнение');
    expect(
      tester.getTopLeft(addExercise).dy - tester.getBottomLeft(workoutDate).dy,
      greaterThan(0),
    );
  });

  testWidgets('оставляет пустую строку между номером и датой тренировки', (
    tester,
  ) async {
    final now = DateTime.now();
    final futureDay = dayKey(DateTime(now.year, now.month, now.day + 1));
    await pumpTodayPage(tester, selectedDay: futureDay);

    final workoutNumber = find.textContaining('Тренировка №');
    final workoutDate = find.text(formatDayNumeric(parseDayKey(futureDay)));
    expect(
      tester.getTopLeft(workoutDate).dy -
          tester.getBottomLeft(workoutNumber).dy,
      greaterThan(0),
    );
  });

  testWidgets('показывает появившийся секундомер и возвращает прокрутку', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await prepareWorkout(completeSets: false, exerciseCount: 12);
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);
    await pumpTodayPage(
      tester,
      selectedDay: dayKey(DateTime.now()),
      scrollController: scrollController,
      restTimerFactory: _TestRestTimer.new,
    );
    expect(find.text('Сегодня'), findsOneWidget);
    expect(find.byType(ExerciseRow), findsWidgets);
    expect(scrollController.position.maxScrollExtent, greaterThan(0));

    final container = ProviderScope.containerOf(
      tester.element(find.byType(TodayPage)),
    );
    container.read(restTimerProvider.notifier).start(60);
    expect(container.read(restTimerProvider), isNotNull);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));

    expect(scrollController.position.pixels, greaterThan(0));
    final skipRestButton = find.byTooltip('Пропустить отдых');
    expect(skipRestButton, findsOneWidget);
    expect(
      tester.getBottomLeft(skipRestButton).dy,
      lessThanOrEqualTo(tester.getBottomLeft(find.byType(CustomScrollView)).dy),
    );
    final offsetWithStopwatch = scrollController.position.pixels;

    container.read(restTimerProvider.notifier).stop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));

    expect(scrollController.position.pixels, lessThan(offsetWithStopwatch));
    expect(scrollController.position.pixels, closeTo(0, 1));
  });

  testWidgets('после удаления строка упражнения плавно исчезает', (
    tester,
  ) async {
    await prepareWorkout(completeSets: false, started: false);
    final exercise = (await db.select(db.exercises).get()).first;
    await pumpTodayPage(tester);
    final exerciseRow = find.byType(ExerciseRow);
    final animatedRow = find.ancestor(
      of: exerciseRow,
      matching: find.byWidgetPredicate(
        (widget) => widget is Align && widget.heightFactor != null,
      ),
    );
    final initialHeight = tester.getSize(animatedRow).height;

    await tester.tap(find.text(exercise.name));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Убрать из тренировки'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Убрать'));
    await tester.pump();

    expect(await db.select(db.workoutExercises).get(), hasLength(1));
    await tester.pump(const Duration(milliseconds: 250));
    var heightDuringRemoval = initialHeight;
    for (var i = 0; i < 25 && heightDuringRemoval >= initialHeight; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      if (animatedRow.evaluate().isNotEmpty) {
        heightDuringRemoval = tester.getSize(animatedRow).height;
      }
    }
    expect(heightDuringRemoval, greaterThan(0));
    expect(heightDuringRemoval, lessThan(initialHeight));

    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    expect(find.text(exercise.name), findsNothing);
    expect(await db.select(db.workoutExercises).get(), isEmpty);
  });

  testWidgets('свайп в любую сторону предлагает удалить упражнение', (
    tester,
  ) async {
    await prepareWorkout(completeSets: false, exerciseCount: 2);
    await pumpTodayPage(tester);

    await tester.drag(find.byType(ExerciseRow).first, const Offset(-400, 0));
    await tester.pumpAndSettle();
    expect(find.text('Убрать упражнение?'), findsOneWidget);
    await tester.tap(find.text('Убрать'));
    await tester.pumpAndSettle();
    expect(await db.select(db.workoutExercises).get(), hasLength(1));

    await tester.drag(find.byType(ExerciseRow).first, const Offset(400, 0));
    await tester.pumpAndSettle();
    expect(find.text('Сбросить тренировку?'), findsOneWidget);
    expect(
      find.text(
        'Это последнее упражнение. Время начала и завершения будут сброшены.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Убрать и сбросить'));
    await tester.pumpAndSettle();

    expect(await db.select(db.workoutExercises).get(), isEmpty);
    expect(find.byType(ExerciseRow), findsNothing);
    final workout = (await db.select(db.workouts).get()).single;
    expect(workout.startedAt, isNull);
    expect(workout.finishedAt, isNull);
  });

  testWidgets('удаление последнего упражнения в редакторе сбрасывает старт', (
    tester,
  ) async {
    final workoutId = await prepareWorkout(completeSets: false);
    final exercise = (await db.select(db.exercises).get()).first;
    await pumpTodayPage(tester);

    await tester.tap(find.text(exercise.name));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Убрать из тренировки'));
    await tester.pumpAndSettle();

    expect(find.text('Сбросить тренировку?'), findsOneWidget);
    expect(
      find.text(
        'Это последнее упражнение. Время начала и завершения будут сброшены.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Убрать и сбросить'));
    await tester.pumpAndSettle();

    final workout = await (db.select(
      db.workouts,
    )..where((item) => item.id.equals(workoutId))).getSingle();
    expect(workout.startedAt, isNull);
    expect(workout.finishedAt, isNull);
    expect(await db.select(db.workoutExercises).get(), isEmpty);
  });

  testWidgets('кнопка завершения остается доступной при прокрутке списка', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await prepareWorkout(completeSets: false, exerciseCount: 12);
    await pumpTodayPage(tester);

    final finishButton = find.text('Завершить тренировку');
    await tester.scrollUntilVisible(
      finishButton,
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(finishButton);
    await tester.pumpAndSettle();

    expect(finishButton, findsOneWidget);
    await tester.tap(finishButton);
    await tester.pumpAndSettle();
    expect(find.text('Есть невыполненные подходы'), findsOneWidget);
  });

  testWidgets('редактор упражнения целиком прокручивается', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await prepareWorkout(completeSets: false);
    final entry = (await db.select(db.workoutExercises).get()).single;
    for (
      var i = 0;
      i < WorkoutRepository.maxSetCount - WorkoutRepository.defaultSetCount - 1;
      i++
    ) {
      await workouts.addSet(entry.id, reps: 10);
    }
    final exercise = (await db.select(db.exercises).get()).first;
    await pumpTodayPage(tester);

    await tester.tap(find.text(exercise.name));
    await tester.pumpAndSettle();

    final bottomSheet = find.byType(BottomSheet);
    expect(tester.getSize(bottomSheet).height, lessThan(620));

    final addButton = find.text('+ подход');
    final removeButton = find.text('Убрать из тренировки');
    final timer = find.text('Секундомер');
    final startTimer = find.byTooltip('Запустить секундомер');
    expect(addButton, findsOneWidget);
    expect(removeButton, findsOneWidget);
    expect(timer, findsOneWidget);
    expect(startTimer, findsOneWidget);
    final firstSetValue = find.descendant(
      of: bottomSheet,
      matching: find.byWidgetPredicate(
        (widget) => widget is LineText && widget.text == '10',
      ),
    );
    expect(firstSetValue, findsWidgets);
    final firstSetBubble = find.descendant(
      of: bottomSheet,
      matching: find.byType(SetBubble),
    );
    final firstSetRow = find
        .ancestor(
          of: firstSetBubble.first,
          matching: find.byWidgetPredicate(
            (widget) => widget is SizedBox && widget.height == 2 * kLine,
          ),
        )
        .first;
    expect(
      (tester.getCenter(firstSetBubble.first).dy -
              tester.getCenter(firstSetValue.first).dy)
          .abs(),
      lessThan(1),
    );
    expect(
      tester.getCenter(firstSetBubble.first).dy,
      closeTo(tester.getTopLeft(firstSetRow).dy + kLine / 2, 1),
    );
    final firstSetRowRect = tester.getRect(firstSetRow);
    final firstSetCircle = find.descendant(
      of: firstSetBubble.first,
      matching: find.byType(Container),
    );
    expect(
      tester.getCenter(firstSetCircle).dx,
      closeTo(
        firstSetRowRect.left +
            kLine / 2 +
            tester.getSize(firstSetBubble.first).width / 2,
        1,
      ),
    );
    final deleteSetButton = find.descendant(
      of: firstSetRow,
      matching: find.byTooltip('Удалить подход'),
    );
    final addRepButton = find.descendant(
      of: firstSetRow,
      matching: find.byTooltip('Больше'),
    );
    expect(
      tester.getRect(deleteSetButton).right,
      closeTo(firstSetRowRect.right - kLine / 2, 1),
    );
    expect(
      tester.getCenter(firstSetValue.first).dx,
      closeTo(tester.getRect(addRepButton).left - 40, 1),
    );
    final removeNotebookButton = find.ancestor(
      of: removeButton,
      matching: find.byType(NotebookButton),
    );
    expect(
      tester.widget<NotebookButton>(removeNotebookButton).variant,
      NotebookButtonVariant.danger,
    );
    final addNotebookButton = find.ancestor(
      of: addButton,
      matching: find.byType(NotebookButton),
    );
    expect(
      tester.getTopLeft(removeNotebookButton).dy -
          tester.getTopLeft(addNotebookButton).dy,
      lessThan(2 * kLine + 1),
    );
    final removeShape =
        tester
                .widget<Material>(
                  find.descendant(
                    of: removeNotebookButton,
                    matching: find.byType(Material),
                  ),
                )
                .shape!
            as RoundedRectangleBorder;
    final addShape =
        tester
                .widget<Material>(
                  find.descendant(
                    of: addNotebookButton,
                    matching: find.byType(Material),
                  ),
                )
                .shape!
            as RoundedRectangleBorder;
    expect(removeShape.side.color, AppColors.red);
    expect(removeShape.borderRadius, addShape.borderRadius);
    final timerTop = tester.getTopLeft(timer).dy;
    final startTimerTop = tester.getTopLeft(startTimer).dy;
    final addButtonTop = tester.getTopLeft(addButton).dy;
    final removeButtonTop = tester.getTopLeft(removeButton).dy;
    final grid = find.descendant(
      of: find.descendant(
        of: bottomSheet,
        matching: find.byType(NotebookSheetFrame),
      ),
      matching: find.byType(CustomPaint),
    );
    final gridBeforeScroll = tester.widget<CustomPaint>(grid.first);

    final scrollView = find.descendant(
      of: bottomSheet,
      matching: find.byType(SingleChildScrollView),
    );
    expect(
      tester.getTopLeft(find.byType(RestTimerBar)).dy -
          tester.getTopLeft(scrollView).dy,
      kLine,
    );
    final scrollable = tester.state<ScrollableState>(
      find.descendant(of: scrollView, matching: find.byType(Scrollable)).first,
    );
    expect(scrollable.position.maxScrollExtent, greaterThan(0));
    await tester.drag(scrollView, const Offset(0, -400));
    await tester.pumpAndSettle();

    expect(scrollable.position.pixels, greaterThan(0));
    expect(tester.getTopLeft(timer).dy, lessThan(timerTop));
    expect(tester.getTopLeft(startTimer).dy, lessThan(startTimerTop));
    expect(tester.getTopLeft(addButton).dy, lessThan(addButtonTop));
    expect(tester.getTopLeft(removeButton).dy, lessThan(removeButtonTop));
    final gridAfterScroll = tester.widget<CustomPaint>(grid.first);
    expect(
      gridAfterScroll.painter!.shouldRepaint(gridBeforeScroll.painter!),
      isTrue,
    );
  });

  testWidgets('надпись о завершении прокручивается вместе с содержимым', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final workoutId = await prepareWorkout(
      completeSets: false,
      exerciseCount: 12,
    );
    await workouts.finishWorkout(workoutId);
    await pumpTodayPage(tester);

    final finishedLabel = find.text('Тренировка завершена');
    await tester.scrollUntilVisible(
      finishedLabel,
      120,
      scrollable: find.byType(Scrollable).first,
    );

    final scrollable = tester.state<ScrollableState>(
      find.byType(Scrollable).first,
    );
    expect(scrollable.position.pixels, greaterThan(0));
    expect(finishedLabel, findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    final finishedRect = tester.getRect(
      find.byKey(const ValueKey('workout-finished')),
    );
    expect(
      tester.getCenter(finishedLabel).dy,
      closeTo(finishedRect.top + 1.5 * kLine, 1),
    );
  });
}

class _FixedSelectedDay extends SelectedDay {
  _FixedSelectedDay(this.selectedDay);

  final String selectedDay;

  @override
  String build() => selectedDay;
}

class _FailingRemovalRepository extends WorkoutRepository {
  _FailingRemovalRepository(super.db);

  @override
  Future<void> removeExercise(int entryId) async {
    throw StateError('write failed');
  }
}

class _FailingAddSetRepository extends WorkoutRepository {
  _FailingAddSetRepository(super.db);

  @override
  Future<int> addSet(int entryId, {int? reps, int? seconds}) async {
    throw StateError('write failed');
  }
}

class _FailingStartRepository extends WorkoutRepository {
  _FailingStartRepository(super.db);

  @override
  Future<void> startWorkout(int workoutId) async {
    throw StateError('write failed');
  }
}

class _FailingFinishRepository extends WorkoutRepository {
  _FailingFinishRepository(super.db);

  @override
  Future<void> finishWorkout(int workoutId) async {
    throw StateError('write failed');
  }
}

class _TestRestTimer extends RestTimer {
  @override
  RestState? build() => null;

  @override
  void start(int seconds) {
    state = RestState(
      endsAt: DateTime.now().add(Duration(seconds: seconds)),
      total: seconds,
    );
  }

  @override
  void stop({bool cancelNotification = true}) {
    state = null;
  }
}
