import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Representasi paket haptik getaran yang diterima dari PC Companion.
class HapticFeedbackEvent {
  final int lowMotor;
  final int highMotor;
  final int durationMs;
  final int effectType;
  final DateTime timestamp;

  const HapticFeedbackEvent({
    required this.lowMotor,
    required this.highMotor,
    required this.durationMs,
    required this.effectType,
    required this.timestamp,
  });

  bool get isStop => effectType == 0 || (lowMotor == 0 && highMotor == 0);
}

/// Layanan penanganan efek getaran Force Feedback (FFB) haptic dari game PC.
/// Menerima paket biner 6-byte dari UDP downlink dan memicu motor vibrasi Android via MethodChannel.
class HapticService {
  HapticService._internal();

  static final HapticService instance = HapticService._internal();

  static const MethodChannel _channel = MethodChannel('com.example.vidric/haptic');

  int _lastTriggerTimeMs = 0;

  final ValueNotifier<HapticFeedbackEvent?> lastEvent =
      ValueNotifier<HapticFeedbackEvent?>(null);

  /// Memicu efek getaran haptik dengan intensitas dan tipe tertentu.
  Future<void> trigger({
    required int lowMotor,
    required int highMotor,
    required int durationMs,
    required int effectType,
  }) async {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    // Throttle 15 ms untuk menjaga performa IPC Android
    if (effectType != 0 && (nowMs - _lastTriggerTimeMs < 15)) {
      return;
    }
    _lastTriggerTimeMs = nowMs;

    final event = HapticFeedbackEvent(
      lowMotor: lowMotor,
      highMotor: highMotor,
      durationMs: durationMs,
      effectType: effectType,
      timestamp: DateTime.now(),
    );
    lastEvent.value = event;

    try {
      await _channel.invokeMethod('triggerHaptic', <String, dynamic>{
        'lowMotor': lowMotor,
        'highMotor': highMotor,
        'durationMs': durationMs,
        'effectType': effectType,
      });
    } on PlatformException catch (e) {
      debugPrint('HapticService PlatformException: $e');
    } on MissingPluginException {
      // Ditangani untuk lingkungan unit test non-Android
    } catch (e) {
      debugPrint('HapticService Unexpected error: $e');
    }
  }

  /// Menghentikan seluruh getaran aktif seketika.
  Future<void> stop() async {
    _lastTriggerTimeMs = 0;
    lastEvent.value = HapticFeedbackEvent(
      lowMotor: 0,
      highMotor: 0,
      durationMs: 0,
      effectType: 0,
      timestamp: DateTime.now(),
    );
    try {
      await _channel.invokeMethod('stopHaptic');
    } on PlatformException catch (e) {
      debugPrint('HapticService stop error: $e');
    } on MissingPluginException {
      // Lingkungan unit test
    } catch (_) {}
  }
}
