import 'package:flutter/material.dart';

/// Shared spacing and layout dimensions used across notebook pages and sheets.
abstract final class AppMetrics {
  static const double space1 = 1;
  static const double space2 = 2;
  static const double space3 = 3;
  static const double space4 = 4;
  static const double space6 = 6;
  static const double space8 = 8;
  static const double space10 = 10;
  static const double space12 = 12;
  static const double space14 = 14;
  static const double space16 = 16;
  static const double space18 = 18;
  static const double space20 = 20;
  static const double space24 = 24;
  static const double space32 = 32;
  static const double space40 = 40;
  static const double space80 = 80;
  static const double space120 = 120;

  static const double notebookLine = 28;
  static const double notebookCell = notebookLine;
  static const double paperMarginX = 54;
  static const double pageLeftInset = paperMarginX + space12;
  static const double pageEdgeInset = space8;
  static const double firstRuleLineY = pageEdgeInset + notebookLine;

  static const double bookFrameInset = space8;
  static const double sheetSideInset = space20;
  static const double sheetBottomInset = space16;
  static const double dialogHorizontalInset = space20;
  static const double dialogVerticalInset = space24;
  static const double notebookSheetContentTopInset = notebookCell;

  static const double pageHeaderButtonSize = 38;
  static const double pageHeaderButtonIconSize = 22;
  static const double pageHeaderButtonOffset = -5;
  static const double calendarDaySize = 40;
  static const double calendarTrailingInset = space8;
  static const double calendarNavButtonSize = calendarDaySize;
  static const double calendarDayVerticalOffset = -12;
  static const double calendarMarkerOffset = space2;
  static const double calendarUnderlineOffset = 1.5;
  static const double calendarUnderlineThickness = space2;
  static const double datePickerRowHeight = 44;
  static const double datePickerDaySize = 36;
  static const double datePickerNavigationIconSize = 30;
  static const double loadingTopInset = space40;
  static const double restTimerVerticalOffset = -space8;
  static const double compactVisualDensity = -4;
  static const double checkboxTapSize = space32;
  static const double checkboxSize = space24;
  static const double todayStreakMaxWidth = 150;
  static const double exerciseSummaryMaxWidth = 92;
  static const double shortPlaceholderHeight = 80;
  static const double tallPlaceholderHeight = 120;
  static const double notebookButtonHeight = 2 * notebookLine;

  static const double bookmarkActivePeek = 54;
  static const double bookmarkInactivePeek = 42;
  static const double bookmarkBottomGap = space6;
  static const double bookmarkHiddenPart = space24;
  static const double bookmarkSidePadding = space14;
  static const double bookmarkTabGap = space3;
  static const double bookmarkContentGap = space1;
  static const double bookmarkBarHeight = bookmarkActivePeek + bookmarkBottomGap;

  static const double notebookSheetGridCell = notebookCell;

  static const BorderRadius bookRadius = BorderRadius.only(
    topLeft: Radius.circular(6),
    bottomLeft: Radius.circular(6),
    topRight: Radius.circular(22),
    bottomRight: Radius.circular(22),
  );
}
