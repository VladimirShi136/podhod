import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podhod/core/theme/app_colors.dart';
import 'package:podhod/core/widgets/notebook_widgets.dart';

void main() {
  testWidgets('circle action buttons preserve their configured surface', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: NotebookCircleButton(
          icon: Icons.add,
          tooltip: 'Добавить',
          onPressed: () => taps++,
        ),
      ),
    );

    final button = find.byType(NotebookCircleButton);
    final surface = find.descendant(
      of: button,
      matching: find.byType(Material),
    );
    expect(tester.widget<Material>(surface).color, Colors.transparent);
    await tester.tap(button);
    expect(taps, 1);
  });

  testWidgets('ink circle button uses the shared paper and ink style', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: NotebookCircleButton.ink(
          label: '+15',
          tooltip: 'Плюс 15 секунд',
          onPressed: () {},
          color: AppColors.red,
        ),
      ),
    );

    final surface = find.descendant(
      of: find.byType(NotebookCircleButton),
      matching: find.byType(Material),
    );
    final material = tester.widget<Material>(surface);
    expect(material.color, AppColors.paper);
    expect(material.shape, isA<CircleBorder>());
  });
}
