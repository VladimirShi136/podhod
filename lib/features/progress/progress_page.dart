import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_metrics.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/date_format.dart';
import '../../core/utils/day_key.dart';
import '../../core/utils/plural.dart';
import '../../core/widgets/load_error_view.dart';
import '../../core/widgets/notebook_widgets.dart';
import '../../core/widgets/paper_lines.dart';
import '../../notebook/page_header.dart';
import 'exercise_progress_sheet.dart';
import 'progress_logic.dart';
import 'progress_providers.dart';

/// Прогресс: общие итоги и личные рекорды по упражнениям.
class ProgressPage extends ConsumerWidget {
  const ProgressPage({super.key});

  /// Рекорд, поставленный не позже этого числа дней назад, помечаем штампом.
  static const _freshDays = 14;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(progressProvider);
    final now = DateTime.now();

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PageHeader(
            title: 'Прогресс',
            subtitle: 'Объём и личные рекорды',
          ),
          data.when(
            data: (value) => value.isEmpty
                ? const Padding(
                    padding: EdgeInsets.only(top: kLine),
                    child: LineText(
                      'Здесь появятся итоги и рекорды, когда вы отметите '
                      'первые подходы на странице «Сегодня».',
                      style: TextStyle(
                        fontFamily: AppText.bodyFamily,
                        fontSize: 18,
                        color: AppColors.ink,
                      ),
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: kLine),
                      _Totals(totals: value.totals),
                      const SizedBox(height: kLine),
                      LineText('Рекорды', style: AppText.hand(28)),
                      for (final exercise in value.exercises)
                        _RecordRow(
                          progress: exercise,
                          fresh:
                              exercise.hasImprovedRecord &&
                              now
                                      .difference(parseDayKey(exercise.bestDay))
                                      .inDays <=
                                  _freshDays,
                          onTap: () => showExerciseProgress(
                            context,
                            exercise.exerciseId,
                          ),
                        ),
                      const SizedBox(height: kLine),
                    ],
                  ),
            loading: () => const Padding(
              padding: EdgeInsets.only(top: AppMetrics.loadingTopInset),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (error, stackTrace) =>
                LoadErrorView(onRetry: () => ref.invalidate(progressProvider)),
          ),
        ],
      ),
    );
  }
}

class _Totals extends StatelessWidget {
  const _Totals({required this.totals});

  final ProgressTotals totals;

  @override
  Widget build(BuildContext context) {
    // две строки тетради: число и подпись.
    Widget cell(int n, String label) => Expanded(
      child: SizedBox(
        height: 2 * kLine,
        child: Column(
          children: [
            LineText('$n', style: AppText.hand(34)),
            LineText(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: AppText.body(14),
            ),
          ],
        ),
      ),
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        cell(
          totals.workouts,
          plural(totals.workouts, 'тренировка', 'тренировки', 'тренировок'),
        ),
        cell(totals.sets, plural(totals.sets, 'подход', 'подхода', 'подходов')),
        cell(
          totals.reps,
          plural(totals.reps, 'повторение', 'повторения', 'повторений'),
        ),
      ],
    );
  }
}

class _RecordRow extends StatelessWidget {
  const _RecordRow({
    required this.progress,
    required this.fresh,
    required this.onTap,
  });

  final ExerciseProgress progress;
  final bool fresh;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final last = formatDayShort(parseDayKey(progress.lastDay));
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: LineSnap(
        minLines: 3,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LineText(
                    progress.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.body(19),
                  ),
                  LineText(
                    '${progress.sessions} '
                    '${plural(progress.sessions, 'тренировка', 'тренировки', 'тренировок')}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.body(
                      13,
                      color: AppColors.ink.withValues(alpha: 0.65),
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: LineText(
                          'Последняя $last',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.body(
                            13,
                            color: AppColors.ink.withValues(alpha: 0.65),
                          ),
                        ),
                      ),
                      if (fresh) ...[
                        const SizedBox(width: AppMetrics.space6),
                        const Stamp('РЕКОРД'),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppMetrics.space8),
            LineText(
              progress.format(progress.bestValue),
              style: AppText.hand(28),
            ),
            SizedBox(
              height: kLine,
              child: Center(
                child: Icon(Icons.chevron_right, color: AppColors.ink),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
