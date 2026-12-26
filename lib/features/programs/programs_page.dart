import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_metrics.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/day_key.dart';
import '../../core/utils/plural.dart';
import '../../core/widgets/input_dialogs.dart';
import '../../core/widgets/load_error_view.dart';
import '../../core/widgets/notebook_widgets.dart';
import '../../core/widgets/paper_lines.dart';
import '../../data/providers.dart';
import '../../data/repositories/program_repository.dart';
import '../../notebook/notebook_scope.dart';
import '../../notebook/page_header.dart';
import '../catalog/catalog_sheet.dart';
import '../today/today_providers.dart';
import 'program_sheet.dart';
import 'programs_providers.dart';

/// Программы: сохранённые комплексы упражнений, которые добавляются
/// в тренировку одним нажатием.
class ProgramsPage extends ConsumerWidget {
  const ProgramsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final programs = ref.watch(programsProvider);

    void open(int id) {
      // Навигацию по тетради берём здесь: у окна поверх страницы своего
      // NotebookScope нет.
      final scope = NotebookScope.of(context);
      showProgramSheet(
        context,
        programId: id,
        onApplied: (day) {
          ref.read(selectedDayProvider.notifier).select(day);
          scope.goTo(0);
        },
      );
    }

    return CustomScrollView(
      slivers: [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const PageHeader(
                title: 'Программы',
                subtitle: 'Сохранённые комплексы',
              ),
              const SizedBox(height: kLine),
              programs.when(
                data: (items) => items.isEmpty
                    ? LineText(
                        'Программа — это заготовка тренировки, например '
                        '«Понедельник: грудь». Создайте её или сохраните '
                        'сегодняшнюю тренировку, а потом добавляйте в любой '
                        'день одним нажатием.',
                        style: AppText.body(18),
                      )
                    : Column(
                        children: [
                          for (final item in items)
                            _ProgramRow(
                              details: item,
                              onTap: () => open(item.program.id),
                            ),
                        ],
                      ),
                loading: () => const Padding(
                  padding: EdgeInsets.only(top: AppMetrics.loadingTopInset),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (error, stackTrace) => LoadErrorView(
                  onRetry: () => ref.invalidate(programsProvider),
                ),
              ),
              const SizedBox(height: kLine),
              NotebookButton(
                label: '📖 Каталог упражнений',
                variant: NotebookButtonVariant.success,
                onPressed: () {
                  final scope = NotebookScope.of(context);
                  showCatalog(
                    context,
                    onAddedToday: () {
                      ref
                          .read(selectedDayProvider.notifier)
                          .select(dayKey(DateTime.now()));
                      scope.goTo(0);
                    },
                  );
                },
              ),
              NotebookButton(
                label: '+ Новая программа',
                variant: NotebookButtonVariant.primary,
                onPressed: () async {
                  final name = await askText(
                    context,
                    title: 'Название программы',
                    hint: 'Например, «Понедельник: грудь»',
                  );
                  if (name == null || name.trim().isEmpty) return;
                  final id = await ref
                      .read(programRepositoryProvider)
                      .create(name);
                  if (context.mounted) open(id);
                },
              ),
              NotebookButton(
                label: 'Из сегодняшней тренировки',
                onPressed: () => _fromToday(context, ref, open),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _fromToday(
    BuildContext context,
    WidgetRef ref,
    void Function(int id) open,
  ) async {
    final today = await ref
        .read(workoutRepositoryProvider)
        .getDay(dayKey(DateTime.now()));
    if (!context.mounted) return;

    if (today == null || today.isEmpty) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.paper,
          title: Text('Пока нечего сохранять', style: AppText.hand(28)),
          content: Text(
            'В сегодняшней тренировке нет упражнений. Добавьте их на '
            'странице «Сегодня» и вернитесь сюда.',
            style: AppText.body(17),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text('Понятно', style: AppText.body(18)),
            ),
          ],
        ),
      );
      return;
    }

    final name = await askText(
      context,
      title: 'Название программы',
      hint: 'Например, «Фулбоди»',
    );
    if (name == null || name.trim().isEmpty) return;
    final id = await ref
        .read(programRepositoryProvider)
        .createFromWorkout(name, today);
    if (context.mounted) open(id);
  }
}

class _ProgramRow extends StatelessWidget {
  const _ProgramRow({required this.details, required this.onTap});

  final ProgramDetails details;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final n = details.items.length;
    final names = details.items.map((e) => e.exercise.name).join(', ');
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      // каждая строка названия и описания — одна строка тетради
      child: LineSnap(
        minLines: 2,
        child: Padding(
          padding: EdgeInsets.zero,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LineText(
                      details.program.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.body(20),
                    ),
                    LineText(
                      n == 0
                          ? 'пока пусто'
                          : '$n ${plural(n, 'упражнение', 'упражнения', 'упражнений')}: $names',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.body(
                        14,
                        color: AppColors.ink.withValues(alpha: 0.65),
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: AppColors.ink),
            ],
          ),
        ),
      ),
    );
  }
}
