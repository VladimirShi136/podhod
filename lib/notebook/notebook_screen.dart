import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_metrics.dart';
import '../core/utils/date_format.dart';
import '../core/utils/day_key.dart';
import '../core/widgets/paper_page.dart';
import '../data/providers.dart';
import '../features/calendar/calendar_page.dart';
import '../features/programs/programs_page.dart';
import '../features/progress/progress_page.dart';
import '../features/settings/app_settings.dart';
import '../features/settings/settings_page.dart';
import '../features/settings/sound_player.dart';
import '../features/today/today_page.dart';
import '../features/today/today_providers.dart';
import 'book_cover.dart';
import 'bookmark_bar.dart';
import 'notebook_page_def.dart';
import 'notebook_scope.dart';

/// Порядок страниц = порядок в тетради. Первые четыре имеют закладки.
final List<NotebookPageDef> _defs = [
  const NotebookPageDef(
    label: 'Сегодня',
    icon: Icons.edit_note,
    page: TodayPage(),
    tabColor: Color(0xFFE8B84A),
  ),
  const NotebookPageDef(
    label: 'Календарь',
    icon: Icons.calendar_month,
    page: CalendarPage(),
    tabColor: Color(0xFFC8553D),
  ),
  const NotebookPageDef(
    label: 'Прогресс',
    icon: Icons.bar_chart,
    page: ProgressPage(),
    tabColor: Color(0xFF4F7F5B),
  ),
  const NotebookPageDef(
    label: 'Программы',
    icon: Icons.bookmarks_outlined,
    page: ProgramsPage(),
    tabColor: Color(0xFF3F5E9E),
  ),
  const NotebookPageDef(
    label: 'Настройки',
    icon: Icons.settings_outlined,
    page: SettingsPage(),
    inTabs: false,
  ),
];

/// Главный экран: тетрадь со страницами и закладками.
///
/// Вся навигация сводится к одному числу [_pos]: 0 — открыта первая страница,
/// 1 — вторая и т. д. Дробное значение означает «страница в процессе
/// перелистывания». Страница i повёрнута на угол, пропорциональный
/// clamp(_pos - i, 0, 1).
class NotebookScreen extends ConsumerStatefulWidget {
  const NotebookScreen({super.key, this.playIntro = true});

  /// Показывать ли обложку при запуске (в тестах можно отключить).
  final bool playIntro;

  @override
  ConsumerState<NotebookScreen> createState() => _NotebookScreenState();
}

class _NotebookScreenState extends ConsumerState<NotebookScreen>
    with TickerProviderStateMixin {
  late final AnimationController _pos = AnimationController.unbounded(
    vsync: this,
    value: 0,
  );
  late final AnimationController _dayFlip = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );

  /// Полоска загрузки на обложке и открытие обложки.
  late final AnimationController _load = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );
  bool _startupFailed = false;
  bool _isStarting = false;
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );
  late final AnimationController _tabsReveal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
  );
  late final Animation<double> _tabsOpacity = CurvedAnimation(
    parent: _tabsReveal,
    curve: Curves.easeOut,
  );
  late final Animation<Offset> _tabsSlide = Tween<Offset>(
    begin: const Offset(0, -0.9),
    end: Offset.zero,
  ).animate(CurvedAnimation(parent: _tabsReveal, curve: Curves.easeOutCubic));

  @override
  void initState() {
    super.initState();
    if (widget.playIntro) {
      _runIntro();
    } else {
      _tabsReveal.value = 1;
    }
  }

  /// Обложка ждёт открытия базы данных. При ошибке остаётся закрытой,
  /// чтобы пользователь мог повторить запуск.
  Future<void> _runIntro() async {
    if (_isStarting) return;
    _isStarting = true;
    try {
      await Future.wait([
        _load.forward(),
        ref.read(appInitProvider.future).timeout(const Duration(seconds: 10)),
      ]);
    } catch (e, s) {
      debugPrint('Ошибка запуска: $e\n$s');
      if (mounted) setState(() => _startupFailed = true);
      return;
    } finally {
      _isStarting = false;
    }
    if (!mounted) return;
    await _intro.forward();
    if (mounted) _tabsReveal.forward();
  }

  void _retryStartup() {
    if (_isStarting) return;
    ref.invalidate(appInitProvider);
    setState(() => _startupFailed = false);
    unawaited(_runIntro());
  }

  // Страницы с бумагой создаются один раз, чтобы не перестраиваться на каждом кадре.
  late final List<ScrollController> _pageScrolls = [
    for (final _ in _defs) ScrollController(),
  ];

  final ValueNotifier<double> _bookPullOffset = ValueNotifier(0);

  late final List<Widget> _papers = [
    for (var i = 0; i < _defs.length; i++)
      PaperPage(
        scrollController: _pageScrolls[i],
        onPullOffsetChanged: (offset) => _bookPullOffset.value = offset,
        child: _defs[i].page,
      ),
  ];

  late final List<BookmarkTab> _tabs = [
    for (var i = 0; i < _defs.length; i++)
      if (_defs[i].inTabs)
        BookmarkTab(
          label: _defs[i].label,
          icon: _defs[i].icon,
          pageIndex: i,
          color: _defs[i].tabColor,
        ),
  ];

  List<BookmarkTab> _tabsForSelectedDay(String day) {
    if (day == dayKey(DateTime.now())) return _tabs;
    final label = formatDayNumeric(parseDayKey(day));
    return [
      for (final tab in _tabs)
        if (tab.pageIndex == kTodayPage)
          BookmarkTab(
            label: label,
            icon: tab.icon,
            pageIndex: tab.pageIndex,
            color: tab.color,
          )
        else
          tab,
    ];
  }

  /// Страница, на которой тетрадь остановилась в последний раз.
  int _settled = 0;

  /// Куда вернуться из настроек.
  int _returnIndex = 0;

  double get _maxPos => (_defs.length - 1).toDouble();

  @override
  void dispose() {
    _pos.dispose();
    _dayFlip.dispose();
    _load.dispose();
    _intro.dispose();
    _tabsReveal.dispose();
    _bookPullOffset.dispose();
    for (final controller in _pageScrolls) {
      controller.dispose();
    }
    super.dispose();
  }

  /// Плавно перелистывает к странице [target] (хоть через несколько страниц).
  void _animateTo(int target) {
    target = math.min(math.max(target, 0), _defs.length - 1);
    final distance = (target - _pos.value).abs();

    if (target == kSettingsPage && _settled != kSettingsPage) {
      _returnIndex = _settled;
    }
    _settled = target;

    if (distance < 0.001) return;

    if (ref.read(settingsProvider).pageSoundEnabled) {
      unawaited(ref.read(soundPlayerProvider).playPageTurn());
    }

    // Одна страница — ~420 мс, далёкий прыжок чуть дольше.
    final ms =
        (distance <= 1
                ? 120 + 300 * distance
                : 420 + 220 * math.min(distance - 1, 4))
            .round();

    _pos.animateTo(
      target.toDouble(),
      duration: Duration(milliseconds: ms),
      curve: Curves.easeInOutCubic,
    );
  }

  void _flipCurrentPage(VoidCallback onTurn) {
    if (_dayFlip.isAnimating) return;
    _runCurrentPageFlip(onTurn);
  }

  Future<void> _runCurrentPageFlip(VoidCallback onTurn) async {
    await _dayFlip.forward(from: 0);
    if (!mounted) return;
    onTurn();
    await _dayFlip.reverse();
  }

  void _onDragStart(DragStartDetails details) => _pos.stop();

  void _onDragUpdate(DragUpdateDetails details, double width) {
    // Палец идёт влево — страница переворачивается вперёд.
    final delta = -details.delta.dx / (width * 0.85);
    _pos.value = (_pos.value + delta).clamp(0.0, _maxPos).toDouble();
  }

  void _onDragEnd(DragEndDetails details) {
    final v = details.velocity.pixelsPerSecond.dx;
    final pos = _pos.value;

    final int target;
    if (v < -500) {
      target = pos.ceil();
    } else if (v > 500) {
      target = pos.floor();
    } else {
      target = pos.round();
    }
    _animateTo(target);
  }

  @override
  Widget build(BuildContext context) {
    return NotebookScope(
      goTo: _animateTo,
      goBack: () => _animateTo(_returnIndex),
      flipCurrentPage: _flipCurrentPage,
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        backgroundColor: AppColors.cover,
        body: Stack(
          fit: StackFit.expand,
          children: [
            SafeArea(
              child: Stack(
                children: [
                  // Закладки рисуются первыми, то есть ПОД тетрадью:
                  // верхняя часть каждой спрятана, торчит только нижняя.
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: BookmarkBar.height,
                    child: ValueListenableBuilder<double>(
                      valueListenable: _bookPullOffset,
                      builder: (context, pullOffset, child) =>
                          Transform.translate(
                            key: const ValueKey('bookmark-pull'),
                            offset: Offset(0, pullOffset),
                            child: child,
                          ),
                      child: Consumer(
                        builder: (context, ref, _) {
                          final selectedDay = ref.watch(selectedDayProvider);
                          final tabs = _tabsForSelectedDay(selectedDay);
                          return FadeTransition(
                            key: const ValueKey('bookmark-reveal'),
                            opacity: _tabsOpacity,
                            child: SlideTransition(
                              key: const ValueKey('bookmark-slide'),
                              position: _tabsSlide,
                              child: AnimatedBuilder(
                                animation: _tabsReveal,
                                child: AnimatedBuilder(
                                  animation: _pos,
                                  builder: (context, _) => BookmarkBar(
                                    tabs: tabs,
                                    activeIndex: _pos.value.round(),
                                    onTap: _animateTo,
                                  ),
                                ),
                                builder: (context, child) => IgnorePointer(
                                  ignoring: !_tabsReveal.isCompleted,
                                  child: child,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  Positioned.fill(
                    bottom: BookmarkBar.height,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppMetrics.bookFrameInset,
                        AppMetrics.bookFrameInset,
                        AppMetrics.bookFrameInset,
                        0,
                      ),
                      child: _buildBook(),
                    ),
                  ),
                ],
              ),
            ),
            // Обложка поверх всего, открывается при запуске.
            if (widget.playIntro)
              IntroOverlay(
                open: _intro,
                loading: _load,
                startupFailed: _startupFailed,
                onRetry: _retryStartup,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildBook() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return ValueListenableBuilder<double>(
          valueListenable: _bookPullOffset,
          builder: (context, pullOffset, child) => Transform.translate(
            key: const ValueKey('book-pull'),
            offset: Offset(0, pullOffset),
            child: child,
          ),
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragStart: _onDragStart,
            onHorizontalDragUpdate: (d) => _onDragUpdate(d, width),
            onHorizontalDragEnd: _onDragEnd,
            // Тень тетради падает на закладки, и видно, что они лежат под ней.
            child: DecoratedBox(
              decoration: const BoxDecoration(
                borderRadius: kBookRadius,
                boxShadow: [
                  BoxShadow(
                    color: Color(0x66000000),
                    offset: Offset(0, 3),
                    blurRadius: 8,
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: kBookRadius,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    const ColoredBox(color: Color(0xFFD8D0BE)),
                    AnimatedBuilder(
                      animation: _pos,
                      builder: (context, _) => _buildPages(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildPages() {
    final pos = _pos.value;
    final top = pos.floor();
    final current = pos.round();

    // Нижняя страница — последняя, верхняя — первая.
    // Перелистанные страницы остаются в дереве (Offstage), чтобы не терять состояние.
    final children = <Widget>[
      for (var i = _defs.length - 1; i >= 0; i--)
        _FlippingPage(
          key: ValueKey(i),
          progress: (pos - i).clamp(0.0, 1.0).toDouble(),
          offstage: pos - i >= 1.0 || i > top + 1,
          interactive: i == current,
          child: i == 0
              ? AnimatedBuilder(
                  animation: _dayFlip,
                  child: _papers[i],
                  builder: (context, child) {
                    final transform = Matrix4.identity()
                      ..setEntry(3, 2, 0.001)
                      ..rotateY(_dayFlip.value * math.pi / 2);
                    return Transform(
                      key: const ValueKey('day-return-page-flip'),
                      alignment: Alignment.centerLeft,
                      transform: transform,
                      child: child,
                    );
                  },
                )
              : _papers[i],
        ),
    ];
    return Stack(fit: StackFit.expand, children: children);
  }
}

/// Страница, которая поворачивается вокруг левого края (переплёта).
class _FlippingPage extends StatelessWidget {
  const _FlippingPage({
    super.key,
    required this.progress,
    required this.offstage,
    required this.interactive,
    required this.child,
  });

  /// 0 — лежит ровно, 1 — полностью перелистнута.
  final double progress;
  final bool offstage;
  final bool interactive;
  final Widget child;

  // Сила перспективы. Если лист «улетает» от глаз, а не приподнимается к вам,
  // поменяйте знак поворота (math.pi → -math.pi).
  static const double _perspective = 0.0012;

  @override
  Widget build(BuildContext context) {
    final matrix = Matrix4.identity()
      ..setEntry(3, 2, _perspective)
      ..rotateY(math.pi * progress);

    return Offstage(
      offstage: offstage,
      child: IgnorePointer(
        ignoring: !interactive,
        child: Transform(
          alignment: Alignment.centerLeft,
          transform: matrix,
          child: Stack(
            fit: StackFit.expand,
            children: [
              child,
              // Лист темнеет по мере поворота.
              IgnorePointer(
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: 0.3 * progress),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
