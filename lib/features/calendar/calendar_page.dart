import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_metrics.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/day_key.dart';
import '../../core/utils/plural.dart';
import '../../core/widgets/load_error_view.dart';
import '../../core/widgets/notebook_widgets.dart';
import '../../core/widgets/paper_lines.dart';
import '../../notebook/notebook_scope.dart';
import '../../notebook/page_header.dart';
import '../today/today_providers.dart';
import 'calendar_logic.dart';
import 'calendar_providers.dart';

const _weekdayLabels = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];
const _partialGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [AppColors.green, AppColors.red],
  stops: [0.5, 0.5],
);

/// Календарь — «оглавление тетради»: дни с тренировками отмечены,
/// нажатие на день открывает его на странице «Сегодня».
class CalendarPage extends ConsumerWidget {
  const CalendarPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final month = ref.watch(calendarMonthProvider);
    final workoutDaysState = ref.watch(monthWorkoutDaysProvider(month));
    final completedDaysState = ref.watch(completedWorkoutDaysProvider);
    final partiallyCompletedDaysState = ref.watch(
      monthPartiallyCompletedWorkoutDaysProvider(month),
    );
    final hasLoadError =
        workoutDaysState.hasError ||
        completedDaysState.hasError ||
        partiallyCompletedDaysState.hasError;
    final isInitiallyLoading =
        !workoutDaysState.hasValue ||
        !completedDaysState.hasValue ||
        !partiallyCompletedDaysState.hasValue;
    if (hasLoadError || isInitiallyLoading) {
      return SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const PageHeader(
              title: 'Календарь',
              subtitle: 'Оглавление тетради',
            ),
            const SizedBox(height: kLine),
            if (hasLoadError)
              LoadErrorView(
                onRetry: () {
                  ref.invalidate(monthWorkoutDaysProvider(month));
                  ref.invalidate(completedWorkoutDaysProvider);
                  ref.invalidate(
                    monthPartiallyCompletedWorkoutDaysProvider(month),
                  );
                },
              )
            else
              const Padding(
                padding: EdgeInsets.only(top: AppMetrics.loadingTopInset),
                child: Center(child: CircularProgressIndicator()),
              ),
          ],
        ),
      );
    }

    final workoutDays = workoutDaysState.requireValue;
    final completedDays = completedDaysState.requireValue;
    final partiallyCompletedDays = partiallyCompletedDaysState.requireValue;
    final selected = ref.watch(selectedDayProvider);
    final todayKey = dayKey(DateTime.now());
    final missedDays = missedWorkoutDays(workoutDays, completedDays, todayKey);
    final cells = monthCells(month);
    final totalCount = workoutDays.length;
    final completedInMonth = workoutDays.intersection(completedDays);
    final partialInMonth = workoutDays
        .intersection(partiallyCompletedDays)
        .difference(completedInMonth);
    final completedCount = completedInMonth.length;
    final partialCount = partialInMonth.length;
    final notDoneCount = totalCount - completedCount - partialCount;
    final streak = ref.watch(streakProvider);

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PageHeader(title: 'Календарь', subtitle: 'Оглавление тетради'),
          const SizedBox(height: kLine),
          Padding(
            padding: const EdgeInsets.only(
              right: AppMetrics.calendarTrailingInset,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // месяц и год — одна строка тетради, как цифры на «Прогрессе»
                SizedBox(
                  height: kLine,
                  child: Row(
                    children: [
                      NotebookCircleButton(
                        icon: Icons.chevron_left,
                        tooltip: 'Предыдущий месяц',
                        onPressed: () =>
                            ref.read(calendarMonthProvider.notifier).shift(-1),
                        width: AppMetrics.calendarNavButtonSize,
                        height: kLine,
                        iconSize: 26,
                      ),
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () =>
                              ref.read(calendarMonthProvider.notifier).reset(),
                          child: Center(
                            child: LineText(
                              '${monthNames[month.month - 1]} ${month.year}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: AppText.hand(24),
                            ),
                          ),
                        ),
                      ),
                      NotebookCircleButton(
                        icon: Icons.chevron_right,
                        tooltip: 'Следующий месяц',
                        onPressed: () =>
                            ref.read(calendarMonthProvider.notifier).shift(1),
                        width: AppMetrics.calendarNavButtonSize,
                        height: kLine,
                        iconSize: 26,
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  height: kLine,
                  child: Row(
                    children: [
                      for (final w in _weekdayLabels)
                        Expanded(
                          child: Center(
                            child: Text(
                              w,
                              style: AppText.body(
                                14,
                                color: AppColors.ink.withValues(alpha: 0.6),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                for (var row = 0; row < cells.length ~/ 7; row++)
                  SizedBox(
                    height: 2 * kLine,
                    child: Row(
                      children: [
                        for (var col = 0; col < 7; col++)
                          Expanded(
                            child: _DayCell(
                              date: cells[row * 7 + col],
                              hasWorkout:
                                  cells[row * 7 + col] != null &&
                                  workoutDays.contains(
                                    dayKey(cells[row * 7 + col]!),
                                  ),
                              isDone:
                                  cells[row * 7 + col] != null &&
                                  completedDays.contains(
                                    dayKey(cells[row * 7 + col]!),
                                  ),
                              isPartial:
                                  cells[row * 7 + col] != null &&
                                  !completedDays.contains(
                                    dayKey(cells[row * 7 + col]!),
                                  ) &&
                                  partiallyCompletedDays.contains(
                                    dayKey(cells[row * 7 + col]!),
                                  ),
                              isMissed:
                                  cells[row * 7 + col] != null &&
                                  missedDays.contains(
                                    dayKey(cells[row * 7 + col]!),
                                  ),
                              isToday:
                                  cells[row * 7 + col] != null &&
                                  dayKey(cells[row * 7 + col]!) == todayKey,
                              isSelected:
                                  cells[row * 7 + col] != null &&
                                  dayKey(cells[row * 7 + col]!) == selected,
                              onTap: (d) {
                                ref
                                    .read(selectedDayProvider.notifier)
                                    .select(dayKey(d));
                                NotebookScope.of(context).goTo(0);
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          LineText(
            'В месяце: $totalCount '
            '${plural(totalCount, 'тренировка', 'тренировки', 'тренировок')}',
            style: AppText.body(18),
          ),
          LineText('Выполнено: $completedCount', style: AppText.body(16)),
          LineText('Не выполнено: $notDoneCount', style: AppText.body(16)),
          LineText('Не завершено: $partialCount', style: AppText.body(16)),
          LineText(
            'Серия: $streak ${plural(streak, 'день', 'дня', 'дней')} подряд',
            style: AppText.body(16),
          ),
          // легенда: каждая её строка — одна строка тетради
          const Wrap(
            spacing: AppMetrics.space14,
            runSpacing: 0,
            children: [
              _Legend(color: AppColors.green, text: 'выполнено'),
              _Legend(
                color: null,
                gradient: _partialGradient,
                text: 'не завершено',
              ),
              _Legend(
                color: AppColors.green,
                text: 'запланировано',
                ring: true,
              ),
              _Legend(color: AppColors.red, text: 'пропущено'),
              _Legend(color: AppColors.ink, text: 'сегодня', ring: true),
              _Legend(
                color: AppColors.accent,
                text: 'открыт на «Сегодня»',
                underline: true,
              ),
            ],
          ),
          const SizedBox(height: kLine),
        ],
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.date,
    required this.hasWorkout,
    required this.isDone,
    required this.isPartial,
    required this.isMissed,
    required this.isToday,
    required this.isSelected,
    required this.onTap,
  });

  final DateTime? date;
  final bool hasWorkout;
  final bool isDone;
  final bool isPartial;
  final bool isMissed;
  final bool isToday;
  final bool isSelected;
  final ValueChanged<DateTime> onTap;

  @override
  Widget build(BuildContext context) {
    final d = date;
    if (d == null) return const SizedBox.shrink();

    final Color? fill = isPartial
        ? null
        : isMissed
        ? AppColors.red
        : isDone
        ? AppColors.green
        : null;
    final Gradient? gradient = isPartial ? _partialGradient : null;
    final Color borderColor = isToday
        ? AppColors.ink
        : isDone || isPartial || isMissed
        ? AppColors.ink
        : hasWorkout
        ? AppColors.green
        : Colors.transparent;
    final number = '${d.day}';
    final numberStyle = AppText.hand(isSelected ? 28 : 24);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onTap(d),
      child: Center(
        child: Transform.translate(
          offset: const Offset(0, AppMetrics.calendarDayVerticalOffset),
          child: SizedBox(
            width: AppMetrics.calendarDaySize,
            height: AppMetrics.calendarDaySize,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Transform.translate(
                  offset: const Offset(AppMetrics.calendarMarkerOffset, 0),
                  child: SizedBox.expand(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: fill,
                        gradient: gradient,
                        border: Border.all(
                          color: borderColor,
                          width: isToday ? 2.5 : 1.6,
                        ),
                      ),
                    ),
                  ),
                ),
                Text(
                  number,
                  textAlign: TextAlign.center,
                  // строка ровно по высоте шрифта: цифра встаёт в центр круга
                  textHeightBehavior: const TextHeightBehavior(
                    applyHeightToFirstAscent: false,
                    applyHeightToLastDescent: false,
                  ),
                  style: numberStyle,
                ),
                if (isSelected)
                  ExcludeSemantics(
                    child: Transform.translate(
                      offset: const Offset(
                        AppMetrics.calendarUnderlineOffset,
                        0,
                      ),
                      child: Text(
                        number,
                        textAlign: TextAlign.center,
                        textHeightBehavior: const TextHeightBehavior(
                          applyHeightToFirstAscent: false,
                          applyHeightToLastDescent: false,
                        ),
                        style: numberStyle.copyWith(
                          color: Colors.transparent,
                          decoration: TextDecoration.underline,
                          decorationColor: AppColors.accent,
                          decorationThickness:
                              AppMetrics.calendarUnderlineThickness,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({
    required this.color,
    required this.text,
    this.gradient,
    this.ring = false,
    this.underline = false,
  });

  final Color? color;
  final String text;
  final Gradient? gradient;
  final bool ring;
  final bool underline;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: kLine,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (underline)
            Text(
              '12',
              style: AppText.hand(18).copyWith(
                decoration: TextDecoration.underline,
                decorationColor: color ?? AppColors.ink,
                decorationThickness: 2,
              ),
            )
          else
            Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: ring ? null : color,
                gradient: gradient,
                border: Border.all(
                  color: ring ? color! : AppColors.ink,
                  width: ring ? 2.5 : 1.4,
                ),
              ),
            ),
          const SizedBox(width: AppMetrics.space6),
          Text(text, style: AppText.body(14)),
        ],
      ),
    );
  }
}
