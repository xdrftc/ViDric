import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vidric/models/layout_profile.dart';
import 'package:vidric/screens/controller_screen.dart';
import 'package:vidric/widgets/artificial_horizon_gauge_widget.dart';
import 'package:vidric/widgets/dpad_widget.dart';
import 'package:vidric/widgets/sequential_shifter_widget.dart';
import 'package:vidric/widgets/steering_wheel_widget.dart';
import 'package:vidric/services/custom_button_service.dart';
import 'package:vidric/services/settings_service.dart';
import 'package:vidric/services/tilt_sensor_service.dart';
import 'package:vidric/services/udp_service.dart';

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
      expect(find.text('D-PAD'), findsNothing);
      expect(find.text('TOMBOL BAWAH'), findsNothing);
      expect(find.text('PEDAL REM'), findsNothing);
      expect(find.text('PEDAL GAS'), findsNothing);
      expect(find.text('FREE LOOK CAM'), findsNothing);

      // Tap the LAYOUT button to enter Edit Mode
      await tester.tap(find.text('LAYOUT'));
      await tester.pumpAndSettle();

      // Edit Mode banner and buttons should be visible
      expect(find.text('EDITING'), findsOneWidget);
      expect(find.text('EDIT MODE: DRAG & DROP'), findsOneWidget);
      expect(find.text('RESET POSISI'), findsOneWidget);
      expect(find.text('SELESAI'), findsOneWidget);

      // Verify caption badges on cockpit controls are removed for a clean UI
      expect(find.text('SETIR'), findsNothing);
      expect(find.text('SHIFTER'), findsNothing);
      expect(find.text('HANDBRAKE'), findsNothing);
      expect(find.text('D-PAD'), findsNothing);
      expect(find.text('TOMBOL BAWAH'), findsNothing);
      expect(find.text('PEDAL REM'), findsNothing);
      expect(find.text('PEDAL GAS'), findsNothing);
      expect(find.text('FREE LOOK CAM'), findsNothing);

      // Verify scale percentage indicators exist on element controls
      expect(find.text('100%'), findsWidgets);

      // Drag SETIR element by 60 pixels right and 40 pixels down
      final initialSteeringX = CustomButtonService.instance.current.elementPositions['steering']?.normalizedX ?? 0.0;
      final setirFinder = find.byType(SteeringWheelWidget);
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

    testWidgets('DPad triggers vJoy buttons 24, 25, 26, 27', (WidgetTester tester) async {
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

      // Test D-Pad UP (24)
      final dpadUp = find.descendant(
        of: find.byType(DPadWidget),
        matching: find.byIcon(Icons.keyboard_arrow_up_rounded),
      );
      expect(dpadUp, findsOneWidget);
      final upGesture = await tester.startGesture(tester.getCenter(dpadUp));
      await tester.pump();
      expect(UdpService.instance.packetProvider!().buttons.contains(24), isTrue);
      await upGesture.up();
      await tester.pump(const Duration(milliseconds: 250));
      expect(UdpService.instance.packetProvider!().buttons.contains(24), isFalse);

      // Test D-Pad DOWN (25)
      final dpadDown = find.descendant(
        of: find.byType(DPadWidget),
        matching: find.byIcon(Icons.keyboard_arrow_down_rounded),
      );
      expect(dpadDown, findsOneWidget);
      final downGesture = await tester.startGesture(tester.getCenter(dpadDown));
      await tester.pump();
      expect(UdpService.instance.packetProvider!().buttons.contains(25), isTrue);
      await downGesture.up();
      await tester.pump(const Duration(milliseconds: 250));
      expect(UdpService.instance.packetProvider!().buttons.contains(25), isFalse);

      // Test D-Pad LEFT (26)
      final dpadLeft = find.descendant(
        of: find.byType(DPadWidget),
        matching: find.byIcon(Icons.keyboard_arrow_left_rounded),
      );
      expect(dpadLeft, findsOneWidget);
      final leftGesture = await tester.startGesture(tester.getCenter(dpadLeft));
      await tester.pump();
      expect(UdpService.instance.packetProvider!().buttons.contains(26), isTrue);
      await leftGesture.up();
      await tester.pump(const Duration(milliseconds: 250));
      expect(UdpService.instance.packetProvider!().buttons.contains(26), isFalse);

      // Test D-Pad RIGHT (27)
      final dpadRight = find.descendant(
        of: find.byType(DPadWidget),
        matching: find.byIcon(Icons.keyboard_arrow_right_rounded),
      );
      expect(dpadRight, findsOneWidget);
      final rightGesture = await tester.startGesture(tester.getCenter(dpadRight));
      await tester.pump();
      expect(UdpService.instance.packetProvider!().buttons.contains(27), isTrue);
      await rightGesture.up();
      await tester.pump(const Duration(milliseconds: 250));
      expect(UdpService.instance.packetProvider!().buttons.contains(27), isFalse);
    });

    testWidgets('top action buttons (MENU, MAP, CAMERA) trigger vJoy buttons 20, 21, 22', (WidgetTester tester) async {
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

      // Test MENU button (vJoy 20)
      final menuFinder = find.text('MENU');
      expect(menuFinder, findsOneWidget);
      final menuGesture = await tester.startGesture(tester.getCenter(menuFinder));
      await tester.pump();
      expect(UdpService.instance.packetProvider!().buttons.contains(20), isTrue);
      await menuGesture.up();
      await tester.pump();
      // Wait for release pulse timer (200ms)
      await tester.pump(const Duration(milliseconds: 250));
      expect(UdpService.instance.packetProvider!().buttons.contains(20), isFalse);

      // Test MAP button (vJoy 21)
      final mapFinder = find.text('MAP');
      expect(mapFinder, findsOneWidget);
      final mapGesture = await tester.startGesture(tester.getCenter(mapFinder));
      await tester.pump();
      expect(UdpService.instance.packetProvider!().buttons.contains(21), isTrue);
      await mapGesture.up();
      await tester.pump(const Duration(milliseconds: 250));
      expect(UdpService.instance.packetProvider!().buttons.contains(21), isFalse);

      // Test CAMERA button (vJoy 22)
      final cameraFinder = find.text('CAMERA');
      expect(cameraFinder, findsOneWidget);
      final cameraGesture = await tester.startGesture(tester.getCenter(cameraFinder));
      await tester.pump();
      expect(UdpService.instance.packetProvider!().buttons.contains(22), isTrue);
      await cameraGesture.up();
      await tester.pump(const Duration(milliseconds: 250));
      expect(UdpService.instance.packetProvider!().buttons.contains(22), isFalse);
    });

    testWidgets('top right GYRO CAM button toggles Gyro Cam state and updates camera stream', (WidgetTester tester) async {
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

      // Initially GYRO CAM is ACTIVE
      expect(find.text('GYRO CAM : ACTIVE'), findsOneWidget);
      expect(TiltSensorService.instance.isGyroCamActive, isTrue);

      // Tap GYRO CAM button to turn OFF
      await tester.tap(find.text('GYRO CAM : ACTIVE'));
      await tester.pumpAndSettle();

      expect(find.text('GYRO CAM : OFF'), findsOneWidget);
      expect(TiltSensorService.instance.isGyroCamActive, isFalse);

      // Tap GYRO CAM button again to turn back ACTIVE
      await tester.tap(find.text('GYRO CAM : OFF'));
      await tester.pumpAndSettle();

      expect(find.text('GYRO CAM : ACTIVE'), findsOneWidget);
      expect(TiltSensorService.instance.isGyroCamActive, isTrue);
    });

    testWidgets('Tilt Mode: synchronizes Steer Mode features including drag badges, shifter, horn, and layout editing', (WidgetTester tester) async {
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

      // Switch to TILT MODE by tapping the mode toggle pill
      await tester.tap(find.text('STEER MODE'));
      await tester.pumpAndSettle();

      expect(find.text('TILT MODE'), findsOneWidget);
      expect(find.text('RECENTER'), findsOneWidget);

      // Verify Shifter is present in Tilt Mode and can shift gear
      expect(find.text('SHIFTER'), findsNothing); // In play mode, badge is hidden
      expect(find.text('N'), findsOneWidget); // Shifter displays Neutral gear
      final shiftUpFinder = find.descendant(
        of: find.byType(SequentialShifterWidget),
        matching: find.byIcon(Icons.keyboard_arrow_up_rounded),
      );
      await tester.tap(shiftUpFinder);
      await tester.pump();
      expect(find.text('1'), findsOneWidget); // Gear shifts to 1

      // Verify Horn can be triggered from ArtificialHorizon center
      final horizonFinder = find.byIcon(Icons.volume_up_rounded);
      expect(horizonFinder, findsOneWidget);
      final hornGesture = await tester.startGesture(tester.getCenter(horizonFinder));
      await tester.pump();
      expect(UdpService.instance.packetProvider!().buttons.contains(7), isTrue);
      await hornGesture.up();
      await tester.pump();
      expect(UdpService.instance.packetProvider!().buttons.contains(7), isFalse);

      // Tap LAYOUT to enter Edit Mode in Tilt Mode
      await tester.tap(find.text('LAYOUT'));
      await tester.pumpAndSettle();

      // Cockpit element label badges are removed for clean layout UI
      expect(find.text('HORIZON'), findsNothing);
      expect(find.text('SHIFTER'), findsNothing);
      expect(find.text('HANDBRAKE'), findsNothing);
      expect(find.text('D-PAD'), findsNothing);
      expect(find.text('TOMBOL BAWAH'), findsNothing);
      expect(find.text('PEDAL REM'), findsNothing);
      expect(find.text('PEDAL GAS'), findsNothing);
      expect(find.text('FREE LOOK CAM'), findsNothing);

      // Drag HORIZON element
      final initialHorizonX = CustomButtonService.instance.current.elementPositions['horizon']?.normalizedX ?? 0.5;
      await tester.drag(find.byType(ArtificialHorizonGaugeWidget), const Offset(50, 30));
      await tester.pumpAndSettle();
      final updatedHorizonX = CustomButtonService.instance.current.elementPositions['horizon']?.normalizedX ?? 0.5;
      expect(updatedHorizonX, greaterThan(initialHorizonX));

      // Tap RESET POSISI to restore default tilt layout
      await tester.tap(find.text('RESET POSISI'));
      await tester.pumpAndSettle();
      final resetHorizonX = CustomButtonService.instance.current.elementPositions['horizon']?.normalizedX ?? 0.5;
      expect(resetHorizonX, equals(LayoutProfile.defaultTiltElementPositions()['horizon']!.normalizedX));

      // Exit Edit Mode
      await tester.tap(find.text('SELESAI'));
      await tester.pumpAndSettle();
      expect(find.text('LAYOUT'), findsOneWidget);
      expect(find.text('HORIZON'), findsNothing);
    });
  });
}
