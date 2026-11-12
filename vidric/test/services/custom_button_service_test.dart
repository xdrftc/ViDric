import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vidric/models/custom_button_model.dart';
import 'package:vidric/models/layout_profile.dart';
import 'package:vidric/services/custom_button_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CustomButtonService service;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    CustomButtonService.resetInstance();
    service = CustomButtonService.instance;
    await service.init();
  });

  group('CustomButtonService Unit Tests', () {
    test('initializes with default profile and preset buttons', () {
      expect(service.current.id, 'default');
      expect(service.buttons.isNotEmpty, true);
      expect(service.editMode, false);
      expect(service.activeToggleButtons.value, isEmpty);
    });

    test('adds, updates and deletes a custom button', () async {
      const newBtn = CustomButtonModel(
        id: 'btn_nitrous',
        label: 'NITRO',
        vjoyButton: 24,
        triggerMode: ButtonTriggerMode.momentary,
        iconKey: 'flash',
        normalizedX: 0.5,
        normalizedY: 0.5,
      );

      await service.addButton(newBtn);
      expect(service.buttons.any((b) => b.id == 'btn_nitrous'), true);

      // Update position
      await service.updateButtonPosition('btn_nitrous', 0.8, 0.7);
      final updated = service.buttons.firstWhere((b) => b.id == 'btn_nitrous');
      expect(updated.normalizedX, 0.8);
      expect(updated.normalizedY, 0.7);

      // Delete button
      await service.deleteButton('btn_nitrous');
      expect(service.buttons.any((b) => b.id == 'btn_nitrous'), false);
    });

    test('toggles toggle button state and manages active set', () {
      expect(service.isButtonToggled(1), false);

      service.toggleButtonState(1);
      expect(service.isButtonToggled(1), true);
      expect(service.activeToggleButtons.value, contains(1));

      service.toggleButtonState(1);
      expect(service.isButtonToggled(1), false);
      expect(service.activeToggleButtons.value, isNot(contains(1)));
    });

    test('mutually cancels turn signals between SEN-L (15) and SEN-R (16)', () {
      expect(service.isButtonToggled(15), false);
      expect(service.isButtonToggled(16), false);

      // Turn on Sen-L
      final auto1 = service.toggleButtonState(15);
      expect(auto1, isEmpty);
      expect(service.isButtonToggled(15), true);
      expect(service.isButtonToggled(16), false);

      // Now turn on Sen-R: Sen-L must automatically deactivate
      final auto2 = service.toggleButtonState(16);
      expect(auto2, contains(15));
      expect(service.isButtonToggled(15), false);
      expect(service.isButtonToggled(16), true);

      // Now turn on Sen-L again: Sen-R must automatically deactivate
      final auto3 = service.toggleButtonState(15);
      expect(auto3, contains(16));
      expect(service.isButtonToggled(15), true);
      expect(service.isButtonToggled(16), false);

      // Turn off Sen-L directly
      final auto4 = service.toggleButtonState(15);
      expect(auto4, isEmpty);
      expect(service.isButtonToggled(15), false);
      expect(service.isButtonToggled(16), false);
    });

    test('creates new profile and switches between profiles', () async {
      await service.createProfile('ETS2 Heavy Cargo');
      expect(service.current.name, 'ETS2 Heavy Cargo');
      // Built-in presets: default and default_tilt (2) + newly created profile (1) = 3
      expect(service.allProfiles.value.length, 3);

      // Switch back to default
      await service.switchProfile('default');
      expect(service.current.name, 'Default Cockpit');
    });

    test('manages separate button profiles between steer and tilt modes when sync is disabled', () async {
      // Initially in Steer mode with default profile
      expect(service.currentCockpitMode, 'steeringWheel');
      expect(service.current.id, 'default');

      // Switch to Tilt mode with sync disabled
      service.onCockpitModeChanged('tilt', syncEnabled: false);
      expect(service.currentCockpitMode, 'tilt');
      expect(service.current.id, 'default_tilt');
      expect(service.current.name, 'Default Tilt Cockpit');

      // Add a tilt-only button
      const tiltOnlyBtn = CustomButtonModel(
        id: 'btn_tilt_exclusive',
        label: 'TILT-X',
        vjoyButton: 30,
        triggerMode: ButtonTriggerMode.momentary,
        normalizedX: 0.5,
        normalizedY: 0.1,
      );
      await service.addButton(tiltOnlyBtn);
      expect(service.buttons.any((b) => b.id == 'btn_tilt_exclusive'), true);

      // Switch back to Steer mode: Steer profile must not have the tilt-only button
      service.onCockpitModeChanged('steeringWheel', syncEnabled: false);
      expect(service.currentCockpitMode, 'steeringWheel');
      expect(service.current.id, 'default');
      expect(service.buttons.any((b) => b.id == 'btn_tilt_exclusive'), false);

      // Switch back to Tilt mode: Tilt-exclusive button is preserved in Tilt state
      service.onCockpitModeChanged('tilt', syncEnabled: false);
      expect(service.currentCockpitMode, 'tilt');
      expect(service.current.id, 'default_tilt');
      expect(service.buttons.any((b) => b.id == 'btn_tilt_exclusive'), true);
    });

    test('shares same layout profile when sync is enabled across modes', () async {
      await service.setSyncMode(true);
      expect(service.syncAcrossModes, true);

      service.onCockpitModeChanged('steeringWheel', syncEnabled: true);
      final steerProfileId = service.current.id;

      service.onCockpitModeChanged('tilt', syncEnabled: true);
      // Mode changed, but profile stays synchronized
      expect(service.current.id, steerProfileId);
    });

    test('copies layout between steer and tilt modes', () async {
      // Switch to tilt mode
      service.onCockpitModeChanged('tilt', syncEnabled: false);
      expect(service.current.id, 'default_tilt');

      // Copy layout from steer to tilt
      await service.copyLayoutBetweenModes(fromMode: 'steeringWheel', toMode: 'tilt');
      final steerProfile = service.allProfiles.value.firstWhere((p) => p.id == 'default');
      expect(service.current.buttons.length, steerProfile.buttons.length);
      expect(service.current.buttons.first.id, steerProfile.buttons.first.id);
    });

    test('updates element position and resets element positions to defaults', () async {
      expect(service.current.elementPositions.containsKey('steering'), true);

      // Move steering wheel to custom position
      await service.updateElementPosition('steering', const CockpitElementPos(normalizedX: 0.35, normalizedY: 0.60));
      expect(service.current.elementPositions['steering']?.normalizedX, 0.35);
      expect(service.current.elementPositions['steering']?.normalizedY, 0.60);

      // Move shifter to custom position
      await service.updateElementPosition('shifter', const CockpitElementPos(normalizedX: 0.50, normalizedY: 0.50));
      expect(service.current.elementPositions['shifter']?.normalizedX, 0.50);

      // Reset positions to default
      await service.resetElementPositions();
      expect(service.current.elementPositions['steering']?.normalizedX, 0.17);
      expect(service.current.elementPositions['shifter']?.normalizedX, 0.80);
    });

    test('toggles edit mode on and off', () {
      expect(service.editMode, false);

      service.toggleEditMode(true);
      expect(service.editMode, true);

      service.toggleEditMode();
      expect(service.editMode, false);
    });
  });
}

