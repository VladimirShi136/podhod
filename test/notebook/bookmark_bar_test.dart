import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podhod/notebook/bookmark_bar.dart';

void main() {
  const tabs = [
    BookmarkTab(
      label: 'Сегодня',
      icon: Icons.edit_note,
      pageIndex: 0,
      color: Color(0xFFE8B84A),
    ),
    BookmarkTab(
      label: 'Календарь',
      icon: Icons.calendar_month,
      pageIndex: 1,
      color: Color(0xFFC8553D),
    ),
    BookmarkTab(
      label: 'Прогресс',
      icon: Icons.bar_chart,
      pageIndex: 2,
      color: Color(0xFF4F7F5B),
    ),
  ];

  testWidgets('у каждой активной закладки подпись и иконка чёрные', (
    tester,
  ) async {
    for (final tab in tabs) {
      await tester.pumpWidget(
        MaterialApp(
          home: SizedBox(
            width: 360,
            height: 80,
            child: BookmarkBar(
              tabs: tabs,
              activeIndex: tab.pageIndex,
              onTap: (_) {},
            ),
          ),
        ),
      );

      expect(tester.widget<Icon>(find.byIcon(tab.icon)).color, Colors.black);
      expect(
        tester.widget<Text>(find.text(tab.label)).style!.color,
        Colors.black,
      );
    }
  });
}
