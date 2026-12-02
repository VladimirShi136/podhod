import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';

/// Кружок подхода с номером. Закрашен, если подход выполнен.
class SetBubble extends StatelessWidget {
  const SetBubble({
    super.key,
    required this.number,
    required this.done,
    this.onTap,
    this.enabled = true,
    this.size = 18,
  });

  final int number;
  final bool done;
  final VoidCallback? onTap;
  final bool enabled;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = enabled
        ? AppColors.ink
        : AppColors.ink.withValues(alpha: 0.4);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: enabled ? onTap : null,
      child: SizedBox(
        // зона нажатия больше самого кружка
        width: size + 6,
        height: size + 6,
        child: Center(
          child: Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: done ? color : Colors.transparent,
              border: Border.all(color: color, width: 1.5),
            ),
            child: Text(
              '$number',
              style: AppText.body(
                size * 0.6,
                color: done ? AppColors.paper : color,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
