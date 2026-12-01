import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../theme/app_metrics.dart';
import '../theme/app_colors.dart';
import 'paper_page.dart';

/// Шаг клетки на листе-окне, пикселей.
const double kCell = AppMetrics.notebookCell;

/// Всплывающее снизу окно в виде листа «в клетку», прихваченного скотчем.
/// Замена [showModalBottomSheet] с теми же основными параметрами;
/// [backgroundColor] и [showDragHandle] оставлены для совместимости
/// и не используются: фон и «ручку» рисует сам лист.
Future<T?> showNotebookSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  Color? backgroundColor,
  bool showDragHandle = true,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    backgroundColor: Colors.transparent,
    elevation: 0,
    enableDrag: false,
    showDragHandle: false,
    builder: (ctx) => NotebookSheetFrame(child: builder(ctx)),
  );
}

/// Лист в клетку: бумага, голубая сетка, полоска скотча сверху.
class NotebookSheetFrame extends StatefulWidget {
  const NotebookSheetFrame({super.key, required this.child});

  final Widget child;

  @override
  State<NotebookSheetFrame> createState() => _NotebookSheetFrameState();
}

class _NotebookSheetFrameState extends State<NotebookSheetFrame>
    with SingleTickerProviderStateMixin {
  double _scrollOffset = 0;
  double _dragOffset = 0;
  double _snapBackFrom = 0;
  int? _dragPointer;
  double _dragStartY = 0;
  double _dragStartX = 0;
  bool _dragAxisResolved = false;
  VelocityTracker? _velocityTracker;
  bool _atTop = true;
  late final AnimationController _snapBack = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );

  static const _radius = BorderRadius.only(
    topLeft: Radius.circular(18),
    topRight: Radius.circular(10),
  );

  @override
  void initState() {
    super.initState();
    _snapBack.addListener(_updateSnapBack);
  }

  @override
  void dispose() {
    _snapBack.removeListener(_updateSnapBack);
    _snapBack.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.metrics.axis == Axis.vertical) {
      _atTop = notification.metrics.pixels <= 0.1;
      if (notification.metrics.pixels != _scrollOffset) {
        setState(() => _scrollOffset = notification.metrics.pixels);
      }
    }
    return false;
  }

  void _onPointerDown(PointerDownEvent event) {
    if (_atTop && event.buttons != 0) {
      _snapBack.stop();
      _dragPointer = event.pointer;
      _dragStartY = event.position.dy;
      _dragStartX = event.position.dx;
      _dragAxisResolved = false;
      _velocityTracker = VelocityTracker.withKind(event.kind)
        ..addPosition(event.timeStamp, event.position);
    }
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (_dragPointer != event.pointer || !_atTop) return;
    _velocityTracker?.addPosition(event.timeStamp, event.position);
    final deltaX = event.position.dx - _dragStartX;
    final deltaY = event.position.dy - _dragStartY;
    if (!_dragAxisResolved) {
      if (math.max(deltaX.abs(), deltaY.abs()) < kTouchSlop) return;
      if (deltaX.abs() >= deltaY.abs() || deltaY <= 0) {
        _dragPointer = null;
        _velocityTracker = null;
        return;
      }
      _dragAxisResolved = true;
    }

    setState(() {
      _dragOffset = math.max(0, deltaY * 0.65);
    });
  }

  void _onPointerEnd(PointerEvent event) {
    if (_dragPointer != event.pointer) return;
    _velocityTracker?.addPosition(event.timeStamp, event.position);
    final velocity = _velocityTracker?.getVelocity().pixelsPerSecond.dy ?? 0;
    final shouldDismiss =
        _dragAxisResolved &&
        (_dragOffset >= 110 || (_dragOffset >= 24 && velocity >= 700));
    _dragPointer = null;
    _velocityTracker = null;

    if (shouldDismiss) {
      Navigator.of(context).pop();
    } else {
      _returnToStart();
    }
  }

  void _updateSnapBack() {
    setState(() {
      _dragOffset = _snapBackFrom * (1 - _snapBack.value);
    });
  }

  void _returnToStart() {
    if (_dragOffset <= 0) return;
    _snapBackFrom = _dragOffset;
    _snapBack.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: Listener(
        onPointerDown: _onPointerDown,
        onPointerMove: _onPointerMove,
        onPointerUp: _onPointerEnd,
        onPointerCancel: _onPointerCancel,
        child: Transform.translate(
          key: const ValueKey('notebook-sheet-drag'),
          offset: Offset(0, _dragOffset),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              DecoratedBox(
                decoration: const BoxDecoration(
                  borderRadius: _radius,
                  boxShadow: [
                    BoxShadow(
                      color: Color(0x44000000),
                      blurRadius: 12,
                      offset: Offset(0, -2),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: _radius,
                  child: CustomPaint(
                    painter: _GridPainter(_scrollOffset),
                    child: Padding(
                      // Одна клетка оставлена под скотч.
                      padding: const EdgeInsets.only(
                        top: AppMetrics.notebookSheetContentTopInset,
                      ),
                      child: ScrollConfiguration(
                        behavior: _NotebookSheetScrollBehavior(
                          shouldLockUserOffset: () =>
                              _dragPointer != null && _dragAxisResolved,
                        ),
                        child: widget.child,
                      ),
                    ),
                  ),
                ),
              ),
              // скотч: держит лист и служит «ручкой» для свайпа вниз
              Positioned(
                top: -8,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: Center(
                    child: Transform.rotate(
                      angle: -0.04,
                      child: Container(
                        width: 92,
                        height: 26,
                        decoration: BoxDecoration(
                          color: AppColors.sticker.withValues(alpha: 0.75),
                          border: Border.all(
                            color: AppColors.ink.withValues(alpha: 0.08),
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x22000000),
                              blurRadius: 2,
                              offset: Offset(0, 1),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _onPointerCancel(PointerCancelEvent event) {
    if (_dragPointer != event.pointer) return;
    _dragPointer = null;
    _velocityTracker = null;
    _returnToStart();
  }
}

class _GridPainter extends CustomPainter {
  const _GridPainter(this.scrollOffset);

  final double scrollOffset;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = AppColors.paper);
    final thin = Paint()
      ..color = AppColors.line.withValues(alpha: 0.75)
      ..strokeWidth = 1;
    // клетка выровнена по центру, чтобы поля слева и справа были равны
    final dx = (size.width % kCell) / 2;
    for (var x = dx; x <= size.width; x += kCell) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), thin);
    }
    var phase = scrollOffset % kCell;
    if (phase < 0) phase += kCell;
    for (var y = -phase; y <= size.height; y += kCell) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), thin);
    }
    // лёгкая неровность края бумаги сверху
    final edge = Paint()
      ..color = AppColors.ink.withValues(alpha: 0.06)
      ..strokeWidth = 2;
    canvas.drawLine(
      const Offset(0, 1),
      Offset(size.width, 1 + math.min(2, size.width / 400)),
      edge,
    );
  }

  @override
  bool shouldRepaint(_GridPainter old) => old.scrollOffset != scrollOffset;
}

class _NotebookSheetScrollBehavior extends MaterialScrollBehavior {
  const _NotebookSheetScrollBehavior({this.shouldLockUserOffset});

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
