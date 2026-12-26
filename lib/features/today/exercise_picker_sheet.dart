import 'package:flutter/material.dart';

import '../../core/widgets/notebook_sheet.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_metrics.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/run_with_error_feedback.dart';
import '../../core/widgets/notebook_widgets.dart';
import '../../core/widgets/paper_lines.dart';
import '../../data/db/database.dart';
import '../../data/db/enums.dart';
import '../../data/providers.dart';
import 'today_providers.dart';

/// Открывает выбор упражнения для добавления в тренировку дня [day].
Future<int?> showExercisePicker(BuildContext context, {required String day}) {
  return showNotebookSheet<int>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.paper,
    showDragHandle: true,
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.9,
      child: ExercisePickerSheet(day: day),
    ),
  );
}

class ExercisePickerSheet extends ConsumerStatefulWidget {
  const ExercisePickerSheet({super.key, required this.day});

  final String day;

  @override
  ConsumerState<ExercisePickerSheet> createState() =>
      _ExercisePickerSheetState();
}

class _ExercisePickerSheetState extends ConsumerState<ExercisePickerSheet> {
  MuscleGroup? _group;
  String _query = '';

  Future<void> _add(int exerciseId) async {
    var added = false;
    await runWithErrorFeedback(
      context,
      action: () async {
        final workouts = ref.read(workoutRepositoryProvider);
        final workoutId = await workouts.ensureWorkout(widget.day);
        await workouts.addExercise(
          workoutId: workoutId,
          exerciseId: exerciseId,
        );
        added = true;
      },
      title: 'Не удалось добавить упражнение',
      message: 'Упражнение не добавлено в тренировку. Попробуйте ещё раз.',
      onError: () => ref.invalidate(workoutDayProvider),
    );
    if (added && mounted) Navigator.of(context).pop(exerciseId);
  }

  Future<void> _addCustom() async {
    final result = await showDialog<_CustomExercise>(
      context: context,
      builder: (_) => const _CustomExerciseDialog(),
    );
    if (result == null || !mounted) return;
    int? id;
    await runWithErrorFeedback(
      context,
      action: () async {
        id = await ref
            .read(exerciseRepositoryProvider)
            .addCustom(
              name: result.name,
              group: result.group,
              kind: result.kind,
            );
      },
      title: 'Не удалось создать упражнение',
      message: 'Упражнение не сохранено. Попробуйте ещё раз.',
    );
    final exerciseId = id;
    if (exerciseId == null || !mounted) return;
    await _add(exerciseId);
  }

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(
      exerciseCatalogProvider((group: _group, query: _query)),
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppMetrics.space16,
        0,
        AppMetrics.space16,
        MediaQuery.of(context).viewInsets.bottom,
      ),
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LineText('Добавить упражнение', style: AppText.hand(30)),
                const SizedBox(height: kLine),
                SizedBox(
                  height: kLine,
                  child: Row(
                    children: [
                      const Icon(Icons.search),
                      const SizedBox(width: AppMetrics.space8),
                      Expanded(
                        child: TextField(
                          style: AppText.body(18),
                          textAlignVertical: TextAlignVertical.center,
                          decoration: const InputDecoration.collapsed(
                            hintText: 'Поиск',
                          ),
                          onChanged: (v) => setState(() => _query = v),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: kLine),
                SizedBox(
                  height: kLine,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      _chip(
                        'Все',
                        _group == null,
                        () => setState(() => _group = null),
                      ),
                      for (final g in MuscleGroup.values)
                        _chip(
                          g.label,
                          _group == g,
                          () => setState(() => _group = g),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: kLine),
              ],
            ),
          ),
          list.when(
            data: (items) => SliverList(
              delegate: SliverChildBuilderDelegate((context, index) {
                if (index == items.length) {
                  return InkWell(
                    onTap: _addCustom,
                    child: SizedBox(
                      height: 2 * kLine,
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: SizedBox(
                          height: kLine,
                          child: Row(
                            children: [
                              const Icon(Icons.add, color: AppColors.ink),
                              const SizedBox(width: AppMetrics.space8),
                              LineText(
                                'Своё упражнение…',
                                style: AppText.body(18),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }
                final Exercise e = items[index];
                return InkWell(
                  onTap: () => _add(e.id),
                  child: SizedBox(
                    height: 2 * kLine,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        LineText(e.name, style: AppText.body(19)),
                        LineText(
                          '${e.muscleGroup.label} · ${e.kind.label}',
                          style: AppText.body(
                            14,
                            color: AppColors.ink.withValues(alpha: 0.65),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }, childCount: items.length + 1),
            ),
            loading: () => const SliverToBoxAdapter(
              child: SizedBox(
                height: 2 * kLine,
                child: Center(child: CircularProgressIndicator()),
              ),
            ),
            error: (e, _) => SliverToBoxAdapter(
              child: LineText('Ошибка: $e', style: AppText.body(16)),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: kLine)),
        ],
      ),
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: AppMetrics.space8),
      child: NotebookChoiceChip(
        label: Text(label, style: AppText.body(15)),
        selected: selected,
        onSelected: (_) => onTap(),
      ),
    );
  }
}

class _CustomExercise {
  const _CustomExercise(this.name, this.group, this.kind);
  final String name;
  final MuscleGroup group;
  final ExerciseKind kind;
}

class _CustomExerciseDialog extends StatefulWidget {
  const _CustomExerciseDialog();

  @override
  State<_CustomExerciseDialog> createState() => _CustomExerciseDialogState();
}

class _CustomExerciseDialogState extends State<_CustomExerciseDialog> {
  final _name = TextEditingController();
  MuscleGroup _group = MuscleGroup.fullBody;
  ExerciseKind _kind = ExerciseKind.reps;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.paper,
      title: Text('Своё упражнение', style: AppText.hand(28)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _name,
              autofocus: true,
              style: AppText.body(19),
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(hintText: 'Название'),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: AppMetrics.space12),
            Wrap(
              spacing: AppMetrics.space6,
              children: [
                for (final g in MuscleGroup.values)
                  NotebookChoiceChip(
                    label: Text(g.label, style: AppText.body(14)),
                    selected: _group == g,
                    onSelected: (_) => setState(() => _group = g),
                  ),
              ],
            ),
            const SizedBox(height: AppMetrics.space8),
            Wrap(
              spacing: AppMetrics.space6,
              children: [
                for (final k in ExerciseKind.values)
                  NotebookChoiceChip(
                    label: Text(k.label, style: AppText.body(14)),
                    selected: _kind == k,
                    onSelected: (_) => setState(() => _kind = k),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('Отмена', style: AppText.body(18)),
        ),
        TextButton(
          onPressed: _name.text.trim().isEmpty
              ? null
              : () =>
                    Navigator.of(context)
                        .pop(_CustomExercise(_name.text.trim(), _group, _kind)),
          child: Text('Добавить', style: AppText.body(18)),
        ),
      ],
    );
  }
}
