import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vidric/widgets/sequential_shifter_widget.dart';

void main() {
  group('SequentialShifterWidget Tests', () {
    testWidgets('renders active gear and triggers shift up and shift down pulses', (WidgetTester tester) async {
      String activeGear = 'N';
      int? triggeredVjoy;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                return SequentialShifterWidget(
                  activeGear: activeGear,
                  onShift: (newGear, vjoyBtn) {
                    setState(() {
                      activeGear = newGear;
                      triggeredVjoy = vjoyBtn;
                    });
                  },
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Initial gear should be N
      expect(find.text('N'), findsOneWidget);
      expect(find.text('SEQUENTIAL'), findsOneWidget);
      expect(find.text('SHIFT UP'), findsOneWidget);
      expect(find.text('SHIFT DOWN'), findsOneWidget);

      // Tap SHIFT UP -> Should go to 1 and trigger vJoy Button 10
      await tester.tap(find.text('SHIFT UP'));
      await tester.pumpAndSettle();

      expect(activeGear, '1');
      expect(triggeredVjoy, 10);
      expect(find.text('1'), findsOneWidget);

      // Tap SHIFT UP again -> Should go to 2
      await tester.tap(find.text('SHIFT UP'));
      await tester.pumpAndSettle();

      expect(activeGear, '2');
      expect(triggeredVjoy, 10);

      // Tap SHIFT DOWN -> Should go back to 1 and trigger vJoy Button 11
      await tester.tap(find.text('SHIFT DOWN'));
      await tester.pumpAndSettle();

      expect(activeGear, '1');
      expect(triggeredVjoy, 11);

      // Tap SHIFT DOWN -> Should go to N
      await tester.tap(find.text('SHIFT DOWN'));
      await tester.pumpAndSettle();

      expect(activeGear, 'N');
      expect(triggeredVjoy, 11);

      // Tap SHIFT DOWN -> Should go to R
      await tester.tap(find.text('SHIFT DOWN'));
      await tester.pumpAndSettle();

      expect(activeGear, 'R');
      expect(triggeredVjoy, 11);

      // Tap SHIFT DOWN when already at R -> Must still pulse vJoy Button 11!
      triggeredVjoy = null;
      await tester.tap(find.text('SHIFT DOWN'));
      await tester.pumpAndSettle();

      expect(activeGear, 'R');
      expect(triggeredVjoy, 11);
    });
  });
}
