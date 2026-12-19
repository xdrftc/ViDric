import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vidric/models/app_settings.dart';
import 'package:vidric/models/custom_button_model.dart';
import 'package:vidric/services/custom_button_service.dart';
import 'package:vidric/services/settings_service.dart';
import 'package:vidric/widgets/dynamic_button_layer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    SettingsService.instance.settings.value = const AppSettings();
    CustomButtonService.resetInstance();
    await CustomButtonService.instance.init();
  });

  group('DynamicButtonLayer Widget Tests', () {
    testWidgets('renders preset buttons and triggers toggle callback', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      int? triggeredVjoy;
      bool? isPressedState;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DynamicButtonLayer(
              onButtonStateChanged: (vjoy, isPressed) {
                triggeredVjoy = vjoy;
                isPressedState = isPressed;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify preset buttons exist
      expect(find.text('LIGHTS'), findsOneWidget);
      expect(find.text('HAZARD'), findsOneWidget);
      expect(find.text('WIPER'), findsOneWidget);

      // Tap LIGHTS toggle button (vJoy 12)
      await tester.tap(find.text('LIGHTS'));
      await tester.pumpAndSettle();

      expect(triggeredVjoy, 12);
      expect(isPressedState, true);
      expect(CustomButtonService.instance.isButtonToggled(12), true);

      // Tap LIGHTS again to turn off
      await tester.tap(find.text('LIGHTS'));
      await tester.pumpAndSettle();

      expect(triggeredVjoy, 12);
      expect(isPressedState, false);
      expect(CustomButtonService.instance.isButtonToggled(12), false);
    });

    testWidgets('shows edit toolbar and enables dragging when edit mode is active', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      CustomButtonService.instance.toggleEditMode(true);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DynamicButtonLayer(
              onButtonStateChanged: (_, _) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify Edit Toolbar
      expect(find.text('EDIT MODE: DRAG & DROP'), findsOneWidget);
      expect(find.text('TAMBAH (+)'), findsOneWidget);
      expect(find.text('GRID: ON'), findsOneWidget);
      expect(find.text('SELESAI'), findsOneWidget);

      // Toggle Grid
      await tester.tap(find.text('GRID: ON'));
      await tester.pumpAndSettle();
      expect(find.text('GRID: OFF'), findsOneWidget);

      // Tap SELESAI to exit Edit Mode
      await tester.tap(find.text('SELESAI'));
      await tester.pumpAndSettle();

      expect(CustomButtonService.instance.editMode, false);
    });

    testWidgets('momentary button holds active pulse for minimum 150ms even on rapid tap', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      // Add a momentary button
      const momentaryBtn = CustomButtonModel(
        id: 'btn_momentary_test',
        label: 'NITRO',
        vjoyButton: 15,
        triggerMode: ButtonTriggerMode.momentary,
        iconKey: 'flash',
        normalizedX: 0.5,
        normalizedY: 0.5,
      );
      await CustomButtonService.instance.addButton(momentaryBtn);

      final stateHistory = <bool>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DynamicButtonLayer(
              onButtonStateChanged: (vjoy, isPressed) {
                if (vjoy == 15) {
                  stateHistory.add(isPressed);
                }
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('NITRO'), findsOneWidget);

      // Rapid tap (down and up immediately)
      await tester.tap(find.text('NITRO'));
      await tester.pump(const Duration(milliseconds: 20));

      // At 20ms, button must still be active (true) due to 150ms minimum hold
      expect(stateHistory.last, true);

      // Advance time past 150ms
      await tester.pump(const Duration(milliseconds: 140));
      await tester.pumpAndSettle();

      // Now it must be released (false)
      expect(stateHistory.last, false);
      expect(stateHistory, [true, false]);
    });
  });
}
