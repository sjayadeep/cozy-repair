import 'dart:math';
import 'package:flutter/material.dart';
import '../models/repair_state.dart';

class Tool3DIcon extends StatelessWidget {
  final ToolType tool;
  final double size;
  final double angle;
  final bool showTipGlow;

  const Tool3DIcon({
    super.key,
    required this.tool,
    this.size = 36,
    this.angle = 0.0,
    this.showTipGlow = false,
  });

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: angle,
      child: CustomPaint(
        size: Size(size, size),
        painter: _Tool3DPainter(tool: tool, showTipGlow: showTipGlow),
      ),
    );
  }
}

class _Tool3DPainter extends CustomPainter {
  final ToolType tool;
  final bool showTipGlow;

  _Tool3DPainter({required this.tool, required this.showTipGlow});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    switch (tool) {
      case ToolType.screwdriver:
        _paintScrewdriver(canvas, w, h);
      case ToolType.brush:
        _paintBrush(canvas, w, h);
      case ToolType.multimeter:
        _paintMultimeter(canvas, w, h);
      case ToolType.tweezers:
        _paintWrench(canvas, w, h);
    }

    if (showTipGlow) {
      final pointsUp = tool == ToolType.screwdriver || tool == ToolType.brush;
      final tip = Offset(w * 0.5, pointsUp ? h * 0.06 : h * 0.94);
      final glowColor = switch (tool) {
        ToolType.screwdriver => const Color(0xFF38BDF8),
        ToolType.brush => const Color(0xFFFBBF24),
        ToolType.multimeter => const Color(0xFF34D399),
        ToolType.tweezers => const Color(0xFFFB7185),
      };
      canvas.drawCircle(
        tip,
        w * 0.14,
        Paint()
          ..color = glowColor.withValues(alpha: 0.45)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
      canvas.drawCircle(tip, w * 0.065, Paint()..color = glowColor);
      canvas.drawCircle(
        tip,
        w * 0.065,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
  }

  void _paintScrewdriver(Canvas canvas, double w, double h) {
    // Drop shadow (handle at bottom)
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.34, h * 0.55, w * 0.34, h * 0.42), Radius.circular(w * 0.14)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );

    // Metallic Shaft (top half)
    final shaftRect = Rect.fromLTWH(w * 0.45, h * 0.14, w * 0.10, h * 0.38);
    canvas.drawRect(
      shaftRect,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF94A3B8), Color(0xFFF8FAFC), Color(0xFF64748B)],
        ).createShader(shaftRect),
    );

    // Flathead Tip (pointing UP)
    final tipPath = Path()
      ..moveTo(w * 0.47, h * 0.05)
      ..lineTo(w * 0.53, h * 0.05)
      ..lineTo(w * 0.57, h * 0.15)
      ..lineTo(w * 0.43, h * 0.15)
      ..close();
    canvas.drawPath(tipPath, Paint()..color = const Color(0xFFCBD5E1));

    // Collar
    final collarRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.38, h * 0.47, w * 0.24, h * 0.08),
      Radius.circular(w * 0.04),
    );
    canvas.drawRRect(
      collarRect,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF475569), Color(0xFFE2E8F0), Color(0xFF334155)],
        ).createShader(collarRect.outerRect),
    );

    // 3D Glossy Cyan-Blue Handle (bottom)
    final handleRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.32, h * 0.53, w * 0.36, h * 0.41),
      Radius.circular(w * 0.16),
    );
    canvas.drawRRect(
      handleRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF7DD3FC), Color(0xFF0284C7), Color(0xFF0369A1)],
        ).createShader(handleRect.outerRect),
    );

    // Specular highlight stripe
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.38, h * 0.58, w * 0.08, h * 0.28),
        Radius.circular(w * 0.04),
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.45),
    );
  }

  void _paintBrush(Canvas canvas, double w, double h) {
    // Shadow (handle at bottom)
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.36, h * 0.54, w * 0.28, h * 0.42), Radius.circular(w * 0.12)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );

    // 3D Bristles (pointing UP)
    final bristlePath = Path()
      ..moveTo(w * 0.22, h * 0.09)
      ..quadraticBezierTo(w * 0.50, h * 0.04, w * 0.78, h * 0.09)
      ..lineTo(w * 0.72, h * 0.44)
      ..lineTo(w * 0.28, h * 0.44)
      ..close();
    canvas.drawPath(
      bristlePath,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFDE68A), Color(0xFFF59E0B), Color(0xFFD97706)],
        ).createShader(Rect.fromLTWH(w * 0.22, h * 0.04, w * 0.56, h * 0.40)),
    );

    // Bristle grooves
    final groovePaint = Paint()
      ..color = const Color(0xFF92400E).withValues(alpha: 0.35)
      ..strokeWidth = 1.4;
    for (final xFrac in [0.36, 0.50, 0.64]) {
      canvas.drawLine(Offset(w * xFrac, h * 0.10), Offset(w * xFrac, h * 0.38), groovePaint);
    }

    // Metallic Ferrule
    final ferruleRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.28, h * 0.42, w * 0.44, h * 0.12),
      Radius.circular(w * 0.03),
    );
    canvas.drawRRect(
      ferruleRect,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF94A3B8), Color(0xFFF8FAFC), Color(0xFF64748B)],
        ).createShader(ferruleRect.outerRect),
    );

    // 3D Warm Amber-Gold Handle (bottom)
    final handlePath = Path()
      ..moveTo(w * 0.34, h * 0.54)
      ..lineTo(w * 0.66, h * 0.54)
      ..lineTo(w * 0.60, h * 0.94)
      ..quadraticBezierTo(w * 0.50, h * 0.98, w * 0.40, h * 0.94)
      ..close();
    canvas.drawPath(
      handlePath,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFCD34D), Color(0xFFF59E0B), Color(0xFFB45309)],
        ).createShader(Rect.fromLTWH(w * 0.34, h * 0.54, w * 0.32, h * 0.42)),
    );
    // Highlight
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.41, h * 0.58, w * 0.06, h * 0.30), Radius.circular(w * 0.03)),
      Paint()..color = Colors.white.withValues(alpha: 0.42),
    );
  }

  void _paintMultimeter(Canvas canvas, double w, double h) {
    // 3D Body Shadow
    final bodyRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.18, h * 0.08, w * 0.64, h * 0.70),
      Radius.circular(w * 0.14),
    );
    canvas.drawRRect(
      bodyRect.shift(const Offset(0, 3)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );

    // 3D Extruded Bottom Edge
    canvas.drawRRect(
      bodyRect.shift(const Offset(0, 3)),
      Paint()..color = const Color(0xFF065F46),
    );

    // Main Glossy Emerald Body
    canvas.drawRRect(
      bodyRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF6EE7B7), Color(0xFF10B981), Color(0xFF047857)],
        ).createShader(bodyRect.outerRect),
    );

    // Dark Backlit LCD Screen
    final screenRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.27, h * 0.16, w * 0.46, h * 0.22),
      Radius.circular(w * 0.05),
    );
    canvas.drawRRect(screenRect, Paint()..color = const Color(0xFF0F172A));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.31, h * 0.22, w * 0.26, h * 0.06),
        Radius.circular(w * 0.02),
      ),
      Paint()..color = const Color(0xFF34D399),
    );

    // 3D Rotary Dial
    final dialCenter = Offset(w * 0.50, h * 0.56);
    canvas.drawCircle(dialCenter, w * 0.15, Paint()..color = const Color(0xFF1E293B));
    canvas.drawCircle(
      dialCenter,
      w * 0.11,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF64748B), Color(0xFF334155)],
        ).createShader(Rect.fromCircle(center: dialCenter, radius: w * 0.11)),
    );
    canvas.drawLine(
      dialCenter,
      dialCenter + Offset(cos(-0.6) * w * 0.09, sin(-0.6) * w * 0.09),
      Paint()
        ..color = const Color(0xFF34D399)
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round,
    );

    // Probe Needle at bottom
    final probePath = Path()
      ..moveTo(w * 0.46, h * 0.78)
      ..lineTo(w * 0.54, h * 0.78)
      ..lineTo(w * 0.51, h * 0.94)
      ..lineTo(w * 0.49, h * 0.94)
      ..close();
    canvas.drawPath(probePath, Paint()..color = const Color(0xFFE2E8F0));
  }

  void _paintWrench(Canvas canvas, double w, double h) {
    // 3D Coral-Orange Precision Wrench / Tweezers
    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.35)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    final stemRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.41, h * 0.28, w * 0.18, h * 0.62),
      Radius.circular(w * 0.09),
    );
    canvas.drawRRect(stemRect.shift(const Offset(0, 2)), shadowPaint);

    // 3D Wrench Head
    final headCenter = Offset(w * 0.50, h * 0.24);
    final headPath = Path()
      ..addOval(Rect.fromCircle(center: headCenter, radius: w * 0.24));
    final cutout = Path()
      ..addRect(Rect.fromLTWH(w * 0.42, h * 0.0, w * 0.16, h * 0.22));
    final wrenchHead = Path.combine(PathOperation.difference, headPath, cutout);

    final shader = const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFFFDA4AF), Color(0xFFF97316), Color(0xFFC2410C)],
    ).createShader(Rect.fromLTWH(w * 0.24, h * 0.04, w * 0.52, h * 0.88));

    canvas.drawPath(wrenchHead, Paint()..shader = shader);
    canvas.drawRRect(stemRect, Paint()..shader = shader);

    // Gloss highlight
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.44, h * 0.34, w * 0.05, h * 0.44), Radius.circular(w * 0.025)),
      Paint()..color = Colors.white.withValues(alpha: 0.42),
    );
  }

  @override
  bool shouldRepaint(covariant _Tool3DPainter oldDelegate) =>
      oldDelegate.tool != tool || oldDelegate.showTipGlow != showTipGlow;
}
