import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Gamepad Directional Pad (D-Pad Arrow) Widget for Menu and UI Navigation.
///
/// Layout:
///         [ ▲ UP ]
/// [ ◀ LEFT ] ( • ) [ RIGHT ▶ ]
///        [ ▼ DOWN ]
///
/// vJoy Button Mapping:
/// - UP    -> Button 24
/// - DOWN  -> Button 25
/// - LEFT  -> Button 26
/// - RIGHT -> Button 27
class DPadWidget extends StatefulWidget {
  final void Function(int buttonId, bool isPressed)? onButtonChanged;
  final VoidCallback? onUpPressed;
  final VoidCallback? onDownPressed;
  final VoidCallback? onLeftPressed;
  final VoidCallback? onRightPressed;
  final Set<int>? activeButtons;
  final double size;
  final int upButtonId;
  final int downButtonId;
  final int leftButtonId;
  final int rightButtonId;

  const DPadWidget({
    super.key,
    this.onButtonChanged,
    this.onUpPressed,
    this.onDownPressed,
    this.onLeftPressed,
    this.onRightPressed,
    this.activeButtons,
    this.size = 96.0,
    this.upButtonId = 24,
    this.downButtonId = 25,
    this.leftButtonId = 26,
    this.rightButtonId = 27,
  });

  @override
  State<DPadWidget> createState() => _DPadWidgetState();
}

class _DPadWidgetState extends State<DPadWidget> {
  final Set<int> _localPressed = <int>{};
  final Map<int, DateTime> _pressDownTimes = <int, DateTime>{};
  final Map<int, Timer> _releaseTimers = <int, Timer>{};

  @override
  void dispose() {
    for (final timer in _releaseTimers.values) {
      timer.cancel();
    }
    _releaseTimers.clear();
    super.dispose();
  }

  void _triggerSpecificCallback(int buttonId) {
    if (buttonId == widget.upButtonId) {
      widget.onUpPressed?.call();
    } else if (buttonId == widget.downButtonId) {
      widget.onDownPressed?.call();
    } else if (buttonId == widget.leftButtonId) {
      widget.onLeftPressed?.call();
    } else if (buttonId == widget.rightButtonId) {
      widget.onRightPressed?.call();
    }
  }

  void _updateTouchDirection(Offset localPos) {
    final double center = widget.size / 2;
    final double dx = localPos.dx - center;
    final double dy = localPos.dy - center;
    final double distance = math.sqrt(dx * dx + dy * dy);

    final Set<int> targetButtons = <int>{};
    // Jika sentuhan berada di luar deadzone tengah (10% radius)
    if (distance >= widget.size * 0.10) {
      final double deg = math.atan2(dy, dx) * 180 / math.pi;

      // 8-Way Angular Direction Sectors
      if (deg >= -112.5 && deg < -67.5) {
        // Murni Atas (▲)
        targetButtons.add(widget.upButtonId);
      } else if (deg >= -67.5 && deg < -22.5) {
        // Diagonal Atas-Kanan (▲▶)
        targetButtons.add(widget.upButtonId);
        targetButtons.add(widget.rightButtonId);
      } else if (deg >= -22.5 && deg < 22.5) {
        // Murni Kanan (▶)
        targetButtons.add(widget.rightButtonId);
      } else if (deg >= 22.5 && deg < 67.5) {
        // Diagonal Bawah-Kanan (▼▶)
        targetButtons.add(widget.downButtonId);
        targetButtons.add(widget.rightButtonId);
      } else if (deg >= 67.5 && deg < 112.5) {
        // Murni Bawah (▼)
        targetButtons.add(widget.downButtonId);
      } else if (deg >= 112.5 && deg < 157.5) {
        // Diagonal Bawah-Kiri (◀▼)
        targetButtons.add(widget.downButtonId);
        targetButtons.add(widget.leftButtonId);
      } else if (deg >= -157.5 && deg < -112.5) {
        // Diagonal Atas-Kiri (▲◀)
        targetButtons.add(widget.upButtonId);
        targetButtons.add(widget.leftButtonId);
      } else {
        // Murni Kiri (◀)
        targetButtons.add(widget.leftButtonId);
      }
    }

    // Identifikasi tombol yang baru ditekan vs yang dilepas
    final toPress = targetButtons.difference(_localPressed);
    final toRelease = _localPressed.difference(targetButtons);

    for (final b in toRelease) {
      _releaseTimers[b]?.cancel();
      _releaseTimers.remove(b);
      widget.onButtonChanged?.call(b, false);
    }

    for (final b in toPress) {
      _releaseTimers[b]?.cancel();
      _releaseTimers.remove(b);
      _pressDownTimes[b] = DateTime.now();
      _triggerSpecificCallback(b);
      widget.onButtonChanged?.call(b, true);
    }

    if (toPress.isNotEmpty) {
      HapticFeedback.lightImpact();
    }

    setState(() {
      _localPressed.clear();
      _localPressed.addAll(targetButtons);
    });
  }

  void _handleTouchEnd() {
    // Berikan jeda minimum 120ms agar paket UDP sempat terkirim sebelum state kembali netral
    for (final buttonId in Set<int>.from(_localPressed)) {
      final downTime = _pressDownTimes[buttonId];
      final elapsed = downTime != null
          ? DateTime.now().difference(downTime).inMilliseconds
          : 120;
      final remaining = (120 - elapsed).clamp(0, 120);

      _releaseTimers[buttonId]?.cancel();
      _releaseTimers[buttonId] = Timer(Duration(milliseconds: remaining), () {
        if (mounted) {
          setState(() {
            _localPressed.remove(buttonId);
          });
        }
        widget.onButtonChanged?.call(buttonId, false);
      });
    }
  }

  bool _isButtonPressed(int buttonId) {
    if (_localPressed.contains(buttonId)) return true;
    if (widget.activeButtons != null && widget.activeButtons!.contains(buttonId)) return true;
    return false;
  }

  Widget _buildArrowArm({
    required IconData icon,
    required int buttonId,
    required double width,
    required double height,
    BorderRadius? borderRadius,
  }) {
    final bool isPressed = _isButtonPressed(buttonId);
    const Color activeColor = Color(0xFF00E5FF);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 100),
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: isPressed
            ? activeColor.withValues(alpha: 0.35)
            : const Color(0xFF1E2833),
        borderRadius: borderRadius ?? BorderRadius.circular(6),
        border: Border.all(
          color: isPressed ? activeColor : const Color(0xFF334455),
          width: isPressed ? 1.6 : 1.0,
        ),
        boxShadow: isPressed
            ? [
                BoxShadow(
                  color: activeColor.withValues(alpha: 0.55),
                  blurRadius: 8,
                  spreadRadius: 1,
                ),
              ]
            : const [
                BoxShadow(
                  color: Colors.black26,
                  blurRadius: 2,
                  offset: Offset(0, 1),
                ),
              ],
      ),
      child: Center(
        child: Icon(
          icon,
          size: 20,
          color: isPressed ? Colors.white : const Color(0xFFBAC7D5),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final btnArmSize = widget.size * 0.34;
    final centerCoreSize = widget.size * 0.28;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanDown: (details) => _updateTouchDirection(details.localPosition),
      onPanStart: (details) => _updateTouchDirection(details.localPosition),
      onPanUpdate: (details) => _updateTouchDirection(details.localPosition),
      onPanEnd: (_) => _handleTouchEnd(),
      onPanCancel: () => _handleTouchEnd(),
      child: Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          color: const Color(0xFF141D26).withValues(alpha: 0.88),
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0xFF263748), width: 1.2),
          boxShadow: const [
            BoxShadow(
              color: Colors.black45,
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Center Core Hub
            Container(
              width: centerCoreSize,
              height: centerCoreSize,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF1B242F),
                border: Border.all(color: const Color(0xFF2E3E50), width: 1.0),
              ),
              child: Center(
                child: Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(0xFF455A64),
                  ),
                ),
              ),
            ),

            // UP Arrow (▲)
            Positioned(
              top: 2,
              child: _buildArrowArm(
                icon: Icons.keyboard_arrow_up_rounded,
                buttonId: widget.upButtonId,
                width: btnArmSize,
                height: btnArmSize,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(8), bottom: Radius.circular(3)),
              ),
            ),

            // DOWN Arrow (▼)
            Positioned(
              bottom: 2,
              child: _buildArrowArm(
                icon: Icons.keyboard_arrow_down_rounded,
                buttonId: widget.downButtonId,
                width: btnArmSize,
                height: btnArmSize,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(3), bottom: Radius.circular(8)),
              ),
            ),

            // LEFT Arrow (◀)
            Positioned(
              left: 2,
              child: _buildArrowArm(
                icon: Icons.keyboard_arrow_left_rounded,
                buttonId: widget.leftButtonId,
                width: btnArmSize,
                height: btnArmSize,
                borderRadius: const BorderRadius.horizontal(left: Radius.circular(8), right: Radius.circular(3)),
              ),
            ),

            // RIGHT Arrow (▶)
            Positioned(
              right: 2,
              child: _buildArrowArm(
                icon: Icons.keyboard_arrow_right_rounded,
                buttonId: widget.rightButtonId,
                width: btnArmSize,
                height: btnArmSize,
                borderRadius: const BorderRadius.horizontal(left: Radius.circular(3), right: Radius.circular(8)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

