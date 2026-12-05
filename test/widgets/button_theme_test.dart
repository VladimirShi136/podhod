import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podhod/core/theme/app_colors.dart';
import 'package:podhod/core/theme/app_theme.dart';

void main() {
  testWidgets('обычные текстовые и иконные кнопки непрозрачны', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: Row(
            children: [
              TextButton(onPressed: () {}, child: const Text('Текст')),
              IconButton(onPressed: () {}, icon: const Icon(Icons.close)),
            ],
          ),
        ),
      ),
    );

    final textButtonMaterial = find.descendant(
      of: find.byType(TextButton),
      matching: find.byType(Material),
    );
    final iconButtonMaterial = find.descendant(
      of: find.byType(IconButton),
      matching: find.byType(Material),
    );

    expect(
      tester.widget<Material>(textButtonMaterial.first).color,
      AppColors.paper,
    );
    expect(
      tester.widget<Material>(iconButtonMaterial.first).color,
      AppColors.paper,
    );
  });
}
