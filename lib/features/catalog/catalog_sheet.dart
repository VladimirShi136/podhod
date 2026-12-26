import 'package:flutter/material.dart';

import '../../core/widgets/notebook_sheet.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_metrics.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/day_key.dart';
import '../../core/utils/plural.dart';
import '../../core/widgets/run_with_error_feedback.dart';
import '../../core/widgets/notebook_widgets.dart';
import '../../core/widgets/paper_lines.dart';
import '../../data/db/enums.dart';
import '../../data/providers.dart';
import '../programs/program_picker.dart';
import '../today/today_providers.dart';
import 'custom_exercise_dialog.dart';
import 'exercise_info_sheet.dart';

/// Каталог упражнений. После добавления в сегодняшнюю тренировку вызывает
/// [onAddedToday] (например, чтобы перелистнуть тетрадь на «Сегодня»).
Future<void> showCatalog(
  BuildContext context, {
  required VoidCallback onAddedToday,
}) {
  return showNotebookSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.paper,
    showDragHandle: true,
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.9,
      child: CatalogSheet(onAddedToday: onAddedToday),
    ),
  );
}

class CatalogSheet extends ConsumerStatefulWidget {
  const CatalogSheet({super.key, required this.onAddedToday});

  final VoidCallback onAddedToday;

  @override
  ConsumerState<CatalogSheet> createState() => _CatalogSheetState();
}

class _CatalogSheetState extends ConsumerState<CatalogSheet> {
  MuscleGroup? _group;
  String _query = '';
  final Set<int> _selected = {};

  void _toggle(int id) => setState(() {
    if (!_selected.remove(id)) _selected.add(id);
  });

  Future<void> _addSelectedToday() async {
    var added = false;
    await runWithErrorFeedback(
      context,
      action: () async {
        final workouts = ref.read(workoutRepositoryProvider);
        final workoutId = await workouts.ensureWorkout(dayKey(DateTime.now()));
        for (final id in _selected) {
          await workouts.addExercise(workoutId: workoutId, exerciseId: id);
        }
        added = true;
      },
      title: 'Не удалось добавить упражнения',
      message:
          'Не все упражнения удалось добавить. Проверьте тренировку и '
          'повторите попытку.',
      onError: () => ref.invalidate(workoutDayProvider),
    );
    if (!added || !mounted) return;
    Navigator.of(context).pop();
    widget.onAddedToday();
  }

  Future<void> _addSelectedToProgram() async {
    final name = await addToProgramFlow(context, ref, _selected.toList());
    if (name != null && mounted) setState(_selected.clear);
  }

  Future<void> _newCustom() async {
    final data = await showCustomExerciseDialog(context);
    if (data == null || !mounted) return;
    await runWithErrorFeedback(
      context,
      action: () async {
        await ref
            .read(exerciseRepositoryProvider)
            .addCustom(name: data.name, group: data.group, kind: data.kind);
      },
      title: 'Не удалось добавить упражнение',
      message: 'Упражнение не сохранено. Попробуйте ещё раз.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(
      exerciseCatalogProvider((group: _group, query: _query)),
    );
    final selecting = _selected.isNotEmpty;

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
                LineText('Каталог упражнений', style: AppText.hand(30)),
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
                    onTap: _newCustom,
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
                final e = items[index];
                final checked = _selected.contains(e.id);
                return InkWell(
                  onLongPress: () => _toggle(e.id),
                  onTap: () async {
                    if (selecting) {
                      _toggle(e.id);
                      return;
                    }
                    final added = await showExerciseInfo(context, e.id);
                    if (added == true && context.mounted) {
                      Navigator.of(context).pop();
                      widget.onAddedToday();
                    }
                  },
                  child: Container(
                    key: ValueKey('catalog-exercise-${e.id}'),
                    height: 2 * kLine,
                    decoration: BoxDecoration(
                      color: checked
                          ? AppColors.sticker.withValues(alpha: 0.55)
                          : null,
                      borderRadius: BorderRadius.circular(AppMetrics.space3),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              LineText(
                                e.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.body(19),
                              ),
                              LineText(
                                '${e.muscleGroup.label} · ${e.kind.label}'
                                '${e.isCustom ? ' · своё' : ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.body(
                                  14,
                                  color: AppColors.ink.withValues(alpha: 0.65),
                                ),
                              ),
                            ],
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
          if (selecting)
            SliverToBoxAdapter(
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: kLine),
                  child: Column(
                    children: [
                      SizedBox(
                        height: 2 * kLine,
                        child: Row(
                          children: [
                            Expanded(
                              child: LineText(
                                'Выбрано: ${_selected.length} '
                                '${plural(_selected.length, 'упражнение', 'упражнения', 'упражнений')}',
                                style: AppText.body(16),
                              ),
                            ),
                            TextButton(
                              onPressed: () => setState(_selected.clear),
                              child: LineText(
                                'Сбросить',
                                style: AppText.body(16),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: NotebookButton(
                              label: 'В программу',
                              onPressed: _addSelectedToProgram,
                            ),
                          ),
                          const SizedBox(width: AppMetrics.space10),
                          Expanded(
                            child: NotebookButton(
                              label: 'В сегодня',
                              variant: NotebookButtonVariant.primary,
                              onPressed: _addSelectedToday,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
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
