import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podhod/core/theme/app_metrics.dart';
import 'package:podhod/core/widgets/notebook_widgets.dart';
import 'package:podhod/features/settings/app_settings.dart';
import 'package:podhod/features/settings/settings_page.dart';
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
}
