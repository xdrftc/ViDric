import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Interactive Manual H-Pattern Shifter Widget.
///
/// Features:
/// - Slide / Drag interaction: pengguna dapat menggeser (slide) tuas persneling
///   secara bebas mengikuti alur H-gate seperti tuas mobil manual sungguhan.
/// - Tap to shift: pengguna juga tetap dapat menyentuh slot gigi secara instan.
/// - Uses authentic `persneling_tight.png` gate asset with cyan glow numbers 1 3 5 / 2 4 6.
/// - Smooth animated shift knob with notch physics snapping into slots (1, 2, 3, 4, 5, 6, N, R).
/// - Discrete vJoy button triggering (Gears 1-6 = Buttons 12-17, R = Button 18, N = Release all).
/// - Tactile haptic notch-lock feedback upon gear engagement.
class HPatternShifterWidget extends StatefulWidget {
  final String activeGear; // 'N', '1', '2', '3', '4', '5', '6', 'R'
  final void Function(String gear, int? vjoyButton) onGearChanged;
  final double width;
  final double height;

  const HPatternShifterWidget({
    super.key,
    required this.activeGear,
    required this.onGearChanged,
    this.width = 110.0,
    this.height = 145.0,
  });

  @override
  State<HPatternShifterWidget> createState() => _HPatternShifterWidgetState();
}

class _HPatternShifterWidgetState extends State<HPatternShifterWidget> {
  // vJoy button mappings:
  // 1 -> Btn 12, 2 -> Btn 13, 3 -> Btn 14, 4 -> Btn 15, 5 -> Btn 16, 6 -> Btn 17, R -> Btn 18
  static const Map<String, int> _gearVJoyMap = {
    '1': 12,
    '2': 13,
    '3': 14,
    '4': 15,
    '5': 16,
    '6': 17,
    'R': 18,
  };

  bool _isDragging = false;
  Alignment? _dragAlignment;
  String? _hoveredGear;

  Alignment _getKnobAlignment(String gear) {
    switch (gear) {
      case '1':
        return const Alignment(-0.62, -0.68);
      case '2':
        return const Alignment(-0.62, 0.68);
      case '3':
        return const Alignment(0.0, -0.68);
      case '4':
        return const Alignment(0.0, 0.68);
      case '5':
        return const Alignment(0.62, -0.68);
      case '6':
        return const Alignment(0.62, 0.68);
      case 'R':
        return const Alignment(-0.95, -0.68);
      case 'N':
      default:
        return const Alignment(0.0, 0.0);
    }
  }

  /// Menentukan gigi terdekat berdasarkan posisi alignment relatif [-1.0 s/d 1.0].
  String _detectGearFromAlignment(double ax, double ay) {
    // 1. Slot Mundur (Reverse R) di pojok kiri atas
    if (ax <= -0.78 && ay <= -0.28) {
      return 'R';
    }

    // 2. Baris Atas (Gigi 1, 3, 5)
    if (ay <= -0.28) {
      if (ax < -0.31) {
        return '1';
      } else if (ax <= 0.31) {
        return '3';
      } else {
        return '5';
      }
    }

    // 3. Baris Bawah (Gigi 2, 4, 6)
    if (ay >= 0.28) {
      if (ax < -0.31) {
        return '2';
      } else if (ax <= 0.31) {
        return '4';
      } else {
        return '6';
      }
    }

    // 4. Koridor Horizontal Tengah (Netral N)
    return 'N';
  }

  void _selectGear(String gear) {
    if (widget.activeGear != gear) {
      HapticFeedback.mediumImpact();
      final vjoyBtn = _gearVJoyMap[gear];
      widget.onGearChanged(gear, vjoyBtn);
    }
  }

  void _updateDragPosition(Offset localPos) {
    final double ax = ((localPos.dx / widget.width) * 2.0 - 1.0).clamp(-1.0, 1.0);
    final double ay = ((localPos.dy / widget.height) * 2.0 - 1.0).clamp(-1.0, 1.0);

    final detectedGear = _detectGearFromAlignment(ax, ay);

    if (detectedGear != _hoveredGear) {
      HapticFeedback.selectionClick();
      _hoveredGear = detectedGear;
    }

    setState(() {
      _dragAlignment = Alignment(ax, ay);
    });
  }

  void _handlePanStart(DragStartDetails details) {
    _isDragging = true;
    _updateDragPosition(details.localPosition);
  }

  void _handlePanUpdate(DragUpdateDetails details) {
    _updateDragPosition(details.localPosition);
  }

  void _handlePanEnd(DragEndDetails details) {
    final selected = _hoveredGear ?? widget.activeGear;
    setState(() {
      _isDragging = false;
      _dragAlignment = null;
      _hoveredGear = null;
    });
    _selectGear(selected);
  }

  void _handlePanCancel() {
    setState(() {
      _isDragging = false;
      _dragAlignment = null;
      _hoveredGear = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final displayGear = _isDragging ? (_hoveredGear ?? widget.activeGear) : widget.activeGear;
    final knobAlignment = _isDragging
        ? (_dragAlignment ?? _getKnobAlignment(widget.activeGear))
        : _getKnobAlignment(widget.activeGear);

    final isReverse = displayGear == 'R';
    final isNeutral = displayGear == 'N';
    final activeColor = isReverse
        ? const Color(0xFFFF1744)
        : (isNeutral ? Colors.white70 : const Color(0xFF00E5FF));

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: _handlePanStart,
      onPanUpdate: _handlePanUpdate,
      onPanEnd: _handlePanEnd,
      onPanCancel: _handlePanCancel,
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: const Color(0xFF141C24),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: _isDragging ? const Color(0xFF00E5FF).withValues(alpha: 0.5) : const Color(0xFF283647),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.45),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Background Gate Image Asset
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.asset(
                'assets/images/persneling_tight.png',
                width: widget.width,
                height: widget.height,
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) {
                  return _buildFallbackGate();
                },
              ),
            ),

            // Tap Target Overlay Matrix for slots
            _buildTapSlots(),

            // Animated Shift Knob with 1:1 Smooth Drag & Spring Snap Physics
            AnimatedAlign(
              duration: _isDragging ? Duration.zero : const Duration(milliseconds: 180),
              curve: Curves.easeOutBack,
              alignment: knobAlignment,
              child: GestureDetector(
                onTap: () {
                  if (widget.activeGear != 'N') {
                    _selectGear('N');
                  }
                },
                child: Container(
                  width: _isDragging ? 36 : 32,
                  height: _isDragging ? 36 : 32,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF1E2834),
                    border: Border.all(
                      color: activeColor,
                      width: _isDragging ? 2.8 : 2.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: activeColor.withValues(alpha: _isDragging ? 0.6 : 0.4),
                        blurRadius: _isDragging ? 14 : (!isNeutral ? 10 : 4),
                        spreadRadius: _isDragging ? 2 : 1,
                      ),
                    ],
                  ),
                  child: Center(
                    child: Text(
                      displayGear,
                      style: TextStyle(
                        color: activeColor,
                        fontSize: _isDragging ? 13 : 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Neutral Line Tap Target (Center bar)
            Positioned(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () => _selectGear('N'),
                child: const SizedBox(
                  width: 60,
                  height: 24,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTapSlots() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        // Top Row Slots: [R] [1] [3] [5]
        Padding(
          padding: const EdgeInsets.only(top: 8.0, left: 6, right: 6),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildSlotTarget('R'),
                const SizedBox(width: 4),
                _buildSlotTarget('1'),
                const SizedBox(width: 4),
                _buildSlotTarget('3'),
                const SizedBox(width: 4),
                _buildSlotTarget('5'),
              ],
            ),
          ),
        ),

        // Bottom Row Slots: [2] [4] [6]
        Padding(
          padding: const EdgeInsets.only(bottom: 8.0, left: 6, right: 6),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                const SizedBox(width: 26),
                const SizedBox(width: 4),
                _buildSlotTarget('2'),
                const SizedBox(width: 4),
                _buildSlotTarget('4'),
                const SizedBox(width: 4),
                _buildSlotTarget('6'),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSlotTarget(String gear) {
    final isActive = (_hoveredGear ?? widget.activeGear) == gear;
    final gearColor = gear == 'R' ? const Color(0xFFFF1744) : const Color(0xFF00E5FF);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _selectGear(gear),
      child: Container(
        width: 26,
        height: 26,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: isActive
              ? gearColor.withValues(alpha: 0.25)
              : Colors.transparent,
          border: isActive
              ? Border.all(color: gearColor, width: 1.4)
              : null,
        ),
        child: Text(
          gear,
          style: TextStyle(
            color: isActive ? gearColor : const Color(0xFF8FA3B8),
            fontSize: 11,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Widget _buildFallbackGate() {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF17202B),
        borderRadius: BorderRadius.circular(12),
      ),
      child: CustomPaint(
        painter: _FallbackHGatePainter(),
      ),
    );
  }
}

class _FallbackHGatePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF2C3C4E)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.0
      ..strokeCap = StrokeCap.round;

    final cx = size.width / 2;
    final cy = size.height / 2;
    final dx = size.width * 0.32;
    final dy = size.height * 0.35;

    // Center horizontal neutral bar
    canvas.drawLine(Offset(cx - dx, cy), Offset(cx + dx, cy), paint);

    // Vertical channels
    canvas.drawLine(Offset(cx - dx, cy - dy), Offset(cx - dx, cy + dy), paint);
    canvas.drawLine(Offset(cx, cy - dy), Offset(cx, cy + dy), paint);
    canvas.drawLine(Offset(cx + dx, cy - dy), Offset(cx + dx, cy + dy), paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
