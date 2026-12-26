import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podhod/core/utils/day_key.dart';
import 'package:podhod/core/utils/date_format.dart';
import 'package:podhod/core/widgets/paper_page.dart';
import 'package:podhod/data/db/database.dart';
import 'package:podhod/data/providers.dart';
import 'package:podhod/features/settings/app_settings.dart';
import 'package:podhod/features/today/today_providers.dart';
import 'package:podhod/notebook/book_cover.dart';
import 'package:podhod/notebook/bookmark_bar.dart';
import 'package:podhod/notebook/notebook_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late AppDatabase db;
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
  });

  tearDown(() => db.close());

  testWidgets('закладки появляются после открытия обложки', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
        child: const MaterialApp(home: NotebookScreen()),
      ),
    );
    await tester.pump();

    var reveal = tester.widget<FadeTransition>(
      find.byKey(const ValueKey('bookmark-reveal')),
    );
    expect(reveal.opacity.value, 0);
    final slide = tester.widget<SlideTransition>(
      find.byKey(const ValueKey('bookmark-slide')),
    );
    expect(slide.position.value.dy, lessThan(0));
    expect(find.byType(BookCover), findsOneWidget);

    await tester.pumpAndSettle();

    reveal = tester.widget<FadeTransition>(
      find.byKey(const ValueKey('bookmark-reveal')),
    );
    expect(reveal.opacity.value, 1);
    final slideAfterOpen = tester.widget<SlideTransition>(
      find.byKey(const ValueKey('bookmark-slide')),
    );
    expect(slideAfterOpen.position.value.dy, 0);
    expect(find.byType(BookCover), findsNothing);
  });

  testWidgets('ошибка запуска позволяет повторить и открыть тетрадь', (
    tester,
  ) async {
    var attempts = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          appInitProvider.overrideWith((ref) async {
            attempts++;
            if (attempts == 1) throw StateError('database unavailable');
          }),
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
        child: const MaterialApp(home: NotebookScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Не удалось открыть данные'), findsOneWidget);
    expect(find.byType(BookCover), findsOneWidget);

    await tester.tap(find.text('Повторить'));
    await tester.pumpAndSettle();

    expect(attempts, 2);
    expect(find.byType(BookCover), findsNothing);
    expect(find.byKey(const ValueKey('bookmark-reveal')), findsOneWidget);
  });

  testWidgets('закладки отображаются сразу без обложки', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
        child: const MaterialApp(home: NotebookScreen(playIntro: false)),
      ),
    );
    await tester.pump();

    final reveal = tester.widget<FadeTransition>(
      find.byKey(const ValueKey('bookmark-reveal')),
    );
    expect(reveal.opacity.value, 1);

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(PaperPage).last),
    );
    await gesture.moveBy(const Offset(0, 60));
    await tester.pump();

    final bookOffset = tester
        .widget<Transform>(find.byKey(const ValueKey('book-pull')))
        .transform
        .getTranslation()
        .y;
    final bookmarkOffset = tester
        .widget<Transform>(find.byKey(const ValueKey('bookmark-pull')))
        .transform
        .getTranslation()
        .y;
    expect(bookOffset, greaterThan(0));
    expect(bookmarkOffset, bookOffset);

    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('экран тетради не сдвигается при появлении клавиатуры', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
        child: const MaterialApp(home: NotebookScreen(playIntro: false)),
      ),
    );
    await tester.pumpAndSettle();

    final body = find
        .descendant(
          of: find.byType(Scaffold).first,
          matching: find.byType(Stack),
        )
        .first;
    final initialHeight = tester.getSize(body).height;
    addTearDown(tester.view.resetViewInsets);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();

    expect(tester.getSize(body).height, initialHeight);
  });

  testWidgets('возврат к сегодняшнему дню перелистывает страницу', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
        child: const MaterialApp(home: NotebookScreen(playIntro: false)),
      ),
    );
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(NotebookScreen)),
    );
    final today = dayKey(DateTime.now());
    container
        .read(selectedDayProvider.notifier)
        .select(dayKey(DateTime.now().subtract(const Duration(days: 1))));
    await tester.pumpAndSettle();

    final returnButton = find.text('Вернуться к сегодняшнему дню');
    expect(returnButton, findsOneWidget);
    await tester.ensureVisible(returnButton);
    await tester.tap(returnButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 110));

    final turningPage = tester.widget<Transform>(
      find.byKey(const ValueKey('day-return-page-flip')),
    );
    expect(turningPage.transform.entry(0, 0), lessThan(1));
    expect(container.read(selectedDayProvider), isNot(today));

    await tester.pump(const Duration(milliseconds: 120));
    expect(container.read(selectedDayProvider), today);
    await tester.pumpAndSettle();
  });

  testWidgets('закладка Today показывает дату выбранного дня', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
        child: const MaterialApp(home: NotebookScreen(playIntro: false)),
      ),
    );
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(NotebookScreen)),
    );
    final selectedDate = DateTime.now().subtract(const Duration(days: 1));
    container.read(selectedDayProvider.notifier).select(dayKey(selectedDate));
    await tester.pumpAndSettle();

    final todayTab = find.descendant(
      of: find.byType(BookmarkBar),
      matching: find.text(formatDayNumeric(selectedDate)),
    );
    expect(todayTab, findsOneWidget);

    container.read(selectedDayProvider.notifier).select(dayKey(DateTime.now()));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(BookmarkBar),
        matching: find.text('Сегодня'),
      ),
      findsOneWidget,
    );
  });
}
