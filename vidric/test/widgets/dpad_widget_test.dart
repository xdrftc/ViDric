import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vidric/widgets/dpad_widget.dart';

void main() {
  group('DPadWidget Tests', () {
    testWidgets('renders all 4 directional arrow buttons and triggers callbacks', (WidgetTester tester) async {
      int? lastButtonId;
      bool? lastState;
      bool upPressed = false;
      bool downPressed = false;
      bool leftPressed = false;
      bool rightPressed = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: DPadWidget(
                onButtonChanged: (id, state) {
                  lastButtonId = id;
                  lastState = state;
                },
                onUpPressed: () => upPressed = true,
                onDownPressed: () => downPressed = true,
                onLeftPressed: () => leftPressed = true,
                onRightPressed: () => rightPressed = true,
              ),
            ),
          ),
        ),
      );

      // Verify all 4 directional icons exist
      expect(find.byIcon(Icons.keyboard_arrow_up_rounded), findsOneWidget);
      expect(find.byIcon(Icons.keyboard_arrow_down_rounded), findsOneWidget);
      expect(find.byIcon(Icons.keyboard_arrow_left_rounded), findsOneWidget);
      expect(find.byIcon(Icons.keyboard_arrow_right_rounded), findsOneWidget);

      // Tap UP (Button 24)
      await tester.tap(find.byIcon(Icons.keyboard_arrow_up_rounded));
      await tester.pump();
      expect(upPressed, isTrue);
      expect(lastButtonId, equals(24));
      expect(lastState, isTrue);

      // Tap DOWN (Button 25)
      await tester.tap(find.byIcon(Icons.keyboard_arrow_down_rounded));
      await tester.pump();
      expect(downPressed, isTrue);
      expect(lastButtonId, equals(25));
      expect(lastState, isTrue);

      // Tap LEFT (Button 26)
      await tester.tap(find.byIcon(Icons.keyboard_arrow_left_rounded));
      await tester.pump();
      expect(leftPressed, isTrue);
      expect(lastButtonId, equals(26));
      expect(lastState, isTrue);

      // Tap RIGHT (Button 27)
      await tester.tap(find.byIcon(Icons.keyboard_arrow_right_rounded));
      await tester.pump();
      expect(rightPressed, isTrue);
      expect(lastButtonId, equals(27));
      expect(lastState, isTrue);

      // Settle any release timers
      await tester.pumpAndSettle();
    });
  });
}

