import 'package:flutter_test/flutter_test.dart';
import 'package:vidric/services/settings_service.dart';
import 'package:vidric/services/tilt_sensor_service.dart';

void main() {
  group('TiltSensorService Unit Tests', () {
    late TiltSensorService service;

    setUp(() {
      service = TiltSensorService.instance;
      SettingsService.instance.resetToDefaults();
      service.resetCalibration();
    });

    test('initial state has zero angles and neutral steering', () {
      final t = service.current;
      expect(t.rawAngleDeg, equals(0.0));
      expect(t.filteredAngleDeg, equals(0.0));
      expect(t.zeroOffsetDeg, equals(0.0));
      expect(t.normalizedSteering, equals(0.0));
      expect(t.isCalibrated, isFalse);
    });

    test('applies low-pass filter (alpha = 0.28) progressively on sensor input', () {
      // Feed first reading: 20.0 degrees
      service.feedMockSensorData(rollDeg: 20.0);
      final t1 = service.current;
      // Filter calculation: 0 * (1 - 0.28) + 20 * 0.28 = 5.6
      expect(t1.filteredAngleDeg, closeTo(5.6, 0.1));

      // Feed second reading: 20.0 degrees
      service.feedMockSensorData(rollDeg: 20.0);
      final t2 = service.current;
      // Filter calculation: 5.6 * 0.72 + 20 * 0.28 = 4.032 + 5.6 = 9.632
      expect(t2.filteredAngleDeg, closeTo(9.63, 0.1));
    });

    test('respects center deadzone', () {
      // Default deadzone is 2.0 degrees
      SettingsService.instance.setCenterDeadzone(3.0);

      // Feed small noise within deadzone repeatedly to settle filter
      for (int i = 0; i < 20; i++) {
        service.feedMockSensorData(rollDeg: 2.0);
      }

      // Filtered angle is ~2.0, which is <= deadzone (3.0), so steering should be 0.0
      expect(service.current.normalizedSteering, equals(0.0));

      // Feed large angle outside deadzone
      for (int i = 0; i < 30; i++) {
        service.feedMockSensorData(rollDeg: 25.0);
      }

      expect(service.current.normalizedSteering, greaterThan(0.25));
    });

    test('recenterZero establishes current angle as neutral 0.0', () {
      // User is holding phone tilted at 18.5 degrees
      for (int i = 0; i < 30; i++) {
        service.feedMockSensorData(rollDeg: 18.5);
      }
      expect(service.current.filteredAngleDeg, closeTo(18.5, 0.5));

      // User presses RECENTER ZERO button
      service.recenterZero();

      expect(service.current.isCalibrated, isTrue);
      expect(service.current.zeroOffsetDeg, closeTo(18.5, 0.1));
      expect(service.current.filteredAngleDeg, equals(0.0));
      expect(service.current.normalizedSteering, equals(0.0));

      // Tilting further to 28.5 degrees represents +10 degrees from calibrated zero
      for (int i = 0; i < 30; i++) {
        service.feedMockSensorData(rollDeg: 28.5);
      }
      expect(service.current.filteredAngleDeg, closeTo(10.0, 0.5));
    });

    test('adjusts sensitivity (Sport 30°, Normal 45°, Truck 60°, Comfort 75°)', () {
      // Set to SPORT (30° max angle) with linear steering for checking linear scaling ratio
      SettingsService.instance.setTiltSensitivity('sport');
      SettingsService.instance.setNonLinearSteering(false);
      expect(SettingsService.instance.current.tiltMaxAngle, equals(30.0));

      // Feed 30 degrees (should reach near 1.0 full right)
      for (int i = 0; i < 35; i++) {
        service.feedMockSensorData(rollDeg: 30.0);
      }
      expect(service.current.normalizedSteering, closeTo(1.0, 0.05));

      // Reset and set to TRUCK (60° max angle) in linear mode
      service.resetCalibration();
      SettingsService.instance.setTiltSensitivity('truck');
      expect(SettingsService.instance.current.tiltMaxAngle, equals(60.0));

      // Feed 30 degrees (linear: (30-2)/(60-2) = 0.4827)
      for (int i = 0; i < 35; i++) {
        service.feedMockSensorData(rollDeg: 30.0);
      }
      expect(service.current.normalizedSteering, closeTo(0.48, 0.05));

      // Test progressive non-linear mode (gamma = 2.0, smoother at center)
      service.resetCalibration();
      SettingsService.instance.setNonLinearSteering(true);
      for (int i = 0; i < 35; i++) {
        service.feedMockSensorData(rollDeg: 30.0);
      }
      // 0.4827^2.0 ≈ 0.233
      expect(service.current.normalizedSteering, closeTo(0.233, 0.05));

      // Test COMFORT (75° max angle)
      SettingsService.instance.setTiltSensitivity('comfort');
      expect(SettingsService.instance.current.tiltMaxAngle, equals(75.0));
    });

    test('gyro cam activation, tracking, recentering, and deactivation', () {
      expect(service.isGyroCamActive, isTrue);
      expect(service.current.gyroCamX, equals(0.0));
      expect(service.current.gyroCamY, equals(0.0));

      // Activate Gyro Cam at resting angle (roll = 10, pitch = 20)
      service.feedMockSensorData(rollDeg: 10.0, pitchDeg: 20.0);
      service.setGyroCamActive(true);
      expect(service.isGyroCamActive, isTrue);
      expect(service.current.isGyroCamActive, isTrue);

      // Immediately after activation / recenter, camX and camY are zero
      expect(service.current.gyroCamX, equals(0.0));
      expect(service.current.gyroCamY, equals(0.0));

      // Tilting right by +15° (roll 25.0) and looking up by +10° (pitch 10.0)
      for (int i = 0; i < 30; i++) {
        service.feedMockSensorData(rollDeg: 25.0, pitchDeg: 10.0);
      }
      expect(service.current.gyroCamX, greaterThan(0.2));
      expect(service.current.gyroCamY, greaterThan(0.2));

      // Recenter Gyro Cam at this new position
      service.recenterGyroCam();
      expect(service.current.gyroCamX, equals(0.0));
      expect(service.current.gyroCamY, equals(0.0));

      // Deactivate Gyro Cam
      service.setGyroCamActive(false);
      expect(service.isGyroCamActive, isFalse);
      expect(service.current.isGyroCamActive, isFalse);
      expect(service.current.gyroCamX, equals(0.0));
      expect(service.current.gyroCamY, equals(0.0));
    });
  });
}

