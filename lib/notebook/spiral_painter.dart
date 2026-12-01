import 'package:flutter/material.dart';

import '../core/theme/app_metrics.dart';
import '../core/widgets/paper_lines.dart';

const double _ringHeight = 12;
const double _firstLineY = AppMetrics.firstRuleLineY;
const double _ringStep = 2 * kLine;
const double _firstRingY = _firstLineY + kLine - _ringHeight / 2 - kLine / 2;

/// Центр отверстий в листах и обложке (по X) от левого края тетради.
const double kSpiralHoleX = 30;

/// Откуда начинается проволока: левее края тетради, за краем экрана.
/// Спираль рисуется без обрезки по тетради, её обрезает край экрана.
const double _wireStartX = -24;
const double _wire = 5;

/// Металлическая спираль вдоль левого края тетради.
///
/// Каждый виток — круглая проволока: приходит из-за левого края экрана,
/// идёт над листом с небольшим наклоном и ныряет в отверстие. Тень падает на бумагу,
/// у отверстия проволока прижимается к листу. Так листы и обложка выглядят
/// надетыми на спираль, а не накрытыми ею.
class SpiralPainter extends CustomPainter {
  const SpiralPainter({
    this.scroll,
    this.bindingShadow = true,
    this.holesOnly = false,
  }) : super(repaint: scroll);

  final ScrollController? scroll;

  /// Тень от переплёта вдоль левого края (на обложке не нужна).
  final bool bindingShadow;

  /// Рисовать только отверстия (для листа/обложки, которые сейчас
  /// перелистываются и лежат поверх проволоки).
  final bool holesOnly;

  double get _offset {
    final controller = scroll;
    if (controller == null || controller.positions.length != 1) return 0;
    return controller.offset;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (bindingShadow) {
      final strip = Rect.fromLTWH(0, 0, 30, size.height);
      canvas.drawRect(
        strip,
        Paint()
          ..shader = const LinearGradient(
            colors: [Color(0x40000000), Color(0x00000000)],
          ).createShader(strip),
      );
    }

    final hole = Paint()..color = const Color(0xFF1E1610);
    final holeRim = Paint()
      ..color = const Color(0x40FFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final wireShadow = Paint()
      ..color = const Color(0x5C000000)
      ..style = PaintingStyle.stroke
      ..strokeWidth = _wire
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2);
    final highlight = Paint()
      ..color = const Color(0xD9FFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;

    // Высота кольца нужна только для привязки к линейкам (см. spiralRingYs).
    for (final y in spiralRingYs(height: size.height, scrollOffset: _offset)) {
      final cy = y + _ringHeight / 2;
      final holeRect = Rect.fromCenter(
        center: Offset(kSpiralHoleX, cy + 3),
        width: 10,
        height: 8,
      );

      // 1. отверстие в листе/обложке
      canvas.drawOval(holeRect, hole);
      canvas.drawArc(
        holeRect.shift(const Offset(0, 0.7)),
        0.3,
        2.5,
        false,
        holeRim,
      );
      if (holesOnly) continue;

      // 2. проволока: приходит из-за левого края экрана и ныряет в отверстие
      final front = Path()
        ..moveTo(_wireStartX, cy - 1)
        ..cubicTo(-4, cy - 8, kSpiralHoleX - 10, cy - 7, kSpiralHoleX, cy + 3);

      // тень на бумаге: дальше от проволоки у корешка, ближе у отверстия
      canvas.drawPath(front.shift(const Offset(2, 4)), wireShadow);

      final bounds = Rect.fromLTRB(
        _wireStartX - 3,
        cy - 9,
        kSpiralHoleX + 3,
        cy + 6,
      );
      canvas.drawPath(
        front,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = _wire
          ..strokeCap = StrokeCap.round
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFF4F4F6), Color(0xFFA3A6AE), Color(0xFF63666F)],
            stops: [0, 0.45, 1],
          ).createShader(bounds),
      );
      canvas.drawPath(front.shift(const Offset(0.3, -1.2)), highlight);

      // 3. нижняя половина отверстия поверх конца проволоки —
      //    проволока уходит сквозь бумагу
      canvas.save();
      canvas.clipRect(
        Rect.fromLTRB(
          holeRect.left - 1,
          holeRect.center.dy + 0.5,
          holeRect.right + 1,
          holeRect.bottom + 1,
        ),
      );
      canvas.drawOval(holeRect, hole);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(SpiralPainter oldDelegate) =>
      oldDelegate.scroll != scroll ||
      oldDelegate.bindingShadow != bindingShadow ||
      oldDelegate.holesOnly != holesOnly;
}

/// Ring positions half a line above every second ruled line.
List<double> spiralRingYs({
  required double height,
  required double scrollOffset,
}) {
  var y = _firstRingY - scrollOffset;
  if (y + _ringHeight <= 0) {
    final skip = ((-y - _ringHeight) / _ringStep).ceil();
    y += skip * _ringStep;
  }

  final ys = <double>[];
  for (; y < height; y += _ringStep) {
    ys.add(y);
  }
  return ys;
}
