import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vidric/screens/controller_screen.dart';
import 'package:vidric/services/custom_button_service.dart';
import 'package:vidric/services/settings_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    SettingsService.instance.resetToDefaults();
    CustomButtonService.resetInstance();
    await CustomButtonService.instance.init();
  });

  group('ControllerScreen Cockpit Drag & Drop Tests', () {
    testWidgets('toggles Edit Mode and renders drag-and-drop label badges for all cockpit controls', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: ControllerScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // In Play Mode, the drag label tags are NOT shown
      expect(find.text('SETIR'), findsNothing);
      expect(find.text('SHIFTER'), findsNothing);
      expect(find.text('HANDBRAKE'), findsNothing);
      expect(find.text('TOMBOL BAWAH'), findsNothing);
      expect(find.text('PEDAL REM'), findsNothing);
      expect(find.text('PEDAL GAS'), findsNothing);

      // Tap the LAYOUT button to enter Edit Mode
      await tester.tap(find.text('LAYOUT'));
      await tester.pumpAndSettle();

      // Edit Mode banner and buttons should be visible
      expect(find.text('EDITING'), findsOneWidget);
      expect(find.text('EDIT MODE: DRAG & DROP'), findsOneWidget);
      expect(find.text('RESET POSISI'), findsOneWidget);
      expect(find.text('SELESAI'), findsOneWidget);

      // Verify all cockpit control drag badges are visible
      expect(find.text('SETIR'), findsOneWidget);
      expect(find.text('SHIFTER'), findsOneWidget);
      expect(find.text('HANDBRAKE'), findsOneWidget);
      expect(find.text('TOMBOL BAWAH'), findsOneWidget);
      expect(find.text('PEDAL REM'), findsOneWidget);
      expect(find.text('PEDAL GAS'), findsOneWidget);

      // Drag SETIR badge by 40 pixels right and down
      final initialSteeringX = CustomButtonService.instance.current.elementPositions['steering']?.normalizedX ?? 0.0;
      final setirFinder = find.text('SETIR');
      await tester.drag(setirFinder, const Offset(60, 40));
      await tester.pumpAndSettle();

      final updatedSteeringX = CustomButtonService.instance.current.elementPositions['steering']?.normalizedX ?? 0.0;
      expect(updatedSteeringX, greaterThan(initialSteeringX));

      // Tap RESET POSISI to restore factory positions
      await tester.tap(find.text('RESET POSISI'));
      await tester.pumpAndSettle();

      final resetSteeringX = CustomButtonService.instance.current.elementPositions['steering']?.normalizedX ?? 0.0;
      expect(resetSteeringX, equals(initialSteeringX));

      // Tap SELESAI to exit Edit Mode
      await tester.tap(find.text('SELESAI'));
      await tester.pumpAndSettle();

      // Badges should disappear and button returns to LAYOUT
      expect(find.text('LAYOUT'), findsOneWidget);
      expect(find.text('SETIR'), findsNothing);
      expect(find.text('SHIFTER'), findsNothing);
    });
  });
}
