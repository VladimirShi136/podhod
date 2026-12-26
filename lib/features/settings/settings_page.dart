import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_metrics.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/notebook_widgets.dart';
import '../../core/widgets/paper_lines.dart';
import '../../core/widgets/run_with_error_feedback.dart';
import '../../core/widgets/time_picker.dart';
import '../../notebook/page_header.dart';
import '../today/rest_timer.dart';
import 'app_settings.dart';
import 'notification_service.dart';
import 'rest_sound.dart';
import 'sound_player.dart';
import 'settings_providers.dart';

/// Заголовок раздела: на шаг меньше заголовка страницы (30).
final _sectionTitle = AppText.hand(23);

const _weekdayLabels = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];

class _SettingsBullet extends StatelessWidget {
  const _SettingsBullet();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 22,
      height: kLine,
      child: Icon(Icons.radio_button_unchecked, color: AppColors.ink, size: 18),
    );
  }
}

class _CustomRestDialog extends StatefulWidget {
  const _CustomRestDialog();

  @override
  State<_CustomRestDialog> createState() => _CustomRestDialogState();
}

class _CustomRestDialogState extends State<_CustomRestDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final seconds = int.tryParse(_controller.text.trim());
    if (seconds == null) return;
    final clamped = seconds < 5 ? 5 : (seconds > 3600 ? 3600 : seconds);
    Navigator.of(context).pop(clamped);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.paper,
      title: Text('Свой отдых', style: AppText.hand(28)),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        style: AppText.body(19),
        decoration: const InputDecoration(hintText: 'Секунды', suffixText: 'с'),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('Отмена', style: AppText.body(18)),
        ),
        TextButton(
          onPressed: _submit,
          child: Text('Выбрать', style: AppText.body(18)),
        ),
      ],
    );
  }
}

/// Настройки: отдых между подходами, напоминания, экспорт и стирание данных.
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  bool _exporting = false;
  bool _soundListOpen = false;

  Future<void> _pickCustomRest() async {
    final result = await showDialog<int>(
      context: context,
      builder: (ctx) => const _CustomRestDialog(),
    );
    if (result != null && mounted) {
      ref.read(settingsProvider.notifier).setRestSeconds(result);
    }
  }

  Future<void> _message(String title, String text) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.paper,
        title: Text(title, style: AppText.hand(28)),
        content: Text(text, style: AppText.body(17)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('Понятно', style: AppText.body(18)),
          ),
        ],
      ),
    );
  }

  Future<void> _toggleReminders(bool enable) async {
    final notifier = ref.read(settingsProvider.notifier);
    if (!enable) {
      notifier.setRemindersEnabled(false);
      return;
    }
    var permissionRequested = false;
    var granted = false;
    await runWithErrorFeedback(
      context,
      action: () async {
        granted = await ref
            .read(notificationServiceProvider)
            .requestPermission();
        permissionRequested = true;
        if (granted) notifier.setRemindersEnabled(true);
      },
      title: 'Не удалось включить напоминания',
      message:
          'Не удалось проверить разрешения уведомлений. '
          'Попробуйте ещё раз.',
    );
    if (!mounted || !permissionRequested || granted) return;
    await _message(
      'Нет разрешения',
      'Чтобы получать напоминания, разрешите уведомления для приложения '
          'в настройках телефона. На Android также разрешите точные '
          'будильники, чтобы напоминания приходили вовремя.',
    );
  }

  Future<void> _export(ExportFormat format) async {
    setState(() => _exporting = true);
    try {
      await exportAndShare(ref, format);
    } catch (e) {
      if (mounted) await _message('Не удалось выгрузить', '$e');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _testSound(RestSound? sound) async {
    if (sound == null) {
      HapticFeedback.heavyImpact();
    } else {
      await runWithErrorFeedback(
        context,
        action: () => ref.read(soundPlayerProvider).play(sound),
        title: 'Не удалось воспроизвести звук',
        message: 'Проверьте выбранный звуковой файл и попробуйте ещё раз.',
      );
    }
  }

  void _selectRestSound(RestSound sound) {
    ref.read(settingsProvider.notifier).setRestSound(sound);
    unawaited(_testSound(sound));
  }

  Future<void> _restore() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.paper,
        title: Text('Восстановить из копии?', style: AppText.hand(28)),
        content: Text(
          'Выберите файл резервной копии (JSON). Текущие тренировки, '
          'программы и ваши упражнения будут заменены данными из файла.',
          style: AppText.body(17),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Отмена', style: AppText.body(18)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('Выбрать файл', style: AppText.body(18)),
          ),
        ],
      ),
    );
    if (sure != true) return;
    setState(() => _exporting = true);
    try {
      final result = await pickAndRestore(ref);
      if (result != null && mounted) {
        await _message(
          'Готово',
          'Восстановлено: тренировок — ${result.workouts}, '
              'программ — ${result.programs}.',
        );
      }
    } on FormatException catch (e) {
      if (mounted) await _message('Не удалось восстановить', e.message);
    } catch (e) {
      if (mounted) await _message('Не удалось восстановить', '$e');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _erase() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.paper,
        title: Text('Стереть все данные?', style: AppText.hand(28)),
        content: Text(
          'Будут удалены все тренировки, программы и ваши упражнения. '
          'Это нельзя отменить. Перед этим можно сделать резервную копию '
          'через экспорт.',
          style: AppText.body(17),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Отмена', style: AppText.body(18)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              'Стереть',
              style: AppText.body(18, color: AppColors.red),
            ),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() => _exporting = true);
    var erased = false;
    try {
      await runWithErrorFeedback(
        context,
        action: () async {
          await ref.read(exportRepositoryProvider).eraseAll();
          erased = true;
        },
        title: 'Не удалось стереть данные',
        message: 'Данные не удалены. Попробуйте ещё раз.',
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
    if (erased && mounted) await _message('Готово', 'Все данные стёрты.');
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PageHeader(
            title: 'Настройки',
            subtitle: 'Напоминания, экспорт, данные',
            showGear: false,
            showBack: true,
          ),
          const SizedBox(height: kLine),
          LineText('Отдых между подходами', style: _sectionTitle),
          LineSnap(
            child: SizedBox(
              height: kLine,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                child: Row(
                  children: [
                    NotebookChoiceChip(
                      label: Text(
                        restPresets.contains(settings.restSeconds)
                            ? 'Свой'
                            : '${settings.restSeconds} с',
                        style: AppText.body(16),
                      ),
                      selected: !restPresets.contains(settings.restSeconds),
                      compact: true,
                      onSelected: (_) => _pickCustomRest(),
                    ),
                    const SizedBox(width: AppMetrics.space2),
                    for (final p in restPresets) ...[
                      NotebookChoiceChip(
                        label: Text(
                          p >= 60 && p % 60 == 0 ? '${p ~/ 60} мин' : '$p с',
                          style: AppText.body(16),
                        ),
                        selected: settings.restSeconds == p,
                        compact: true,
                        onSelected: (_) => notifier.setRestSeconds(p),
                      ),
                      const SizedBox(width: AppMetrics.space2),
                    ],
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: kLine),
          LineText('Звуки', style: _sectionTitle),
          NotebookSwitchTile(
            label: 'Звук страниц',
            value: settings.pageSoundEnabled,
            onChanged: notifier.setPageSoundEnabled,
          ),
          NotebookSwitchTile(
            label: 'Звук при окончании отдыха',
            value: settings.restSoundEnabled,
            onChanged: (enabled) {
              if (!enabled) setState(() => _soundListOpen = false);
              notifier.setRestSoundEnabled(enabled);
            },
          ),
          ClipRect(
            child: AnimatedCrossFade(
              duration: const Duration(milliseconds: 280),
              sizeCurve: Curves.easeInOutCubic,
              crossFadeState: settings.restSoundEnabled
                  ? CrossFadeState.showFirst
                  : CrossFadeState.showSecond,
              firstChild: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () =>
                        setState(() => _soundListOpen = !_soundListOpen),
                    child: SizedBox(
                      height: 2 * kLine,
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: SizedBox(
                          height: kLine,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              const _SettingsBullet(),
                              const SizedBox(width: AppMetrics.space6),
                              Expanded(
                                child: LineText(
                                  'Мелодия',
                                  style: AppText.body(19),
                                ),
                              ),
                              LineText(
                                settings.restSound.label,
                                style: AppText.hand(28),
                              ),
                              AnimatedRotation(
                                turns: _soundListOpen ? 0.5 : 0,
                                duration: const Duration(milliseconds: 220),
                                curve: Curves.easeInOut,
                                child: const Icon(Icons.expand_more),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  ClipRect(
                    child: AnimatedCrossFade(
                      duration: const Duration(milliseconds: 280),
                      sizeCurve: Curves.easeInOutCubic,
                      crossFadeState: _soundListOpen
                          ? CrossFadeState.showFirst
                          : CrossFadeState.showSecond,
                      firstChild: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final sound in RestSound.values)
                            SizedBox(
                              height: 2 * kLine,
                              child: Align(
                                alignment: Alignment.bottomCenter,
                                child: SizedBox(
                                  height: kLine,
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: NotebookChoiceChip(
                                          label: LineText(
                                            sound.label,
                                            style: AppText.body(18),
                                          ),
                                          selected: settings.restSound == sound,
                                          compact: true,
                                          onSelected: (_) =>
                                              _selectRestSound(sound),
                                        ),
                                      ),
                                      GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onTap: () => _selectRestSound(sound),
                                        child: const SizedBox(
                                          width: 32,
                                          height: kLine,
                                          child: Center(
                                            child: Icon(
                                              Icons.volume_up_outlined,
                                              size: 20,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      secondChild: const SizedBox.shrink(),
                    ),
                  ),
                  NotebookButton(
                    label: 'Проверить звук',
                    onPressed: () => _testSound(settings.activeRestSound),
                  ),
                ],
              ),
              secondChild: const SizedBox.shrink(),
            ),
          ),
          const SizedBox(height: kLine),
          LineText('Напоминания', style: _sectionTitle),
          NotebookSwitchTile(
            label: 'Напоминать о тренировке',
            value: settings.remindersEnabled,
            onChanged: _toggleReminders,
          ),
          ClipRect(
            child: AnimatedCrossFade(
              duration: const Duration(milliseconds: 280),
              sizeCurve: Curves.easeInOutCubic,
              crossFadeState: settings.remindersEnabled
                  ? CrossFadeState.showFirst
                  : CrossFadeState.showSecond,
              firstChild: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () async {
                      final minutes = await pickTimeOfDay(
                        context,
                        initial: settings.reminderMinutes,
                      );
                      if (minutes != null) notifier.setReminderMinutes(minutes);
                    },
                    child: SizedBox(
                      height: 2 * kLine,
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: SizedBox(
                          height: kLine,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              const _SettingsBullet(),
                              const SizedBox(width: AppMetrics.space6),
                              Expanded(
                                child: LineText(
                                  'Время',
                                  style: AppText.body(19),
                                ),
                              ),
                              LineText(
                                settings.reminderTimeText,
                                style: AppText.hand(32),
                              ),
                              const SizedBox(width: AppMetrics.space8),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: kLine),
                  SizedBox(
                    height: kLine,
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      child: Row(
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(
                              right: AppMetrics.space4,
                            ),
                            child: NotebookChoiceChip(
                              label: Text('Все', style: AppText.body(16)),
                              selected: settings.reminderWeekdays.length == 7,
                              compact: true,
                              onSelected: (_) {
                                notifier.setReminderWeekdays(
                                  settings.reminderWeekdays.length == 7
                                      ? <int>{}
                                      : const {1, 2, 3, 4, 5, 6, 7},
                                );
                              },
                            ),
                          ),
                          for (var d = 1; d <= 7; d++)
                            Padding(
                              padding: const EdgeInsets.only(
                                right: AppMetrics.space4,
                              ),
                              child: NotebookChoiceChip(
                                label: Text(
                                  _weekdayLabels[d - 1],
                                  style: AppText.body(16),
                                ),
                                selected: settings.reminderWeekdays.contains(d),
                                compact: true,
                                onSelected: (_) => notifier.toggleWeekday(d),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  LineText(
                    'Если в этот день вы уже сделали подход, напоминание не придёт. '
                    'Расписание обновляется при каждом открытии приложения.',
                    style: AppText.body(
                      13,
                      color: AppColors.ink.withValues(alpha: 0.65),
                    ),
                  ),
                ],
              ),
              secondChild: const SizedBox.shrink(),
            ),
          ),
          const SizedBox(height: kLine),
          LineText('Данные', style: _sectionTitle),
          NotebookButton(
            label: 'Резервная копия (JSON)',
            onPressed: _exporting ? null : () => _export(ExportFormat.json),
          ),
          NotebookButton(
            label: 'Восстановить из копии',
            onPressed: _exporting ? null : _restore,
          ),
          NotebookButton(
            label: 'Таблица для Excel (CSV)',
            onPressed: _exporting ? null : () => _export(ExportFormat.csv),
          ),
          SizedBox(
            width: double.infinity,
            child: NotebookButton(
              label: 'Стереть все данные',
              icon: Icons.delete_outline,
              variant: NotebookButtonVariant.danger,
              onPressed: _exporting ? null : _erase,
            ),
          ),
          LineText(
            'Подход · версия 1.0.0\nВсе данные хранятся только на этом телефоне.',
            style: AppText.body(
              13,
              color: AppColors.ink.withValues(alpha: 0.6),
            ),
          ),
          const SizedBox(height: kLine),
        ],
      ),
    );
  }
}
