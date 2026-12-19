import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:sensors_plus/sensors_plus.dart';
import '../models/app_settings.dart';
import 'settings_service.dart';

/// Data pembacaan sensor kemudi fisik (Tilt Telemetry).
class TiltTelemetry {
  final double rawAngleDeg;
  final double filteredAngleDeg;
  final double zeroOffsetDeg;
  final double normalizedSteering; // -1.0 (Full Left) s/d +1.0 (Full Right)
  final double pitchDeg;
  final double rollDeg;
  final bool isCalibrated;
  final double gyroCamX;
  final double gyroCamY;
  final bool isGyroCamActive;

  const TiltTelemetry({
    this.rawAngleDeg = 0.0,
    this.filteredAngleDeg = 0.0,
    this.zeroOffsetDeg = 0.0,
    this.normalizedSteering = 0.0,
    this.pitchDeg = 0.0,
    this.rollDeg = 0.0,
    this.isCalibrated = false,
    this.gyroCamX = 0.0,
    this.gyroCamY = 0.0,
    this.isGyroCamActive = false,
  });
}

/// Layanan sensor gerak fisik (Akselerometer & Giroskop) untuk TILT MODE.
///
/// Fitur Utama (Issue #6):
/// 1. Integrasi sensor hardware via package:sensors_plus.
/// 2. Filter peredam getaran (Low-Pass Filter, alpha = 0.28).
/// 3. Kalibrasi posisi netral instan (Recenter Zero Calibration).
/// 4. Center Deadzone filtering (mencegah kemudi bergoyang saat lurus).
/// 5. Penyesuaian sensitivitas kemiringan (Normal 45°, Sport 30°, Truck 60°).
class TiltSensorService {
  TiltSensorService._internal();

  static final TiltSensorService instance = TiltSensorService._internal();

  // Stream Subscriptions
  StreamSubscription<AccelerometerEvent>? _accelSub;
  StreamSubscription<GyroscopeEvent>? _gyroSub;

  // Konfigurasi Filter
  static const double lowPassAlpha = 0.28; // Nilai dasar filter low-pass (damping 0.60)

  // State Orientasi & Fusion Sensor
  bool _isLandscapeRight = false;
  int _landscapeHysteresisCount = 0;
  bool _orientationLocked = false;
  DateTime? _lastGyroTimestamp;
  DateTime? _lastProcessTimestamp;
  double _accelReferenceRoll = 0.0;
  double _gyroFusedAngle = 0.0;

  // State Kalibrasi & Filter
  double _rawAngleDeg = 0.0;
  double _filteredAngleDeg = 0.0;
  double _zeroOffsetDeg = 0.0;
  double _pitchDeg = 0.0;
  double _rollDeg = 0.0;
  bool _isCalibrated = false;

  // State Gyro Cam (Free Look Head-Tracking via Gyroscope / Accelerometer)
  bool _isGyroCamActive = false;
  double _gyroCamRefPitch = 0.0;
  double _gyroCamRefRoll = 0.0;
  double _gyroCamFilteredX = 0.0;
  double _gyroCamFilteredY = 0.0;

  // Reaktif Notifier untuk UI Kokpit
  final ValueNotifier<TiltTelemetry> telemetry = ValueNotifier<TiltTelemetry>(
    const TiltTelemetry(),
  );

  TiltTelemetry get current => telemetry.value;

  /// Memulai langganan stream sensor fisik smartphone.
  void startListening() {
    stopListening();

    try {
      _accelSub = accelerometerEventStream(
        samplingPeriod: SensorInterval.gameInterval,
      ).listen(
        _onAccelerometerData,
        onError: (err) {
          debugPrint('TiltSensorService Accel Error: $err');
        },
        cancelOnError: false,
      );

      _gyroSub = gyroscopeEventStream(
        samplingPeriod: SensorInterval.gameInterval,
      ).listen(
        _onGyroscopeData,
        onError: (err) {
          debugPrint('TiltSensorService Gyro Error: $err');
        },
        cancelOnError: false,
      );
    } catch (e) {
      debugPrint('TiltSensorService: Hardware sensor tidak tersedia di platform ini: $e');
    }
  }

  /// Menghentikan langganan stream sensor.
  void stopListening() {
    _accelSub?.cancel();
    _accelSub = null;
    _gyroSub?.cancel();
    _gyroSub = null;
    _lastGyroTimestamp = null;
    _lastProcessTimestamp = null;
  }

  /// Memproses data akselerometer dalam mode lanskap.
  void _onAccelerometerData(AccelerometerEvent event) {
    final double ax = event.x;
    final double ay = event.y;
    final double az = event.z;

    // 1. Deteksi orientasi landscape yang stabil dengan hysteresis kuat
    // Hanya periksa orientasi jika belum terkunci dan kemudi sedang mendekati netral lurus
    if (!_orientationLocked && _filteredAngleDeg.abs() < 5.0) {
      if (ax > 4.5) {
        // Landscape Right (kamera kanan, charging port kiri)
        if (_isLandscapeRight) {
          _landscapeHysteresisCount++;
          if (_landscapeHysteresisCount >= 10) {
            _isLandscapeRight = false;
            _landscapeHysteresisCount = 0;
          }
        } else {
          _landscapeHysteresisCount = 0;
        }
      } else if (ax < -4.5) {
        // Landscape Left (kamera kiri, charging port kanan)
        if (!_isLandscapeRight) {
          _landscapeHysteresisCount++;
          if (_landscapeHysteresisCount >= 10) {
            _isLandscapeRight = true;
            _landscapeHysteresisCount = 0;
          }
        } else {
          _landscapeHysteresisCount = 0;
        }
      } else {
        _landscapeHysteresisCount = 0;
      }
    }

    final double effX = _isLandscapeRight ? -ax : ax;
    final double effY = _isLandscapeRight ? -ay : ay;

    // 2. Hitung Roll & Pitch murni tanpa distorsi math.max(0.2)
    // math.atan2(effY, effX) menghasilkan sudut rotasi kontinu di bidang layar (-180° s/d +180°)
    final double inPlaneMag = math.sqrt(effX * effX + effY * effY);
    final double rawRoll;
    if (inPlaneMag >= 0.8) {
      rawRoll = math.atan2(effY, effX) * (180.0 / math.pi);
      _rollDeg = rawRoll;
    } else {
      // Ponsel rebah mendatar mendekati 90° pitch: pertahankan roll terakhir agar tidak meloncat
      rawRoll = _rollDeg;
    }

    final double rawPitch = math.atan2(
      az,
      math.max(0.1, inPlaneMag),
    ) * (180.0 / math.pi);
    _pitchDeg = rawPitch;

    // Inisialisasi awal sudut referensi kamera saat pertama kali menerima data sensor
    if (_gyroCamRefPitch == 0.0 && _gyroCamRefRoll == 0.0) {
      _gyroCamRefPitch = rawPitch;
      _gyroCamRefRoll = rawRoll;
    }

    // 3. Linear Acceleration Rejection untuk Referensi Gravitasi
    // Hanya perbarui referensi gravitasi akselerometer jika magnitudo total mendekati 1G (9.81 m/s²)
    final double totalAccel = math.sqrt(ax * ax + ay * ay + az * az);
    final bool isStaticGravity = (totalAccel - 9.81).abs() < 1.8;

    if (_accelReferenceRoll == 0.0 && _gyroFusedAngle == 0.0) {
      _accelReferenceRoll = rawRoll;
      _gyroFusedAngle = rawRoll;
    } else if (isStaticGravity) {
      _accelReferenceRoll = (_accelReferenceRoll * 0.90) + (rawRoll * 0.10);
    }

    final AppSettings settings = SettingsService.instance.current;

    // Jika mode sensor yang aktif adalah accelerometer
    if (settings.tiltSensorType == 'accelerometer') {
      final now = DateTime.now();
      final dt = _lastProcessTimestamp != null
          ? now.difference(_lastProcessTimestamp!).inMicroseconds / 1000000.0
          : 0.02;
      _lastProcessTimestamp = now;
      _processAngleUpdate(rawRoll, dt);
    }
  }

  /// Memproses data giroskop.
  void _onGyroscopeData(GyroscopeEvent event) {
    final AppSettings settings = SettingsService.instance.current;

    // Jika mode sensor yang aktif adalah gyro, manfaatkan pembacaan sudut responsif 6-axis
    if (settings.tiltSensorType == 'gyro') {
      final now = DateTime.now();
      if (_lastGyroTimestamp != null) {
        final dt = now.difference(_lastGyroTimestamp!).inMicroseconds / 1000000.0;
        if (dt > 0.001 && dt < 0.2) {
          // Rotasi kemudi adalah putaran terhadap sumbu normal layar (sumbu Z)
          final double gyroRateDeg = -event.z * (180.0 / math.pi);
          final double effectiveRate = _isLandscapeRight ? -gyroRateDeg : gyroRateDeg;

          // Prediksi sudut dari integrasi kecepatan sudut giroskop murni
          final double predictedAngle = _gyroFusedAngle + (effectiveRate * dt);

          // Dynamic Adaptive Complementary Filter:
          // 1. Saat kemudi aktif berputar (|effectiveRate| > 1.8°/s):
          //    Gunakan 100% integrasi giroskop tanpa ditarik akselerometer.
          //    Hal ini meniadakan pertarungan antar-sensor (zero judder, zero patah-patah).
          // 2. Saat kemudi diam / konstan (|effectiveRate| <= 1.8°/s):
          //    Lakukan konvergensi lembut ke referensi gravitasi (tau = 4.0s)
          //    untuk meniadakan gyro bias drift jangka panjang.
          if (effectiveRate.abs() > 1.8) {
            _gyroFusedAngle = predictedAngle;
          } else {
            const double tau = 4.0;
            final double alphaComp = (tau / (tau + dt)).clamp(0.985, 0.998);
            _gyroFusedAngle = (alphaComp * predictedAngle) +
                ((1.0 - alphaComp) * _accelReferenceRoll);
          }

          _processAngleUpdate(_gyroFusedAngle, dt);
        }
      } else {
        _lastGyroTimestamp = now;
      }
      _lastGyroTimestamp = now;
    }
  }

  /// Fungsi deadzone halus kontinu (mencegah lonjakan diskrit saat melewati ambang batas).
  double _applyContinuousDeadzone(double value, double deadzone) {
    final double absVal = value.abs();
    if (absVal <= deadzone) return 0.0;
    final double normalized = (absVal - deadzone) / (1.0 - deadzone);
    return normalized.clamp(0.0, 1.0) * value.sign;
  }

  /// Memproses filter low-pass, kalibrasi zero offset, dan deadzone.
  void _processAngleUpdate(double rawAngle, [double? dt]) {
    _rawAngleDeg = rawAngle;

    // 1. Hitung sudut terkalibrasi relatif terhadap Recenter Zero
    double calibratedAngle = _rawAngleDeg - _zeroOffsetDeg;

    // Normalisasi rentang sudut ke interval [-180, +180] derajat
    while (calibratedAngle > 180.0) {
      calibratedAngle -= 360.0;
    }
    while (calibratedAngle < -180.0) {
      calibratedAngle += 360.0;
    }

    final AppSettings settings = SettingsService.instance.current;

    // 2. Filter peredam getaran dengan continuous time-correction (dt)
    final double alpha;
    if (dt != null && dt > 0.0005) {
      // Time-constant 40ms: sangat responsif (< 2 frame) namun 100% mulus kontinu
      alpha = (1.0 - math.exp(-dt / 0.040)).clamp(0.08, 0.75);
    } else {
      // Kompatibilitas mock sensor feed pada unit test
      final double damping = settings.springDamping.clamp(0.1, 1.0);
      alpha = (0.46 - (damping * 0.30)).clamp(0.08, 0.60);
    }

    _filteredAngleDeg = (_filteredAngleDeg * (1.0 - alpha)) +
        (calibratedAngle * alpha);

    final double deadzone = settings.centerDeadzone;
    final double maxAngle = settings.tiltMaxAngle; // 30, 45, 60, atau 75 derajat

    // 3. Center Deadzone & Progressive Quadratic Sensitivity Filter
    double normalized = 0.0;
    final double absAngle = _filteredAngleDeg.abs();

    if (absAngle > deadzone) {
      final double span = math.max(0.1, maxAngle - deadzone);
      final double excess = ((absAngle - deadzone) / span).clamp(0.0, 1.0);

      final double outputMag;
      if (settings.nonLinearSteering) {
        // Kurva eksponensial kuadratik (gamma = 2.0) untuk kestabilan lurus di kecepatan tinggi
        outputMag = math.pow(excess, 2.0).toDouble();
      } else {
        outputMag = excess;
      }

      normalized = outputMag.clamp(0.0, 1.0) * _filteredAngleDeg.sign;
    }

    // 4. Kalkulasi Gyro Cam (jika aktif) dengan deadzone mulus & filter eksponensial
    if (_isGyroCamActive) {
      final double sens = settings.gyroCamSensitivity.clamp(0.4, 2.5);

      // Sumbu Vertikal (Pitch / Y): kemiringan atas/bawah
      // Standar DirectInput controller PC Windows:
      // Nilai negatif mengarah ke atas (Look UP, axis minimum) dan nilai positif ke bawah (Look DOWN, axis maksimum).
      final double deltaPitch = _pitchDeg - _gyroCamRefPitch;
      final double pitchDivisor = 55.0 / sens; // 55° divisor: gerakan halus, santai, dan tidak menyentak cepat
      double rawCamY = (-deltaPitch / pitchDivisor).clamp(-1.0, 1.0);
      if (settings.invertGyroCamY) {
        rawCamY = -rawCamY;
      }
      final double smoothCamY = _applyContinuousDeadzone(rawCamY, 0.04);

      // Sumbu Horisontal (Yaw / Roll / X): kemiringan kiri/kanan
      final double deltaRoll = _rollDeg - _gyroCamRefRoll;
      final double rollDivisor =
          (settings.cockpitMode == 'tilt' ? 75.0 : 55.0) / sens;
      double rawCamX = (deltaRoll / rollDivisor).clamp(-1.0, 1.0);
      if (settings.invertGyroCamX) {
        rawCamX = -rawCamX;
      }
      final double smoothCamX = _applyContinuousDeadzone(rawCamX, 0.04);

      // Filter peredam getaran kamera (alpha = 0.12 untuk pergerakan halus, sinematik, stabil tanpa jitter)
      _gyroCamFilteredX = (_gyroCamFilteredX * 0.88) + (smoothCamX * 0.12);
      _gyroCamFilteredY = (_gyroCamFilteredY * 0.88) + (smoothCamY * 0.12);
    } else {
      _gyroCamFilteredX = 0.0;
      _gyroCamFilteredY = 0.0;
    }

    // Pembalikan nilai jika kemiringan negatif adalah belok kiri (-1.0) dan positif belok kanan (+1.0)
    // Sesuai orientasi standar kemudi
    telemetry.value = TiltTelemetry(
      rawAngleDeg: _rawAngleDeg,
      filteredAngleDeg: _filteredAngleDeg,
      zeroOffsetDeg: _zeroOffsetDeg,
      normalizedSteering: normalized,
      pitchDeg: _pitchDeg,
      rollDeg: _rollDeg,
      isCalibrated: _isCalibrated,
      gyroCamX: _gyroCamFilteredX,
      gyroCamY: _gyroCamFilteredY,
      isGyroCamActive: _isGyroCamActive,
    );
  }

  /// Status apakah fitur Gyro Cam sedang aktif.
  bool get isGyroCamActive => _isGyroCamActive;

  /// Mengaktifkan atau menonaktifkan fitur Gyro Cam.
  void setGyroCamActive(bool active) {
    _isGyroCamActive = active;
    if (active) {
      recenterGyroCam();
    } else {
      _gyroCamFilteredX = 0.0;
      _gyroCamFilteredY = 0.0;
      _processAngleUpdate(_rawAngleDeg);
    }
  }

  /// Men-toggle status aktif Gyro Cam.
  void toggleGyroCam() {
    setGyroCamActive(!_isGyroCamActive);
  }

  /// Menetapkan posisi orientasi smartphone saat ini sebagai pusat kamera netral (0, 0).
  void recenterGyroCam() {
    _gyroCamRefPitch = _pitchDeg;
    _gyroCamRefRoll = _rollDeg;
    _gyroCamFilteredX = 0.0;
    _gyroCamFilteredY = 0.0;
    _processAngleUpdate(_rawAngleDeg);
  }

  /// Menetapkan posisi kemiringan ponsel saat ini sebagai titik nol netral (0.0°).
  void recenterZero() {
    _zeroOffsetDeg = _rawAngleDeg;
    _filteredAngleDeg = 0.0;
    _gyroFusedAngle = _rawAngleDeg;
    _orientationLocked = true;
    _isCalibrated = true;
    if (_isGyroCamActive) {
      _gyroCamRefPitch = _pitchDeg;
      _gyroCamRefRoll = _rollDeg;
      _gyroCamFilteredX = 0.0;
      _gyroCamFilteredY = 0.0;
    }

    telemetry.value = TiltTelemetry(
      rawAngleDeg: _rawAngleDeg,
      filteredAngleDeg: 0.0,
      zeroOffsetDeg: _zeroOffsetDeg,
      normalizedSteering: 0.0,
      pitchDeg: _pitchDeg,
      rollDeg: _rollDeg,
      isCalibrated: true,
      gyroCamX: _gyroCamFilteredX,
      gyroCamY: _gyroCamFilteredY,
      isGyroCamActive: _isGyroCamActive,
    );
  }

  /// Mengatur ulang kalibrasi titik nol ke default pabrik (0.0).
  void resetCalibration() {
    _rawAngleDeg = 0.0;
    _filteredAngleDeg = 0.0;
    _zeroOffsetDeg = 0.0;
    _pitchDeg = 0.0;
    _rollDeg = 0.0;
    _accelReferenceRoll = 0.0;
    _gyroFusedAngle = 0.0;
    _lastGyroTimestamp = null;
    _lastProcessTimestamp = null;
    _landscapeHysteresisCount = 0;
    _orientationLocked = false;
    _isCalibrated = false;
    _isGyroCamActive = false;
    _gyroCamRefPitch = 0.0;
    _gyroCamRefRoll = 0.0;
    _gyroCamFilteredX = 0.0;
    _gyroCamFilteredY = 0.0;
    _processAngleUpdate(0.0);
  }

  /// Pemasukan data sensor mock untuk pengujian otomatis (Unit/Widget Tests).
  void feedMockSensorData({
    required double rollDeg,
    double pitchDeg = 0.0,
  }) {
    _pitchDeg = pitchDeg;
    _rollDeg = rollDeg;
    _accelReferenceRoll = rollDeg;
    _gyroFusedAngle = rollDeg;
    _processAngleUpdate(rollDeg);
  }
}

