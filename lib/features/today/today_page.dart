import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_metrics.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/date_format.dart';
import '../../core/utils/day_key.dart';
import '../../core/utils/plural.dart';
import '../../core/widgets/input_dialogs.dart';
import '../../core/widgets/load_error_view.dart';
import '../../core/widgets/notebook_widgets.dart';
import '../../core/widgets/paper_lines.dart';
import '../../core/widgets/run_with_error_feedback.dart';
import '../../data/providers.dart';
import '../../data/repositories/models.dart';
import '../../notebook/notebook_page_def.dart';
import '../../notebook/page_header.dart';
import '../../notebook/notebook_scope.dart';
import 'exercise_picker_sheet.dart';
import 'exercise_row.dart';
import 'exercise_sheet.dart';
import 'rest_timer.dart';
import 'today_providers.dart';

const _moods = ['😫', '😕', '😐', '🙂', '💪'];

/// Страница «Сегодня»: тренировка выбранного дня из базы данных.
class TodayPage extends ConsumerStatefulWidget {
  const TodayPage({super.key});

  @override
  ConsumerState<TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends ConsumerState<TodayPage>
    with WidgetsBindingObserver {
  bool _exercisePickerOpen = false;
  Set<int> _exerciseIdsWhenPickerOpened = {};
  int? _removingExerciseId;
  final GlobalKey _restStopwatchKey = GlobalKey();
  double? _scrollOffsetBeforeRestStopwatch;
  bool _restStopwatchWasVisible = false;

  static const _exerciseSheetCloseDuration = Duration(milliseconds: 250);
  static const _exerciseRemovalDuration = Duration(milliseconds: 260);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(selectedDayProvider.notifier).refreshToday();
      ref.invalidate(streakProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final day = ref.watch(selectedDayProvider);
    final workoutState = ref.watch(workoutDayProvider);
    final activeDaysState = ref.watch(activeDaysProvider);
    final completedDaysState = ref.watch(completedWorkoutDaysProvider);
    final todayKey = dayKey(DateTime.now());
    final isToday = day == todayKey;
    final isFuture = day.compareTo(todayKey) > 0;
    final date = parseDayKey(day);
    final pageScrollController = PrimaryScrollController.maybeOf(context);

    final hasLoadError =
        workoutState.hasError ||
        activeDaysState.hasError ||
        completedDaysState.hasError;
    final isInitiallyLoading =
        !workoutState.hasValue ||
        !activeDaysState.hasValue ||
        !completedDaysState.hasValue;
    if (hasLoadError || isInitiallyLoading) {
      return CustomScrollView(
        controller: pageScrollController,
        slivers: [
          const SliverToBoxAdapter(child: SizedBox(height: kLine)),
          SliverToBoxAdapter(
            child: PageHeader(
              title: formatDayTitle(date),
              wrapTitle: true,
              showGear: isToday,
              showBack: !isToday,
              onBack: isToday
                  ? null
                  : () => NotebookScope.of(context).goTo(kCalendarPage),
            ),
          ),
          SliverFillRemaining(
            hasScrollBody: false,
            child: hasLoadError
                ? LoadErrorView(
                    onRetry: () {
                      ref.invalidate(workoutDayProvider);
                      ref.invalidate(activeDaysProvider);
                      ref.invalidate(completedWorkoutDaysProvider);
                    },
                  )
                : const Center(child: CircularProgressIndicator()),
          ),
        ],
      );
    }

    final details = workoutState.requireValue;
    final streak = ref.watch(streakProvider);
    final number = ref.watch(workoutNumberProvider);
    final repo = ref.read(workoutRepositoryProvider);
    final workout = details?.workout;
    final restTimer = ref.watch(restTimerProvider);
    final showRestStopwatch = isToday && restTimer != null;
    if (showRestStopwatch && !_restStopwatchWasVisible) {
      _restStopwatchWasVisible = true;
      _focusRestStopwatch();
    } else if (!showRestStopwatch && _restStopwatchWasVisible) {
      _restStopwatchWasVisible = false;
      _restoreScrollPosition();
    }

    return CustomScrollView(
      controller: pageScrollController,
      slivers: [
        const SliverToBoxAdapter(child: SizedBox(height: kLine)),
        SliverToBoxAdapter(
          child: PageHeader(
            title: formatDayTitle(date),
            wrapTitle: true,
            showGear: isToday,
            showBack: !isToday,
            onBack: isToday
                ? null
                : () => NotebookScope.of(context).goTo(kCalendarPage),
          ),
        ),
        SliverToBoxAdapter(
          child: SizedBox(
            height: kLine,
            child: Row(
              children: [
                Expanded(
                  child: LineText(
                    'Тренировка №$number',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.body(15),
                  ),
                ),
                if (isToday && streak > 0) ...[
                  const SizedBox(width: AppMetrics.space8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: AppMetrics.todayStreakMaxWidth,
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Sticker(
                          '🔥 серия: $streak '
                          '${plural(streak, 'день', 'дня', 'дней')}',
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: kLine)),
        SliverToBoxAdapter(
          child: LineText(
            isToday ? 'Сегодня' : formatDayNumeric(date),
            style: AppText.hand(24),
          ),
        ),
        if (!isToday && details?.exercises.isNotEmpty != true)
          const SliverToBoxAdapter(child: SizedBox(height: kLine)),
        if (details != null)
          SliverList(
            delegate: SliverChildBuilderDelegate((context, index) {
              final item = details.exercises[index];
              final shouldAnimate =
                  !_exercisePickerOpen ||
                  _exerciseIdsWhenPickerOpened.contains(item.entry.id);
              final isRemoving = _removingExerciseId == item.entry.id;
              return Dismissible(
                key: ValueKey('exercise-${item.entry.id}'),
                direction: DismissDirection.horizontal,
                background: _exerciseSwipeBackground(Alignment.centerLeft),
                secondaryBackground: _exerciseSwipeBackground(
                  Alignment.centerRight,
                ),
                confirmDismiss: (_) => confirmExerciseRemoval(
                  context,
                  resetsWorkout:
                      isToday &&
                      details.workout.startedAt != null &&
                      details.exercises.length == 1,
                ),
                onDismissed: (_) => unawaited(_deleteExercise(item.entry.id)),
                child: TweenAnimationBuilder<double>(
                  key: ValueKey('${item.entry.id}-$shouldAnimate-$isRemoving'),
                  tween: Tween(
                    begin: isRemoving ? 1.0 : (shouldAnimate ? 0.0 : 1.0),
                    end: isRemoving ? 0.0 : 1.0,
                  ),
                  duration: _exerciseRemovalDuration,
                  curve: Curves.easeOutCubic,
                  builder: (context, progress, child) => ClipRect(
                    child: Align(
                      alignment: Alignment.topCenter,
                      heightFactor: progress,
                      child: Opacity(opacity: progress, child: child),
                    ),
                  ),
                  child: ExerciseRow(
                    details: item,
                    day: day,
                    workoutStartedAt: details.workout.startedAt,
                    onOpen: () => _openExerciseSheet(item.entry.id, day),
                  ),
                ),
              );
            }, childCount: details.exercises.length),
          ),
        if (isToday || details?.exercises.isNotEmpty == true)
          const SliverToBoxAdapter(child: SizedBox(height: kLine)),
        SliverToBoxAdapter(
          child: SizedBox(
            height: kLine,
            child: Align(
              alignment: Alignment.centerLeft,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _pickExercises(day),
                child: LineText(
                  '+ добавить упражнение',
                  style: AppText.body(
                    19,
                    color: AppColors.ink.withValues(alpha: 0.7),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: kLine)),
        if (workout != null && !isFuture)
          SliverToBoxAdapter(
            child: Column(
              children: [
                _MoodRow(
                  mood: workout.mood,
                  onChanged: (m) => unawaited(
                    runWithErrorFeedback(
                      context,
                      action: () => repo.setMood(workout.id, m),
                      title: 'Не удалось сохранить настроение',
                      message: 'Изменение не сохранено. Попробуйте ещё раз.',
                    ),
                  ),
                ),
                const SizedBox(height: kLine),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () async {
                    final text = await askText(
                      context,
                      title: 'Заметка',
                      initial: workout.note,
                      hint: 'Как прошла тренировка?',
                    );
                    if (text == null || !context.mounted) return;
                    await runWithErrorFeedback(
                      context,
                      action: () => repo.setNote(workout.id, text.trim()),
                      title: 'Не удалось сохранить заметку',
                      message: 'Заметка не сохранена. Попробуйте ещё раз.',
                    );
                  },
                  child: LineSnap(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: LineText(
                        workout.note.isEmpty
                            ? '✎ заметка…'
                            : '✎ ${workout.note}',
                        style: AppText.body(
                          17,
                          color: AppColors.ink.withValues(
                            alpha: workout.note.isEmpty ? 0.5 : 1,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: kLine),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  transitionBuilder: _fadeSizeTransition,
                  child: isToday && workout.startedAt != null
                      ? LineText(
                          _timeInfo(workout),
                          key: ValueKey(
                            workout.finishedAt == null ? 'started' : 'finished',
                          ),
                          style: AppText.body(14),
                        )
                      : const SizedBox.shrink(key: ValueKey('not-started')),
                ),
              ],
            ),
          ),
        SliverToBoxAdapter(
          child: AnimatedSize(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeInOutCubic,
            alignment: Alignment.topCenter,
            child:
                _mainButton(day, details, isToday) ??
                const SizedBox.shrink(key: ValueKey('no-main-button')),
          ),
        ),
        if (isToday)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(right: AppMetrics.space12),
              child: Align(
                key: _restStopwatchKey,
                alignment: Alignment.centerRight,
                child: RestStopwatchOverlay(),
              ),
            ),
          ),
        if (!isToday)
          SliverToBoxAdapter(
            child: NotebookButton(
              label: 'Вернуться к сегодняшнему дню',
              variant: NotebookButtonVariant.primary,
              onPressed: () => NotebookScope.of(context).flipCurrentPage(
                () => ref.read(selectedDayProvider.notifier).select(todayKey),
              ),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: kLine)),
      ],
    );
  }

  void _focusRestStopwatch() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final targetContext = _restStopwatchKey.currentContext;
      if (targetContext != null) {
        final target = targetContext.findRenderObject();
        if (target is RenderBox && target.hasSize) {
          final viewport = RenderAbstractViewport.of(target) as RenderBox;
          if (viewport.hasSize) {
            final targetRect = target.localToGlobal(Offset.zero) & target.size;
            final viewportRect =
                viewport.localToGlobal(Offset.zero) & viewport.size;
            if (targetRect.top >= viewportRect.top &&
                targetRect.bottom <= viewportRect.bottom) {
              return;
            }
          }
        }
      }

      final position = _restStopwatchScrollPosition();
      if (position == null || !position.hasContentDimensions) return;
      final targetOffset = position.maxScrollExtent;
      _scrollOffsetBeforeRestStopwatch = position.pixels;
      if (targetOffset <= position.pixels) {
        _alignRestStopwatch();
        return;
      }
      unawaited(
        position
            .animateTo(
              targetOffset,
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeInOutCubic,
            )
            .then((_) => _alignRestStopwatch()),
      );
    });
  }

  void _alignRestStopwatch() {
    if (!mounted || !_restStopwatchWasVisible) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_restStopwatchWasVisible) return;
      final targetContext = _restStopwatchKey.currentContext;
      if (targetContext != null) {
        final target = targetContext.findRenderObject();
        if (target is RenderBox && target.hasSize) {
          unawaited(
            Scrollable.ensureVisible(
              targetContext,
              alignment: 1,
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeInOutCubic,
            ),
          );
          return;
        }
      }

      final position = _restStopwatchScrollPosition();
      if (position == null || !position.hasContentDimensions) return;
      final targetOffset = position.maxScrollExtent;
      if (targetOffset <= position.pixels) return;
      unawaited(
        position.animateTo(
          targetOffset,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOutCubic,
        ),
      );
    });
  }

  void _restoreScrollPosition() {
    final previousOffset = _scrollOffsetBeforeRestStopwatch;
    if (previousOffset == null) return;
    _scrollOffsetBeforeRestStopwatch = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final position = _restStopwatchScrollPosition();
      if (position == null || !position.hasContentDimensions) return;
      final offset = previousOffset
          .clamp(position.minScrollExtent, position.maxScrollExtent)
          .toDouble();
      unawaited(
        position.animateTo(
          offset,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeInOutCubic,
        ),
      );
    });
  }

  ScrollPosition? _restStopwatchScrollPosition() {
    final controller = PrimaryScrollController.maybeOf(context);
    if (controller != null && controller.hasClients) return controller.position;
    final targetContext = _restStopwatchKey.currentContext;
    return targetContext == null
        ? null
        : Scrollable.maybeOf(targetContext)?.position;
  }

  Future<void> _pickExercises(String day) async {
    _exerciseIdsWhenPickerOpened =
        ref
            .read(workoutDayProvider)
            .value
            ?.exercises
            .map((exercise) => exercise.entry.id)
            .toSet() ??
        {};
    setState(() => _exercisePickerOpen = true);
    try {
      await showExercisePicker(context, day: day);
    } finally {
      if (mounted) setState(() => _exercisePickerOpen = false);
    }
  }

  Future<void> _openExerciseSheet(int entryId, String day) async {
    final removedEntryId = await showExerciseSheet(
      context,
      entryId: entryId,
      day: day,
    );
    if (removedEntryId != null && mounted) {
      await Future<void>.delayed(_exerciseSheetCloseDuration);
      if (!mounted) return;
      await _removeExercise(removedEntryId);
    }
  }

  Future<void> _removeExercise(int entryId) async {
    if (_removingExerciseId == entryId) return;
    setState(() => _removingExerciseId = entryId);
    await Future<void>.delayed(_exerciseRemovalDuration);
    try {
      await _deleteExercise(entryId);
    } finally {
      if (mounted) setState(() => _removingExerciseId = null);
    }
  }

  Future<void> _deleteExercise(int entryId) async {
    await runWithErrorFeedback(
      context,
      action: () => ref.read(workoutRepositoryProvider).removeExercise(entryId),
      title: 'Не удалось убрать упражнение',
      message: 'Изменения не сохранены. Попробуйте ещё раз.',
      onError: () => ref.invalidate(workoutDayProvider),
    );
  }

  Future<void> _promptAndPickExercises(String day) async {
    final shouldAdd = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.paper,
        title: Text('Добавьте упражнения', style: AppText.hand(28)),
        content: Text(
          'Перед началом тренировки нужно добавить упражнения.',
          style: AppText.body(17),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Позже', style: AppText.body(18)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              'Добавить',
              style: AppText.body(18, color: AppColors.red),
            ),
          ),
        ],
      ),
    );
    if (shouldAdd == true && mounted) await _pickExercises(day);
  }

  String _timeInfo(dynamic workout) {
    final start = workout.startedAt as DateTime;
    final end = workout.finishedAt as DateTime?;
    if (end == null) return 'Начало: ${formatTime(start)}';
    final minutes = end.difference(start).inMinutes;
    return 'Длительность: $minutes мин (${formatTime(start)}–${formatTime(end)})';
  }

  /// Главная кнопка внизу страницы. Для прошлых и будущих дней таймера
  /// «начать/завершить» нет: там можно только записать или спланировать
  /// упражнения, поэтому при уже внесённых упражнениях кнопки нет (null).
  Widget? _mainButton(String day, WorkoutDetails? details, bool isToday) {
    final repo = ref.read(workoutRepositoryProvider);
    final workout = details?.workout;

    if (!isToday) return null;

    if (workout == null || details!.isEmpty) {
      return _todayMainButton(
        label: 'Начать тренировку',
        onPressed: () => _promptAndPickExercises(day),
      );
    }
    if (workout.finishedAt != null) {
      // Кнопки нет: если дописать упражнение или подход, тренировка
      // сама станет снова «идущей».
      return SizedBox(
        key: const ValueKey('workout-finished'),
        height: 2 * kLine,
        child: Align(
          alignment: Alignment.bottomCenter,
          child: SizedBox(
            height: kLine,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Тренировка завершена',
                    style: AppText.hand(30, color: AppColors.red),
                  ),
                  const SizedBox(width: AppMetrics.space4),
                  const Icon(
                    Icons.check_rounded,
                    color: AppColors.red,
                    size: 28,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    if (workout.startedAt == null) {
      return _todayMainButton(
        label: 'Начать тренировку',
        onPressed: () => unawaited(
          runWithErrorFeedback(
            context,
            action: () => repo.startWorkout(workout.id),
            title: 'Не удалось начать тренировку',
            message: 'Тренировка не начата. Попробуйте ещё раз.',
          ),
        ),
      );
    }
    return _todayMainButton(
      label: 'Завершить тренировку',
      onPressed: () async {
        final incompleteSets = details.exercises.fold<int>(
          0,
          (count, exercise) =>
              count + exercise.sets.where((set) => !set.done).length,
        );
        if (incompleteSets > 0) {
          final confirmed = await _confirmFinishIncomplete(
            context,
            incompleteSets,
          );
          if (confirmed != true || !mounted) return;
        }
        var finished = false;
        await runWithErrorFeedback(
          context,
          action: () async {
            await repo.finishWorkout(workout.id);
            finished = true;
          },
          title: 'Не удалось завершить тренировку',
          message: 'Тренировка не завершена. Попробуйте ещё раз.',
        );
        if (finished && mounted) {
          ref.read(restTimerProvider.notifier).stop();
        }
      },
      onCancel: () => unawaited(
        runWithErrorFeedback(
          context,
          action: () => repo.cancelWorkoutStart(workout.id),
          title: 'Не удалось отменить начало тренировки',
          message: 'Изменение не сохранено. Попробуйте ещё раз.',
        ),
      ),
    );
  }

  Widget _todayMainButton({
    required String label,
    required VoidCallback onPressed,
    VoidCallback? onCancel,
  }) {
    return Column(
      key: const ValueKey('today-main-button'),
      mainAxisSize: MainAxisSize.min,
      children: [
        NotebookButton(
          key: const ValueKey('today-workout-action'),
          label: label,
          variant: NotebookButtonVariant.primary,
          animateLabel: true,
          onPressed: onPressed,
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeInOutCubic,
          alignment: Alignment.topCenter,
          child: onCancel == null
              ? const SizedBox.shrink(key: ValueKey('no-cancel-start'))
              : SizedBox(
                  key: const ValueKey('cancel-start'),
                  height: kLine,
                  child: TextButton(
                    onPressed: onCancel,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, kLine),
                      padding: EdgeInsets.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                    ),
                    child: LineText('Отменить начало', style: AppText.body(16)),
                  ),
                ),
        ),
      ],
    );
  }

  Future<bool?> _confirmFinishIncomplete(
    BuildContext context,
    int incompleteSets,
  ) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.paper,
        title: Text('Есть невыполненные подходы', style: AppText.hand(28)),
        content: Text(
          'Осталось $incompleteSets '
          '${plural(incompleteSets, 'подход', 'подхода', 'подходов')}. '
          'Завершить тренировку всё равно?',
          style: AppText.body(17),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Продолжить', style: AppText.body(18)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              'Завершить',
              style: AppText.body(18, color: AppColors.red),
            ),
          ),
        ],
      ),
    );
  }
}

Widget _fadeSizeTransition(Widget child, Animation<double> animation) {
  return SizeTransition(
    sizeFactor: animation,
    alignment: Alignment.topCenter,
    child: FadeTransition(opacity: animation, child: child),
  );
}

Widget _exerciseSwipeBackground(Alignment alignment) {
  return Container(
    color: AppColors.red,
    alignment: alignment,
    padding: const EdgeInsets.symmetric(horizontal: AppMetrics.space16),
    child: const Icon(Icons.delete_outline, color: AppColors.paper),
  );
}

class _MoodRow extends StatelessWidget {
  const _MoodRow({required this.mood, required this.onChanged});

  final int? mood;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: kLine,
      child: Row(
        children: [
          LineText('Самочувствие', style: AppText.body(16)),
          const SizedBox(width: AppMetrics.space6),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < _moods.length; i++)
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onChanged(mood == i + 1 ? null : i + 1),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppMetrics.space4,
                        ),
                        child: Opacity(
                          opacity: mood == null || mood == i + 1 ? 1 : 0.3,
                          child: Text(
                            _moods[i],
                            style: const TextStyle(fontSize: 22),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
