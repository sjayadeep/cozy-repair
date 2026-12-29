import 'dart:math';
import 'package:flutter/material.dart';
import '../models/repair_state.dart';

class CuttingMatPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final bgPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color(0xFF1D1F45),
          Color(0xFF1B2B52),
          Color(0xFF17405A),
          Color(0xFF184A5E),
        ],
      ).createShader(rect);
    canvas.drawRect(rect, bgPaint);

    // Soft ambient radial glow behind the workbench center
    final glowPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(0, 0.05),
        radius: 0.75,
        colors: [
          const Color(0xFF38BDF8).withValues(alpha: 0.14),
          Colors.transparent,
        ],
      ).createShader(rect);
    canvas.drawRect(rect, glowPaint);

    final minorPaint = Paint()
      ..color = const Color(0xFF93C5FD).withValues(alpha: 0.045)
      ..strokeWidth = 1;
    final majorPaint = Paint()
      ..color = const Color(0xFF93C5FD).withValues(alpha: 0.09)
      ..strokeWidth = 1.2;

    const step = 24.0;
    for (double x = 0; x < size.width; x += step) {
      final isMajor = (x ~/ step) % 5 == 0;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), isMajor ? majorPaint : minorPaint);
    }
    for (double y = 0; y < size.height; y += step) {
      final isMajor = (y ~/ step) % 5 == 0;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), isMajor ? majorPaint : minorPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class WorkbenchPainter extends CustomPainter {
  final RepairGameState state;
  final double pulseValue;

  WorkbenchPainter({
    required this.state,
    required this.pulseValue,
  });

  static bool isPortrait(Size size) => size.height > size.width * 0.95;

  static double computeScale(Size size) {
    if (isPortrait(size)) {
      return min(1.05, min((size.width - 20) / 380.0, (size.height - 20) / 340.0));
    }
    return min(1.0, min((size.width - 28) / 490.0, (size.height - 28) / 290.0));
  }

  static Offset radioCenterOffset(Size size) {
    return isPortrait(size)
        ? Offset(size.width / 2, size.height / 2 + 24)
        : Offset(size.width / 2 + 26, size.height / 2 - 6);
  }

  static Offset toLocal(Offset tapPos, Size size) {
    final scale = computeScale(size);
    final center = radioCenterOffset(size);
    return Offset(
      (tapPos.dx - center.dx) / scale,
      (tapPos.dy - center.dy) / scale,
    );
  }

  void _draw3DBox(
    Canvas canvas,
    double x,
    double y,
    double w,
    double h,
    double r,
    double depth,
    Color topColor,
    Color sideColor,
  ) {
    final shadowRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(x + 6, y + depth + 8, w, h),
      Radius.circular(r),
    );
    canvas.drawRRect(
      shadowRect,
      Paint()..color = const Color(0xFF3C3020).withValues(alpha: 0.14),
    );

    final sideRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(x, y + depth, w, h),
      Radius.circular(r),
    );
    canvas.drawRRect(sideRect, Paint()..color = sideColor);

    final topRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(x, y, w, h),
      Radius.circular(r),
    );
    canvas.drawRRect(topRect, Paint()..color = topColor);
  }

  void _drawText(
    Canvas canvas,
    String text,
    Offset center, {
    double fontSize = 10,
    Color color = const Color(0xFF8A7E6D),
    FontWeight weight = FontWeight.bold,
    String? fontFamily,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: fontSize,
          color: color,
          fontWeight: weight,
          fontFamily: fontFamily,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(center.dx - tp.width / 2, center.dy - tp.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final rng = Random(42);
    final shakeX = state.shakeTicks > 0 ? (Random().nextDouble() - 0.5) * 8 : 0.0;
    final shakeY = state.shakeTicks > 0 ? (Random().nextDouble() - 0.5) * 8 : 0.0;

    final center = radioCenterOffset(size);
    final portrait = isPortrait(size);

    canvas.save();
    canvas.translate(center.dx + shakeX, center.dy + shakeY);
    final scale = computeScale(size);
    canvas.scale(scale, scale);

    // 1. Screw Tray (above radio in portrait, to the left in landscape)
    final trayPos = portrait ? const Offset(-126, -154) : const Offset(-236, -86);
    canvas.drawOval(
      Rect.fromCenter(center: trayPos + const Offset(3, 7), width: 64, height: 44),
      Paint()..color = const Color(0xFF3C3020).withValues(alpha: 0.12),
    );
    canvas.drawOval(
      Rect.fromCenter(center: trayPos + const Offset(0, 4), width: 64, height: 44),
      Paint()..color = const Color(0xFFD6CFC2),
    );
    canvas.drawOval(
      Rect.fromCenter(center: trayPos, width: 64, height: 44),
      Paint()..color = const Color(0xFFECE7DC),
    );
    canvas.drawOval(
      Rect.fromCenter(center: trayPos + const Offset(0, 1), width: 48, height: 32),
      Paint()..color = const Color(0xFFDFD8C9),
    );

    for (int i = 0; i < state.screwsRemoved.length; i++) {
      if (!state.screwsRemoved[i]) continue;
      final sx = trayPos.dx - 9 + (i % 2) * 18;
      final sy = trayPos.dy - 5 + (i ~/ 2) * 11;
      canvas.drawCircle(Offset(sx, sy), 4.5, Paint()..color = const Color(0xFFD97706));
      canvas.drawLine(
        Offset(sx - 2.5, sy),
        Offset(sx + 2.5, sy),
        Paint()
          ..color = const Color(0xFF92400E)
          ..strokeWidth = 1.2,
      );
    }

    // 2. Radio 3D Casing
    const rx = -RepairGameState.radioWidth / 2;
    const ry = -RepairGameState.radioHeight / 2;
    _draw3DBox(
      canvas,
      rx,
      ry,
      RepairGameState.radioWidth,
      RepairGameState.radioHeight,
      24,
      RepairGameState.radioDepth,
      const Color(0xFFF7F1E3),
      const Color(0xFFD9CEB8),
    );

    // Inner cavity
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(rx + 14, ry + 14, RepairGameState.radioWidth - 28, RepairGameState.radioHeight - 28),
        const Radius.circular(16),
      ),
      Paint()..color = const Color(0xFFE5DCC8),
    );

    if (state.caseOpen) {
      // === OPEN INTERIOR ===
      _draw3DBox(
        canvas,
        rx + 26,
        ry + 26,
        RepairGameState.radioWidth - 52,
        RepairGameState.radioHeight - 52,
        12,
        6,
        const Color(0xFF22C55E),
        const Color(0xFF15803D),
      );

      final powerLit = state.springFixed && state.poweredOn;
      final tracePaint = Paint()
        ..color = powerLit ? const Color(0xFFBBF7D0) : const Color(0xFF4ADE80)
        ..strokeWidth = powerLit ? 3.5 : 2.0
        ..style = PaintingStyle.stroke;

      if (powerLit) {
        final glowPaint = Paint()
          ..color = const Color(0xFF4ADE80).withValues(alpha: 0.45)
          ..strokeWidth = 8.0
          ..style = PaintingStyle.stroke
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
        _drawTraces(canvas, glowPaint);
      }
      _drawTraces(canvas, tracePaint);

      // Center IC Chip
      _draw3DBox(canvas, -16, -24, 38, 32, 4, 4, const Color(0xFF334155), const Color(0xFF1E293B));
      _drawText(canvas, 'AM-IC', const Offset(3, -8), fontSize: 8, color: const Color(0xFF94A3B8), fontFamily: 'monospace');

      // Speaker Cone
      canvas.drawCircle(RepairGameState.speakerPos, 38, Paint()..color = const Color(0xFF334155));
      canvas.drawCircle(RepairGameState.speakerPos, 30, Paint()..color = const Color(0xFF475569));
      canvas.drawCircle(RepairGameState.speakerPos, 12, Paint()..color = const Color(0xFF1E293B));

      // Capacitor
      canvas.drawCircle(RepairGameState.capPos, 16, Paint()..color = const Color(0xFF0284C7));
      canvas.drawCircle(RepairGameState.capPos + const Offset(0, -3), 12, Paint()..color = const Color(0xFFBAE6FD));

      // Battery Compartment + Battery
      _draw3DBox(
        canvas,
        RepairGameState.springPos.dx - 42,
        RepairGameState.springPos.dy - 22,
        84,
        44,
        8,
        4,
        const Color(0xFFFEF08A),
        const Color(0xFFEAB308),
      );
      _draw3DBox(
        canvas,
        RepairGameState.springPos.dx - 28,
        RepairGameState.springPos.dy - 14,
        50,
        28,
        6,
        3,
        const Color(0xFFF59E0B),
        const Color(0xFFB45309),
      );
      _drawText(canvas, '1.5V', RepairGameState.springPos + const Offset(-3, 0), fontSize: 9, color: Colors.white);

      // Battery Spring (Broken Red vs Snapped Silver)
      if (!state.springFixed) {
        final pulse = 0.5 + 0.5 * sin(pulseValue * 2 * pi);
        canvas.drawCircle(
          RepairGameState.springPos + const Offset(30, 0),
          18 + pulse * 4,
          Paint()
            ..color = Color.fromRGBO(239, 68, 68, 0.35 + pulse * 0.5)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3,
        );
        final brokenPath = Path()
          ..moveTo(RepairGameState.springPos.dx + 22, RepairGameState.springPos.dy - 8)
          ..lineTo(RepairGameState.springPos.dx + 36, RepairGameState.springPos.dy + 12)
          ..lineTo(RepairGameState.springPos.dx + 28, RepairGameState.springPos.dy + 18);
        canvas.drawPath(
          brokenPath,
          Paint()
            ..color = const Color(0xFFEF4444)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..strokeCap = StrokeCap.round,
        );
      } else {
        final fixedPath = Path()
          ..moveTo(RepairGameState.springPos.dx + 22, RepairGameState.springPos.dy - 8)
          ..lineTo(RepairGameState.springPos.dx + 28, RepairGameState.springPos.dy)
          ..lineTo(RepairGameState.springPos.dx + 22, RepairGameState.springPos.dy + 8);
        canvas.drawPath(
          fixedPath,
          Paint()
            ..color = const Color(0xFFE2E8F0)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..strokeCap = StrokeCap.round,
        );
      }

      // Interior Power LED
      canvas.drawCircle(
        const Offset(135, -62),
        6,
        Paint()..color = powerLit ? const Color(0xFF4ADE80) : const Color(0xFF475569),
      );

      // Dust Spots
      for (final d in state.dustSpots) {
        if (d.isClean) continue;
        final alpha = (1 - d.cleanProgress) * 0.85;
        canvas.drawCircle(
          d.pos,
          d.radius,
          Paint()..color = const Color(0xFFA89F91).withValues(alpha: alpha),
        );
        canvas.drawCircle(
          d.pos + const Offset(-6, 4),
          d.radius * 0.55,
          Paint()..color = const Color(0xFF8C8273).withValues(alpha: alpha),
        );
      }
    } else {
      // === CLOSED FACE ===
      _draw3DBox(
        canvas,
        rx + 18,
        ry + 18,
        RepairGameState.radioWidth - 36,
        RepairGameState.radioHeight - 36,
        16,
        6,
        const Color(0xFFFDFAF3),
        const Color(0xFFE2D8C5),
      );

      // Speaker Grille
      final grillePaint = Paint()..color = const Color(0xFFCFC4AF);
      for (int i = 0; i < 6; i++) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(rx + 36, ry + 48 + i * 18.0, 120, 8),
            const Radius.circular(4),
          ),
          grillePaint,
        );
      }

      // Tuning Window
      _draw3DBox(canvas, 18, -68, 120, 42, 8, 3, const Color(0xFF334155), const Color(0xFF1E293B));
      canvas.drawRect(const Rect.fromLTWH(28, -50, 100, 2), Paint()..color = const Color(0xFF94A3B8));
      final needleX = 28 + ((state.frequency - 96.0) / 12.0) * 100;
      canvas.drawRect(Rect.fromLTWH(needleX - 1.5, -60, 3, 22), Paint()..color = const Color(0xFFF43F5E));

      // Front Power LED
      final ledOn = state.springFixed && state.poweredOn;
      canvas.drawCircle(
        const Offset(130, 10),
        7,
        Paint()..color = ledOn ? const Color(0xFF22C55E) : const Color(0xFF94A3B8),
      );

      _drawText(
        canvas,
        state.allScrewsOut ? 'CLICK TO OPEN COVER' : 'UNSCREW 4 CORNERS',
        const Offset(0, 72),
        fontSize: 11,
      );

      // 4 Brass Corner Screws
      for (int i = 0; i < RepairGameState.screwPositions.length; i++) {
        final s = RepairGameState.screwPositions[i];
        if (!state.screwsRemoved[i]) {
          canvas.drawCircle(s + const Offset(0, 2), 9, Paint()..color = const Color(0xFFB45309));
          canvas.drawCircle(s, 9, Paint()..color = const Color(0xFFF59E0B));
          canvas.drawLine(
            s + const Offset(-4.5, 0),
            s + const Offset(4.5, 0),
            Paint()
              ..color = const Color(0xFF78350F)
              ..strokeWidth = 2,
          );
        } else {
          canvas.drawCircle(s, 6, Paint()..color = const Color(0xFFA89F91));
        }
      }
    }

    // Close & Reassemble pill button when open & spring is fixed
    if (state.caseOpen && state.springFixed) {
      _draw3DBox(canvas, -72, ry - 28, 144, 26, 13, 3, const Color(0xFF0EA5E9), const Color(0xFF0369A1));
      _drawText(canvas, 'Close & Reassemble', Offset(0, ry - 15), fontSize: 11, color: Colors.white);
    }

    // Particles (Dust & Confetti)
    for (final p in state.particles) {
      final alpha = (p.life / 40.0).clamp(0.0, 1.0);
      canvas.drawRect(
        Rect.fromLTWH(p.x, p.y, p.size, p.size),
        Paint()..color = p.color.withValues(alpha: alpha),
      );
    }

    // Keep rng used cleanly
    if (rng.nextDouble() < 0) {}

    canvas.restore();
  }

  void _drawTraces(Canvas canvas, Paint paint) {
    final path = Path()
      ..moveTo(RepairGameState.springPos.dx + 25, RepairGameState.springPos.dy)
      ..lineTo(0, RepairGameState.springPos.dy)
      ..lineTo(0, -10)
      ..lineTo(RepairGameState.capPos.dx, -10)
      ..lineTo(RepairGameState.capPos.dx, RepairGameState.capPos.dy + 18)
      ..moveTo(0, -10)
      ..lineTo(RepairGameState.speakerPos.dx + 35, -10);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant WorkbenchPainter oldDelegate) => true;
}
