import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vidric/widgets/nav_cluster_widget.dart';

void main() {
  group('NavClusterWidget Tests', () {
    testWidgets('renders gamepad buttons and triggers tap callbacks', (WidgetTester tester) async {
      bool aPressed = false;
      bool lbPressed = false;
      int? changedBtn;
      bool? changedState;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: NavClusterWidget(
                onAPressed: () {
                  aPressed = true;
                },
                onLBPressed: () {
                  lbPressed = true;
                },
                onButtonChanged: (id, state) {
                  changedBtn = id;
                  changedState = state;
                },
              ),
            ),
          ),
        ),
      );

      // Verify gamepad buttons exist
      expect(find.text('A'), findsOneWidget);
      expect(find.text('B'), findsOneWidget);
      expect(find.text('X'), findsOneWidget);
      expect(find.text('Y'), findsOneWidget);
      expect(find.text('LB'), findsOneWidget);
      expect(find.text('RB'), findsOneWidget);

      await tester.tap(find.text('A'));
      await tester.pump();
      expect(aPressed, isTrue);
      expect(changedBtn, equals(1));
      expect(changedState, isTrue);

      await tester.tap(find.text('LB'));
      await tester.pump();
      expect(lbPressed, isTrue);
      expect(changedBtn, equals(5));
      expect(changedState, isTrue);

      // Wait for release timers to settle
      await tester.pumpAndSettle();
    });
  });
}
