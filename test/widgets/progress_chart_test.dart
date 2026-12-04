import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podhod/features/progress/progress_chart.dart';

void main() {
  testWidgets('shows a point value when tapped, not as a fixed axis label', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 280,
              child: ProgressChart(
                points: [ChartPoint('1.12', 12)],
                valueSuffix: ' с',
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.bySemanticsLabel('Значение: 12 с'), findsNothing);
    expect(
      find.bySemanticsLabel('График упражнения. Коснитесь точки для значения.'),
      findsOneWidget,
    );

    final chartSurface = find.descendant(
      of: find.byType(ProgressChart),
      matching: find.byType(GestureDetector),
    );
    final topLeft = tester.getTopLeft(chartSurface);
    final size = tester.getSize(chartSurface);
    await tester.tapAt(topLeft + Offset(size.width / 2, size.height / 2));
    await tester.pump();

    expect(find.bySemanticsLabel('Значение: 12 с'), findsOneWidget);
    semantics.dispose();
  });
}
