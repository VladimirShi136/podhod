import 'package:flutter/material.dart';

import '../../core/widgets/notebook_sheet.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_metrics.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/day_key.dart';
import '../../core/widgets/input_dialogs.dart';
import '../../core/widgets/load_error_view.dart';
import '../../core/widgets/notebook_widgets.dart';
import '../../core/widgets/paper_lines.dart';
import '../../core/widgets/run_with_error_feedback.dart';
import '../../data/db/database.dart';
import '../../data/db/enums.dart';
import '../../data/providers.dart';
import '../../data/repositories/models.dart';
import '../../data/repositories/workout_repository.dart';
import 'rest_timer.dart';
import 'set_bubble.dart';
import 'sets_format.dart';
import 'today_providers.dart';

/// Открывает редактор подходов упражнения.
Future<int?> showExerciseSheet(
  BuildContext context, {
  required int entryId,
  required String day,
}) {
  return showNotebookSheet<int>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.paper,
    showDragHandle: true,
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.9,
      child: ExerciseSheet(entryId: entryId, day: day),
    ),
  );
}

Future<bool?> confirmExerciseRemoval(
  BuildContext context, {
  bool resetsWorkout = false,
}) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: AppColors.paper,
      title: Text(
        resetsWorkout ? 'Сбросить тренировку?' : 'Убрать упражнение?',
        style: AppText.hand(28),
      ),
      content: Text(
        resetsWorkout
            ? 'Это последнее упражнение. Время начала и завершения будут сброшены.'
            : 'Все подходы будут удалены.',
        style: AppText.body(17),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text('Отмена', style: AppText.body(18)),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(
            resetsWorkout ? 'Убрать и сбросить' : 'Убрать',
            style: AppText.body(18, color: AppColors.red),
          ),
        ),
      ],
    ),
  );
}

class ExerciseSheet extends ConsumerWidget {
  const ExerciseSheet({super.key, required this.entryId, required this.day});

  final int entryId;
  final String day;

  WorkoutExerciseDetails? _find(WorkoutDetails? w) {
    if (w == null) return null;
    for (final e in w.exercises) {
      if (e.entry.id == entryId) return e;
    }
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workoutState = ref.watch(workoutDayProvider);
    if (workoutState.hasError) {
      return SafeArea(
        child: LoadErrorView(
          message: 'Не удалось загрузить тренировку.',
          onRetry: () => ref.invalidate(workoutDayProvider),
        ),
      );
    }
    if (!workoutState.hasValue) {
      return const Center(child: CircularProgressIndicator());
    }

    final workoutDetails = workoutState.requireValue;
    final details = _find(workoutDetails);
    if (details == null) {
      // упражнение удалено: закрываем лист
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted && Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        }
      });
      return const SizedBox(height: AppMetrics.shortPlaceholderHeight);
    }

    final repo = ref.read(workoutRepositoryProvider);
    final kind = details.exercise.kind;
    final isTime = kind == ExerciseKind.time;
    final isToday = day == dayKey(DateTime.now());
    final workoutStartedAt = workoutDetails?.workout.startedAt;
    final canAddSet = details.sets.length < WorkoutRepository.maxSetCount;
    final lastState = ref.watch(lastSetsProvider((details.exercise.id, day)));
    final bestState = ref.watch(bestBeforeProvider((details.exercise.id, day)));
    final Widget history;
    if (lastState.hasError || bestState.hasError) {
      history = LoadErrorView(
        message: 'Не удалось загрузить историю упражнения.',
        onRetry: () {
          ref.invalidate(lastSetsProvider((details.exercise.id, day)));
          ref.invalidate(bestBeforeProvider((details.exercise.id, day)));
        },
      );
    } else if (!lastState.hasValue || !bestState.hasValue) {
      history = const Padding(
        padding: EdgeInsets.symmetric(vertical: kLine),
        child: Center(child: CircularProgressIndicator()),
      );
    } else {
      final last = lastState.requireValue;
      final bestStr = bestText(bestState.requireValue, kind);
      history = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (last.isNotEmpty)
            LineText(
              'Прошлый раз: ${setsSummary(last, kind)}',
              style: AppText.body(16),
            ),
          if (bestStr != null)
            LineText('Рекорд: $bestStr', style: AppText.body(16)),
        ],
      );
    }

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          AppMetrics.sheetSideInset,
          0,
          AppMetrics.sheetSideInset,
          MediaQuery.of(context).viewInsets.bottom + AppMetrics.space8,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (isToday) ...[
              const SizedBox(height: kLine),
              const RestTimerBar(),
            ],
            LineText(details.exercise.name, style: AppText.hand(32)),
            LineText(
              '${details.exercise.muscleGroup.label} · ${kind.label}',
              style: AppText.body(
                15,
                color: AppColors.ink.withValues(alpha: 0.7),
              ),
            ),
            history,
            const SizedBox(height: kLine),
            for (var index = 0; index < details.sets.length; index++)
              _SetEditor(
                index: index,
                set: details.sets[index],
                isTime: isTime,
                day: day,
                workoutStartedAt: workoutStartedAt,
              ),
            const SizedBox(height: kLine),
            Row(
              children: [
                Expanded(
                  child: NotebookButton(
                    label: canAddSet
                        ? '+ подход'
                        : 'Максимум ${WorkoutRepository.maxSetCount} подходов',
                    onPressed: canAddSet
                        ? () => runWithErrorFeedback(
                            context,
                            action: () async {
                              final lastSet = details.sets.isEmpty
                                  ? null
                                  : details.sets.last;
                              await repo.addSet(
                                details.entry.id,
                                reps: isTime ? null : (lastSet?.reps ?? 10),
                                seconds: isTime
                                    ? (lastSet?.seconds ?? 30)
                                    : null,
                              );
                            },
                            title: 'Не удалось добавить подход',
                            message:
                                'Подход не был сохранён. Попробуйте ещё раз.',
                          )
                        : null,
                  ),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: NotebookButton(
                    label: 'Убрать из тренировки',
                    icon: Icons.delete_outline,
                    variant: NotebookButtonVariant.danger,
                    onPressed: () async {
                      final ok = await confirmExerciseRemoval(
                        context,
                        resetsWorkout:
                            isToday &&
                            workoutStartedAt != null &&
                            workoutDetails!.exercises.length == 1,
                      );
                      if (ok == true && context.mounted) {
                        Navigator.of(context).pop(details.entry.id);
                      }
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SetEditor extends ConsumerWidget {
  const _SetEditor({
    required this.index,
    required this.set,
    required this.isTime,
    required this.day,
    required this.workoutStartedAt,
  });

  final int index;
  final WorkoutSet set;
  final bool isTime;
  final String day;
  final DateTime? workoutStartedAt;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(workoutRepositoryProvider);
    final value = (isTime ? set.seconds : set.reps) ?? (isTime ? 30 : 10);
    final step = isTime ? 5 : 1;
    final canToggleSet =
        WorkoutRepository.canToggleSetForWorkout(day, workoutStartedAt) ||
        set.done;

    Future<void> save(int v) {
      final clamped = v < 1 ? 1 : v;
      return runWithErrorFeedback(
        context,
        action: () => isTime
            ? repo.updateSet(set.id, seconds: clamped)
            : repo.updateSet(set.id, reps: clamped),
        title: 'Не удалось сохранить подход',
        message: 'Изменения не сохранены. Попробуйте ещё раз.',
      );
    }

    return SizedBox(
      height: 2 * kLine,
      child: Transform.translate(
        offset: const Offset(0, -kLine / 2),
        child: Row(
          children: [
            Padding(
              padding: const EdgeInsets.only(left: kLine / 2),
              child: SetBubble(
                number: index + 1,
                done: set.done,
                size: 28,
                enabled: canToggleSet,
                onTap: canToggleSet
                    ? () => runWithErrorFeedback(
                        context,
                        action: () => toggleSetWithRest(
                          ref,
                          set,
                          day,
                          workoutStartedAt: workoutStartedAt,
                        ),
                        title: 'Не удалось отметить подход',
                        message: 'Изменение не сохранено. Попробуйте ещё раз.',
                      )
                    : null,
              ),
            ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.only(right: kLine / 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  NotebookCircleButton(
                    icon: Icons.remove_circle_outline,
                    tooltip: 'Меньше',
                    onPressed: () => save(value - step),
                  ),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () async {
                      final v = await askNumber(
                        context,
                        title: isTime ? 'Секунды' : 'Повторения',
                        initial: value,
                        suffix: isTime ? 'с' : null,
                      );
                      if (v != null) await save(v);
                    },
                    child: SizedBox(
                      width: 80,
                      height: 2 * kLine,
                      child: Center(
                        child: LineText(
                          isTime ? '$value с' : '$value',
                          textAlign: TextAlign.center,
                          style: AppText.hand(32),
                        ),
                      ),
                    ),
                  ),
                  NotebookCircleButton(
                    icon: Icons.add_circle_outline,
                    tooltip: 'Больше',
                    onPressed: () => save(value + step),
                  ),
                  NotebookCircleButton(
                    icon: Icons.close,
                    tooltip: 'Удалить подход',
                    onPressed: () => runWithErrorFeedback(
                      context,
                      action: () => repo.removeSet(set.id),
                      title: 'Не удалось удалить подход',
                      message: 'Подход не был удалён. Попробуйте ещё раз.',
                    ),
                    color: AppColors.red,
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
