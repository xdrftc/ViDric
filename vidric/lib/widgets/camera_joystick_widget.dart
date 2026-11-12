import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Joystick Analog Virtual 2D untuk Kendali Kamera Bebas (*Free Look Cam*).
///
/// Mengontrol sudut pandang kamera pengemudi (Yaw / Horisontal dan Pitch / Vertikal).
/// Fitur:
/// - Pegas otomatis (*auto-centering spring return*) kembali ke posisi netral saat dilepas.
/// - Menghitung koordinat ternormalisasi X (-1.0 s/d 1.0) dan Y (-1.0 s/d 1.0).
/// - Tap pada bagian tengah memicu callback kalibrasi ulang sudut kamera (Recenter Camera, vJoy #23).
/// - Desain estetika kokpit otomotif sci-fi dengan panduan crosshair dan indikator 4 arah.
class CameraJoystickWidget extends StatefulWidget {
  final void Function(double x, double y)? onChanged;
  final VoidCallback? onRecenter;
  final double size;

  const CameraJoystickWidget({
    super.key,
    this.onChanged,
    this.onRecenter,
    this.size = 96.0,
  });

  @override
  State<CameraJoystickWidget> createState() => _CameraJoystickWidgetState();
}

class _CameraJoystickWidgetState extends State<CameraJoystickWidget>
    with SingleTickerProviderStateMixin {
  Offset _knobOffset = Offset.zero;
  bool _isInteracting = false;

  late final AnimationController _springController;
  late Animation<Offset> _springAnimation;

  @override
  void initState() {
    super.initState();
    _springController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 140),
    )..addListener(() {
        setState(() {
          _knobOffset = _springAnimation.value;
        });
      });
  }

  @override
  void dispose() {
    _springController.dispose();
    super.dispose();
  }

  void _handlePanUpdate(Offset localPos) {
    _springController.stop();
    final center = Offset(widget.size / 2.0, widget.size / 2.0);
    final delta = localPos - center;
    final maxRadius = (widget.size / 2.0) - 20.0;

    final distance = delta.distance;
    Offset clampedOffset;
    if (distance <= maxRadius) {
      clampedOffset = delta;
    } else {
      clampedOffset = Offset.fromDirection(delta.direction, maxRadius);
    }

    setState(() {
      _knobOffset = clampedOffset;
      _isInteracting = true;
    });

    if (maxRadius > 0) {
      final normX = (clampedOffset.dx / maxRadius).clamp(-1.0, 1.0);
      // Sumbu vertikal: gerak ke atas bernilai positif (+1.0), ke bawah negatif (-1.0)
      final normY = (-clampedOffset.dy / maxRadius).clamp(-1.0, 1.0);
      widget.onChanged?.call(normX, normY);
    }
  }

  void _handlePanEnd() {
    setState(() {
      _isInteracting = false;
    });

    // Animasikan pegas kembali ke posisi netral (0, 0)
    _springAnimation = Tween<Offset>(
      begin: _knobOffset,
      end: Offset.zero,
    ).animate(
      CurvedAnimation(parent: _springController, curve: Curves.easeOutCubic),
    );

    _springController.forward(from: 0.0);
    widget.onChanged?.call(0.0, 0.0);
  }

  void _handleTap() {
    HapticFeedback.lightImpact();
    widget.onRecenter?.call();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final center = size / 2.0;
    const knobRadius = 19.0;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: (details) => _handlePanUpdate(details.localPosition),
      onPanUpdate: (details) => _handlePanUpdate(details.localPosition),
      onPanEnd: (_) => _handlePanEnd(),
      onPanCancel: () => _handlePanEnd(),
      onTap: _handleTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const RadialGradient(
            colors: [Color(0xFF16202C), Color(0xFF0C1219)],
            stops: [0.3, 1.0],
          ),
          border: Border.all(
            color: _isInteracting
                ? const Color(0xFF00E5FF)
                : const Color(0xFF2A3C4E),
            width: _isInteracting ? 1.8 : 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.6),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
            if (_isInteracting)
              BoxShadow(
                color: const Color(0xFF00E5FF).withValues(alpha: 0.25),
                blurRadius: 10,
                spreadRadius: 1,
              ),
          ],
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // 1. Crosshair & Directional Guide Lines
            CustomPaint(
              size: Size(size, size),
              painter: _JoystickGuidePainter(
                isInteracting: _isInteracting,
              ),
            ),

            // 2. Indikator Arah Kardinal (▲, ▼, ◀, ▶)
            Positioned(
              top: 5,
              child: Icon(
                Icons.arrow_drop_up_rounded,
                size: 16,
                color: _isInteracting
                    ? const Color(0xFF00E5FF).withValues(alpha: 0.8)
                    : const Color(0xFF4A6076),
              ),
            ),
            Positioned(
              bottom: 5,
              child: Icon(
                Icons.arrow_drop_down_rounded,
                size: 16,
                color: _isInteracting
                    ? const Color(0xFF00E5FF).withValues(alpha: 0.8)
                    : const Color(0xFF4A6076),
              ),
            ),
            Positioned(
              left: 5,
              child: Icon(
                Icons.arrow_left_rounded,
                size: 16,
                color: _isInteracting
                    ? const Color(0xFF00E5FF).withValues(alpha: 0.8)
                    : const Color(0xFF4A6076),
              ),
            ),
            Positioned(
              right: 5,
              child: Icon(
                Icons.arrow_right_rounded,
                size: 16,
                color: _isInteracting
                    ? const Color(0xFF00E5FF).withValues(alpha: 0.8)
                    : const Color(0xFF4A6076),
              ),
            ),

            // 3. Thumbstick Knob
            Positioned(
              left: center + _knobOffset.dx - knobRadius,
              top: center + _knobOffset.dy - knobRadius,
              child: Container(
                width: knobRadius * 2,
                height: knobRadius * 2,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const RadialGradient(
                    colors: [Color(0xFF2A3D52), Color(0xFF141F2B)],
                    stops: [0.2, 1.0],
                  ),
                  border: Border.all(
                    color: _isInteracting
                        ? const Color(0xFF00E5FF)
                        : const Color(0xFF5A758F),
                    width: 1.5,
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Colors.black54,
                      blurRadius: 6,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Center(
                  child: Icon(
                    Icons.remove_red_eye_rounded,
                    size: 15,
                    color: _isInteracting
                        ? const Color(0xFF00E5FF)
                        : const Color(0xFF8FA3B8),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Painter garis pandu crosshair dan lingkaran batas joystick.
class _JoystickGuidePainter extends CustomPainter {
  final bool isInteracting;

  _JoystickGuidePainter({required this.isInteracting});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2.0, size.height / 2.0);
    final guidePaint = Paint()
      ..color = (isInteracting ? const Color(0xFF00E5FF) : const Color(0xFF223446))
          .withValues(alpha: 0.35)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;

    // Crosshair Lines
    canvas.drawLine(
      Offset(center.dx - (size.width * 0.35), center.dy),
      Offset(center.dx + (size.width * 0.35), center.dy),
      guidePaint,
    );
    canvas.drawLine(
      Offset(center.dx, center.dy - (size.height * 0.35)),
      Offset(center.dx, center.dy + (size.height * 0.35)),
      guidePaint,
    );

    // Inner Reference Ring
    canvas.drawCircle(center, (size.width / 2.0) - 20.0, guidePaint);
  }

  @override
  bool shouldRepaint(covariant _JoystickGuidePainter oldDelegate) {
    return oldDelegate.isInteracting != isInteracting;
  }
}
