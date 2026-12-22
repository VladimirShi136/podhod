import 'package:flutter/material.dart';

import '../../core/widgets/notebook_sheet.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_metrics.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/notebook_widgets.dart';
import '../../core/widgets/paper_lines.dart';
import '../../data/db/database.dart';
import '../../data/db/enums.dart';
import '../today/today_providers.dart';

/// Выбор упражнения из каталога. Возвращает выбранное или null.
Future<Exercise?> chooseExercise(BuildContext context) {
  return showNotebookSheet<Exercise>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.paper,
    showDragHandle: true,
    builder: (_) =>
        const FractionallySizedBox(heightFactor: 0.9, child: _Chooser()),
  );
}

class _Chooser extends ConsumerStatefulWidget {
  const _Chooser();

  @override
  ConsumerState<_Chooser> createState() => _ChooserState();
}

class _ChooserState extends ConsumerState<_Chooser> {
  MuscleGroup? _group;
  String _query = '';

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
                LineText('Выбрать упражнение', style: AppText.hand(30)),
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
              delegate: SliverChildBuilderDelegate(
                (context, index) => InkWell(
                  onTap: () => Navigator.of(context).pop(items[index]),
                  child: SizedBox(
                    height: 2 * kLine,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        LineText(items[index].name, style: AppText.body(19)),
                        LineText(
                          '${items[index].muscleGroup.label} · '
                          '${items[index].kind.label}',
                          style: AppText.body(
                            14,
                            color: AppColors.ink.withValues(alpha: 0.65),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                childCount: items.length,
              ),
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
