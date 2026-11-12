import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Gamepad Button Cluster Widget matching standard console controllers (A, B, X, Y, LB, RB).
///
/// Layout (2 rows x 3 columns):
/// Row 1 (Top):    [ LB ]   [ Y ]   [ RB ]
/// Row 2 (Bottom): [ X  ]   [ A ]   [ B  ]
///
/// vJoy Button Mapping:
/// - A  -> Button 1 (Green)
/// - B  -> Button 2 (Red)
/// - X  -> Button 3 (Cyan/Blue)
/// - Y  -> Button 4 (Yellow/Amber)
/// - LB -> Button 5 (Silver/Gunmetal)
/// - RB -> Button 6 (Silver/Gunmetal)
class NavClusterWidget extends StatefulWidget {
  final VoidCallback? onAPressed;
  final VoidCallback? onBPressed;
  final VoidCallback? onXPressed;
  final VoidCallback? onYPressed;
  final VoidCallback? onLBPressed;
  final VoidCallback? onRBPressed;
  final void Function(int buttonId, bool isPressed)? onButtonChanged;
  final Set<int>? activeButtons;
  final double buttonWidth;
  final double buttonHeight;

  const NavClusterWidget({
    super.key,
    this.onAPressed,
    this.onBPressed,
    this.onXPressed,
    this.onYPressed,
    this.onLBPressed,
    this.onRBPressed,
    this.onButtonChanged,
    this.activeButtons,
    this.buttonWidth = 50.0,
    this.buttonHeight = 34.0,
  });

  @override
  State<NavClusterWidget> createState() => _NavClusterWidgetState();
}

class _NavClusterWidgetState extends State<NavClusterWidget> {
  final Set<String> _localPressed = <String>{};
  final Map<String, DateTime> _pressDownTimes = <String, DateTime>{};
  final Map<String, Timer> _releaseTimers = <String, Timer>{};

  @override
  void dispose() {
    for (final timer in _releaseTimers.values) {
      timer.cancel();
    }
    _releaseTimers.clear();
    super.dispose();
  }

  void _handlePressDown(String label, int buttonId, VoidCallback? callback) {
    _releaseTimers[label]?.cancel();
    _releaseTimers.remove(label);
    _pressDownTimes[label] = DateTime.now();
    setState(() {
      _localPressed.add(label);
    });
    HapticFeedback.lightImpact();
    callback?.call();
    widget.onButtonChanged?.call(buttonId, true);
  }

  void _handlePressUp(String label, int buttonId) {
    final downTime = _pressDownTimes[label];
    final elapsed = downTime != null
        ? DateTime.now().difference(downTime).inMilliseconds
        : 180;
    final remaining = (180 - elapsed).clamp(0, 180);

    _releaseTimers[label]?.cancel();
    _releaseTimers[label] = Timer(Duration(milliseconds: remaining), () {
      if (mounted) {
        setState(() {
          _localPressed.remove(label);
        });
      }
      widget.onButtonChanged?.call(buttonId, false);
    });
  }

  bool _isButtonPressed(String label, int buttonId) {
    if (_localPressed.contains(label)) return true;
    if (widget.activeButtons != null && widget.activeButtons!.contains(buttonId)) return true;
    return false;
  }

  Widget _buildGamepadButton({
    required String label,
    required int buttonId,
    required Color color,
    required VoidCallback? callback,
  }) {
    final bool isPressed = _isButtonPressed(label, buttonId);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _handlePressDown(label, buttonId, callback),
      onTapUp: (_) => _handlePressUp(label, buttonId),
      onTapCancel: () => _handlePressUp(label, buttonId),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 100),
        width: widget.buttonWidth,
        height: widget.buttonHeight,
        decoration: BoxDecoration(
          color: isPressed ? color.withValues(alpha: 0.30) : const Color(0xFF1E2833),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isPressed ? color : color.withValues(alpha: 0.45),
            width: isPressed ? 1.8 : 1.2,
          ),
          boxShadow: isPressed
              ? [
                  BoxShadow(
                    color: color.withValues(alpha: 0.55),
                    blurRadius: 8,
                    spreadRadius: 1,
                  ),
                ]
              : const [
                  BoxShadow(
                    color: Colors.black38,
                    blurRadius: 3,
                    offset: Offset(0, 1.5),
                  ),
                ],
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              color: isPressed ? Colors.white : color,
              fontSize: label.length > 1 ? 11 : 13,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.5,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF161F28).withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF263545), width: 1.0),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Row 1: [ LB ]  [ Y ]  [ RB ]
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildGamepadButton(
                label: 'LB',
                buttonId: 5,
                color: const Color(0xFF90A4AE),
                callback: widget.onLBPressed,
              ),
              const SizedBox(width: 6),
              _buildGamepadButton(
                label: 'Y',
                buttonId: 4,
                color: const Color(0xFFFFD600),
                callback: widget.onYPressed,
              ),
              const SizedBox(width: 6),
              _buildGamepadButton(
                label: 'RB',
                buttonId: 6,
                color: const Color(0xFF90A4AE),
                callback: widget.onRBPressed,
              ),
            ],
          ),
          const SizedBox(height: 6),

          // Row 2: [ X ]  [ A ]  [ B ]
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildGamepadButton(
                label: 'X',
                buttonId: 3,
                color: const Color(0xFF00E5FF),
                callback: widget.onXPressed,
              ),
              const SizedBox(width: 6),
              _buildGamepadButton(
                label: 'A',
                buttonId: 1,
                color: const Color(0xFF00E676),
                callback: widget.onAPressed,
              ),
              const SizedBox(width: 6),
              _buildGamepadButton(
                label: 'B',
                buttonId: 2,
                color: const Color(0xFFFF1744),
                callback: widget.onBPressed,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
