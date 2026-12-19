import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/app_settings.dart';
import '../models/control_packet.dart';
import '../models/layout_profile.dart';
import '../services/custom_button_service.dart';
import '../services/settings_service.dart';
import '../services/tilt_sensor_service.dart';
import '../services/udp_service.dart';
import '../widgets/steering_wheel_widget.dart';
import '../widgets/analog_pedal_widget.dart';
import '../widgets/nav_cluster_widget.dart';
import '../widgets/dpad_widget.dart';
import '../widgets/camera_joystick_widget.dart';
import '../widgets/artificial_horizon_gauge_widget.dart';
import '../widgets/dynamic_button_layer.dart';
import '../widgets/sequential_shifter_widget.dart';
import 'settings_screen.dart';

enum CockpitMode { steeringWheel, tilt }

/// Main Cockpit Controller Screen (Landscape Locked).
///
/// Faithfully reproduces the user's wireframe design:
/// - STEERING MODE:
///   - Top Left: [MENU], [MAP], [CAMERA]
///   - Top Right: GYRO CAM : ACTIVE, (O) Recenter Camera, [*] Settings
///   - Left: SteeringWheelWidget (custom image asset, atan2 rotation, damped spring, center horn)
///   - Center Bottom: NavClusterWidget (Gamepad: A, B, X, Y, LB, RB)
///   - Center-Right: SequentialShifterWidget (Gears 1-6, N, R) & Handbrake
///   - Right Bottom: AnalogPedalWidget for Brake (pedal_rem_tight.png) and Gas (pedal_gas_tight.png)
/// - TILT MODE:
///   - Top Left adds [RECENTER] zero calibration button
///   - Center: Artificial Horizon Gauge with live degrees
///   - Left Bottom: Relocated Brake pedal for left-thumb braking
///   - Right Bottom: Handbrake & Gas pedal
class ControllerScreen extends StatefulWidget {
  const ControllerScreen({super.key});

  @override
  State<ControllerScreen> createState() => _ControllerScreenState();
}

class _ControllerScreenState extends State<ControllerScreen> {
  // Mode selection
  CockpitMode _activeMode = CockpitMode.steeringWheel;

  // Telemetry States
  double _steering = 0.0;
  double _steeringAngleDeg = 0.0;
  double _gas = 0.0;
  double _brake = 0.0;
  double _clutch = 0.0;
  double _camX = 0.0;
  double _camY = 0.0;
  bool _isJoystickInteracting = false;
  DateTime? _gyroCamPressStartTime;
  bool _isHandbrakeActive = false;
  String _activeGear = 'N';
  final Set<int> _activeButtons = <int>{};
  int _sequenceNumber = 0;

  // Steering Asset
  final String _selectedWheelAsset = 'assets/images/steering_wheel_cropped.png';

  @override
  void initState() {
    super.initState();
    _lockLandscapeAndImmersive();
    _syncWithSettings();
    SettingsService.instance.settings.addListener(_onSettingsUpdated);
    TiltSensorService.instance.telemetry.addListener(_onTiltTelemetry);
    TiltSensorService.instance.startListening();
    CustomButtonService.instance.init(
      initialCockpitMode: SettingsService.instance.current.cockpitMode,
      syncButtons: SettingsService.instance.current.syncCockpitModeButtons,
    );
    UdpService.instance.init();
    UdpService.instance.packetProvider = buildCurrentPacket;
  }

  Timer? _shifterPulseTimer;

  @override
  void dispose() {
    _shifterPulseTimer?.cancel();
    SettingsService.instance.settings.removeListener(_onSettingsUpdated);
    TiltSensorService.instance.telemetry.removeListener(_onTiltTelemetry);
    TiltSensorService.instance.stopListening();
    UdpService.instance.disconnect();
    super.dispose();
  }

  DateTime _lastTiltUiUpdate = DateTime.fromMillisecondsSinceEpoch(0);

  void _onTiltTelemetry() {
    if (!mounted) return;
    final t = TiltSensorService.instance.current;

    // 1. Selalu perbarui state telemetri secara instan tanpa menunggu frame UI
    // agar soket transmisi UDP mendapatkan data real-time ultra-low latency
    if (_activeMode == CockpitMode.tilt) {
      _steering = t.normalizedSteering;
      _steeringAngleDeg = t.filteredAngleDeg;
    }

    if (t.isGyroCamActive && !_isJoystickInteracting) {
      _camX = t.gyroCamX;
      _camY = t.gyroCamY;
    } else if (!t.isGyroCamActive &&
        !_isJoystickInteracting &&
        (_camX != 0.0 || _camY != 0.0)) {
      _camX = 0.0;
      _camY = 0.0;
    }

    // 2. Throttle setState() ke 60 FPS (16ms) agar UI tidak drop frame / patah-patah
    final now = DateTime.now();
    if (now.difference(_lastTiltUiUpdate).inMilliseconds >= 16) {
      _lastTiltUiUpdate = now;
      setState(() {});
    }
  }

  void _syncWithSettings() {
    final mode = SettingsService.instance.current.cockpitMode;
    _activeMode = mode == 'tilt' ? CockpitMode.tilt : CockpitMode.steeringWheel;
  }

  void _onSettingsUpdated() {
    if (mounted) {
      setState(() {
        _syncWithSettings();
      });
    }
  }

  void _lockLandscapeAndImmersive() {
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  void _onSteeringChanged(double normalizedValue) {
    setState(() {
      _steering = normalizedValue;
    });
  }

  void _onSteeringDegreeChanged(double degrees) {
    setState(() {
      _steeringAngleDeg = degrees;
    });
  }

  void _onHornPressed() {
    setState(() {
      _activeButtons.add(7); // vJoy Button 7 = Horn
    });
  }

  void _onHornReleased() {
    setState(() {
      _activeButtons.remove(7);
    });
  }

  void _toggleHandbrake() {
    HapticFeedback.mediumImpact();
    setState(() {
      _isHandbrakeActive = !_isHandbrakeActive;
      if (_isHandbrakeActive) {
        _activeButtons.add(9); // vJoy Button 9 = Handbrake
      } else {
        _activeButtons.remove(9);
      }
    });
  }

  void _toggleCockpitMode() {
    HapticFeedback.mediumImpact();
    final newMode = _activeMode == CockpitMode.steeringWheel
        ? 'tilt'
        : 'steeringWheel';
    SettingsService.instance.setCockpitMode(newMode);
  }

  void _recenterZero() {
    HapticFeedback.heavyImpact();
    TiltSensorService.instance.recenterZero();
    TiltSensorService.instance.recenterGyroCam();
    setState(() {
      _steering = 0.0;
      _steeringAngleDeg = 0.0;
      if (!TiltSensorService.instance.isGyroCamActive && !_isJoystickInteracting) {
        _camX = 0.0;
        _camY = 0.0;
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          '🎯 Recenter Zero: Posisi sudut netral berhasil dikalibrasi (0.0°).',
          style: TextStyle(
            color: Colors.white,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        duration: Duration(milliseconds: 900),
        backgroundColor: Color(0xFF1B2836),
      ),
    );
  }

  void _triggerMomentaryButton(int buttonId) {
    HapticFeedback.lightImpact();
    setState(() {
      _activeButtons.add(buttonId);
    });
    Future.delayed(const Duration(milliseconds: 150), () {
      if (mounted) {
        setState(() {
          _activeButtons.remove(buttonId);
        });
      }
    });
  }

  void _onSequentialShift(String newGear, int pulseVjoyBtn) {
    _shifterPulseTimer?.cancel();
    setState(() {
      _activeGear = newGear;
      _activeButtons.add(pulseVjoyBtn);
    });
    _shifterPulseTimer = Timer(const Duration(milliseconds: 200), () {
      if (mounted) {
        setState(() {
          _activeButtons.remove(pulseVjoyBtn);
        });
      }
    });
  }

  void _onCustomButtonChanged(int vjoyButton, bool isPressed) {
    setState(() {
      if (isPressed) {
        _activeButtons.add(vjoyButton);
      } else {
        _activeButtons.remove(vjoyButton);
      }
    });
  }

  void _onCameraJoystickChanged(double x, double y) {
    if (x != 0.0 || y != 0.0) {
      _isJoystickInteracting = true;
      final settings = SettingsService.instance.current;
      final double effX = settings.invertAnalogCamX ? -x : x;
      final double effY = settings.invertAnalogCamY ? -y : y;
      _camX = effX;
      _camY = effY;
    } else {
      _isJoystickInteracting = false;
      if (TiltSensorService.instance.isGyroCamActive) {
        final t = TiltSensorService.instance.current;
        _camX = t.gyroCamX;
        _camY = t.gyroCamY;
      } else {
        _camX = 0.0;
        _camY = 0.0;
      }
    }
  }

  void _handleGyroCamTapDown() {
    _gyroCamPressStartTime = DateTime.now();
    HapticFeedback.selectionClick();
  }

  void _handleGyroCamTapUp() {
    final pressDuration = _gyroCamPressStartTime != null
        ? DateTime.now().difference(_gyroCamPressStartTime!)
        : Duration.zero;

    if (pressDuration.inMilliseconds > 350) {
      // Hold / Push-To-Look: saat tombol dilepas, matikan Gyro Cam
      TiltSensorService.instance.setGyroCamActive(false);
      HapticFeedback.lightImpact();
      _showGyroCamToast('Gyro Cam: NONAKTIF');
    } else {
      // Tap toggle: beralih ON/OFF
      final willBeActive = !TiltSensorService.instance.isGyroCamActive;
      TiltSensorService.instance.setGyroCamActive(willBeActive);
      HapticFeedback.mediumImpact();
      _showGyroCamToast(
        willBeActive
            ? 'Gyro Cam: AKTIF (Pusat Terkalibrasi)'
            : 'Gyro Cam: NONAKTIF',
      );
    }
    _gyroCamPressStartTime = null;
  }

  void _handleGyroCamLongPress() {
    if (!TiltSensorService.instance.isGyroCamActive) {
      TiltSensorService.instance.setGyroCamActive(true);
      HapticFeedback.heavyImpact();
      _showGyroCamToast('Gyro Cam: AKTIF (Tahan untuk melihat)');
    } else {
      TiltSensorService.instance.recenterGyroCam();
      HapticFeedback.mediumImpact();
      _showGyroCamToast('Gyro Cam: Recenter Posisi Netral');
    }
  }

  void _showGyroCamToast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          msg,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Color(0xFF00E5FF),
            fontWeight: FontWeight.bold,
            fontSize: 11,
          ),
        ),
        duration: const Duration(milliseconds: 900),
        backgroundColor: const Color(0xFF131B24),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.only(bottom: 24, left: 140, right: 140),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: const BorderSide(color: Color(0xFF1E384D)),
        ),
      ),
    );
  }

  ControlPacket buildCurrentPacket() {
    _sequenceNumber++;
    return ControlPacket(
      mode: _activeMode == CockpitMode.steeringWheel
          ? 'guiWheel'
          : 'accelerometer',
      steering: _steering,
      gas: _gas,
      brake: _brake,
      clutch: _clutch,
      camX: _camX,
      camY: _camY,
      buttons: _activeButtons.toList()..sort(),
      seq: _sequenceNumber,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF131D24),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 8.0),
          child: Stack(
            children: [
              // 1. Cockpit Main Layout (Changes depending on Steering vs Tilt Mode)
              Positioned.fill(
                top: 50,
                child: _activeMode == CockpitMode.steeringWheel
                    ? _buildSteeringModeLayout()
                    : _buildTiltModeLayout(),
              ),

              // 2. Lapisan Tombol Kustom Dinamis (Dynamic Draggable Button Box)
              Positioned.fill(
                top: 50,
                child: ValueListenableBuilder<AppSettings>(
                  valueListenable: SettingsService.instance.settings,
                  builder: (context, settings, _) {
                    return DynamicButtonLayer(
                      opacity: settings.buttonOpacity,
                      scale: settings.buttonScale,
                      onButtonStateChanged: _onCustomButtonChanged,
                    );
                  },
                ),
              ),

              // 3. Top Header Controls (Left Action Buttons & Right Status Cluster)
              // Ditempatkan paling atas Stack agar tombol MENU, MAP, CAMERA tidak tertutup elemen kokpit
              Align(alignment: Alignment.topCenter, child: _buildTopHeader()),
            ],
          ),
        ),
      ),
    );
  }

  /// Top Bar: [MENU] [MAP] [CAMERA] di kiri, Status & Settings di kanan.
  Widget _buildTopHeader() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Top Left Cluster: [MENU] [MAP] [CAMERA] dalam satu baris horizontal rapi
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildTopActionButton(
              label: 'MENU',
              icon: Icons.menu_rounded,
              buttonId: 20,
            ),
            const SizedBox(width: 8),
            _buildTopActionButton(
              label: 'MAP',
              icon: Icons.map_rounded,
              buttonId: 21,
            ),
            const SizedBox(width: 8),
            _buildTopActionButton(
              label: 'CAMERA',
              icon: Icons.videocam_rounded,
              buttonId: 22,
            ),
            if (_activeMode == CockpitMode.tilt) ...[
              const SizedBox(width: 8),
              _buildTopActionButton(
                label: 'RECENTER',
                icon: Icons.replay_rounded,
                onTap: _recenterZero,
              ),
            ],
          ],
        ),

        const Spacer(),

        // Top Right Cluster: [GYRO CAM: ACTIVE], (O) Recenter, [*] Settings
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Mode Switcher Pill (Interactive toggle between Steer & Tilt)
            GestureDetector(
              onTap: _toggleCockpitMode,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF1C2733),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: const Color(0xFF2E3E50),
                    width: 1.2,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _activeMode == CockpitMode.steeringWheel
                          ? Icons.sports_esports_rounded
                          : Icons.screen_rotation_rounded,
                      size: 13,
                      color: const Color(0xFF00E5FF),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      _activeMode == CockpitMode.steeringWheel
                          ? 'STEER MODE'
                          : 'TILT MODE',
                      style: const TextStyle(
                        color: Color(0xFF00E5FF),
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(width: 8),

            // UDP Connection Status Pill (Tapping opens ConnectionModalWidget)
            ValueListenableBuilder<NetworkMetrics>(
              valueListenable: UdpService.instance.metrics,
              builder: (context, net, _) {
                final isLive = net.isConnected;
                return InkWell(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (context) => const SettingsScreen(
                          initialTab: SettingsTab.connection,
                        ),
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1C2733),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isLive
                            ? const Color(0xFF00E676)
                            : const Color(0xFF2E3E50),
                        width: 1.2,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isLive
                                ? const Color(0xFF00E676)
                                : const Color(0xFFFF1744),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          isLive ? 'UDP 50 HZ' : 'UDP OFF',
                          style: TextStyle(
                            color: isLive
                                ? const Color(0xFF00E676)
                                : const Color(0xFFD4E0EC),
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),

            const SizedBox(width: 8),

            // GYRO CAM Interactive Button
            ValueListenableBuilder<TiltTelemetry>(
              valueListenable: TiltSensorService.instance.telemetry,
              builder: (context, telem, _) {
                final isGyroActive = telem.isGyroCamActive;
                return GestureDetector(
                  onTapDown: (_) => _handleGyroCamTapDown(),
                  onTapUp: (_) => _handleGyroCamTapUp(),
                  onLongPress: _handleGyroCamLongPress,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: isGyroActive
                          ? const Color(0xFF0D2833)
                          : const Color(0xFF1C2733),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isGyroActive
                            ? const Color(0xFF00E5FF)
                            : const Color(0xFF2E3E50),
                        width: 1.2,
                      ),
                      boxShadow: isGyroActive
                          ? [
                              BoxShadow(
                                color: const Color(0xFF00E5FF)
                                    .withValues(alpha: 0.3),
                                blurRadius: 6,
                                spreadRadius: 0.5,
                              ),
                            ]
                          : null,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isGyroActive
                              ? Icons.videocam_rounded
                              : Icons.videocam_off_rounded,
                          size: 13,
                          color: isGyroActive
                              ? const Color(0xFF00E5FF)
                              : const Color(0xFF7E93A8),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          isGyroActive ? 'GYRO CAM : ACTIVE' : 'GYRO CAM : OFF',
                          style: TextStyle(
                            color: isGyroActive
                                ? const Color(0xFF00E5FF)
                                : const Color(0xFF7E93A8),
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),

            const SizedBox(width: 8),

            // Edit Layout Button (Drag & Drop Mode)
            ValueListenableBuilder<bool>(
              valueListenable: CustomButtonService.instance.isEditMode,
              builder: (context, isEditing, _) {
                return InkWell(
                  onTap: () {
                    HapticFeedback.mediumImpact();
                    CustomButtonService.instance.toggleEditMode();
                  },
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    height: 32,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      color: isEditing
                          ? const Color(0xFF00E5FF).withValues(alpha: 0.2)
                          : const Color(0xFF222E3A),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isEditing
                            ? const Color(0xFF00E5FF)
                            : const Color(0xFF334455),
                        width: 1.2,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.dashboard_customize_rounded,
                          size: 15,
                          color: isEditing
                              ? const Color(0xFF00E5FF)
                              : const Color(0xFFD4E0EC),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          isEditing ? 'EDITING' : 'LAYOUT',
                          style: TextStyle(
                            color: isEditing
                                ? const Color(0xFF00E5FF)
                                : const Color(0xFFD4E0EC),
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),

            const SizedBox(width: 8),

            // Settings Gear Button [*]
            InkWell(
              onTap: () {
                HapticFeedback.lightImpact();
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (context) => const SettingsScreen(),
                  ),
                );
              },
              borderRadius: BorderRadius.circular(8),
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: const Color(0xFF222E3A),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: const Color(0xFF334455),
                    width: 1.2,
                  ),
                ),
                child: const Icon(
                  Icons.settings,
                  size: 18,
                  color: Color(0xFFD4E0EC),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildTopActionButton({
    required String label,
    required IconData icon,
    int? buttonId,
    VoidCallback? onTap,
  }) {
    final bool isPressed =
        buttonId != null && _activeButtons.contains(buttonId);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) {
        HapticFeedback.lightImpact();
        if (buttonId != null) {
          setState(() {
            _activeButtons.add(buttonId);
          });
        } else {
          onTap?.call();
        }
      },
      onTapUp: (_) {
        if (buttonId != null) {
          Timer(const Duration(milliseconds: 200), () {
            if (mounted) {
              setState(() {
                _activeButtons.remove(buttonId);
              });
            }
          });
        }
      },
      onTapCancel: () {
        if (buttonId != null) {
          Timer(const Duration(milliseconds: 200), () {
            if (mounted) {
              setState(() {
                _activeButtons.remove(buttonId);
              });
            }
          });
        }
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 100),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isPressed
              ? const Color(0xFF00E5FF).withValues(alpha: 0.3)
              : const Color(0xFF1E2834),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isPressed
                ? const Color(0xFF00E5FF)
                : const Color(0xFF334556),
            width: isPressed ? 1.5 : 1.2,
          ),
          boxShadow: isPressed
              ? [
                  BoxShadow(
                    color: const Color(0xFF00E5FF).withValues(alpha: 0.5),
                    blurRadius: 8,
                    spreadRadius: 1,
                  ),
                ]
              : const [
                  BoxShadow(
                    color: Colors.black26,
                    blurRadius: 4,
                    offset: Offset(0, 2),
                  ),
                ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 13,
              color: isPressed
                  ? const Color(0xFF00E5FF)
                  : const Color(0xFF8FA3B8),
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: isPressed
                    ? const Color(0xFF00E5FF)
                    : const Color(0xFFD4E0EC),
                fontSize: 10,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.6,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Helper wrapper untuk membungkus elemen kokpit agar dapat di-drag & drop pada Edit Mode.
  Widget _buildDraggableCockpitItem({
    required String keyName,
    required String label,
    required CockpitElementPos pos,
    required double width,
    required double height,
    required bool isEditing,
    required double canvasWidth,
    required double canvasHeight,
    required bool snapToGrid,
    required double gridSize,
    required Widget child,
  }) {
    final double scale = pos.scale.clamp(0.5, 2.0);
    final double effWidth = width * scale;
    final double effHeight = height * scale;

    // 1. Hitung koordinat pixel berdasarkan normalized center (0.0 - 1.0)
    double pixelX = (pos.normalizedX * canvasWidth) - (effWidth / 2);
    double pixelY = (pos.normalizedY * canvasHeight) - (effHeight / 2);

    // 2. Batasi agar tetap berada di dalam kanvas kokpit
    final double maxX = (canvasWidth - effWidth).clamp(0.0, double.infinity);
    final double maxY = (canvasHeight - effHeight).clamp(0.0, double.infinity);
    pixelX = pixelX.clamp(0.0, maxX);
    pixelY = pixelY.clamp(0.0, maxY);

    if (!isEditing) {
      return Positioned(
        left: pixelX,
        top: pixelY,
        width: effWidth,
        height: effHeight,
        child: FittedBox(
          fit: BoxFit.contain,
          child: SizedBox(
            width: width,
            height: height,
            child: child,
          ),
        ),
      );
    }

    return Positioned(
      left: pixelX,
      top: pixelY,
      width: effWidth,
      height: effHeight,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanUpdate: (details) {
          double newPixelX = pixelX + details.delta.dx;
          double newPixelY = pixelY + details.delta.dy;

          if (snapToGrid && gridSize > 0) {
            newPixelX = (newPixelX / gridSize).round() * gridSize;
            newPixelY = (newPixelY / gridSize).round() * gridSize;
          }

          newPixelX = newPixelX.clamp(0.0, maxX);
          newPixelY = newPixelY.clamp(0.0, maxY);

          final newNormX = ((newPixelX + (effWidth / 2)) / canvasWidth).clamp(
            0.0,
            1.0,
          );
          final newNormY = ((newPixelY + (effHeight / 2)) / canvasHeight).clamp(
            0.0,
            1.0,
          );

          CustomButtonService.instance.updateElementPosition(
            keyName,
            pos.copyWith(normalizedX: newNormX, normalizedY: newNormY),
          );
        },
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // Kontrol dinonaktifkan dari event klik/geser gameplay selama edit mode
            IgnorePointer(
              child: FittedBox(
                fit: BoxFit.contain,
                child: SizedBox(
                  width: width,
                  height: height,
                  child: child,
                ),
              ),
            ),

            // Indikator visual border edit mode
            Positioned.fill(
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: const Color(0xFF00E5FF),
                    width: 1.5,
                  ),
                  color: const Color(0xFF00E5FF).withValues(alpha: 0.08),
                ),
              ),
            ),

            // Tombol Resize [-] dan [+] di pojok kanan atas elemen saat Edit Mode
            Positioned(
              top: 4,
              right: 4,
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF131D27).withValues(alpha: 0.95),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: const Color(0xFF00E5FF), width: 0.8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    InkWell(
                      onTap: () {
                        HapticFeedback.lightImpact();
                        final newScale = (scale - 0.1).clamp(0.6, 1.8);
                        CustomButtonService.instance.updateElementPosition(
                          keyName,
                          pos.copyWith(
                            scale: double.parse(newScale.toStringAsFixed(1)),
                          ),
                        );
                      },
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                        child: Icon(Icons.remove, size: 11, color: Color(0xFF00E5FF)),
                      ),
                    ),
                    Text(
                      '${(scale * 100).toInt()}%',
                      style: const TextStyle(
                        color: Color(0xFFE0E6ED),
                        fontSize: 8,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    InkWell(
                      onTap: () {
                        HapticFeedback.lightImpact();
                        final newScale = (scale + 0.1).clamp(0.6, 1.8);
                        CustomButtonService.instance.updateElementPosition(
                          keyName,
                          pos.copyWith(
                            scale: double.parse(newScale.toStringAsFixed(1)),
                          ),
                        );
                      },
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                        child: Icon(Icons.add, size: 11, color: Color(0xFF00E5FF)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// STEERING MODE Layout: Kanvas bebas dengan penataan posisi drag & drop interaktif.
  Widget _buildSteeringModeLayout() {
    return ValueListenableBuilder<bool>(
      valueListenable: CustomButtonService.instance.isEditMode,
      builder: (context, isEditing, _) {
        return ValueListenableBuilder<LayoutProfile>(
          valueListenable: CustomButtonService.instance.activeProfile,
          builder: (context, profile, _) {
            return ValueListenableBuilder<AppSettings>(
              valueListenable: SettingsService.instance.settings,
              builder: (context, settings, _) {
                return LayoutBuilder(
                  builder: (context, constraints) {
                    final canvasWidth = constraints.maxWidth;
                    final canvasHeight = constraints.maxHeight;
                    if (canvasWidth <= 0 || canvasHeight <= 0) {
                      return const SizedBox.shrink();
                    }

                    final positions = profile.elementPositions;
                    final defaultPositions =
                        LayoutProfile.defaultElementPositions();
                    final hasClutch = settings.enableClutchPedal;
                    final snap = profile.snapToGrid;
                    final grid = profile.gridSize;

                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        // 1. Setir (Steering Wheel Module)
                        _buildDraggableCockpitItem(
                          keyName: 'steering',
                          label: 'SETIR',
                          pos:
                              positions['steering'] ??
                              defaultPositions['steering']!,
                          width: 265.0,
                          height: 300.0,
                          isEditing: isEditing,
                          canvasWidth: canvasWidth,
                          canvasHeight: canvasHeight,
                          snapToGrid: snap,
                          gridSize: grid,
                          child: SteeringWheelWidget(
                            assetPath: _selectedWheelAsset,
                            size: 265.0,
                            maxAngleDegrees: settings.steeringMaxAngleDegrees,
                            autoSpringReturn: true,
                            onAngleChanged: _onSteeringChanged,
                            onRawDegreeChanged: _onSteeringDegreeChanged,
                            onHornPressed: _onHornPressed,
                            onHornReleased: _onHornReleased,
                            showDegreeBadge: false,
                          ),
                        ),

                        // 2. D-PAD Gamepad Arrows (▲, ▼, ◀, ▶)
                        _buildDraggableCockpitItem(
                          keyName: 'dpad',
                          label: 'D-PAD',
                          pos: positions['dpad'] ?? defaultPositions['dpad']!,
                          width: 96.0,
                          height: 96.0,
                          isEditing: isEditing,
                          canvasWidth: canvasWidth,
                          canvasHeight: canvasHeight,
                          snapToGrid: snap,
                          gridSize: grid,
                          child: DPadWidget(
                            activeButtons: _activeButtons,
                            onButtonChanged: _onCustomButtonChanged,
                          ),
                        ),

                        // 3. Tombol Nav Bawah (Gamepad Cluster: A, B, X, Y, LB, RB)
                        _buildDraggableCockpitItem(
                          keyName: 'navCluster',
                          label: 'TOMBOL BAWAH',
                          pos:
                              positions['navCluster'] ??
                              defaultPositions['navCluster']!,
                          width: 184.0,
                          height: 84.0,
                          isEditing: isEditing,
                          canvasWidth: canvasWidth,
                          canvasHeight: canvasHeight,
                          snapToGrid: snap,
                          gridSize: grid,
                          child: NavClusterWidget(
                            activeButtons: _activeButtons,
                            onButtonChanged: _onCustomButtonChanged,
                          ),
                        ),

                        // 3. Shifter (Sequential Shifter)
                        _buildDraggableCockpitItem(
                          keyName: 'shifter',
                          label: 'SHIFTER',
                          pos:
                              positions['shifter'] ??
                              defaultPositions['shifter']!,
                          width: 105.0,
                          height: 130.0,
                          isEditing: isEditing,
                          canvasWidth: canvasWidth,
                          canvasHeight: canvasHeight,
                          snapToGrid: snap,
                          gridSize: grid,
                          child: SequentialShifterWidget(
                            activeGear: _activeGear,
                            onShift: _onSequentialShift,
                            width: 105,
                            height: 130,
                          ),
                        ),

                        // 4. Handbrake Lever
                        _buildDraggableCockpitItem(
                          keyName: 'handbrake',
                          label: 'HANDBRAKE',
                          pos:
                              positions['handbrake'] ??
                              defaultPositions['handbrake']!,
                          width: 100.0,
                          height: 52.0,
                          isEditing: isEditing,
                          canvasWidth: canvasWidth,
                          canvasHeight: canvasHeight,
                          snapToGrid: snap,
                          gridSize: grid,
                          child: _buildHandbrakeLever(),
                        ),

                        // 5. Optional Clutch Pedal (Pedal Kopling)
                        if (hasClutch)
                          _buildDraggableCockpitItem(
                            keyName: 'clutch',
                            label: 'KOPLING',
                            pos:
                                positions['clutch'] ??
                                defaultPositions['clutch']!,
                            width: 66.0,
                            height: 105.0,
                            isEditing: isEditing,
                            canvasWidth: canvasWidth,
                            canvasHeight: canvasHeight,
                            snapToGrid: snap,
                            gridSize: grid,
                            child: AnalogPedalWidget(
                              label: 'CLUTCH',
                              assetPath: 'assets/images/pedal_rem_tight.png',
                              activeColor: const Color(0xFF00E5FF),
                              value: _clutch,
                              width: 66,
                              height: 105,
                              onChanged: (val) {
                                setState(() {
                                  _clutch = val;
                                });
                              },
                            ),
                          ),

                        // 6. Brake Pedal (Pedal Rem)
                        _buildDraggableCockpitItem(
                          keyName: 'brake',
                          label: 'PEDAL REM',
                          pos: positions['brake'] ?? defaultPositions['brake']!,
                          width: hasClutch ? 66.0 : 82.0,
                          height: 105.0,
                          isEditing: isEditing,
                          canvasWidth: canvasWidth,
                          canvasHeight: canvasHeight,
                          snapToGrid: snap,
                          gridSize: grid,
                          child: AnalogPedalWidget(
                            label: 'BRAKE',
                            assetPath: 'assets/images/pedal_rem_tight.png',
                            activeColor: const Color(0xFFFF1744),
                            value: _brake,
                            width: hasClutch ? 66 : 82,
                            height: 105,
                            onChanged: (val) {
                              setState(() {
                                _brake = val;
                              });
                            },
                          ),
                        ),

                        // 7. Gas / Throttle Pedal (Pedal Gas)
                        _buildDraggableCockpitItem(
                          keyName: 'gas',
                          label: 'PEDAL GAS',
                          pos: positions['gas'] ?? defaultPositions['gas']!,
                          width: 78.0,
                          height: 155.0,
                          isEditing: isEditing,
                          canvasWidth: canvasWidth,
                          canvasHeight: canvasHeight,
                          snapToGrid: snap,
                          gridSize: grid,
                          child: AnalogPedalWidget(
                            label: 'THROTTLE',
                            assetPath: 'assets/images/pedal_gas_tight.png',
                            activeColor: const Color(0xFF00E676),
                            value: _gas,
                            width: 78,
                            height: 155,
                            onChanged: (val) {
                              setState(() {
                                _gas = val;
                              });
                            },
                          ),
                        ),

                        // 8. Free Look Camera Joystick (2D Analog Free Look Cam)
                        _buildDraggableCockpitItem(
                          keyName: 'cameraJoystick',
                          label: 'FREE LOOK CAM',
                          pos:
                              positions['cameraJoystick'] ??
                              defaultPositions['cameraJoystick']!,
                          width: 96.0,
                          height: 96.0,
                          isEditing: isEditing,
                          canvasWidth: canvasWidth,
                          canvasHeight: canvasHeight,
                          snapToGrid: snap,
                          gridSize: grid,
                          child: CameraJoystickWidget(
                            onChanged: _onCameraJoystickChanged,
                            onRecenter: () => _triggerMomentaryButton(23),
                          ),
                        ),
                      ],
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }

  /// TILT MODE Layout: Kanvas bebas dengan penataan posisi drag & drop interaktif,
  /// sinkron dengan fitur-fitur Steer Mode (Horizon Indicator, D-Pad, Tombol Bawah,
  /// Sequential Shifter, Handbrake, Pedal Rem & Gas, Kopling, Free Look Cam, dan Klakson).
  Widget _buildTiltModeLayout() {
    return ValueListenableBuilder<bool>(
      valueListenable: CustomButtonService.instance.isEditMode,
      builder: (context, isEditing, _) {
        return ValueListenableBuilder<LayoutProfile>(
          valueListenable: CustomButtonService.instance.activeProfile,
          builder: (context, profile, _) {
            return ValueListenableBuilder<AppSettings>(
              valueListenable: SettingsService.instance.settings,
              builder: (context, settings, _) {
                return LayoutBuilder(
                  builder: (context, constraints) {
                    final canvasWidth = constraints.maxWidth;
                    final canvasHeight = constraints.maxHeight;
                    if (canvasWidth <= 0 || canvasHeight <= 0) {
                      return const SizedBox.shrink();
                    }

                    final positions = profile.elementPositions;
                    final defaultPositions =
                        LayoutProfile.defaultTiltElementPositions();
                    final hasClutch = settings.enableClutchPedal;
                    final snap = profile.snapToGrid;
                    final grid = profile.gridSize;

                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        // 1. Artificial Horizon Gauge (Indikator Kemiringan Setir & Klakson)
                        _buildDraggableCockpitItem(
                          keyName: 'horizon',
                          label: 'HORIZON',
                          pos: positions['horizon'] ??
                              defaultPositions['horizon']!,
                          width: 190.0,
                          height: 190.0,
                          isEditing: isEditing,
                          canvasWidth: canvasWidth,
                          canvasHeight: canvasHeight,
                          snapToGrid: snap,
                          gridSize: grid,
                          child: RepaintBoundary(
                            child: ArtificialHorizonGaugeWidget(
                              angleDeg: _steeringAngleDeg,
                              maxAngleDeg: settings.tiltMaxAngle,
                              pitchDeg:
                                  TiltSensorService.instance.current.pitchDeg,
                              isCalibrated:
                                  TiltSensorService.instance.current.isCalibrated,
                              size: 190.0,
                              onHornPressed: _onHornPressed,
                              onHornReleased: _onHornReleased,
                            ),
                          ),
                        ),

                        // 2. D-PAD Gamepad Arrows (▲, ▼, ◀, ▶)
                        _buildDraggableCockpitItem(
                          keyName: 'dpad',
                          label: 'D-PAD',
                          pos: positions['dpad'] ?? defaultPositions['dpad']!,
                          width: 96.0,
                          height: 96.0,
                          isEditing: isEditing,
                          canvasWidth: canvasWidth,
                          canvasHeight: canvasHeight,
                          snapToGrid: snap,
                          gridSize: grid,
                          child: DPadWidget(
                            activeButtons: _activeButtons,
                            onButtonChanged: _onCustomButtonChanged,
                          ),
                        ),

                        // 3. Tombol Nav Bawah (Gamepad Cluster: A, B, X, Y, LB, RB)
                        _buildDraggableCockpitItem(
                          keyName: 'navCluster',
                          label: 'TOMBOL BAWAH',
                          pos: positions['navCluster'] ??
                              defaultPositions['navCluster']!,
                          width: 184.0,
                          height: 84.0,
                          isEditing: isEditing,
                          canvasWidth: canvasWidth,
                          canvasHeight: canvasHeight,
                          snapToGrid: snap,
                          gridSize: grid,
                          child: NavClusterWidget(
                            activeButtons: _activeButtons,
                            onButtonChanged: _onCustomButtonChanged,
                          ),
                        ),

                        // 4. Shifter (Sequential Shifter: Gigi 1-6, N, R)
                        _buildDraggableCockpitItem(
                          keyName: 'shifter',
                          label: 'SHIFTER',
                          pos: positions['shifter'] ??
                              defaultPositions['shifter']!,
                          width: 105.0,
                          height: 130.0,
                          isEditing: isEditing,
                          canvasWidth: canvasWidth,
                          canvasHeight: canvasHeight,
                          snapToGrid: snap,
                          gridSize: grid,
                          child: SequentialShifterWidget(
                            activeGear: _activeGear,
                            onShift: _onSequentialShift,
                            width: 105,
                            height: 130,
                          ),
                        ),

                        // 5. Handbrake Lever
                        _buildDraggableCockpitItem(
                          keyName: 'handbrake',
                          label: 'HANDBRAKE',
                          pos: positions['handbrake'] ??
                              defaultPositions['handbrake']!,
                          width: 100.0,
                          height: 52.0,
                          isEditing: isEditing,
                          canvasWidth: canvasWidth,
                          canvasHeight: canvasHeight,
                          snapToGrid: snap,
                          gridSize: grid,
                          child: _buildHandbrakeLever(),
                        ),

                        // 6. Optional Clutch Pedal (Pedal Kopling)
                        if (hasClutch)
                          _buildDraggableCockpitItem(
                            keyName: 'clutch',
                            label: 'KOPLING',
                            pos: positions['clutch'] ??
                                defaultPositions['clutch']!,
                            width: 66.0,
                            height: 105.0,
                            isEditing: isEditing,
                            canvasWidth: canvasWidth,
                            canvasHeight: canvasHeight,
                            snapToGrid: snap,
                            gridSize: grid,
                            child: AnalogPedalWidget(
                              label: 'CLUTCH',
                              assetPath: 'assets/images/pedal_rem_tight.png',
                              activeColor: const Color(0xFF00E5FF),
                              value: _clutch,
                              width: 66,
                              height: 105,
                              onChanged: (val) {
                                setState(() {
                                  _clutch = val;
                                });
                              },
                            ),
                          ),

                        // 7. Brake Pedal (Pedal Rem)
                        _buildDraggableCockpitItem(
                          keyName: 'brake',
                          label: 'PEDAL REM',
                          pos: positions['brake'] ?? defaultPositions['brake']!,
                          width: hasClutch ? 66.0 : 82.0,
                          height: 105.0,
                          isEditing: isEditing,
                          canvasWidth: canvasWidth,
                          canvasHeight: canvasHeight,
                          snapToGrid: snap,
                          gridSize: grid,
                          child: AnalogPedalWidget(
                            label: 'BRAKE',
                            assetPath: 'assets/images/pedal_rem_tight.png',
                            activeColor: const Color(0xFFFF1744),
                            value: _brake,
                            width: hasClutch ? 66 : 82,
                            height: 105,
                            onChanged: (val) {
                              setState(() {
                                _brake = val;
                              });
                            },
                          ),
                        ),

                        // 8. Gas / Throttle Pedal (Pedal Gas)
                        _buildDraggableCockpitItem(
                          keyName: 'gas',
                          label: 'PEDAL GAS',
                          pos: positions['gas'] ?? defaultPositions['gas']!,
                          width: 78.0,
                          height: 155.0,
                          isEditing: isEditing,
                          canvasWidth: canvasWidth,
                          canvasHeight: canvasHeight,
                          snapToGrid: snap,
                          gridSize: grid,
                          child: AnalogPedalWidget(
                            label: 'THROTTLE',
                            assetPath: 'assets/images/pedal_gas_tight.png',
                            activeColor: const Color(0xFF00E676),
                            value: _gas,
                            width: 78,
                            height: 155,
                            onChanged: (val) {
                              setState(() {
                                _gas = val;
                              });
                            },
                          ),
                        ),

                        // 9. Free Look Camera Joystick (2D Analog Free Look Cam)
                        _buildDraggableCockpitItem(
                          keyName: 'cameraJoystick',
                          label: 'FREE LOOK CAM',
                          pos: positions['cameraJoystick'] ??
                              defaultPositions['cameraJoystick']!,
                          width: 96.0,
                          height: 96.0,
                          isEditing: isEditing,
                          canvasWidth: canvasWidth,
                          canvasHeight: canvasHeight,
                          snapToGrid: snap,
                          gridSize: grid,
                          child: CameraJoystickWidget(
                            onChanged: _onCameraJoystickChanged,
                            onRecenter: () => _triggerMomentaryButton(23),
                          ),
                        ),
                      ],
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }

  /// Handbrake lever widget switching between pulled and released image assets.
  Widget _buildHandbrakeLever() {
    final asset = _isHandbrakeActive
        ? 'assets/images/handbrake_tight.png'
        : 'assets/images/handbrake_down_tight.png';

    return GestureDetector(
      onTap: _toggleHandbrake,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: 100,
        height: 52,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: _isHandbrakeActive
              ? const Color(0xFFFF1744).withValues(alpha: 0.15)
              : const Color(0xFF16202A),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: _isHandbrakeActive
                ? const Color(0xFFFF1744)
                : const Color(0xFF283647),
            width: 1.2,
          ),
        ),
        child: Image.asset(
          asset,
          fit: BoxFit.contain,
          errorBuilder: (context, error, stackTrace) {
            return Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.pan_tool_alt_rounded,
                  size: 18,
                  color: _isHandbrakeActive
                      ? const Color(0xFFFF1744)
                      : Colors.white60,
                ),
                const SizedBox(width: 4),
                Text(
                  _isHandbrakeActive ? 'PARK ON' : 'PARK OFF',
                  style: TextStyle(
                    color: _isHandbrakeActive
                        ? const Color(0xFFFF1744)
                        : Colors.white60,
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
