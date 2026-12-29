import 'dart:ui' show Size;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cozy_repair/main.dart';
import 'package:cozy_repair/models/repair_levels.dart';
import 'package:cozy_repair/models/repair_state.dart';

void main() {
  testWidgets('CozyRepairApp renders HUD and tool dock', (WidgetTester tester) async {
    await tester.pumpWidget(const CozyRepairApp());

    expect(find.text('LVL 1: RADIO'), findsOneWidget);
    expect(find.text('\$20'), findsOneWidget);
    expect(find.byTooltip('Screwdriver'), findsOneWidget);
    expect(find.byTooltip('Brush'), findsOneWidget);
    expect(find.byTooltip('Multimeter'), findsOneWidget);
    expect(find.byTooltip('Fix / Snap'), findsOneWidget);
    expect(find.byIcon(Icons.power_settings_new_rounded), findsOneWidget);

    // Tapping power switch before fixing spring should trip 1 strike
    await tester.tap(find.byIcon(Icons.power_settings_new_rounded));
    await tester.pump();
    expect(find.text('⚡ SHORT! Loose spring!'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1200));
  });

  testWidgets('CozyRepairApp renders cleanly in mobile portrait (390x844)', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const CozyRepairApp());
    expect(find.text('LVL 1: RADIO'), findsOneWidget);
    expect(find.byIcon(Icons.power_settings_new_rounded), findsOneWidget);
    expect(find.byTooltip('Screwdriver'), findsOneWidget);
  });

  test('RepairGameState calculates 1, 2, and 3 stars accurately', () {
    final s = RepairGameState();
    expect(s.earnedStars, 0);

    // Fixed & powered on with a strike -> 1 star
    s.springFixed = true;
    s.poweredOn = true;
    s.strikes = 1;
    expect(s.earnedStars, 1);

    // 0 strikes & budget >= 15 -> 2 stars
    s.strikes = 0;
    expect(s.earnedStars, 2);

    // Clean + tuned to 104.5 + closed & all screws in -> 3 stars
    for (final d in s.dustSpots) {
      d.cleanProgress = 1.0;
    }
    s.tunedStation = true;
    s.caseOpen = false;
    s.screwsRemoved = [false, false, false, false];
    expect(s.earnedStars, 3);
  });

  test('All 11 repair levels are configured and load cleanly', () {
    expect(repairLevels.length, 11);
    final s = RepairGameState();
    for (var i = 0; i < repairLevels.length; i++) {
      s.reset(levelIndex: i);
      expect(s.level.number, i + 1);
      expect(s.budget, s.level.startingBudget);
      expect(s.dustSpots.length, s.level.dustOffsets.length);
      expect(s.level.isDialLocked(s.level.targetDial), isTrue);
    }
  });
}
