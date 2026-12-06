import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_metrics.dart';
import '../core/theme/app_theme.dart';
import '../core/widgets/notebook_widgets.dart';
import '../core/widgets/paper_lines.dart';
import 'notebook_page_def.dart';
import 'notebook_scope.dart';

/// Шапка страницы: рукописный заголовок и шестерёнка настроек справа.
/// На странице настроек вместо шестерёнки показывается кнопка «назад».
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.showGear = true,
    this.showBack = false,
    this.onBack,
    this.wrapTitle = false,
  });

  final String title;
  final String? subtitle;
  final bool showGear;
  final bool showBack;
  final VoidCallback? onBack;
  final bool wrapTitle;

  @override
  Widget build(BuildContext context) {
    final scope = NotebookScope.of(context);
    final titleRow = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          // заголовок стоит на линии, каждая его строка — одна строка тетради
          child: LineText(
            title,
            maxLines: wrapTitle ? null : 1,
            overflow: wrapTitle ? null : TextOverflow.ellipsis,
            style: AppText.hand(30),
          ),
        ),
        // «назад» стоит там же, где на других страницах шестерёнка
        if (showBack)
          Transform.translate(
            offset: const Offset(0, AppMetrics.pageHeaderButtonOffset),
            child: NotebookCircleButton(
              icon: Icons.arrow_back,
              tooltip: 'Назад',
              size: AppMetrics.pageHeaderButtonSize,
              iconSize: AppMetrics.pageHeaderButtonIconSize,
              borderColor: AppColors.ink,
              onPressed: onBack ?? scope.goBack,
            ),
          )
        else if (showGear)
          Transform.translate(
            offset: const Offset(0, AppMetrics.pageHeaderButtonOffset),
            child: NotebookCircleButton(
              icon: Icons.settings_outlined,
              tooltip: 'Настройки',
              size: AppMetrics.pageHeaderButtonSize,
              iconSize: AppMetrics.pageHeaderButtonIconSize,
              borderColor: AppColors.ink,
              onPressed: () => scope.goTo(kSettingsPage),
            ),
          ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Обычные заголовки пропускают одну строку и стоят ровно на линии
        // (как Today, у которого отступ задан снаружи).
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 2 * kLine),
          child: wrapTitle
              ? titleRow
              : Padding(
                  padding: const EdgeInsets.only(top: kLine),
                  // строка заголовка ровно в одну линию: кнопка (38 px)
                  // выступает за неё и не раздвигает тетрадную сетку
                  child: SizedBox(
                    height: kLine,
                    child: OverflowBox(
                      alignment: Alignment.topCenter,
                      maxHeight: double.infinity,
                      child: titleRow,
                    ),
                  ),
                ),
        ),
        if (subtitle != null)
          LineText(
            subtitle!,
            style: AppText.body(
              15,
              color: AppColors.ink.withValues(alpha: 0.7),
            ),
          ),
      ],
    );
  }
}
