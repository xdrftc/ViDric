import 'package:flutter_test/flutter_test.dart';
import 'package:vidric/models/custom_button_model.dart';
import 'package:vidric/models/layout_profile.dart';

void main() {
  group('CustomButtonModel Unit Tests', () {
    test('serializes and deserializes CustomButtonModel correctly', () {
      const button = CustomButtonModel(
        id: 'btn_test_1',
        label: 'HEADLIGHTS',
        vjoyButton: 3,
        triggerMode: ButtonTriggerMode.toggle,
        iconKey: 'lightbulb',
        normalizedX: 0.25,
        normalizedY: 0.40,
        width: 60.0,
        height: 60.0,
        colorValue: 0xFF00E5FF,
      );

      final json = button.toJson();
      expect(json['id'], 'btn_test_1');
      expect(json['label'], 'HEADLIGHTS');
      expect(json['vjoyButton'], 3);
      expect(json['triggerMode'], 'toggle');
      expect(json['iconKey'], 'lightbulb');
      expect(json['normalizedX'], 0.25);
      expect(json['normalizedY'], 0.40);

      final restored = CustomButtonModel.fromJson(json);
      expect(restored.id, button.id);
      expect(restored.label, button.label);
      expect(restored.vjoyButton, button.vjoyButton);
      expect(restored.triggerMode, ButtonTriggerMode.toggle);
      expect(restored.isToggle, true);
    });

    test('copyWith updates specified properties while preserving others', () {
      const button = CustomButtonModel(
        id: 'btn_orig',
        label: 'HORN',
        vjoyButton: 7,
        triggerMode: ButtonTriggerMode.momentary,
        normalizedX: 0.1,
        normalizedY: 0.1,
      );

      final updated = button.copyWith(
        label: 'SIREN',
        vjoyButton: 8,
        normalizedX: 0.85,
      );

      expect(updated.id, 'btn_orig');
      expect(updated.label, 'SIREN');
      expect(updated.vjoyButton, 8);
      expect(updated.normalizedX, 0.85);
      expect(updated.normalizedY, 0.1);
      expect(updated.isToggle, false);
    });
  });

  group('CockpitElementPos Tests', () {
    test('serializes and deserializes CockpitElementPos correctly', () {
      const pos = CockpitElementPos(normalizedX: 0.25, normalizedY: 0.65, scale: 1.3);
      final json = pos.toJson();
      expect(json['x'], 0.25);
      expect(json['y'], 0.65);
      expect(json['scale'], 1.3);

      final restored = CockpitElementPos.fromJson(json);
      expect(restored, equals(pos));
      expect(restored.normalizedX, 0.25);
      expect(restored.normalizedY, 0.65);
      expect(restored.scale, 1.3);
    });

    test('copyWith updates specified coordinates and scale', () {
      const pos = CockpitElementPos(normalizedX: 0.2, normalizedY: 0.4);
      final updated = pos.copyWith(normalizedX: 0.8, scale: 1.5);
      expect(updated.normalizedX, 0.8);
      expect(updated.normalizedY, 0.4);
      expect(updated.scale, 1.5);
    });
  });

  group('LayoutProfile Unit Tests', () {
    test('defaultProfile provides pre-configured automotive buttons and element positions', () {
      final profile = LayoutProfile.defaultProfile();
      expect(profile.id, 'default');
      expect(profile.name, 'Default Cockpit');
      expect(profile.snapToGrid, true);
      expect(profile.buttons.length, greaterThanOrEqualTo(5));
      expect(profile.elementPositions, isNotEmpty);
      expect(profile.elementPositions.containsKey('steering'), true);
      expect(profile.elementPositions.containsKey('dpad'), true);
      expect(profile.elementPositions.containsKey('navCluster'), true);
      expect(profile.elementPositions.containsKey('shifter'), true);
      expect(profile.elementPositions.containsKey('handbrake'), true);
      expect(profile.elementPositions.containsKey('brake'), true);
      expect(profile.elementPositions.containsKey('gas'), true);

      final vjoyButtons = profile.buttons.map((b) => b.vjoyButton).toList();
      expect(vjoyButtons, contains(15)); // SEN-L
      expect(vjoyButtons, contains(16)); // SEN-R
      expect(vjoyButtons, contains(12)); // LIGHTS
      expect(vjoyButtons, contains(13)); // HAZARD
    });

    test('serializes and deserializes LayoutProfile JSON', () {
      final profile = LayoutProfile.defaultProfile();
      final json = profile.toJson();

      expect(json['id'], 'default');
      expect(json['snapToGrid'], true);
      expect(json['buttons'] is List, true);
      expect(json['elementPositions'] is Map, true);

      final restored = LayoutProfile.fromJson(json);
      expect(restored.id, profile.id);
      expect(restored.name, profile.name);
      expect(restored.buttons.length, profile.buttons.length);
      expect(restored.elementPositions.length, profile.elementPositions.length);
      expect(restored.elementPositions['steering'], profile.elementPositions['steering']);
    });

    test('defaultTiltProfile provides synchronized element positions tailored for tilt mode', () {
      final tiltProfile = LayoutProfile.defaultTiltProfile();
      expect(tiltProfile.id, 'default_tilt');
      expect(tiltProfile.elementPositions.containsKey('horizon'), true);
      expect(tiltProfile.elementPositions.containsKey('shifter'), true);
      expect(tiltProfile.elementPositions.containsKey('dpad'), true);
      expect(tiltProfile.elementPositions.containsKey('navCluster'), true);
      expect(tiltProfile.elementPositions.containsKey('handbrake'), true);
      expect(tiltProfile.elementPositions.containsKey('brake'), true);
      expect(tiltProfile.elementPositions.containsKey('gas'), true);
      expect(tiltProfile.elementPositions.containsKey('cameraJoystick'), true);

      // Verify Tilt Mode default coordinates: Horizon in center, Brake on left (thumb), Gas on right
      expect(tiltProfile.elementPositions['horizon']!.normalizedX, 0.50);
      expect(tiltProfile.elementPositions['brake']!.normalizedX, lessThan(0.30));
      expect(tiltProfile.elementPositions['gas']!.normalizedX, greaterThan(0.80));
    });
  });
}

