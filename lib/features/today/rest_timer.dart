import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/widgets/notebook_sheet.dart';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_metrics.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/day_key.dart';
import '../../core/widgets/paper_lines.dart';
import '../../data/db/database.dart';
import '../../data/providers.dart';
import '../../data/repositories/workout_repository.dart';
import '../settings/app_settings.dart';
import '../settings/notification_service.dart';
import '../settings/sound_player.dart';

/// Допустимые значения отдыха по умолчанию, секунды.
const restPresets = [30, 60, 90, 120, 180];

/// Сколько секунд отдыха запускать после выполненного подхода.
/// Значение хранится в настройках и переживает перезапуск приложения.
class RestDuration extends Notifier<int> {
  @override
  int build() => ref.watch(settingsProvider).restSeconds;

  void set(int seconds) =>
      ref.read(settingsProvider.notifier).setRestSeconds(seconds);
}

final restDurationProvider = NotifierProvider<RestDuration, int>(
  RestDuration.new,
);

/// Идущий отдых. Хранится время окончания, а не «осталось N секунд»,
/// поэтому после сворачивания приложения отсчёт остаётся верным.
class RestState {
  const RestState({
    required this.endsAt,
    required this.total,
    this.fired = false,
  });

  final DateTime endsAt;

  /// Полная длительность в секундах (для полоски прогресса).
  final int total;

  /// Сигнал об окончании уже подан.
  final bool fired;

  RestState copyWith({DateTime? endsAt, int? total, bool? fired}) => RestState(
    endsAt: endsAt ?? this.endsAt,
    total: total ?? this.total,
    fired: fired ?? this.fired,
  );

  Duration remaining(DateTime now) => endsAt.difference(now);
}

/// Приложение сейчас на экране? В тестах без привязки к движку — нет.
bool _appInForeground() {
  try {
    return WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  } catch (_) {
    return false;
  }
}

class RestTimer extends Notifier<RestState?> with WidgetsBindingObserver {
  @override
  RestState? build() {
    try {
      WidgetsBinding.instance.addObserver(this);
      ref.onDispose(() => WidgetsBinding.instance.removeObserver(this));
    } catch (_) {
      // нет привязки к движку (юнит-тесты)
    }
    return null;
  }

  /// Пока приложение открыто, сигнал подаёт оно само (звук без уведомления
  /// в шторке). Уведомление нужно, только когда приложение свёрнуто.
  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycle) {
    final s = state;
    if (s == null) return;
    final notifications = ref.read(notificationServiceProvider);
    switch (lifecycle) {
      case AppLifecycleState.resumed:
        unawaited(notifications.cancelRestTimer());
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        if (!s.fired && s.endsAt.isAfter(DateTime.now())) {
          unawaited(
            notifications.scheduleRestTimer(
              s.endsAt,
              ref.read(settingsProvider).activeRestSound,
            ),
          );
        }
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  void _scheduleIfBackground(DateTime endsAt) {
    if (_appInForeground()) return;
    unawaited(
      ref
          .read(notificationServiceProvider)
          .scheduleRestTimer(
            endsAt,
            ref.read(settingsProvider).activeRestSound,
          ),
    );
  }

  void start(int seconds) {
    final rest = RestState(
      endsAt: DateTime.now().add(Duration(seconds: seconds)),
      total: seconds,
    );
    state = rest;
    _scheduleIfBackground(rest.endsAt);
  }

  /// Добавляет или убирает секунды. Если время вышло, отдых завершается.
  void adjust(int deltaSeconds) {
    final s = state;
    if (s == null) return;
    final newEnd = s.endsAt.add(Duration(seconds: deltaSeconds));
    if (!newEnd.isAfter(DateTime.now())) {
      stop();
      return;
    }
    final adjusted = s.copyWith(
      endsAt: newEnd,
      total: (s.total + deltaSeconds).clamp(1, 3600),
      fired: false,
    );
    state = adjusted;
    _scheduleIfBackground(adjusted.endsAt);
  }

  void markFired() {
    final s = state;
    if (s != null && !s.fired) state = s.copyWith(fired: true);
  }

  void stop({bool cancelNotification = true}) {
    state = null;
    if (cancelNotification) {
      unawaited(ref.read(notificationServiceProvider).cancelRestTimer());
    }
  }
}

final restTimerProvider = NotifierProvider<RestTimer, RestState?>(
  RestTimer.new,
);

/// Переключает подход и, если он стал выполненным сегодня, запускает отдых.
Future<void> toggleSetWithRest(
  WidgetRef ref,
  WorkoutSet set,
  String day, {
  required DateTime? workoutStartedAt,
}) async {
  if (!set.done &&
      !WorkoutRepository.canToggleSetForWorkout(day, workoutStartedAt)) {
    return;
  }
  await ref.read(workoutRepositoryProvider).toggleSet(set.id);
  final becameDone = !set.done;
  if (becameDone && day == dayKey(DateTime.now())) {
    ref.read(restTimerProvider.notifier).start(ref.read(restDurationProvider));
  }
}

String formatCountdown(Duration d) {
  final total = d.inMilliseconds <= 0 ? 0 : (d.inMilliseconds / 1000).ceil();
  final m = total ~/ 60;
  final s = (total % 60).toString().padLeft(2, '0');
  return '$m:$s';
}

/// Доля прошедшего отдыха, 0…1.
double _progressOf(RestState s, Duration left) => left <= Duration.zero
    ? 1.0
    : (1 - left.inMilliseconds / (s.total * 1000)).clamp(0.0, 1.0);

/// Нарисованный секундомер, всплывающий поверх тетради во время отдыха.
/// Он же следит за окончанием отдыха: подаёт сигнал и сам убирается.
/// Висит на экране тетради постоянно (пока отдыха нет — пустой).
class RestStopwatchOverlay extends ConsumerStatefulWidget {
  const RestStopwatchOverlay({super.key});

  @override
  ConsumerState<RestStopwatchOverlay> createState() =>
      _RestStopwatchOverlayState();
}

class _RestStopwatchOverlayState extends ConsumerState<RestStopwatchOverlay> {
  Timer? _ticker;

  /// Сколько секунд после окончания держим надпись «На подход!».
  static const _lingerSeconds = 6;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) => _tick());
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _tick() {
    final s = ref.read(restTimerProvider);
    if (s == null) return;
    final left = s.remaining(DateTime.now());
    if (left <= Duration.zero) {
      if (!s.fired) {
        ref.read(restTimerProvider.notifier).markFired();
        // Сигналим, только если закончилось только что, а не пока приложение
        // было свёрнуто.
        if (-left.inSeconds <= 3) unawaited(_signal());
      }
      if (-left.inSeconds >= _lingerSeconds) {
        ref.read(restTimerProvider.notifier).stop(cancelNotification: false);
        return;
      }
    }
    if (mounted) setState(() {});
  }

  Future<void> _signal() async {
    // Приложение открыто: звук играем сами, без уведомления в шторке.
    final sound = ref.read(settingsProvider).activeRestSound;
    if (sound != null) unawaited(ref.read(soundPlayerProvider).play(sound));
    for (var i = 0; i < 3; i++) {
      HapticFeedback.heavyImpact();
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(restTimerProvider);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 380),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, anim) => SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0.18, 0.14),
          end: Offset.zero,
        ).animate(anim),
        child: FadeTransition(
          opacity: anim,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.96, end: 1).animate(anim),
            alignment: Alignment.bottomRight,
            child: child,
          ),
        ),
      ),
      child: s == null
          ? const SizedBox.shrink(key: ValueKey('no-rest'))
          : _buildWatch(context, s),
    );
  }

  Widget _buildWatch(BuildContext context, RestState s) {
    final left = s.remaining(DateTime.now());
    final finished = left <= Duration.zero;
    final notifier = ref.read(restTimerProvider.notifier);

    return Transform.rotate(
      key: const ValueKey('rest'),
      angle: -0.05, // чуть наискосок, как приклеенный рисунок
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onLongPress: () => pickRestDefault(context, ref),
            child: Tooltip(
              message: 'Удерживайте, чтобы выбрать отдых по умолчанию',
              child: _Stopwatch(
                size: 128,
                progress: _progressOf(s, left),
                finished: finished,
                label: finished ? 'На подход!' : formatCountdown(left),
              ),
            ),
          ),
          const SizedBox(height: AppMetrics.space4),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!finished) ...[
                _InkCircleButton(
                  label: '−15',
                  tooltip: 'Минус 15 секунд',
                  onTap: () => notifier.adjust(-15),
                ),
                const SizedBox(width: AppMetrics.space6),
                _InkCircleButton(
                  label: '+15',
                  tooltip: 'Плюс 15 секунд',
                  onTap: () => notifier.adjust(15),
                ),
                const SizedBox(width: AppMetrics.space6),
              ],
              _InkCircleButton(
                icon: Icons.close,
                tooltip: finished ? 'Закрыть' : 'Пропустить отдых',
                red: true,
                onTap: notifier.stop,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Секундомер вверху редактора упражнения: отдых и ручной хронометраж.
class RestTimerBar extends ConsumerStatefulWidget {
  const RestTimerBar({super.key});

  @override
  ConsumerState<RestTimerBar> createState() => _RestTimerBarState();
}

class _RestTimerBarState extends ConsumerState<RestTimerBar> {
  Timer? _ticker;
  final Stopwatch _exerciseStopwatch = Stopwatch();

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (mounted &&
          (ref.read(restTimerProvider) != null ||
              _exerciseStopwatch.isRunning)) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _exerciseStopwatch.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<RestState?>(restTimerProvider, (previous, next) {
      if (previous == null && next != null) _exerciseStopwatch.stop();
    });
    final s = ref.watch(restTimerProvider);
    final resting = s != null;
    final left = s?.remaining(DateTime.now()) ?? Duration.zero;
    final finished = resting && left <= Duration.zero;
    final notifier = ref.read(restTimerProvider.notifier);
    final elapsed = _exerciseStopwatch.elapsed;

    return Padding(
      padding: EdgeInsets.zero,
      child: SizedBox(
        height: 3 * kLine,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Transform.translate(
              offset: const Offset(0, AppMetrics.restTimerVerticalOffset),
              child: GestureDetector(
                onLongPress: () => pickRestDefault(context, ref),
                child: _Stopwatch(
                  size: 56,
                  progress: resting
                      ? _progressOf(s, left)
                      : (elapsed.inMilliseconds % 60000) / 60000,
                  finished: finished,
                  showProgress: resting,
                ),
              ),
            ),
            const SizedBox(width: AppMetrics.space12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  LineText(
                    resting
                        ? (finished ? 'Отдых закончен' : 'Отдых')
                        : 'Секундомер',
                    style: AppText.body(15),
                  ),
                  LineText(
                    resting
                        ? (finished ? 'На подход!' : formatCountdown(left))
                        : formatCountdown(elapsed),
                    style: AppText.hand(
                      finished ? 28 : 34,
                      color: finished ? AppColors.red : AppColors.ink,
                    ),
                  ),
                ],
              ),
            ),
            Transform.translate(
              offset: const Offset(0, AppMetrics.restTimerVerticalOffset),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (resting) ...[
                    if (!finished) ...[
                      _InkCircleButton(
                        label: '−15',
                        tooltip: 'Минус 15 секунд',
                        onTap: () => notifier.adjust(-15),
                      ),
                      const SizedBox(width: AppMetrics.space6),
                      _InkCircleButton(
                        label: '+15',
                        tooltip: 'Плюс 15 секунд',
                        onTap: () => notifier.adjust(15),
                      ),
                      const SizedBox(width: AppMetrics.space6),
                    ],
                    _InkCircleButton(
                      icon: Icons.close,
                      tooltip: finished ? 'Закрыть' : 'Пропустить отдых',
                      red: true,
                      onTap: notifier.stop,
                    ),
                  ] else ...[
                    _InkCircleButton(
                      icon: _exerciseStopwatch.isRunning
                          ? Icons.pause
                          : Icons.play_arrow,
                      tooltip: _exerciseStopwatch.isRunning
                          ? 'Приостановить секундомер'
                          : 'Запустить секундомер',
                      onTap: () {
                        setState(() {
                          if (_exerciseStopwatch.isRunning) {
                            _exerciseStopwatch.stop();
                          } else {
                            _exerciseStopwatch.start();
                          }
                        });
                      },
                    ),
                    const SizedBox(width: AppMetrics.space6),
                    _InkCircleButton(
                      icon: Icons.refresh,
                      tooltip: 'Сбросить секундомер',
                      red: true,
                      onTap: () => setState(() {
                        _exerciseStopwatch
                          ..stop()
                          ..reset();
                      }),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Выбор отдыха по умолчанию (долгое нажатие на секундомер).
Future<void> pickRestDefault(BuildContext context, WidgetRef ref) async {
  final picked = await showNotebookSheet<int>(
    context: context,
    backgroundColor: AppColors.paper,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppMetrics.sheetSideInset,
          0,
          AppMetrics.sheetSideInset,
          AppMetrics.sheetBottomInset,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LineText('Отдых между подходами', style: AppText.hand(30)),
            const SizedBox(height: AppMetrics.space8),
            Wrap(
              spacing: AppMetrics.space8,
              children: [
                for (final p in restPresets)
                  ChoiceChip(
                    label: LineText(
                      p >= 60 && p % 60 == 0 ? '${p ~/ 60} мин' : '$p с',
                      style: AppText.body(17),
                    ),
                    selected: p == ref.read(restDurationProvider),
                    selectedColor: AppColors.accent,
                    onSelected: (_) => Navigator.of(ctx).pop(p),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  if (picked != null) ref.read(restDurationProvider.notifier).set(picked);
}

/// Секундомер «от руки»: циферблат с делениями, красный сектор оставшегося
/// времени и стрелка. Сверху заводная головка.
class _Stopwatch extends StatelessWidget {
  const _Stopwatch({
    required this.size,
    required this.progress,
    required this.finished,
    this.label,
    this.showProgress = true,
  });

  final double size;
  final double progress;
  final bool finished;

  /// Надпись в нижней половине циферблата (только у большого секундомера).
  final String? label;
  final bool showProgress;

  @override
  Widget build(BuildContext context) {
    final crown = size * 0.12;
    return SizedBox(
      width: size,
      height: size + crown,
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _StopwatchPainter(
                progress: progress,
                finished: finished,
                crown: crown,
                showProgress: showProgress,
              ),
            ),
          ),
          if (label != null)
            Positioned(
              left: size * 0.18,
              right: size * 0.18,
              top: crown + size * 0.54,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label!,
                  style: AppText.hand(
                    finished ? 24 : 32,
                    color: finished ? AppColors.red : AppColors.ink,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _StopwatchPainter extends CustomPainter {
  _StopwatchPainter({
    required this.progress,
    required this.finished,
    required this.crown,
    required this.showProgress,
  });

  final double progress;
  final bool finished;
  final double crown;
  final bool showProgress;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final r = w / 2 - 3;
    final c = Offset(w / 2, crown + w / 2);
    final stroke = math.max(2.0, w / 45);
    final ink = Paint()
      ..color = AppColors.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    // заводная головка и кнопка сбоку
    final crownRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(c.dx, crown * 0.55),
        width: w * 0.16,
        height: crown * 0.8,
      ),
      Radius.circular(crown * 0.2),
    );
    canvas.drawRRect(crownRect, Paint()..color = AppColors.paper);
    canvas.drawRRect(crownRect, ink);
    canvas.drawLine(Offset(c.dx, crown * 0.95), Offset(c.dx, c.dy - r), ink);
    final side = c + Offset.fromDirection(-math.pi / 4, r + crown * 0.35);
    canvas.drawLine(
      c + Offset.fromDirection(-math.pi / 4, r),
      side,
      ink..strokeWidth = stroke * 1.6,
    );
    ink.strokeWidth = stroke;

    // тень и циферблат
    canvas.drawCircle(
      c + const Offset(2, 3),
      r,
      Paint()..color = const Color(0x33000000),
    );
    canvas.drawCircle(
      c,
      r,
      Paint()..color = finished ? AppColors.accent : AppColors.paper,
    );

    // оставшееся время — красный сектор
    if (showProgress && !finished && progress < 1) {
      final start = -math.pi / 2 + progress * 2 * math.pi;
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r * 0.86),
        start,
        (1 - progress) * 2 * math.pi,
        true,
        Paint()..color = AppColors.red.withValues(alpha: 0.16),
      );
    }

    // обводка «от руки»: два чуть смещённых круга
    canvas.drawCircle(c, r, ink);
    canvas.drawCircle(
      c + const Offset(0.8, -0.6),
      r - stroke * 0.6,
      Paint()
        ..color = AppColors.ink.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke * 0.5,
    );

    // деления
    final tick = Paint()
      ..color = AppColors.ink
      ..strokeCap = StrokeCap.round;
    final count = w < 80 ? 12 : 60;
    for (var i = 0; i < count; i++) {
      final big = count == 12 || i % 5 == 0;
      final a = -math.pi / 2 + i * 2 * math.pi / count;
      final outer = r - stroke * 1.4;
      final inner = outer - (big ? r * 0.13 : r * 0.06);
      tick.strokeWidth = big ? stroke * 0.9 : stroke * 0.45;
      canvas.drawLine(
        c + Offset.fromDirection(a, inner),
        c + Offset.fromDirection(a, outer),
        tick,
      );
    }

    // стрелка
    final handAngle = -math.pi / 2 + progress * 2 * math.pi;
    canvas.drawLine(
      c - Offset.fromDirection(handAngle, r * 0.12),
      c + Offset.fromDirection(handAngle, r * 0.72),
      Paint()
        ..color = AppColors.red
        ..strokeWidth = stroke * 1.1
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(c, stroke * 1.4, Paint()..color = AppColors.red);
  }

  @override
  bool shouldRepaint(_StopwatchPainter old) =>
      old.progress != progress ||
      old.finished != finished ||
      old.showProgress != showProgress;
}

/// Круглая кнопка, обведённая чернилами.
class _InkCircleButton extends StatelessWidget {
  const _InkCircleButton({
    this.label,
    this.icon,
    required this.tooltip,
    required this.onTap,
    this.red = false,
  });

  final String? label;
  final IconData? icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool red;

  @override
  Widget build(BuildContext context) {
    final color = red ? AppColors.red : AppColors.ink;
    final shape = CircleBorder(side: BorderSide(color: color, width: 2));
    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppColors.paper,
        shape: shape,
        elevation: 1.5,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          customBorder: shape,
          child: SizedBox(
            width: 40,
            height: 40,
            child: Center(
              child: icon != null
                  ? Icon(icon, size: 22, color: color)
                  : Text(label!, style: AppText.body(15, color: color)),
            ),
          ),
        ),
      ),
    );
  }
}
