import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podhod/core/theme/app_colors.dart';
import 'package:podhod/core/utils/day_key.dart';
import 'package:podhod/core/widgets/notebook_sheet.dart';
import 'package:podhod/core/widgets/notebook_widgets.dart';
import 'package:podhod/core/widgets/paper_lines.dart';
import 'package:podhod/data/db/database.dart';
import 'package:podhod/data/providers.dart';
import 'package:podhod/data/repositories/workout_repository.dart';
import 'package:podhod/features/today/rest_timer.dart';
import 'package:podhod/features/today/today_page.dart';
import 'package:podhod/features/today/set_bubble.dart';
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

  Future<void> pumpTodayPage(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          home: NotebookScope(
            goTo: (_) {},
            goBack: () {},
            flipCurrentPage: (onTurn) => onTurn(),
            child: const Scaffold(body: TodayPage()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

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
    await pumpTodayPage(tester);

    await tester.tap(find.text('Завершить тренировку'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Завершить'));
    await tester.pumpAndSettle();

    final workout = await (db.select(
      db.workouts,
    )..where((w) => w.id.equals(workoutId))).getSingle();
    expect(workout.finishedAt, isNotNull);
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

  testWidgets('можно отменить начало тренировки, не теряя упражнения', (
    tester,
  ) async {
    final workoutId = await prepareWorkout(completeSets: false, started: false);
    await pumpTodayPage(tester);

    await tester.tap(find.text('Начать тренировку'));
    await tester.pumpAndSettle();

    expect(find.text('Завершить тренировку'), findsOneWidget);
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
    for (var i = 0; i < 20; i++) {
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
    expect(
      (tester.getCenter(firstSetBubble.first).dy -
              tester.getCenter(firstSetValue.first).dy)
          .abs(),
      lessThan(1),
    );
    final removeNotebookButton = find.ancestor(
      of: removeButton,
      matching: find.byType(NotebookButton),
    );
    final addNotebookButton = find.ancestor(
      of: addButton,
      matching: find.byType(NotebookButton),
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
  });
}
