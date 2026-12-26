import 'package:flutter/material.dart';

import '../../core/widgets/notebook_sheet.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_metrics.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/date_format.dart';
import '../../core/utils/day_key.dart';
import '../../core/widgets/load_error_view.dart';
import '../../core/widgets/notebook_widgets.dart';
import '../../core/widgets/paper_lines.dart';
import '../../data/db/enums.dart';
import 'progress_chart.dart';
import 'progress_logic.dart';
import 'progress_providers.dart';

Future<void> showExerciseProgress(BuildContext context, int exerciseId) {
  return showNotebookSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.paper,
    showDragHandle: true,
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.9,
      child: ExerciseProgressSheet(exerciseId: exerciseId),
    ),
  );
}

class ExerciseProgressSheet extends ConsumerStatefulWidget {
  const ExerciseProgressSheet({super.key, required this.exerciseId});

  final int exerciseId;

  @override
  ConsumerState<ExerciseProgressSheet> createState() =>
      _ExerciseProgressSheetState();
}

class _ExerciseProgressSheetState extends ConsumerState<ExerciseProgressSheet> {
  bool _showTotal = false;

  static const _maxPoints = 30;

  @override
  Widget build(BuildContext context) {
    final progressState = ref.watch(progressProvider);
    if (progressState.hasError) {
      return SafeArea(
        child: LoadErrorView(
          message: 'Не удалось загрузить прогресс упражнения.',
          onRetry: () => ref.invalidate(progressProvider),
        ),
      );
    }
    if (!progressState.hasValue) {
      return const Center(child: CircularProgressIndicator());
    }

    final data = progressState.requireValue;
    ExerciseProgress? ex;
    for (final e in data.exercises) {
      if (e.exerciseId == widget.exerciseId) ex = e;
    }
    if (ex == null) {
      return const Center(child: Text('Нет данных о прогрессе упражнения.'));
    }

    final isTime = ex.kind == ExerciseKind.time;
    final all = ex.points;
    final shown = all.length > _maxPoints
        ? all.sublist(all.length - _maxPoints)
        : all;
    final chartPoints = [
      for (final p in shown)
        ChartPoint(shortDate(p.day), _showTotal ? p.total : p.best),
    ];
    final recent = all.reversed.take(5).toList();
    final unit = isTime ? ' с' : '';

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppMetrics.sheetSideInset,
          0,
          AppMetrics.sheetSideInset,
          AppMetrics.sheetBottomInset,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LineText(ex.name, style: AppText.hand(32)),
            LineText(
              'Рекорд: ${ex.format(ex.bestValue)} · '
              '${formatDayShort(parseDayKey(ex.bestDay))}',
              style: AppText.body(17),
            ),
            LineText(
              'Тренировок с упражнением: ${ex.sessions}',
              style: AppText.body(
                15,
                color: AppColors.ink.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(height: kLine),
            ProgressChart(points: chartPoints, valueSuffix: unit),
            const SizedBox(height: kLine),
            SizedBox(
              height: kLine,
              child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minWidth: constraints.maxWidth),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        NotebookChoiceChip(
                          label: Text('Лучший подход', style: AppText.body(15)),
                          selected: !_showTotal,
                          onSelected: (_) => setState(() => _showTotal = false),
                        ),
                        const SizedBox(width: AppMetrics.space8),
                        NotebookChoiceChip(
                          label: Text('Всего за день', style: AppText.body(15)),
                          selected: _showTotal,
                          onSelected: (_) => setState(() => _showTotal = true),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (all.length == 1)
              LineText(
                'Пока одна тренировка — график появится после второй.',
                style: AppText.body(
                  14,
                  color: AppColors.ink.withValues(alpha: 0.7),
                ),
              ),
            const SizedBox(height: kLine),
            LineText('Последние тренировки', style: AppText.hand(26)),
            for (final p in recent)
              Padding(
                padding: EdgeInsets.zero,
                child: Row(
                  children: [
                    Expanded(
                      child: LineText(
                        formatDayShort(parseDayKey(p.day)),
                        style: AppText.body(17),
                      ),
                    ),
                    LineText(
                      'лучший ${p.best}$unit · всего ${p.total}$unit · '
                      '${p.sets} подх.',
                      style: AppText.body(15),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
