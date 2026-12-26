import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podhod/core/widgets/load_error_view.dart';
import 'package:podhod/data/repositories/program_repository.dart';
import 'package:podhod/features/programs/programs_page.dart';
import 'package:podhod/features/programs/programs_providers.dart';
import 'package:podhod/features/progress/progress_logic.dart';
import 'package:podhod/features/progress/progress_page.dart';
import 'package:podhod/features/progress/progress_providers.dart';
import 'package:podhod/notebook/notebook_scope.dart';

void main() {
  testWidgets('ошибка программ показывается и повторно загружает список', (
    tester,
  ) async {
    var attempts = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          programsProvider.overrideWith((ref) {
            attempts++;
            if (attempts == 1) {
              return Stream<List<ProgramDetails>>.error(
                StateError('database unavailable'),
              );
            }
            return Stream.value(const <ProgramDetails>[]);
          }),
        ],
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

    expect(find.byType(LoadErrorView), findsOneWidget);
    await tester.tap(find.text('Повторить'));
    await tester.pumpAndSettle();

    expect(attempts, 2);
    expect(find.text('Не удалось загрузить данные.'), findsNothing);
    expect(find.textContaining('Программа — это заготовка'), findsOneWidget);
  });

  testWidgets('ошибка прогресса показывается и повторно загружает данные', (
    tester,
  ) async {
    var attempts = 0;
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
            return Stream.value(
              const ProgressData(
                exercises: [],
                totals: ProgressTotals(workouts: 0, sets: 0, reps: 0),
              ),
            );
          }),
        ],
        child: MaterialApp(
          home: NotebookScope(
            goTo: (_) {},
            goBack: () {},
            flipCurrentPage: (_) {},
            child: const Scaffold(body: ProgressPage()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(LoadErrorView), findsOneWidget);
    await tester.tap(find.text('Повторить'));
    await tester.pumpAndSettle();

    expect(attempts, 2);
    expect(find.text('Не удалось загрузить данные.'), findsNothing);
    expect(
      find.textContaining('Здесь появятся итоги и рекорды'),
      findsOneWidget,
    );
  });
}
