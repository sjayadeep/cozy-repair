import 'dart:math';
import 'package:flutter/material.dart';
import '../models/repair_levels.dart';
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
  final Offset? wireDragStart;
  final Offset? wireDragCurrent;

  WorkbenchPainter({
    required this.state,
    required this.pulseValue,
    this.wireDragStart,
    this.wireDragCurrent,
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

    // 2. Device 3D Casing + Original Silhouette
    final bw = state.level.bodySize.width;
    final bh = state.level.bodySize.height;
    final rx = -bw / 2;
    final ry = -bh / 2;
    final front = state.level.caseFrontColor;
    final side = state.level.caseSideColor;
    _drawDeviceOuterSilhouette(canvas, rx, ry, bw, bh, front, side);

    if (state.caseOpen) {
      // Inner cavity
      if (state.level.number != 4) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(rx + 14, ry + 14, bw - 28, bh - 28),
            const Radius.circular(16),
          ),
          Paint()..color = Color.lerp(side, const Color(0xFF0F172A), 0.18)!,
        );
      }

      // === OPEN INTERIOR ===
      _drawOpenInterior(canvas, rx, ry, bw, bh);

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

      // Live Wire Dragging Overlay
      if (wireDragStart != null && wireDragCurrent != null) {
        final target = wireDragStart! + const Offset(16, 0);
        canvas.drawCircle(
          target,
          14,
          Paint()
            ..color = const Color(0xFF38BDF8).withValues(alpha: 0.35)
            ..style = PaintingStyle.fill,
        );
        canvas.drawCircle(
          target,
          14,
          Paint()
            ..color = const Color(0xFF38BDF8)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5,
        );
        canvas.drawLine(
          wireDragStart! + const Offset(-14, 0),
          wireDragCurrent!,
          Paint()
            ..color = const Color(0xFFF59E0B)
            ..strokeWidth = 4.5
            ..strokeCap = StrokeCap.round,
        );
        canvas.drawCircle(wireDragCurrent!, 6, Paint()..color = const Color(0xFFFDE68A));
      }
    } else {
      // === CLOSED FACE ===
      _drawClosedDeviceFace(canvas, rx, ry, bw, bh);

      // Front Power LED
      final ledOn = state.allFaultsFixed && state.poweredOn;
      canvas.drawCircle(
        Offset(bw / 2 - 26, bh / 2 - 42),
        6,
        Paint()..color = ledOn ? const Color(0xFF22C55E) : const Color(0xFF94A3B8),
      );

      _drawText(
        canvas,
        state.allScrewsOut ? 'CLICK TO OPEN COVER' : 'UNSCREW 4 CORNERS',
        Offset(0, bh / 2 - 22),
        fontSize: 10.5,
      );

      // 4 Brass Corner Screws
      final screws = state.level.screwPositions;
      for (int i = 0; i < screws.length; i++) {
        final s = screws[i];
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

    // Close & Reassemble pill button when open & all faults are fixed
    if (state.caseOpen && state.allFaultsFixed) {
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

  void _drawCustomRRectBox(
    Canvas canvas,
    Rect rect,
    BorderRadius radius,
    double depth,
    Color frontColor,
    Color sideColor,
  ) {
    canvas.drawRRect(
      radius.toRRect(rect.shift(Offset(4, depth + 8))),
      Paint()..color = const Color(0xFF3C3020).withValues(alpha: 0.16),
    );
    canvas.drawRRect(
      radius.toRRect(rect.shift(Offset(0, depth))),
      Paint()..color = sideColor,
    );
    canvas.drawRRect(
      radius.toRRect(rect),
      Paint()..color = frontColor,
    );
  }

  void _drawDeviceOuterSilhouette(
    Canvas canvas,
    double rx,
    double ry,
    double bw,
    double bh,
    Color front,
    Color side,
  ) {
    const depth = RepairGameState.radioDepth;
    switch (state.level.number) {
      case 1: // Radio: carry handle + telescoping antenna + rounded radio body
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(-64, ry - 18, 128, 18), const Radius.circular(9)),
          Paint()..color = const Color(0xFF92400E)..style = PaintingStyle.stroke..strokeWidth = 6,
        );
        canvas.drawLine(
          Offset(bw / 2 - 38, ry + 2),
          Offset(bw / 2 - 8, ry - 46),
          Paint()..color = const Color(0xFFCBD5E1)..strokeWidth = 4..strokeCap = StrokeCap.round,
        );
        canvas.drawCircle(Offset(bw / 2 - 8, ry - 46), 5, Paint()..color = const Color(0xFF94A3B8));
        _draw3DBox(canvas, rx, ry, bw, bh, 24, depth, front, side);
        break;

      case 2: // Toaster: bread slices peeking out top + rubber feet + arched chrome dome
        for (final bx in [-72.0, 12.0]) {
          _draw3DBox(canvas, bx, ry - 22, 60, 30, 12, 4, const Color(0xFFFDE68A), const Color(0xFFB45309));
        }
        _draw3DBox(canvas, rx + 18, -ry - 2, 30, 14, 5, 3, const Color(0xFF1E293B), const Color(0xFF0F172A));
        _draw3DBox(canvas, -rx - 48, -ry - 2, 30, 14, 5, 3, const Color(0xFF1E293B), const Color(0xFF0F172A));
        _drawCustomRRectBox(
          canvas,
          Rect.fromLTWH(rx, ry, bw, bh),
          const BorderRadius.only(
            topLeft: Radius.circular(76),
            topRight: Radius.circular(76),
            bottomLeft: Radius.circular(18),
            bottomRight: Radius.circular(18),
          ),
          depth,
          front,
          side,
        );
        break;

      case 3: // Walkman Cassette: compact pocket player + top transport buttons
        for (int b = 0; b < 3; b++) {
          _draw3DBox(canvas, -64 + b * 40.0, ry - 12, 30, 16, 4, 3, const Color(0xFFF43F5E), const Color(0xFF9F1239));
        }
        _draw3DBox(canvas, 72, ry - 10, 16, 14, 4, 2, const Color(0xFF334155), const Color(0xFF0F172A));
        _draw3DBox(canvas, rx, ry, bw, bh, 14, depth, front, side);
        break;

      case 4: // Brass Desk Lamp: tiered turned-brass base + S-neck + emerald/amber banker shade
        // Weighted tiered brass base
        canvas.drawOval(
          Rect.fromCenter(center: const Offset(4, 72 + depth), width: 192, height: 124),
          Paint()..color = const Color(0xFF3C3020).withValues(alpha: 0.18),
        );
        canvas.drawOval(
          Rect.fromCenter(center: const Offset(0, 62 + depth * 0.7), width: 188, height: 120),
          Paint()..color = side,
        );
        canvas.drawOval(
          Rect.fromCenter(center: const Offset(0, 56), width: 188, height: 120),
          Paint()..color = front,
        );
        // Inner stepped brass ring
        canvas.drawOval(
          Rect.fromCenter(center: const Offset(0, 54), width: 146, height: 90),
          Paint()..color = const Color(0xFFF59E0B)..style = PaintingStyle.stroke..strokeWidth = 3,
        );
        if (!state.caseOpen) {
          // Brass swivel joint + graceful S-curve gooseneck stem
          canvas.drawCircle(const Offset(-46, 36), 11, Paint()..color = const Color(0xFFB45309));
          canvas.drawPath(
            Path()
              ..moveTo(-46, 36)
              ..cubicTo(-92, 6, -96, -78, -14, -84),
            Paint()..color = const Color(0xFFB45309)..style = PaintingStyle.stroke..strokeWidth = 14..strokeCap = StrokeCap.round,
          );
          canvas.drawPath(
            Path()
              ..moveTo(-46, 36)
              ..cubicTo(-92, 6, -96, -78, -14, -84),
            Paint()..color = const Color(0xFFFCD34D)..style = PaintingStyle.stroke..strokeWidth = 6..strokeCap = StrokeCap.round,
          );
          // Classic emerald banker's dome lampshade with brass rim
          final shade = Path()
            ..moveTo(-48, -46)
            ..quadraticBezierTo(6, -122, 74, -68)
            ..quadraticBezierTo(64, -26, 46, -24)
            ..lineTo(-42, -36)
            ..close();
          canvas.drawPath(shade, Paint()..color = const Color(0xFF065F46));
          canvas.drawPath(shade, Paint()..color = const Color(0xFF34D399)..style = PaintingStyle.stroke..strokeWidth = 3);
          // Brass finial cap on top of shade
          canvas.drawCircle(const Offset(10, -88), 7, Paint()..color = const Color(0xFFFBBF24));
          // Glowing bulb visible under shade rim
          canvas.drawOval(
            Rect.fromCenter(center: const Offset(10, -34), width: 34, height: 16),
            Paint()..color = state.allFaultsFixed && state.poweredOn ? const Color(0xFFFEF08A) : const Color(0xFFCBD5E1),
          );
        }
        break;

      case 5: // Cuckoo Clock: pointed chalet roof + vertical wooden house + pendulum
        final roofShadow = Path()
          ..moveTo(rx - 22, ry + 56)
          ..lineTo(0, ry - 44 + depth)
          ..lineTo(-rx + 22, ry + 56)
          ..close();
        canvas.drawPath(roofShadow, Paint()..color = const Color(0xFF451A03));
        _draw3DBox(canvas, rx, ry + 42, bw, bh - 42, 10, depth, front, side);
        final roof = Path()
          ..moveTo(rx - 22, ry + 48)
          ..lineTo(0, ry - 48)
          ..lineTo(-rx + 22, ry + 48)
          ..close();
        canvas.drawPath(roof, Paint()..color = const Color(0xFF78350F));
        canvas.drawPath(roof, Paint()..color = const Color(0xFF451A03)..style = PaintingStyle.stroke..strokeWidth = 4);
        canvas.drawLine(Offset(0, -ry), Offset(0, -ry + 36), Paint()..color = const Color(0xFFFBBF24)..strokeWidth = 3);
        canvas.drawCircle(Offset(0, -ry + 38), 11, Paint()..color = const Color(0xFFF59E0B));
        break;

      case 6: // Gameboy: tall vertical portrait handheld with curved bottom-right corner
        _draw3DBox(canvas, -46, ry - 18, 92, 24, 6, 4, const Color(0xFF6366F1), const Color(0xFF4338CA));
        _drawCustomRRectBox(
          canvas,
          Rect.fromLTWH(rx, ry, bw, bh),
          const BorderRadius.only(
            topLeft: Radius.circular(14),
            topRight: Radius.circular(14),
            bottomLeft: Radius.circular(14),
            bottomRight: Radius.circular(46),
          ),
          depth,
          front,
          side,
        );
        break;

      case 7: // Film Camera: wide low-profile SLR + pentaprism hump + shutter + wind lever
        _draw3DBox(canvas, -44, ry - 24, 88, 30, 8, 4, const Color(0xFF334155), const Color(0xFF0F172A));
        _draw3DBox(canvas, 76, ry - 12, 24, 16, 6, 3, const Color(0xFF94A3B8), const Color(0xFF475569));
        _draw3DBox(canvas, -104, ry - 10, 32, 14, 4, 3, const Color(0xFFCBD5E1), const Color(0xFF64748B));
        _draw3DBox(canvas, rx, ry, bw, bh, 14, depth, front, side);
        break;

      case 8: // Vinyl Turntable: rich walnut plinth + brushed aluminum top plate
        _draw3DBox(canvas, rx, ry, bw, bh, 14, depth, const Color(0xFF78350F), const Color(0xFF451A03));
        _draw3DBox(canvas, rx + 10, ry + 10, bw - 20, bh - 20, 10, 3, const Color(0xFFE2E8F0), const Color(0xFF94A3B8));
        break;

      case 9: // Mini Analog Synth: wide keyboard synth + pitch/mod wheels
        _draw3DBox(canvas, rx - 10, -24, 14, 58, 6, 3, const Color(0xFF1E293B), const Color(0xFF0F172A));
        _draw3DBox(canvas, rx, ry, bw, bh, 12, depth, front, side);
        break;

      case 10: // CRT Pocket TV: V-shaped rabbit-ear antennas + rounded retro bezel
        canvas.drawLine(Offset(0, ry + 4), Offset(-58, ry - 54), Paint()..color = const Color(0xFFCBD5E1)..strokeWidth = 4..strokeCap = StrokeCap.round);
        canvas.drawLine(Offset(0, ry + 4), Offset(58, ry - 54), Paint()..color = const Color(0xFFCBD5E1)..strokeWidth = 4..strokeCap = StrokeCap.round);
        canvas.drawCircle(Offset(-58, ry - 54), 5, Paint()..color = const Color(0xFFE11D48));
        canvas.drawCircle(Offset(58, ry - 54), 5, Paint()..color = const Color(0xFFE11D48));
        _draw3DBox(canvas, rx, ry, bw, bh, 34, depth, front, side);
        break;

      case 11: // Diner Jukebox: tall arched Wurlitzer dome
        _drawCustomRRectBox(
          canvas,
          Rect.fromLTWH(rx, ry, bw, bh),
          const BorderRadius.only(
            topLeft: Radius.circular(118),
            topRight: Radius.circular(118),
            bottomLeft: Radius.circular(14),
            bottomRight: Radius.circular(14),
          ),
          depth,
          front,
          side,
        );
        break;
    }
  }

  void _drawOpenInterior(Canvas canvas, double rx, double ry, double bw, double bh) {
    final level = state.level;
    if (level.number == 4) {
      // Desk lamp circular base interior
      canvas.drawOval(
        Rect.fromCenter(center: const Offset(0, 56), width: 150, height: 96),
        Paint()..color = level.pcbSideColor,
      );
      canvas.drawOval(
        Rect.fromCenter(center: const Offset(0, 52), width: 142, height: 88),
        Paint()..color = level.pcbFrontColor,
      );
    } else {
      _draw3DBox(
        canvas,
        rx + 24,
        ry + (level.number == 5 ? 54 : 24),
        bw - 48,
        bh - (level.number == 5 ? 78 : 48),
        12,
        6,
        level.pcbFrontColor,
        level.pcbSideColor,
      );
    }

    final powerLit = state.allFaultsFixed && state.poweredOn;
    final traceColor = Color.lerp(level.pcbFrontColor, Colors.white, powerLit ? 0.72 : 0.35)!;
    final tracePaint = Paint()
      ..color = traceColor
      ..strokeWidth = powerLit ? 3.5 : 2.0
      ..style = PaintingStyle.stroke;

    if (powerLit) {
      final glowPaint = Paint()
        ..color = level.accentColor.withValues(alpha: 0.45)
        ..strokeWidth = 8.0
        ..style = PaintingStyle.stroke
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
      _drawTraces(canvas, glowPaint);
    }
    _drawTraces(canvas, tracePaint);

    // Center IC / Mechanical Hub
    const icLabels = [
      'AM-IC', 'HEAT-IC', 'TAPE-IC', 'DIM-IC', 'CLK-IC',
      '8BIT-IC', 'LENS-IC', 'RPM-IC', 'OSC-IC', 'CRT-IC', 'JUKE-IC',
    ];
    final icLabel = icLabels[(level.number - 1).clamp(0, icLabels.length - 1)];
    _draw3DBox(canvas, -22, -24, 48, 32, 4, 4, const Color(0xFF334155), const Color(0xFF1E293B));
    _drawText(canvas, icLabel, const Offset(2, -8), fontSize: 7.5, color: const Color(0xFF94A3B8), fontFamily: 'monospace');

    // Device-specific Part 1 & Part 2 internals
    _drawDeviceInternalParts(canvas, level);

    // Device-specific Fault Components (broken vs fixed)
    _drawFaultComponent(canvas, level);
    if (level.hasSecondFault) {
      _drawSecondaryFault(
        canvas,
        pos: level.secondFaultPos!,
        broken: !state.secondFaultFixed,
        isPaidPart: level.secondFaultCost > 0,
      );
    }
    if (level.hasThirdFault) {
      _drawSecondaryFault(
        canvas,
        pos: level.thirdFaultPos!,
        broken: !state.thirdFaultFixed,
        isPaidPart: level.thirdFaultCost > 0,
      );
    }

    // Interior Power LED
    canvas.drawCircle(
      const Offset(135, -62),
      6,
      Paint()..color = powerLit ? const Color(0xFF4ADE80) : const Color(0xFF475569),
    );
  }

  void _drawDeviceInternalParts(Canvas canvas, RepairLevel level) {
    final p1 = level.part1Pos;
    final p2 = level.part2Pos;

    switch (level.number) {
      case 2: // Toaster: Heating element coils + thermostat block
        for (int i = -1; i <= 1; i++) {
          canvas.drawLine(p1 + Offset(-26, i * 10.0), p1 + Offset(26, i * 10.0), Paint()..color = const Color(0xFFFB923C)..strokeWidth = 3.5..strokeCap = StrokeCap.round);
        }
        _draw3DBox(canvas, p2.dx - 18, p2.dy - 14, 36, 28, 6, 3, const Color(0xFFCBD5E1), const Color(0xFF64748B));
        break;
      case 3: // Cassette: Capstan motor + magnetic tape head
        canvas.drawCircle(p1, 24, Paint()..color = const Color(0xFF475569));
        canvas.drawCircle(p1, 9, Paint()..color = const Color(0xFFF43F5E));
        _draw3DBox(canvas, p2.dx - 16, p2.dy - 14, 32, 28, 4, 3, const Color(0xFFE2E8F0), const Color(0xFF94A3B8));
        break;
      case 5: // Clock: Mainspring barrel + brass chime gong
        canvas.drawCircle(p1, 26, Paint()..color = const Color(0xFFD97706));
        canvas.drawCircle(p1, 14, Paint()..color = const Color(0xFFFDE68A)..style = PaintingStyle.stroke..strokeWidth = 3);
        canvas.drawCircle(p2, 22, Paint()..color = const Color(0xFFFBBF24));
        canvas.drawCircle(p2, 8, Paint()..color = const Color(0xFF78350F));
        break;
      case 6: // Gameboy: Cartridge slot pins + LCD ribbon
        _draw3DBox(canvas, p1.dx - 28, p1.dy - 16, 56, 32, 4, 3, const Color(0xFF1E293B), const Color(0xFF0F172A));
        for (int i = -2; i <= 2; i++) {
          canvas.drawLine(p1 + Offset(i * 9.0, -10), p1 + Offset(i * 9.0, 10), Paint()..color = const Color(0xFFFACC15)..strokeWidth = 2);
        }
        _draw3DBox(canvas, p2.dx - 20, p2.dy - 12, 40, 24, 3, 2, const Color(0xFFEA580C), const Color(0xFF9A3412));
        break;
      case 7: // Camera: Prism box + light meter sensor
        _draw3DBox(canvas, p1.dx - 24, p1.dy - 18, 48, 36, 4, 3, const Color(0xFF94A3B8), const Color(0xFF475569));
        canvas.drawCircle(p2, 16, Paint()..color = const Color(0xFF0EA5E9));
        canvas.drawCircle(p2, 8, Paint()..color = const Color(0xFFBAE6FD));
        break;
      case 10: // CRT TV: Flyback transformer + CRT yoke coil
        _draw3DBox(canvas, p1.dx - 22, p1.dy - 18, 44, 36, 6, 4, const Color(0xFF1E293B), const Color(0xFF0F172A));
        canvas.drawCircle(p2, 24, Paint()..color = const Color(0xFFD97706));
        canvas.drawCircle(p2, 12, Paint()..color = const Color(0xFF1E293B));
        break;
      case 11: // Jukebox: Glowing vacuum tube amp + 45rpm changer
        canvas.drawCircle(p1, 18, Paint()..color = const Color(0xFFFDE047));
        canvas.drawCircle(p1, 9, Paint()..color = const Color(0xFFFB923C));
        canvas.drawCircle(p2, 24, Paint()..color = const Color(0xFF1E293B));
        canvas.drawCircle(p2, 10, Paint()..color = const Color(0xFFF472B6));
        break;
      default: // Radio / Lamp / Turntable / Synth: coil/motor + capacitor/filter
        canvas.drawCircle(p1, 30, Paint()..color = const Color(0xFF334155));
        canvas.drawCircle(p1, 20, Paint()..color = const Color(0xFF475569));
        canvas.drawCircle(p1, 8, Paint()..color = const Color(0xFF1E293B));
        canvas.drawCircle(p2, 16, Paint()..color = const Color(0xFF0284C7));
        canvas.drawCircle(p2 + const Offset(0, -3), 11, Paint()..color = const Color(0xFFBAE6FD));
        break;
    }
  }

  void _drawFaultComponent(Canvas canvas, RepairLevel level) {
    final fp = level.faultPos;
    final broken = !state.springFixed;

    // Housing pad
    _draw3DBox(canvas, fp.dx - 38, fp.dy - 20, 76, 40, 8, 4, const Color(0xFF1E293B), const Color(0xFF0F172A));

    // Terminal pads on left and right
    canvas.drawCircle(fp + const Offset(-22, 0), 4.5, Paint()..color = const Color(0xFF94A3B8));
    canvas.drawCircle(fp + const Offset(22, 0), 4.5, Paint()..color = const Color(0xFF94A3B8));

    final fg = Paint()
      ..color = broken ? const Color(0xFFD97706) : const Color(0xFF4ADE80)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;

    switch (level.faultKind) {
      case FaultKind.spring:
      case FaultKind.contact:
        if (broken) {
          // Two visibly disconnected copper/spring leads with an open air gap
          canvas.drawPath(
            Path()
              ..moveTo(fp.dx - 22, fp.dy)
              ..lineTo(fp.dx - 11, fp.dy - 8)
              ..lineTo(fp.dx - 6, fp.dy + 9),
            fg,
          );
          canvas.drawLine(fp + const Offset(10, -7), fp + const Offset(22, 0), fg);
        } else {
          final p = Path()
            ..moveTo(fp.dx - 22, fp.dy)
            ..lineTo(fp.dx - 8, fp.dy - 5)
            ..lineTo(fp.dx + 4, fp.dy + 5)
            ..lineTo(fp.dx + 22, fp.dy);
          canvas.drawPath(p, fg);
        }
        break;
      case FaultKind.belt:
        canvas.drawCircle(fp + const Offset(-16, 0), 10, Paint()..color = const Color(0xFF94A3B8));
        canvas.drawCircle(fp + const Offset(16, 0), 10, Paint()..color = const Color(0xFF94A3B8));
        if (broken) {
          // Slack, slipped belt hanging off the left pulley
          canvas.drawPath(
            Path()
              ..moveTo(fp.dx - 16, fp.dy - 10)
              ..quadraticBezierTo(fp.dx - 4, fp.dy + 14, fp.dx + 6, fp.dy + 12),
            Paint()
              ..color = const Color(0xFF475569)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3.5
              ..strokeCap = StrokeCap.round,
          );
        } else {
          canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: fp, width: 52, height: 22), const Radius.circular(11)), fg);
        }
        break;
      case FaultKind.latch:
        canvas.drawCircle(fp + const Offset(20, 0), 5, Paint()..color = const Color(0xFFFBBF24));
        if (broken) {
          // Latch arm dangling off the catch pin
          canvas.drawLine(fp + const Offset(-20, 0), fp + const Offset(2, -13), fg);
        } else {
          canvas.drawLine(fp + const Offset(-20, 0), fp + const Offset(20, 0), fg);
        }
        break;
      case FaultKind.gear:
        canvas.drawCircle(fp + Offset(broken ? -16 : -9, 0), 12, fg);
        canvas.drawCircle(fp + Offset(broken ? 18 : 11, broken ? 4 : 0), 10, fg);
        break;
      case FaultKind.coil:
        if (broken) {
          for (int i = -2; i <= 0; i++) {
            canvas.drawCircle(fp + Offset(i * 8.0, 0), 5.5, fg);
          }
          // Loose frayed wire end on the right
          canvas.drawLine(fp + const Offset(8, 8), fp + const Offset(22, 0), fg);
        } else {
          for (int i = -2; i <= 2; i++) {
            canvas.drawCircle(fp + Offset(i * 8.0, 0), 5.5, fg);
          }
        }
        break;
      case FaultKind.shutter:
        canvas.save();
        canvas.translate(fp.dx, fp.dy);
        if (broken) canvas.rotate(-0.28);
        canvas.drawRect(const Rect.fromLTWH(-17, -7, 34, 14), fg);
        canvas.restore();
        break;
    }
  }

  void _drawSecondaryFault(
    Canvas canvas, {
    required Offset pos,
    required bool broken,
    required bool isPaidPart,
  }) {
    _draw3DBox(canvas, pos.dx - 24, pos.dy - 14, 48, 28, 7, 3, const Color(0xFF1E293B), const Color(0xFF0F172A));
    if (isPaidPart) {
      // Glass fuse / tube / cell silhouette: charred & cracked filament when broken vs bright intact when fixed
      _draw3DBox(
        canvas,
        pos.dx - 16,
        pos.dy - 7,
        32,
        14,
        7,
        2,
        broken ? const Color(0xFF334155) : const Color(0xFF10B981),
        const Color(0xFF0F172A),
      );
      if (broken) {
        // Scorch mark + broken filament gap
        canvas.drawCircle(pos, 5, Paint()..color = const Color(0xFF0F172A).withValues(alpha: 0.75));
        canvas.drawLine(
          pos + const Offset(-10, 0),
          pos + const Offset(-3, -2),
          Paint()..color = const Color(0xFF94A3B8)..strokeWidth = 1.6,
        );
        canvas.drawLine(
          pos + const Offset(3, 2),
          pos + const Offset(10, 0),
          Paint()..color = const Color(0xFF94A3B8)..strokeWidth = 1.6,
        );
      } else {
        canvas.drawLine(
          pos + const Offset(-10, 0),
          pos + const Offset(10, 0),
          Paint()..color = const Color(0xFFFEF08A)..strokeWidth = 2.2,
        );
      }
    } else {
      // Wire / contact / hook: visible gap between two terminals when broken
      canvas.drawCircle(pos + const Offset(-14, 0), 3.5, Paint()..color = const Color(0xFF94A3B8));
      canvas.drawCircle(pos + const Offset(14, 0), 3.5, Paint()..color = const Color(0xFF94A3B8));
      if (broken) {
        canvas.drawLine(
          pos + const Offset(-14, 0),
          pos + const Offset(-3, -7),
          Paint()..color = const Color(0xFFD97706)..strokeWidth = 2.8..strokeCap = StrokeCap.round,
        );
        canvas.drawLine(
          pos + const Offset(5, 6),
          pos + const Offset(14, 0),
          Paint()..color = const Color(0xFFD97706)..strokeWidth = 2.8..strokeCap = StrokeCap.round,
        );
      } else {
        canvas.drawLine(
          pos + const Offset(-14, 0),
          pos + const Offset(14, 0),
          Paint()..color = const Color(0xFF4ADE80)..strokeWidth = 3..strokeCap = StrokeCap.round,
        );
      }
    }
  }

  void _drawClosedDeviceFace(Canvas canvas, double rx, double ry, double bw, double bh) {
    final dialSpan = (state.level.maxDial - state.level.minDial).clamp(0.01, double.infinity);
    final dialRatio = ((state.frequency - state.level.minDial) / dialSpan).clamp(0.0, 1.0);
    final powered = state.allFaultsFixed && state.poweredOn;

    switch (state.level.number) {
      case 1: // Vintage Radio
        final grillePaint = Paint()..color = state.level.caseSideColor.withValues(alpha: 0.75);
        for (int i = 0; i < 6; i++) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(Rect.fromLTWH(rx + 28, ry + 42 + i * 17.0, 114, 8), const Radius.circular(4)),
            grillePaint,
          );
        }
        _draw3DBox(canvas, 10, -64, 120, 42, 8, 3, const Color(0xFF334155), const Color(0xFF1E293B));
        canvas.drawRect(const Rect.fromLTWH(20, -46, 100, 2), Paint()..color = const Color(0xFF94A3B8));
        canvas.drawRect(Rect.fromLTWH(20 + dialRatio * 100 - 1.5, -56, 3, 22), Paint()..color = const Color(0xFFF43F5E));
        break;

      case 2: // Chrome Toaster
        _draw3DBox(canvas, 84, -36, 14, 68, 6, 2, const Color(0xFF475569), const Color(0xFF1E293B));
        _draw3DBox(canvas, 78, -28 + dialRatio * 34, 26, 15, 6, 3, const Color(0xFFFB923C), const Color(0xFFC2410C));
        _draw3DBox(canvas, -92, -20, 154, 32, 10, 3, const Color(0xFF334155), const Color(0xFF1E293B));
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(-82, -9, 134 * dialRatio, 10), const Radius.circular(5)),
          Paint()..color = powered ? const Color(0xFFFB923C) : const Color(0xFF64748B),
        );
        break;

      case 3: // Retro Walkman Cassette
        _draw3DBox(canvas, -88, -60, 176, 88, 10, 4, const Color(0xFF1E293B), const Color(0xFF0F172A));
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(-74, -46, 148, 56), const Radius.circular(8)),
          Paint()..color = const Color(0xFF334155),
        );
        for (final reelX in [-36.0, 36.0]) {
          canvas.drawCircle(Offset(reelX, -18), 18, Paint()..color = const Color(0xFFF8FAFC));
          canvas.drawCircle(Offset(reelX, -18), 6, Paint()..color = const Color(0xFF0F172A));
        }
        canvas.drawRect(const Rect.fromLTWH(-28, -28, 56, 20), Paint()..color = const Color(0xFF0F172A));
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(-24, -22, 48 * dialRatio, 8), const Radius.circular(3)),
          Paint()..color = const Color(0xFFF43F5E),
        );
        break;

      case 4: // Brass Desk Lamp
        if (powered) {
          canvas.drawPath(
            Path()
              ..moveTo(-40, -34)
              ..lineTo(44, -24)
              ..lineTo(86, 48)
              ..lineTo(-82, 42)
              ..close(),
            Paint()
              ..color = const Color(0xFFFEF08A).withValues(alpha: 0.16 + dialRatio * 0.24)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
          );
        }
        // Rotary brass dimmer dial on round base
        canvas.drawCircle(const Offset(0, 56), 24, Paint()..color = const Color(0xFF78350F));
        canvas.drawCircle(const Offset(0, 56), 17, Paint()..color = const Color(0xFFFBBF24));
        final knobAngle = -pi * 0.75 + dialRatio * pi * 1.5;
        canvas.drawLine(
          const Offset(0, 56),
          Offset(cos(knobAngle) * 14, 56 + sin(knobAngle) * 14),
          Paint()..color = const Color(0xFF451A03)..strokeWidth = 3.2..strokeCap = StrokeCap.round,
        );
        break;

      case 5: // Cuckoo Wall Clock
        canvas.drawCircle(const Offset(0, 14), 52, Paint()..color = const Color(0xFFFFFBEB));
        canvas.drawCircle(const Offset(0, 14), 52, Paint()..color = const Color(0xFF78350F)..style = PaintingStyle.stroke..strokeWidth = 6);
        final angle = dialRatio * 2 * pi - pi / 2;
        canvas.drawLine(
          const Offset(0, 14),
          Offset(cos(angle) * 34, 14 + sin(angle) * 34),
          Paint()..color = const Color(0xFF1E293B)..strokeWidth = 4..strokeCap = StrokeCap.round,
        );
        canvas.drawLine(
          const Offset(0, 14),
          const Offset(0, -14),
          Paint()..color = const Color(0xFFDC2626)..strokeWidth = 3..strokeCap = StrokeCap.round,
        );
        _draw3DBox(canvas, -24, -68, 48, 28, 6, 3, const Color(0xFF451A03), const Color(0xFF290F02));
        _drawText(canvas, '12', const Offset(0, -54), fontSize: 10, color: const Color(0xFFFDE68A));
        break;

      case 6: // Gameboy (tall vertical handheld)
        _draw3DBox(canvas, -76, -112, 152, 108, 10, 4, const Color(0xFF1E293B), const Color(0xFF0F172A));
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(-62, -98, 124, 80), const Radius.circular(6)),
          Paint()..color = powered ? Color.lerp(const Color(0xFF84CC16), const Color(0xFFDCFCE7), dialRatio)! : const Color(0xFF4D7C0F),
        );
        // D-pad on bottom-left, A/B on bottom-right
        _draw3DBox(canvas, -48, 16, 16, 44, 4, 2, const Color(0xFF334155), const Color(0xFF1E293B));
        _draw3DBox(canvas, -62, 30, 44, 16, 4, 2, const Color(0xFF334155), const Color(0xFF1E293B));
        canvas.drawCircle(const Offset(32, 44), 11, Paint()..color = const Color(0xFFDB2777));
        canvas.drawCircle(const Offset(60, 30), 11, Paint()..color = const Color(0xFFDB2777));
        break;

      case 7: // Vintage Film Camera
        canvas.drawCircle(const Offset(0, -4), 56, Paint()..color = const Color(0xFF334155));
        canvas.drawCircle(const Offset(0, -4), 42, Paint()..color = const Color(0xFF1E293B));
        canvas.drawCircle(const Offset(0, -4), 26 + dialRatio * 7, Paint()..color = const Color(0xFF0EA5E9).withValues(alpha: 0.48));
        canvas.drawCircle(const Offset(-9, -13), 8, Paint()..color = Colors.white.withValues(alpha: 0.55));
        _draw3DBox(canvas, -118, -56, 36, 20, 4, 2, const Color(0xFF1E293B), const Color(0xFF0F172A));
        break;

      case 8: // Vinyl Turntable: strobe platter, grooved LP, label, S-tonearm, pitch fader
        const platterCenter = Offset(-36, -6);
        // Brushed strobe platter rim
        canvas.drawCircle(platterCenter, 72, Paint()..color = const Color(0xFF94A3B8));
        canvas.drawCircle(platterCenter, 68, Paint()..color = const Color(0xFF1E293B));
        // Vinyl grooves + subtle sheen arc
        for (final r in [58.0, 48.0, 38.0]) {
          canvas.drawCircle(platterCenter, r, Paint()..color = const Color(0xFF334155)..style = PaintingStyle.stroke..strokeWidth = 1.6);
        }
        canvas.drawArc(
          Rect.fromCircle(center: platterCenter, radius: 52),
          -2.4,
          0.9,
          false,
          Paint()..color = Colors.white.withValues(alpha: 0.22)..style = PaintingStyle.stroke..strokeWidth = 5..strokeCap = StrokeCap.round,
        );
        // Center record label & silver spindle
        canvas.drawCircle(platterCenter, 22, Paint()..color = const Color(0xFFF43F5E));
        canvas.drawCircle(platterCenter, 5, Paint()..color = const Color(0xFFE2E8F0));

        // Gimbal pivot, counterweight, S-shaped chrome tonearm & headshell
        const pivot = Offset(94, -56);
        canvas.drawCircle(pivot, 16, Paint()..color = const Color(0xFF475569));
        canvas.drawCircle(pivot, 10, Paint()..color = const Color(0xFFCBD5E1));
        // Counterweight behind pivot
        _draw3DBox(canvas, 84, -84, 20, 14, 4, 2, const Color(0xFF64748B), const Color(0xFF334155));
        final tipPos = Offset(28 + dialRatio * 14, 28);
        canvas.drawPath(
          Path()
            ..moveTo(pivot.dx, pivot.dy)
            ..quadraticBezierTo(92, -8, tipPos.dx, tipPos.dy),
          Paint()..color = const Color(0xFF94A3B8)..style = PaintingStyle.stroke..strokeWidth = 5.5..strokeCap = StrokeCap.round,
        );
        // Headshell cartridge
        _draw3DBox(canvas, tipPos.dx - 10, tipPos.dy - 5, 16, 12, 3, 2, const Color(0xFF1E293B), const Color(0xFF0F172A));

        // Pitch slider & 33/45 speed buttons on bottom-right
        _draw3DBox(canvas, 96, -4, 12, 74, 4, 2, const Color(0xFF334155), const Color(0xFF1E293B));
        _draw3DBox(canvas, 92, 4 + dialRatio * 44, 20, 12, 3, 2, const Color(0xFFF472B6), const Color(0xFFBE185D));
        canvas.drawCircle(const Offset(66, 62), 7, Paint()..color = powered ? const Color(0xFF22C55E) : const Color(0xFF64748B));
        canvas.drawCircle(const Offset(46, 62), 7, Paint()..color = const Color(0xFF475569));
        break;

      case 9: // Mini Analog Synth
        _draw3DBox(canvas, -152, -68, 176, 40, 8, 3, const Color(0xFF0F172A), const Color(0xFF020617));
        final wavePaint = Paint()..color = powered ? const Color(0xFF38BDF8) : const Color(0xFF475569)..strokeWidth = 2.5..style = PaintingStyle.stroke;
        final wave = Path();
        for (int x = 0; x <= 146; x += 6) {
          final y = -48 + sin((x / 146) * (3 + dialRatio * 5) * pi) * 11;
          if (x == 0) {
            wave.moveTo(-136.0 + x, y);
          } else {
            wave.lineTo(-136.0 + x, y);
          }
        }
        canvas.drawPath(wave, wavePaint);
        for (int k = 0; k < 10; k++) {
          _draw3DBox(canvas, -152 + k * 30.0, -16, 26, 62, 4, 2, Colors.white, const Color(0xFFCBD5E1));
        }
        for (final bk in [0, 1, 3, 4, 5, 7, 8]) {
          _draw3DBox(canvas, -135 + bk * 30.0, -16, 15, 36, 3, 2, const Color(0xFF1E293B), const Color(0xFF0F172A));
        }
        break;

      case 10: // Retro CRT Pocket TV
        _draw3DBox(canvas, -108, -74, 170, 114, 16, 4, const Color(0xFF1E293B), const Color(0xFF0F172A));
        final screenRect = const Rect.fromLTWH(-94, -60, 142, 86);
        if (!powered) {
          canvas.drawRRect(RRect.fromRectAndRadius(screenRect, const Radius.circular(10)), Paint()..color = const Color(0xFF334155));
        } else if (state.tunedStation) {
          const bars = [Color(0xFFFACC15), Color(0xFF22D3EE), Color(0xFF4ADE80), Color(0xFFF472B6), Color(0xFFEF4444), Color(0xFF3B82F6)];
          for (int b = 0; b < bars.length; b++) {
            canvas.drawRect(Rect.fromLTWH(-94 + b * 23.6, -60, 23.7, 86), Paint()..color = bars[b]);
          }
        } else {
          canvas.drawRRect(RRect.fromRectAndRadius(screenRect, const Radius.circular(10)), Paint()..color = const Color(0xFF94A3B8));
        }
        canvas.drawCircle(const Offset(94, -36), 14, Paint()..color = const Color(0xFF475569));
        break;

      case 11: // Diner Jukebox (tall arched Wurlitzer)
        canvas.drawArc(
          Rect.fromLTWH(rx + 22, ry + 18, bw - 44, 156),
          pi,
          pi,
          false,
          Paint()
            ..color = powered ? const Color(0xFFFBBF24) : const Color(0xFF64748B)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 10,
        );
        _draw3DBox(canvas, -74, -46, 148, 44, 10, 3, const Color(0xFF1E293B), const Color(0xFF0F172A));
        _drawText(canvas, 'TRACK ${state.frequency.toStringAsFixed(0)}', const Offset(0, -24), fontSize: 13, color: const Color(0xFFFBBF24), fontFamily: 'monospace');
        for (int i = 0; i < 4; i++) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(Rect.fromLTWH(-74 + i * 38.0, 14, 30, 38), const Radius.circular(6)),
            Paint()..color = const Color(0xFF4C1D95),
          );
        }
        break;
    }
  }

  void _drawTraces(Canvas canvas, Paint paint) {
    final fp = state.level.faultPos;
    final p1 = state.level.part1Pos;
    final p2 = state.level.part2Pos;
    final path = Path()
      ..moveTo(fp.dx, fp.dy)
      ..lineTo(0, fp.dy)
      ..lineTo(0, -10)
      ..lineTo(p2.dx, -10)
      ..lineTo(p2.dx, p2.dy)
      ..moveTo(0, -10)
      ..lineTo(p1.dx, -10)
      ..lineTo(p1.dx, p1.dy);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant WorkbenchPainter oldDelegate) => true;
}
