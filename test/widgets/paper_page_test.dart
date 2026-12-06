import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podhod/core/theme/app_metrics.dart';
import 'package:podhod/core/widgets/paper_page.dart';

void main() {
  test('default paper page padding is centralized and keeps the left margin', () {
    const page = PaperPage(child: SizedBox());
    expect(
      page.padding,
      const EdgeInsets.fromLTRB(
        AppMetrics.pageLeftInset,
        AppMetrics.pageEdgeInset,
        AppMetrics.pageEdgeInset,
        AppMetrics.pageEdgeInset,
      ),
    );
  });

  group('ruleLineYs', () {
    test('без прокрутки линии начинаются от поля страницы', () {
      final ys = ruleLineYs(height: 140, scrollOffset: 0);
      expect(ys, [36, 64, 92, 120]);
    });

    test('при прокрутке линии едут вверх вместе с содержимым', () {
      expect(ruleLineYs(height: 100, scrollOffset: 10), [26, 54, 82]);
    });

    test('линия, ушедшая за верхний край, заменяется следующей', () {
      // На 40 пикселей вверх первая линия уехала за край.
      expect(ruleLineYs(height: 60, scrollOffset: 40), [24, 52]);
      // На 50 следующая линия находится на 14 пикселях.
      expect(ruleLineYs(height: 60, scrollOffset: 50), [14, 42]);
      // на ровно целое число строк рисунок повторяется
      expect(
        ruleLineYs(height: 100, scrollOffset: 68),
        ruleLineYs(height: 100, scrollOffset: 40),
      );
    });

    test('растяжка вниз (отрицательное смещение) сдвигает линии вниз', () {
      expect(ruleLineYs(height: 100, scrollOffset: -10), [46, 74]);
    });
  });

  testWidgets('прокрутка внутри страницы передаётся линейке', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: PaperPage(
          child: SingleChildScrollView(child: SizedBox(height: 2000)),
        ),
      ),
    );
    final state = tester.state<PaperPageState>(find.byType(PaperPage));
    expect(state.scrollOffset, 0);

    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -120),
    );
    await tester.pump();
    expect(state.scrollOffset, greaterThan(0));
  });

  testWidgets('свайп по левому полю прокручивает содержимое', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: PaperPage(
          child: SingleChildScrollView(child: SizedBox(height: 2000)),
        ),
      ),
    );
    final state = tester.state<PaperPageState>(find.byType(PaperPage));
    final leftMargin =
        tester.getTopLeft(find.byType(PaperPage)) + const Offset(20, 200);

    await tester.dragFrom(leftMargin, const Offset(0, -120));
    await tester.pump();
    expect(state.scrollOffset, greaterThan(0));

    await tester.dragFrom(leftMargin, const Offset(0, 60));
    await tester.pump();
    expect(state.scrollOffset, lessThan(120));
  });

  testWidgets('у верхнего края весь лист смещается вниз целиком', (
    tester,
  ) async {
    var pullOffset = 0.0;
    await tester.pumpWidget(
      MaterialApp(
        home: PaperPage(
          onPullOffsetChanged: (offset) => pullOffset = offset,
          child: SingleChildScrollView(child: SizedBox(height: 2000)),
        ),
      ),
    );
    final state = tester.state<PaperPageState>(find.byType(PaperPage));

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(PaperPage)),
    );
    await gesture.moveBy(const Offset(0, 80));
    await tester.pump();
    expect(state.scrollOffset, 0);
    expect(pullOffset, greaterThan(0));
    await gesture.moveBy(const Offset(0, -80));
    await tester.pump();
    expect(state.scrollOffset, 0);
    expect(pullOffset, 0);
    await gesture.moveBy(const Offset(0, -80));
    await tester.pump();
    expect(state.scrollOffset, 0);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(state.scrollOffset, 0);
    expect(pullOffset, 0);
  });

  testWidgets('горизонтальное движение не тянет страницу вниз', (tester) async {
    var pullOffset = 0.0;
    await tester.pumpWidget(
      MaterialApp(
        home: PaperPage(
          onPullOffsetChanged: (offset) => pullOffset = offset,
          child: SingleChildScrollView(child: SizedBox(height: 2000)),
        ),
      ),
    );

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(PaperPage)),
    );
    await gesture.moveBy(const Offset(100, 20));
    await tester.pump();

    expect(pullOffset, 0);
    await gesture.up();
    await tester.pumpAndSettle();
  });
}
