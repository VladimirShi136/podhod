import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podhod/core/theme/app_metrics.dart';
import 'package:podhod/core/widgets/notebook_widgets.dart';
import 'package:podhod/data/db/database.dart';
import 'package:podhod/data/repositories/export_repository.dart';
import 'package:podhod/features/settings/app_settings.dart';
import 'package:podhod/features/settings/notification_service.dart';
import 'package:podhod/features/settings/rest_sound.dart';
import 'package:podhod/features/settings/settings_page.dart';
import 'package:podhod/features/settings/settings_providers.dart';
import 'package:podhod/features/settings/sound_player.dart';
import 'package:podhod/notebook/notebook_scope.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'settings rows use notebook lines and sound list expands smoothly',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(preferences)],
          child: MaterialApp(
            home: NotebookScope(
              goTo: (_) {},
              goBack: () {},
              flipCurrentPage: (_) {},
              child: const Material(child: SettingsPage()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final switchTiles = find.byType(NotebookSwitchTile);
      expect(switchTiles, findsNWidgets(3));
      expect(find.text('Звук страниц'), findsOneWidget);
      expect(find.text('Проверить звук'), findsOneWidget);
      for (final tile in tester.widgetList(switchTiles)) {
        expect(
          tester.getSize(find.byWidget(tile)).height,
          AppMetrics.notebookLine,
        );
      }

      final melodyRow = find
          .ancestor(of: find.text('Мелодия'), matching: find.byType(SizedBox))
          .first;
      expect(tester.getSize(melodyRow).height, AppMetrics.notebookLine);

      final expansion = find.byType(AnimatedCrossFade).at(1);
      expect(tester.getSize(expansion).height, 0);
      await tester.ensureVisible(find.text('Мелодия'));
      await tester.tap(find.text('Мелодия'));
      await tester.pump();
      final initialAnimationHeight = tester.getSize(expansion).height;
      await tester.pump(const Duration(milliseconds: 100));
      final intermediateHeight = tester.getSize(expansion).height;
      expect(intermediateHeight, greaterThan(initialAnimationHeight));

      await tester.pumpAndSettle();
      expect(find.text('Колокольчик'), findsNWidgets(2));
      expect(tester.getSize(expansion).height, greaterThan(intermediateHeight));

      final restSoundLabel = find.text('Звук при окончании отдыха');
      await tester.ensureVisible(restSoundLabel);
      final restSoundTile = find
          .ancestor(
            of: restSoundLabel,
            matching: find.byType(NotebookSwitchTile),
          )
          .first;
      final tileRect = tester.getRect(restSoundTile);
      await tester.tapAt(Offset(tileRect.right - 25, tileRect.center.dy));
      await tester.pumpAndSettle();
      final settings = ProviderScope.containerOf(
        tester.element(find.byType(SettingsPage)),
      );
      expect(settings.read(settingsProvider).restSoundEnabled, isFalse);
      expect(
        tester
            .widgetList<AnimatedCrossFade>(find.byType(AnimatedCrossFade))
            .first
            .crossFadeState,
        CrossFadeState.showSecond,
      );
    },
  );

  testWidgets('ошибка стирания данных не показывает успех', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(preferences),
          exportRepositoryProvider.overrideWithValue(
            _FailingEraseRepository(db),
          ),
        ],
        child: MaterialApp(
          home: NotebookScope(
            goTo: (_) {},
            goBack: () {},
            flipCurrentPage: (_) {},
            child: const Material(child: SettingsPage()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Стереть все данные'));
    await tester.tap(find.text('Стереть все данные'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Стереть'));
    await tester.pumpAndSettle();

    expect(find.text('Не удалось стереть данные'), findsOneWidget);
    expect(find.text('Данные не удалены. Попробуйте ещё раз.'), findsOneWidget);
    expect(find.text('Готово'), findsNothing);
  });

  testWidgets('сбой запроса разрешения не считается отказом пользователя', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(preferences),
          notificationServiceProvider.overrideWithValue(
            _FailingNotificationService(),
          ),
        ],
        child: MaterialApp(
          home: NotebookScope(
            goTo: (_) {},
            goBack: () {},
            flipCurrentPage: (_) {},
            child: const Material(child: SettingsPage()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final reminderLabel = find.text('Напоминать о тренировке');
    await tester.ensureVisible(reminderLabel);
    final reminderTile = find
        .ancestor(of: reminderLabel, matching: find.byType(NotebookSwitchTile))
        .first;
    final tileRect = tester.getRect(reminderTile);
    await tester.tapAt(Offset(tileRect.right - 25, tileRect.center.dy));
    await tester.pumpAndSettle();

    expect(find.text('Не удалось включить напоминания'), findsOneWidget);
    expect(find.text('Нет разрешения'), findsNothing);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(SettingsPage)),
    );
    expect(container.read(settingsProvider).remindersEnabled, isFalse);
  });

  testWidgets('сбой предпрослушивания звука виден пользователю', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(preferences),
          soundPlayerProvider.overrideWithValue(_FailingSoundPlayer()),
        ],
        child: MaterialApp(
          home: NotebookScope(
            goTo: (_) {},
            goBack: () {},
            flipCurrentPage: (_) {},
            child: const Material(child: SettingsPage()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Мелодия'));
    await tester.tap(find.text('Мелодия'));
    await tester.pumpAndSettle();
    final previewButton = find.byIcon(Icons.volume_up_outlined).first;
    await tester.ensureVisible(previewButton);
    await tester.tap(previewButton);
    await tester.pumpAndSettle();

    expect(find.text('Не удалось воспроизвести звук'), findsOneWidget);
    expect(
      find.text('Проверьте выбранный звуковой файл и попробуйте ещё раз.'),
      findsOneWidget,
    );
  });
}

class _FailingEraseRepository extends ExportRepository {
  _FailingEraseRepository(super.db);

  @override
  Future<void> eraseAll() async {
    throw StateError('database write failed');
  }
}

class _FailingNotificationService extends NotificationService {
  @override
  Future<bool> requestPermission() async {
    throw StateError('platform request failed');
  }
}

class _FailingSoundPlayer extends SoundPlayer {
  @override
  Future<void> play(RestSound sound) async {
    throw StateError('audio playback failed');
  }
}
