import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

Future<void> runWithErrorFeedback(
  BuildContext context, {
  required Future<void> Function() action,
  required String title,
  required String message,
  VoidCallback? onError,
}) async {
  try {
    await action();
  } catch (error, stackTrace) {
    debugPrint('$title: $error\n$stackTrace');
    if (!context.mounted) return;
    onError?.call();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.paper,
        title: Text(title, style: AppText.hand(28)),
        content: Text(message, style: AppText.body(17)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('Понятно', style: AppText.body(18)),
          ),
        ],
      ),
    );
  }
}
