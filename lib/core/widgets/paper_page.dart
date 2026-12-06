import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../theme/app_metrics.dart';
import '../theme/app_colors.dart';

/// Страница тетради: бумага, линейка, красное поле, тень у переплёта.
/// Растягивается на всё доступное место.
///
/// Линейка едет вместе с содержимым: страница отдаёт своей прокрутке общий
/// контроллер (через PrimaryScrollController), а рисунок линий следит за его
/// смещением. Поэтому любой вертикальный список или SingleChildScrollView
/// внутри страницы листается «вместе с бумагой» без дополнительного кода.
/// Красное поле и тень остаются на месте как часть переплёта.
class PaperPage extends StatefulWidget {
  const PaperPage({
    super.key,
    required this.child,
    this.scrollController,
    this.onPullOffsetChanged,
    // Сетка начинается через одну строку после верхнего поля содержимого.
    this.padding = const EdgeInsets.fromLTRB(
      AppMetrics.pageLeftInset,
      AppMetrics.pageEdgeInset,
      AppMetrics.pageEdgeInset,
      AppMetrics.pageEdgeInset,
    ),
  });

  final Widget child;
  final ScrollController? scrollController;
  final ValueChanged<double>? onPullOffsetChanged;
  final EdgeInsetsGeometry padding;

  @override
  State<PaperPage> createState() => PaperPageState();
}

class PaperPageState extends State<PaperPage>
    with SingleTickerProviderStateMixin {
  ScrollController? _localScroll;
  late final AnimationController _overscrollReset = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );
  double _overscrollOffset = 0;
  double _overscrollResetFrom = 0;
  int? _pullPointer;
  double _pullStartX = 0;
  double _pullStartY = 0;
  bool _pullAxisResolved = false;
  bool _atTop = true;

  ScrollController get _scroll =>
      widget.scrollController ?? (_localScroll ??= ScrollController());

  /// Насколько содержимое страницы прокручено вверх (для тестов).
  @visibleForTesting
  double get scrollOffset => _scroll.positions.length == 1 ? _scroll.offset : 0;

  /// Насколько лист смещён вниз как целое при pull-down от верхнего края.
  @visibleForTesting
  double get overscrollOffset => _overscrollOffset;

  @override
  void initState() {
    super.initState();
    _overscrollReset.addListener(_updateOverscrollReset);
  }

  void _updateOverscrollReset() {
    setState(() {
      _overscrollOffset = _overscrollResetFrom * (1 - _overscrollReset.value);
    });
    widget.onPullOffsetChanged?.call(_overscrollOffset);
  }

  void _startOverscrollReset() {
    if (_overscrollOffset <= 0) return;
    _overscrollResetFrom = _overscrollOffset;
    _overscrollReset.forward(from: 0);
  }

  bool _onScrollNotification(ScrollNotification notification) {
    if (notification.metrics.axis == Axis.vertical) {
      _atTop = notification.metrics.pixels <= 0.1;
    }
    if (notification is ScrollEndNotification &&
        _pullPointer == null &&
        _overscrollOffset > 0) {
      _startOverscrollReset();
    }
    return false;
  }

  void _onPointerDown(PointerDownEvent event) {
    if (_atTop && event.buttons != 0) {
      _pullPointer = event.pointer;
      _pullStartX = event.position.dx;
      _pullStartY = event.position.dy;
      _pullAxisResolved = false;
      _overscrollReset.stop();
    }
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (_pullPointer != event.pointer || !_atTop) return;
    final deltaX = event.position.dx - _pullStartX;
    final deltaY = event.position.dy - _pullStartY;
    if (!_pullAxisResolved) {
      if (math.max(deltaX.abs(), deltaY.abs()) < kTouchSlop) return;
      if (deltaX.abs() >= deltaY.abs() || deltaY <= 0) {
        _pullPointer = null;
        return;
      }
      _pullAxisResolved = true;
    }

    _overscrollReset.stop();
    setState(() {
      _overscrollOffset = math.min(120.0, math.max(0.0, deltaY * 0.55));
    });
    widget.onPullOffsetChanged?.call(_overscrollOffset);
  }

  void _onPointerEnd(PointerEvent event) {
    if (_pullPointer != event.pointer) return;
    _pullPointer = null;
    if (_pullAxisResolved) _startOverscrollReset();
  }

  void _onVerticalDragUpdate(DragUpdateDetails details) {
    final positions = _scroll.positions;
    if (positions.length != 1) return;
    final position = positions.single;
    final target = (position.pixels - details.delta.dy)
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble();
    if (target != position.pixels) _scroll.jumpTo(target);
  }

  @override
  void dispose() {
    _overscrollReset.removeListener(_updateOverscrollReset);
    _overscrollReset.dispose();
    _localScroll?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: _onScrollNotification,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onVerticalDragUpdate: _onVerticalDragUpdate,
        child: Listener(
          onPointerDown: _onPointerDown,
          onPointerMove: _onPointerMove,
          onPointerUp: _onPointerEnd,
          onPointerCancel: _onPointerEnd,
          child: RepaintBoundary(
            child: SizedBox.expand(
              child: CustomPaint(
                painter: PaperPainter(scroll: _scroll),
                child: PrimaryScrollController(
                  controller: _scroll,
                  // на любой платформе, не только на телефонах
                  automaticallyInheritForPlatforms: TargetPlatform.values.toSet(),
                  child: ScrollConfiguration(
                    behavior: PaperScrollBehavior(
                      shouldLockUserOffset: () =>
                          _pullPointer != null && _pullAxisResolved,
                    ),
                    child: Padding(
                      padding: widget.padding,
                      child: widget.child,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Содержимое пружинит у нижнего края, но не растягивается вниз у верхнего:
/// pull-down в этой точке перемещает всю тетрадь, а не только содержимое.
class PaperScrollBehavior extends MaterialScrollBehavior {
  const PaperScrollBehavior({this.shouldLockUserOffset});

  final bool Function()? shouldLockUserOffset;

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      TopClampedBouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
        shouldLockUserOffset: shouldLockUserOffset,
      );

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}

class TopClampedBouncingScrollPhysics extends BouncingScrollPhysics {
  const TopClampedBouncingScrollPhysics({
    super.parent,
    this.shouldLockUserOffset,
  });

  final bool Function()? shouldLockUserOffset;

  @override
  TopClampedBouncingScrollPhysics applyTo(ScrollPhysics? ancestor) {
    return TopClampedBouncingScrollPhysics(
      parent: buildParent(ancestor),
      shouldLockUserOffset: shouldLockUserOffset,
    );
  }

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) {
    if (shouldLockUserOffset?.call() == true) return 0;
    return super.applyPhysicsToUserOffset(position, offset);
  }

  @override
  double applyBoundaryConditions(ScrollMetrics position, double value) {
    if (value < position.minScrollExtent &&
        position.pixels >= position.minScrollExtent) {
      return value - position.minScrollExtent;
    }
    return super.applyBoundaryConditions(position, value);
  }
}

/// Вертикальные позиции линий в окне высотой [height] при прокрутке
/// содержимого на [scrollOffset]. Первая линия лежит на [firstLineY] и уезжает
/// вверх вместе с содержимым; выше неё линий нет, пока страница не прокручена.
List<double> ruleLineYs({
  required double height,
  required double scrollOffset,
  double firstLineY = AppMetrics.firstRuleLineY,
  double lineSpacing = AppMetrics.notebookLine,
}) {
  final ys = <double>[];
  var y = firstLineY - scrollOffset;
  if (y < 0) {
    // пропускаем строки, которые уже уехали за верхний край
    final skip = (-y / lineSpacing).ceil();
    y += skip * lineSpacing;
  }
  for (; y < height; y += lineSpacing) {
    ys.add(y);
  }
  return ys;
}

class PaperPainter extends CustomPainter {
  PaperPainter({
    this.scroll,
    this.lineSpacing = AppMetrics.notebookLine,
    this.firstLineY = AppMetrics.firstRuleLineY,
    this.marginX = AppMetrics.paperMarginX,
  }) : super(repaint: scroll);

  final ScrollController? scroll;
  final double lineSpacing;
  final double firstLineY;
  final double marginX;

  double get _offset {
    final s = scroll;
    if (s == null || s.positions.length != 1) return 0;
    return s.offset;
  }

  @override
  void paint(Canvas canvas, Size size) {
    // бумага
    canvas.drawRect(Offset.zero & size, Paint()..color = AppColors.paper);

    // линейка (едет вместе с содержимым)
    final rule = Paint()
      ..color = AppColors.line
      ..strokeWidth = 1.2;
    for (final y in ruleLineYs(
      height: size.height,
      scrollOffset: _offset,
      firstLineY: firstLineY,
      lineSpacing: lineSpacing,
    )) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), rule);
    }

    // красное поле
    canvas.drawLine(
      Offset(marginX, 0),
      Offset(marginX, size.height),
      Paint()
        ..color = AppColors.margin
        ..strokeWidth = 1.4,
    );

    // тень у переплёта (слева)
    final shadowRect = Rect.fromLTWH(0, 0, 14, size.height);
    canvas.drawRect(
      shadowRect,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0x40000000), Color(0x00000000)],
        ).createShader(shadowRect),
    );
  }

  @override
  bool shouldRepaint(PaperPainter old) =>
      old.scroll != scroll ||
      old.lineSpacing != lineSpacing ||
      old.firstLineY != firstLineY ||
      old.marginX != marginX;
}
