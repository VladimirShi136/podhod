import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_metrics.dart';
import 'paper_lines.dart';

/// Тетрадный вариант выбора: галочка и подчёркивание вместо заливки кнопки.
class NotebookChoiceChip extends StatefulWidget {
  const NotebookChoiceChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
    this.compact = false,
  });

  final Widget label;
  final bool selected;
  final ValueChanged<bool> onSelected;
  final bool compact;

  @override
  State<NotebookChoiceChip> createState() => _NotebookChoiceChipState();
}

class _NotebookChoiceChipState extends State<NotebookChoiceChip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );

  @override
  void initState() {
    super.initState();
    if (widget.selected) {
      _controller.value = 1;
    }
  }

  @override
  void didUpdateWidget(covariant NotebookChoiceChip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected == widget.selected) return;
    if (widget.selected) {
      _controller.forward(from: 0);
    } else {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final height = kLine;
    return InkWell(
      borderRadius: BorderRadius.circular(AppMetrics.space6),
      splashColor: AppColors.accent.withValues(alpha: 0.12),
      highlightColor: AppColors.accent.withValues(alpha: 0.06),
      onTap: () => widget.onSelected(!widget.selected),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 32),
        child: SizedBox(
          height: height,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: widget.compact
                  ? AppMetrics.space2
                  : AppMetrics.space4,
              vertical: AppMetrics.space2,
            ),
            child: Stack(
              alignment: Alignment.centerLeft,
              clipBehavior: Clip.none,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 18,
                      height: 24,
                      child: Center(
                        child: AnimatedBuilder(
                          animation: _controller,
                          builder: (context, child) {
                            final progress = Curves.easeOutCubic.transform(
                              (_controller.value / 0.58).clamp(0, 1),
                            );
                            return SizedBox(
                              width: 16,
                              height: 16,
                              child: CustomPaint(
                                painter: _NotebookChoiceCheckPainter(progress),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    const SizedBox(width: AppMetrics.space2),
                    Stack(
                      alignment: Alignment.center,
                      clipBehavior: Clip.none,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: widget.label,
                        ),
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          height: 6,
                          child: AnimatedBuilder(
                            animation: _controller,
                            builder: (context, child) {
                              final progress = Curves.easeOut.transform(
                                ((_controller.value - 0.42) / 0.58).clamp(0, 1),
                              );
                              return CustomPaint(
                                painter: _NotebookChoiceUnderlinePainter(
                                  progress,
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NotebookChoiceCheckPainter extends CustomPainter {
  const _NotebookChoiceCheckPainter(this.progress);

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path()
      ..moveTo(size.width * 0.05, size.height * 0.52)
      ..quadraticBezierTo(
        size.width * 0.28,
        size.height * 0.76,
        size.width * 0.43,
        size.height * 0.86,
      )
      ..quadraticBezierTo(
        size.width * 0.64,
        size.height * 0.54,
        size.width * 0.98,
        size.height * 0.12,
      );
    if (progress > 0) {
      final metric = path.computeMetrics().single;
      canvas.drawPath(metric.extractPath(0, metric.length * progress), paint);
    }
  }

  @override
  bool shouldRepaint(_NotebookChoiceCheckPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _NotebookChoiceUnderlinePainter extends CustomPainter {
  const _NotebookChoiceUnderlinePainter(this.progress);

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.accent.withValues(alpha: 0.88)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;

    final path = Path()
      ..moveTo(1, size.height * 0.56)
      ..quadraticBezierTo(
        size.width * 0.22,
        size.height * 0.34,
        size.width * 0.48,
        size.height * 0.58,
      )
      ..quadraticBezierTo(
        size.width * 0.76,
        size.height * 0.82,
        size.width - 1,
        size.height * 0.48,
      );
    if (progress > 0) {
      final metric = path.computeMetrics().single;
      canvas.drawPath(metric.extractPath(0, metric.length * progress), paint);
    }
  }

  @override
  bool shouldRepaint(_NotebookChoiceUnderlinePainter oldDelegate) =>
      oldDelegate.progress != progress;
}
