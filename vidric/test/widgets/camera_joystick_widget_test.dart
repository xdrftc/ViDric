import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vidric/widgets/camera_joystick_widget.dart';

void main() {
  group('CameraJoystickWidget Tests', () {
    testWidgets('renders camera joystick with guide indicators and knob', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: CameraJoystickWidget(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(CameraJoystickWidget), findsOneWidget);
      expect(find.text('FREE LOOK'), findsNothing);
      expect(find.byIcon(Icons.remove_red_eye_rounded), findsOneWidget);
      expect(find.byIcon(Icons.arrow_drop_up_rounded), findsOneWidget);
      expect(find.byIcon(Icons.arrow_drop_down_rounded), findsOneWidget);
      expect(find.byIcon(Icons.arrow_left_rounded), findsOneWidget);
      expect(find.byIcon(Icons.arrow_right_rounded), findsOneWidget);
    });

    testWidgets('triggers pan updates and spring return to center', (WidgetTester tester) async {
      double latestX = 0.0;
      double latestY = 0.0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: CameraJoystickWidget(
                size: 100.0,
                onChanged: (x, y) {
                  latestX = x;
                  latestY = y;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final center = tester.getCenter(find.byType(CameraJoystickWidget));

      // Drag to the right
      final gesture = await tester.startGesture(center);
      await gesture.moveBy(const Offset(30, 0));
      await tester.pump();

      expect(latestX, greaterThan(0.5));

      // Release: knob springs back to center (0.0, 0.0)
      await gesture.up();
      await tester.pumpAndSettle();

      expect(latestX, equals(0.0));
      expect(latestY, equals(0.0));
    });

    testWidgets('triggers onRecenter callback when tapped', (WidgetTester tester) async {
      bool recentered = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: CameraJoystickWidget(
                onRecenter: () {
                  recentered = true;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(CameraJoystickWidget));
      await tester.pumpAndSettle();

      expect(recentered, isTrue);
    });
  });
}

