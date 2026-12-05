import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/paper_lines.dart';

/// Одна точка графика: подпись по оси X и значение.
class ChartPoint {
  const ChartPoint(this.label, this.value);

  final String label;
  final int value;
}

/// График с выбором точки и анимацией между наборами значений.
class ProgressChart extends StatefulWidget {
  const ProgressChart({
    super.key,
    required this.points,
    this.valueSuffix = '',
    this.height = 7 * kLine,
  });

  final List<ChartPoint> points;
  final String valueSuffix;
  final double height;

  @override
  State<ProgressChart> createState() => _ProgressChartState();
}

class _ProgressChartState extends State<ProgressChart>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late List<_ChartValuePoint> _fromPoints;
  late List<_ChartValuePoint> _toPoints;
  int? _selectedIndex;
  Offset? _tapPosition;

  @override
  void initState() {
    super.initState();
    _fromPoints = _toPoints = _toChartValues(widget.points);
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
      value: 1,
    );
  }

  @override
  void didUpdateWidget(ProgressChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_samePoints(oldWidget.points, widget.points)) return;

    final nextPoints = _toChartValues(widget.points);
    final currentPoints = _interpolatedPoints();
    if (!_sameLabels(_toPoints, nextPoints)) _selectedIndex = null;
    if (_sameLabels(currentPoints, nextPoints)) {
      _fromPoints = currentPoints;
      _toPoints = nextPoints;
      _controller.forward(from: 0);
    } else {
      _fromPoints = _toPoints = nextPoints;
      _controller.value = 1;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final chart = DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.paper,
        border: Border.all(color: AppColors.line, width: 1.5),
        borderRadius: BorderRadius.circular(10),
      ),
      child: SizedBox(
        height: widget.height,
        width: double.infinity,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => LayoutBuilder(
            builder: (context, constraints) {
              final size = Size(constraints.maxWidth, constraints.maxHeight);
              final points = _interpolatedPoints();
              final selectedPoint =
                  _selectedIndex != null && _selectedIndex! < points.length
                  ? points[_selectedIndex!]
                  : null;
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (details) {
                  _tapPosition = details.localPosition;
                  _selectPoint(details.localPosition, size);
                },
                onTap: () {
                  final position =
                      _tapPosition ?? Offset(size.width / 2, size.height / 2);
                  _tapPosition = null;
                  _selectPoint(position, size);
                },
                child: Semantics(
                  container: true,
                  liveRegion: selectedPoint != null,
                  label: selectedPoint == null
                      ? 'График упражнения. Коснитесь точки для значения.'
                      : 'Значение: '
                            '${selectedPoint.value.round()}${widget.valueSuffix}',
                  child: CustomPaint(
                    painter: _ChartPainter(
                      points,
                      selectedIndex: _selectedIndex,
                      valueSuffix: widget.valueSuffix,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
    if (widget.points.isEmpty) return chart;

    return Column(
      children: [
        chart,
        SizedBox(
          height: kLine,
          child: widget.points.length == 1
              ? LineText(
                  widget.points.single.label,
                  textAlign: TextAlign.center,
                  style: AppText.body(15),
                )
              : Row(
                  children: [
                    Expanded(
                      child: LineText(
                        widget.points.first.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.body(15),
                      ),
                    ),
                    Expanded(
                      child: LineText(
                        widget.points.last.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: AppText.body(15),
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }

  void _selectPoint(Offset position, Size size) {
    final points = _interpolatedPoints();
    if (points.isEmpty) return;

    final layout = _ChartLayout(points, size);
    var closestIndex = 0;
    var closestDistance = double.infinity;
    for (var i = 0; i < points.length; i++) {
      final distance = (position - layout.at(i)).distance;
      if (distance < closestDistance) {
        closestIndex = i;
        closestDistance = distance;
      }
    }

    setState(() {
      _selectedIndex = closestDistance <= 28 ? closestIndex : null;
    });
  }

  List<_ChartValuePoint> _interpolatedPoints() {
    final progress = Curves.easeInOut.transform(_controller.value);
    return [
      for (var i = 0; i < _fromPoints.length; i++)
        _ChartValuePoint(
          _toPoints[i].label,
          _fromPoints[i].value +
              (_toPoints[i].value - _fromPoints[i].value) * progress,
        ),
    ];
  }

  List<_ChartValuePoint> _toChartValues(List<ChartPoint> points) => [
    for (final point in points)
      _ChartValuePoint(point.label, point.value.toDouble()),
  ];

  bool _samePoints(List<ChartPoint> a, List<ChartPoint> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].label != b[i].label || a[i].value != b[i].value) return false;
    }
    return true;
  }

  bool _sameLabels(List<_ChartValuePoint> a, List<_ChartValuePoint> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].label != b[i].label) return false;
    }
    return true;
  }
}

class _ChartValuePoint {
  const _ChartValuePoint(this.label, this.value);

  final String label;
  final double value;
}

class _ChartLayout {
  _ChartLayout(this.points, Size size)
    : plot = Rect.fromLTRB(12, 12, size.width - 12, size.height - 12),
      minValue = _getMin(points),
      maxValue = _getMax(points);

  final List<_ChartValuePoint> points;
  final Rect plot;
  final double minValue;
  final double maxValue;

  static double _getMin(List<_ChartValuePoint> points) {
    final min = _getMinWithoutPadding(points);
    final max = _getMaxWithoutPadding(points);
    return min == max ? math.max(0, min - 1).toDouble() : min;
  }

  static double _getMax(List<_ChartValuePoint> points) {
    final min = _getMinWithoutPadding(points);
    final max = _getMaxWithoutPadding(points);
    return min == max ? max + 1 : max;
  }

  static double _getMinWithoutPadding(List<_ChartValuePoint> points) {
    var min = points.first.value;
    for (final point in points.skip(1)) {
      min = math.min(min, point.value);
    }
    return min;
  }

  static double _getMaxWithoutPadding(List<_ChartValuePoint> points) {
    var max = points.first.value;
    for (final point in points.skip(1)) {
      max = math.max(max, point.value).toDouble();
    }
    return max;
  }

  Offset at(int index) {
    final x = points.length == 1
        ? plot.center.dx
        : plot.left + plot.width * index / (points.length - 1);
    final y =
        plot.bottom -
        plot.height * (points[index].value - minValue) / (maxValue - minValue);
    return Offset(x, y);
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter(
    this.points, {
    required this.selectedIndex,
    required this.valueSuffix,
  });

  final List<_ChartValuePoint> points;
  final int? selectedIndex;
  final String valueSuffix;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;

    final layout = _ChartLayout(points, size);
    final grid = Paint()
      ..color = AppColors.line.withValues(alpha: 0.9)
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final y = layout.plot.top + layout.plot.height * i / 4;
      canvas.drawLine(
        Offset(layout.plot.left, y),
        Offset(layout.plot.right, y),
        grid,
      );
    }

    if (points.length > 1) {
      final path = Path()..moveTo(layout.at(0).dx, layout.at(0).dy);
      for (var i = 1; i < points.length; i++) {
        path.lineTo(layout.at(i).dx, layout.at(i).dy);
      }
      final fill = Path.from(path)
        ..lineTo(layout.at(points.length - 1).dx, layout.plot.bottom)
        ..lineTo(layout.at(0).dx, layout.plot.bottom)
        ..close();
      canvas.drawPath(
        fill,
        Paint()..color = AppColors.accent.withValues(alpha: 0.16),
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = AppColors.ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    final maxValue = points.map((point) => point.value).reduce(math.max);
    final recordIndex = points.indexWhere((point) => point.value == maxValue);
    for (var i = 0; i < points.length; i++) {
      final isRecord = i == recordIndex && points.length > 1;
      final isSelected = i == selectedIndex;
      if (isSelected) {
        canvas.drawCircle(layout.at(i), 9, Paint()..color = AppColors.accent);
      }
      canvas.drawCircle(
        layout.at(i),
        isSelected ? 6 : (isRecord ? 6 : 4),
        Paint()..color = isRecord ? AppColors.red : AppColors.ink,
      );
    }

    if (selectedIndex != null && selectedIndex! < points.length) {
      _drawValue(canvas, layout, selectedIndex!);
    }
  }

  void _drawValue(Canvas canvas, _ChartLayout layout, int index) {
    final point = points[index];
    final textPainter = TextPainter(
      text: TextSpan(
        text: '${point.value.round()}$valueSuffix',
        style: AppText.body(15),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: math.max(0, layout.plot.width - 24).toDouble());

    const horizontalPadding = 6.0;
    const verticalPadding = 3.0;
    final bubbleWidth = textPainter.width + horizontalPadding * 2;
    final bubbleHeight = textPainter.height + verticalPadding * 2;
    final pointPosition = layout.at(index);
    var left = pointPosition.dx + 12;
    if (left + bubbleWidth > layout.plot.right) {
      left = pointPosition.dx - bubbleWidth - 12;
    }
    left = left
        .clamp(layout.plot.left, layout.plot.right - bubbleWidth)
        .toDouble();

    var top = pointPosition.dy - bubbleHeight - 8;
    if (top < layout.plot.top) top = pointPosition.dy + 8;
    top = top
        .clamp(layout.plot.top, layout.plot.bottom - bubbleHeight)
        .toDouble();

    final bubble = Rect.fromLTWH(left, top, bubbleWidth, bubbleHeight);
    canvas.drawRRect(
      RRect.fromRectAndRadius(bubble, const Radius.circular(5)),
      Paint()..color = AppColors.paper,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(bubble, const Radius.circular(5)),
      Paint()
        ..color = AppColors.ink.withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    textPainter.paint(
      canvas,
      Offset(left + horizontalPadding, top + verticalPadding),
    );
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.points != points ||
      old.selectedIndex != selectedIndex ||
      old.valueSuffix != valueSuffix;
}
