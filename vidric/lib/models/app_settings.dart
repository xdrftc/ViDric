/// Model data konfigurasi dan setelan aplikasi ViDric.
///
/// Menyimpan preferensi kendali, kemudi, pedal, sensor, dan haptik.
class AppSettings {
  // Mode Kendali
  final String cockpitMode; // 'steeringWheel' atau 'tilt'

  // Setelan Kemudi (Steering)
  final String tiltSensorType; // 'gyro' atau 'accelerometer'
  final String tiltSensitivity; // 'sport' (30°), 'normal' (45°), 'truck' (60°), 'comfort' (75°)
  final int steeringDegrees; // 180, 360, 540, 900, 1080
  final double springDamping; // 0.1 s/d 1.0
  final double centerDeadzone; // 0.0 s/d 15.0 derajat
  final bool nonLinearSteering; // Kurva eksponensial halus untuk tilt kemudi
  final bool invertSteering; // Balik arah kemudi (kiri <-> kanan) jika terbalik

  // Setelan Pedal & Transmisi
  final bool nonLinearBrake;
  final String handbrakeMode; // 'toggle' atau 'momentary'
  final String transmissionMode; // 'sequential'
  final bool enableClutchPedal; // Pedal kopling analog ketiga
  final bool invertPedals;

  // Setelan Suara & Haptik
  final String hapticIntensity; // 'off', 'low', 'medium', 'high'
  final bool mechanicalAudioClicks;
  final bool lockBumpHaptic;

  // Kustomisasi Tampilan & Tata Letak
  final double buttonOpacity; // 0.3 s/d 1.0
  final double buttonScale; // 0.8 s/d 1.2
  final bool syncCockpitModeButtons; // Sinkronisasi tombol kustom antara Steer Mode dan Tilt Mode

  // Setelan Transmisi & Jaringan (Latency & Rate)
  final int transmissionRateHz; // Konstan 120 Hz (Ultra High Gaming Rate)
  final bool useBinaryProtocol; // True: Paket biner 21-byte, False: JSON

  // Setelan Gyro Cam (Free Look Head-Tracking)
  final bool invertGyroCamY; // Invert sumbu vertikal (Pitch Look Up/Down)
  final bool invertGyroCamX; // Invert sumbu horisontal (Look Left/Right)
  final double gyroCamSensitivity; // Pengali sensitivitas (0.5 s/d 2.0)

  // Setelan Free Look Analog Virtual Joystick
  final bool invertAnalogCamX; // Invert sumbu X virtual joystick (Look Left/Right)
  final bool invertAnalogCamY; // Invert sumbu Y virtual joystick (Look Up/Down)

  const AppSettings({
    this.cockpitMode = 'steeringWheel',
    this.tiltSensorType = 'gyro',
    this.tiltSensitivity = 'normal',
    this.steeringDegrees = 900,
    this.springDamping = 0.6,
    this.centerDeadzone = 2.0,
    this.nonLinearSteering = true,
    this.invertSteering = false,
    this.nonLinearBrake = true,
    this.handbrakeMode = 'toggle',
    this.transmissionMode = 'sequential',
    this.enableClutchPedal = false,
    this.invertPedals = false,
    this.hapticIntensity = 'medium',
    this.mechanicalAudioClicks = true,
    this.lockBumpHaptic = true,
    this.buttonOpacity = 0.9,
    this.buttonScale = 1.0,
    this.syncCockpitModeButtons = false,
    this.transmissionRateHz = 120,
    this.useBinaryProtocol = true,
    this.invertGyroCamY = false,
    this.invertGyroCamX = false,
    this.gyroCamSensitivity = 1.0,
    this.invertAnalogCamX = false,
    this.invertAnalogCamY = false,
  });

  /// Derajat kemiringan maksimal berdasarkan sensitivitas yang dipilih.
  double get tiltMaxAngle {
    switch (tiltSensitivity) {
      case 'sport':
        return 30.0;
      case 'truck':
        return 60.0;
      case 'comfort':
        return 75.0;
      case 'wide':
        return 90.0;
      case 'normal':
      default:
        return 45.0;
    }
  }

  /// Batas derajat putaran setir satu arah (setengah dari total lock-to-lock).
  /// Contoh: 900° total lock-to-lock = 450° satu arah (kiri -450°, kanan +450°).
  double get steeringMaxAngleDegrees => (steeringDegrees / 2.0);

  AppSettings copyWith({
    String? cockpitMode,
    String? tiltSensorType,
    String? tiltSensitivity,
    int? steeringDegrees,
    double? springDamping,
    double? centerDeadzone,
    bool? nonLinearSteering,
    bool? invertSteering,
    bool? nonLinearBrake,
    String? handbrakeMode,
    String? transmissionMode,
    bool? enableClutchPedal,
    bool? invertPedals,
    String? hapticIntensity,
    bool? mechanicalAudioClicks,
    bool? lockBumpHaptic,
    double? buttonOpacity,
    double? buttonScale,
    bool? syncCockpitModeButtons,
    int? transmissionRateHz,
    bool? useBinaryProtocol,
    bool? invertGyroCamY,
    bool? invertGyroCamX,
    double? gyroCamSensitivity,
    bool? invertAnalogCamX,
    bool? invertAnalogCamY,
  }) {
    return AppSettings(
      cockpitMode: cockpitMode ?? this.cockpitMode,
      tiltSensorType: tiltSensorType ?? this.tiltSensorType,
      tiltSensitivity: tiltSensitivity ?? this.tiltSensitivity,
      steeringDegrees: steeringDegrees ?? this.steeringDegrees,
      springDamping: springDamping ?? this.springDamping,
      centerDeadzone: centerDeadzone ?? this.centerDeadzone,
      nonLinearSteering: nonLinearSteering ?? this.nonLinearSteering,
      invertSteering: invertSteering ?? this.invertSteering,
      nonLinearBrake: nonLinearBrake ?? this.nonLinearBrake,
      handbrakeMode: handbrakeMode ?? this.handbrakeMode,
      transmissionMode: transmissionMode ?? this.transmissionMode,
      enableClutchPedal: enableClutchPedal ?? this.enableClutchPedal,
      invertPedals: invertPedals ?? this.invertPedals,
      hapticIntensity: hapticIntensity ?? this.hapticIntensity,
      mechanicalAudioClicks:
          mechanicalAudioClicks ?? this.mechanicalAudioClicks,
      lockBumpHaptic: lockBumpHaptic ?? this.lockBumpHaptic,
      buttonOpacity: buttonOpacity ?? this.buttonOpacity,
      buttonScale: buttonScale ?? this.buttonScale,
      syncCockpitModeButtons:
          syncCockpitModeButtons ?? this.syncCockpitModeButtons,
      transmissionRateHz: transmissionRateHz ?? this.transmissionRateHz,
      useBinaryProtocol: useBinaryProtocol ?? this.useBinaryProtocol,
      invertGyroCamY: invertGyroCamY ?? this.invertGyroCamY,
      invertGyroCamX: invertGyroCamX ?? this.invertGyroCamX,
      gyroCamSensitivity: gyroCamSensitivity ?? this.gyroCamSensitivity,
      invertAnalogCamX: invertAnalogCamX ?? this.invertAnalogCamX,
      invertAnalogCamY: invertAnalogCamY ?? this.invertAnalogCamY,
    );
  }
}
