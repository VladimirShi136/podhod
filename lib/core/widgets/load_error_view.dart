import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'notebook_widgets.dart';
import 'paper_lines.dart';

class LoadErrorView extends StatelessWidget {
  const LoadErrorView({
    super.key,
    required this.onRetry,
    this.message = 'Не удалось загрузить данные.',
  });

  final VoidCallback onRetry;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        LineText(message, textAlign: TextAlign.center, style: AppText.body(17)),
        const SizedBox(height: kLine),
        NotebookButton(
          label: 'Повторить',
          variant: NotebookButtonVariant.outlined,
          onPressed: onRetry,
        ),
      ],
    );
  }
}
