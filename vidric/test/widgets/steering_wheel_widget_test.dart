import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vidric/widgets/steering_wheel_widget.dart';

void main() {
  group('SteeringWheelWidget Tests', () {
    testWidgets('renders steering wheel without degree badge by default', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: SteeringWheelWidget(
                size: 200,
                maxAngleDegrees: 90.0,
              ),
            ),
          ),
        ),
      );

      // Verify the 0° CENTER badge and sound icon are not displayed
      expect(find.text('0° CENTER'), findsNothing);
      expect(find.byIcon(Icons.volume_up_rounded), findsNothing);
    });

    testWidgets('renders degree badge when showDegreeBadge is true', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: SteeringWheelWidget(
                size: 200,
                maxAngleDegrees: 90.0,
                showDegreeBadge: true,
              ),
            ),
          ),
        ),
      );

      // Verify the 0° CENTER badge is displayed when enabled
      expect(find.text('0° CENTER'), findsOneWidget);
      expect(find.byIcon(Icons.volume_up_rounded), findsNothing);
    });

    testWidgets('horn tap invokes onHornPressed and onHornReleased callbacks', (WidgetTester tester) async {
      bool hornPressed = false;
      bool hornReleased = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SteeringWheelWidget(
                size: 200,
                onHornPressed: () {
                  hornPressed = true;
                },
                onHornReleased: () {
                  hornReleased = true;
                },
              ),
            ),
          ),
        ),
      );

      final wheelCenter = tester.getCenter(find.byType(SteeringWheelWidget));
      final gesture = await tester.startGesture(wheelCenter);
      await tester.pump();
      expect(hornPressed, isTrue);
      expect(hornReleased, isFalse);

      await gesture.up();
      await tester.pump();
      expect(hornReleased, isTrue);
    });

    testWidgets('rotational drag updates steering angle and triggers callback', (WidgetTester tester) async {
      double lastNormalizedAngle = 0.0;
      double lastDegree = 0.0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SteeringWheelWidget(
                size: 200,
                maxAngleDegrees: 90.0,
                autoSpringReturn: false,
                onAngleChanged: (val) {
                  lastNormalizedAngle = val;
                },
                onRawDegreeChanged: (deg) {
                  lastDegree = deg;
                },
              ),
            ),
          ),
        ),
      );

      // Wheel center is at center of widget box
      final wheelCenter = tester.getCenter(find.byType(SteeringWheelWidget));
      
      // Drag along right rim downward (clockwise rotation = turning right)
      final startPos = Offset(wheelCenter.dx + 80, wheelCenter.dy);
      final dragGesture = await tester.startGesture(startPos);
      await tester.pump();

      await dragGesture.moveTo(Offset(wheelCenter.dx + 50, wheelCenter.dy + 60));
      await tester.pump();
      await dragGesture.up();
      await tester.pump();

      // Steering angle should have updated to positive (right)
      expect(lastNormalizedAngle, greaterThan(0.0));
      expect(lastDegree, greaterThan(0.0));
    });

    testWidgets('spring-return smoothly returns wheel angle to zero on release', (WidgetTester tester) async {
      double currentNormalized = 0.0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SteeringWheelWidget(
                size: 200,
                maxAngleDegrees: 90.0,
                autoSpringReturn: true,
                showDegreeBadge: true,
                springDuration: const Duration(milliseconds: 200),
                onAngleChanged: (val) {
                  currentNormalized = val;
                },
              ),
            ),
          ),
        ),
      );

      final wheelCenter = tester.getCenter(find.byType(SteeringWheelWidget));
      final startPos = Offset(wheelCenter.dx + 80, wheelCenter.dy);
      final dragGesture = await tester.startGesture(startPos);
      await tester.pump();

      // Drag clockwise
      await dragGesture.moveTo(Offset(wheelCenter.dx + 50, wheelCenter.dy + 60));
      await tester.pump();
      expect(currentNormalized, greaterThan(0.0));

      // Release finger
      await dragGesture.up();
      await tester.pump(); // Start spring animation

      // Advance clock past spring animation duration
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pumpAndSettle();

      // Should be returned to 0.0 center
      expect(currentNormalized.abs(), lessThan(0.01));
      expect(find.text('0° CENTER'), findsOneWidget);
    });

    testWidgets('supports large rotation angles up to maxAngleDegrees (e.g. 450.0 degrees)', (WidgetTester tester) async {
      double lastNormalized = 0.0;
      double lastDegrees = 0.0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SteeringWheelWidget(
                size: 200,
                maxAngleDegrees: 450.0,
                autoSpringReturn: false,
                onAngleChanged: (val) => lastNormalized = val,
                onRawDegreeChanged: (deg) => lastDegrees = deg,
              ),
            ),
          ),
        ),
      );

      final wheelCenter = tester.getCenter(find.byType(SteeringWheelWidget));
      const radius = 70.0;

      // Start drag at 3 o'clock (0 rad relative to center)
      final gesture = await tester.startGesture(Offset(wheelCenter.dx + radius, wheelCenter.dy));
      await tester.pump();

      // Complete more than 1 full rotation clockwise (multiple steps around circle)
      for (double deg = 30; deg <= 360; deg += 30) {
        final rad = deg * (math.pi / 180.0);
        await gesture.moveTo(Offset(
          wheelCenter.dx + radius * math.cos(rad),
          wheelCenter.dy + radius * math.sin(rad),
        ));
        await tester.pump();
      }

      // After 360 degrees clockwise rotation:
      expect(lastDegrees, greaterThan(300.0));
      expect(lastNormalized, greaterThan(0.6)); // 360 / 450 = 0.8

      await gesture.up();
      await tester.pump();
    });

    testWidgets('didUpdateWidget clamps angle if maxAngleDegrees is reduced', (WidgetTester tester) async {
      double lastDegrees = 0.0;

      Widget buildWidget(double maxAngle) {
        return MaterialApp(
          home: Scaffold(
            body: Center(
              child: SteeringWheelWidget(
                size: 200,
                maxAngleDegrees: maxAngle,
                autoSpringReturn: false,
                onRawDegreeChanged: (deg) => lastDegrees = deg,
              ),
            ),
          ),
        );
      }

      await tester.pumpWidget(buildWidget(450.0));

      final wheelCenter = tester.getCenter(find.byType(SteeringWheelWidget));
      const radius = 70.0;

      final gesture = await tester.startGesture(Offset(wheelCenter.dx + radius, wheelCenter.dy));
      await tester.pump();

      // Drag to 180 degrees
      for (double deg = 30; deg <= 180; deg += 30) {
        final rad = deg * (math.pi / 180.0);
        await gesture.moveTo(Offset(
          wheelCenter.dx + radius * math.cos(rad),
          wheelCenter.dy + radius * math.sin(rad),
        ));
        await tester.pump();
      }
      await gesture.up();
      await tester.pump();

      expect(lastDegrees, greaterThan(150.0));

      // Rebuild with smaller maxAngleDegrees: 90.0
      await tester.pumpWidget(buildWidget(90.0));
      await tester.pump();

      // Angle should be clamped to 90.0
      expect(lastDegrees, closeTo(90.0, 0.01));
    });
  });
}

