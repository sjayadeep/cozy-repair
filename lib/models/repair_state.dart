import 'dart:math';
import 'package:flutter/material.dart';

enum ToolType { screwdriver, brush, multimeter, tweezers }

class DustSpot {
  final Offset pos;
  final double radius;
  double cleanProgress; // 0.0 (dirty) -> 1.0 (clean)

  DustSpot({
    required this.pos,
    required this.radius,
    this.cleanProgress = 0.0,
  });

  bool get isClean => cleanProgress >= 1.0;
}

class BenchParticle {
  double x;
  double y;
  double vx;
  double vy;
  final double size;
  final Color color;
  int life;

  BenchParticle({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.size,
    required this.color,
    required this.life,
  });
}

class ToastItem {
  final int id;
  final String text;
  final Offset position;
  final Color color;

  ToastItem({
    required this.id,
    required this.text,
    required this.position,
    required this.color,
  });
}

class RepairGameState {
  ToolType selectedTool = ToolType.screwdriver;
  int budget = 20;
  int strikes = 0;
  final int maxStrikes = 3;

  List<bool> screwsRemoved = [false, false, false, false];
  bool caseOpen = false;

  late List<DustSpot> dustSpots;
  bool springFixed = false;
  bool speakerReplaced = false;
  bool capReplaced = false;

  bool poweredOn = false;
  double frequency = 98.0;
  bool tunedStation = false;
  bool completed = false;

  String? meterValue;
  String? meterNote;
  bool meterIsGood = true;

  List<BenchParticle> particles = [];
  int shakeTicks = 0;

  static const double radioWidth = 360;
  static const double radioHeight = 230;
  static const double radioDepth = 24;

  static const List<Offset> screwPositions = [
    Offset(-158, -93),
    Offset(158, -93),
    Offset(-158, 93),
    Offset(158, 93),
  ];

  static const Offset springPos = Offset(-105, 42);
  static const Offset speakerPos = Offset(-95, -40);
  static const Offset capPos = Offset(85, -42);

  RepairGameState() {
    reset();
  }

  void reset() {
    selectedTool = ToolType.screwdriver;
    budget = 20;
    strikes = 0;
    screwsRemoved = [false, false, false, false];
    caseOpen = false;
    dustSpots = [
      DustSpot(pos: const Offset(-55, -35), radius: 28),
      DustSpot(pos: const Offset(40, 20), radius: 30),
      DustSpot(pos: const Offset(-10, 45), radius: 24),
      DustSpot(pos: const Offset(75, -30), radius: 26),
    ];
    springFixed = false;
    speakerReplaced = false;
    capReplaced = false;
    poweredOn = false;
    frequency = 98.0;
    tunedStation = false;
    completed = false;
    meterValue = '0.0 V';
    meterNote = 'Probe any part (\$0)';
    meterIsGood = true;
    particles.clear();
    shakeTicks = 0;
  }

  bool get isAllClean => dustSpots.every((d) => d.isClean);
  bool get allScrewsIn => screwsRemoved.every((removed) => !removed);
  bool get allScrewsOut => screwsRemoved.every((removed) => removed);
  bool get isBreakerTripped => strikes >= maxStrikes;

  int get earnedStars {
    if (!springFixed || !poweredOn) return 0;
    int stars = 1;
    if (strikes == 0 && budget >= 15) stars = 2;
    if (stars == 2 && isAllClean && tunedStation && !caseOpen && allScrewsIn) {
      stars = 3;
    }
    return stars;
  }

  double get repairProgress {
    double p = 0.0;
    final removedCount = screwsRemoved.where((r) => r).length;
    if (caseOpen || springFixed) {
      p += 0.20;
    } else {
      p += (removedCount / 4.0) * 0.16;
    }
    final avgClean = dustSpots.fold<double>(0.0, (sum, d) => sum + d.cleanProgress) / dustSpots.length;
    p += avgClean * 0.20;
    if (springFixed) p += 0.25;
    if (poweredOn && springFixed) p += 0.10;
    if (tunedStation) p += 0.10;
    if (springFixed && !caseOpen) {
      final tightened = screwsRemoved.where((r) => !r).length;
      p += (tightened / 4.0) * 0.15;
    }
    return p.clamp(0.0, 1.0);
  }

  String get currentHint {
    if (!caseOpen && !springFixed) {
      return 'Use the Screwdriver to remove the 4 brass screws and open the radio.';
    } else if (caseOpen && !springFixed) {
      return 'Scrub dust with Brush, probe with Multimeter (\$0), and snap the loose spring with Fix / Snap!';
    } else if (springFixed && !poweredOn) {
      return 'Tap Test Power to check your repair, then tune to 104.5 FM!';
    } else if (poweredOn && !tunedStation) {
      return 'Slide the AM/FM Tuner to Grandma\'s station (104.5 FM)!';
    } else if (tunedStation && (caseOpen || !allScrewsIn)) {
      return 'Almost 3⭐! Close the cover & tighten all 4 screws to finish!';
    }
    return 'Radio restored!';
  }

  void spawnDustParticles(Offset center) {
    final rng = Random();
    for (int i = 0; i < 5; i++) {
      particles.add(BenchParticle(
        x: center.dx + (rng.nextDouble() - 0.5) * 18,
        y: center.dy + (rng.nextDouble() - 0.5) * 18,
        vx: (rng.nextDouble() - 0.5) * 2.5,
        vy: -rng.nextDouble() * 2 - 0.5,
        size: 3 + rng.nextDouble() * 3,
        color: const Color(0xFFB8AD99),
        life: 28,
      ));
    }
  }

  void spawnConfetti() {
    final rng = Random();
    const colors = [
      Color(0xFFF59E0B),
      Color(0xFF10B981),
      Color(0xFF0EA5E9),
      Color(0xFFF43F5E),
      Color(0xFF8B5CF6),
    ];
    for (int i = 0; i < 45; i++) {
      particles.add(BenchParticle(
        x: (rng.nextDouble() - 0.5) * 80,
        y: (rng.nextDouble() - 0.5) * 40,
        vx: (rng.nextDouble() - 0.5) * 7,
        vy: -rng.nextDouble() * 6 - 2,
        size: 4 + rng.nextDouble() * 5,
        color: colors[i % colors.length],
        life: 90,
      ));
    }
  }

  void stepParticles() {
    for (int i = particles.length - 1; i >= 0; i--) {
      final p = particles[i];
      p.x += p.vx;
      p.y += p.vy;
      p.vy += 0.14;
      p.life--;
      if (p.life <= 0) {
        particles.removeAt(i);
      }
    }
    if (shakeTicks > 0) shakeTicks--;
  }
}
