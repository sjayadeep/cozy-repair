import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/repair_state.dart';
import '../widgets/workbench_painter.dart';

class RepairScreen extends StatefulWidget {
  const RepairScreen({super.key});

  @override
  State<RepairScreen> createState() => _RepairScreenState();
}

class _RepairScreenState extends State<RepairScreen> with SingleTickerProviderStateMixin {
  final RepairGameState _state = RepairGameState();
  late final AnimationController _animController;
  final List<ToastItem> _toasts = [];
  int _toastCounter = 0;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..addListener(() {
        if (!mounted) return;
        if (_state.particles.isNotEmpty || _state.shakeTicks > 0 || (_state.caseOpen && !_state.springFixed)) {
          _state.stepParticles();
          setState(() {});
        }
      });
    _animController.repeat();
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  void _addToast(String text, Offset pos, Color color) {
    final id = ++_toastCounter;
    setState(() {
      _toasts.add(ToastItem(id: id, text: text, position: pos, color: color));
    });
    Future.delayed(const Duration(milliseconds: 1100), () {
      if (!mounted) return;
      setState(() {
        _toasts.removeWhere((t) => t.id == id);
      });
    });
  }

  void _resetGame() {
    HapticFeedback.selectionClick();
    setState(() {
      _state.reset();
      _toasts.clear();
    });
  }

  void _selectTool(ToolType tool) {
    HapticFeedback.selectionClick();
    setState(() {
      _state.selectedTool = tool;
    });
  }

  void _togglePower(Offset globalBtnCenter) {
    if (!_state.springFixed) {
      HapticFeedback.heavyImpact();
      setState(() {
        _state.strikes++;
        _state.shakeTicks = 18;
      });
      _addToast('⚡ SHORT! Loose spring!', const Offset(180, 120), const Color(0xFFDC2626));
      if (_state.isBreakerTripped) {
        _showResultDialog(failed: true);
      }
      return;
    }

    HapticFeedback.mediumImpact();
    setState(() {
      _state.poweredOn = !_state.poweredOn;
    });
  }

  void _onFrequencyChanged(double val) {
    setState(() {
      _state.frequency = val;
      if ((val - 104.5).abs() <= 0.1 && !_state.tunedStation) {
        _state.tunedStation = true;
        HapticFeedback.mediumImpact();
        _addToast('🎵 104.5 FM Locked!', const Offset(200, 140), const Color(0xFF059669));
      }
    });
    _checkCompletion();
  }

  void _checkCompletion() {
    if (_state.completed) return;
    if (_state.springFixed && _state.poweredOn && _state.tunedStation && !_state.caseOpen && _state.allScrewsIn) {
      _state.completed = true;
      HapticFeedback.heavyImpact();
      _state.spawnConfetti();
      setState(() {});
      Future.delayed(const Duration(milliseconds: 650), () {
        if (mounted) _showResultDialog(failed: false);
      });
    }
  }

  void _handleCanvasTap(Offset localPos, Size canvasSize) {
    final pt = WorkbenchPainter.toLocal(localPos, canvasSize);

    // "Close & Reassemble" pill when open and spring is fixed
    if (_state.caseOpen && _state.springFixed) {
      const ry = -RepairGameState.radioHeight / 2;
      if (pt.dx >= -72 && pt.dx <= 72 && pt.dy >= ry - 30 && pt.dy <= ry + 4) {
        HapticFeedback.mediumImpact();
        setState(() => _state.caseOpen = false);
        _addToast('Cover Closed! Tighten screws.', localPos, const Color(0xFF0284C7));
        _checkCompletion();
        return;
      }
    }

    // 1. SCREWDRIVER
    if (_state.selectedTool == ToolType.screwdriver && !_state.caseOpen) {
      for (int i = 0; i < RepairGameState.screwPositions.length; i++) {
        final s = RepairGameState.screwPositions[i];
        if ((pt - s).distance < 24) {
          if (!_state.screwsRemoved[i] && !_state.springFixed) {
            HapticFeedback.lightImpact();
            setState(() => _state.screwsRemoved[i] = true);
            _addToast('Screw removed', localPos, const Color(0xFF0284C7));
            if (_state.allScrewsOut) {
              Future.delayed(const Duration(milliseconds: 220), () {
                if (mounted) {
                  HapticFeedback.mediumImpact();
                  setState(() => _state.caseOpen = true);
                }
              });
            }
            return;
          } else if (_state.screwsRemoved[i] && _state.springFixed) {
            HapticFeedback.lightImpact();
            setState(() => _state.screwsRemoved[i] = false);
            _addToast('Screw tightened!', localPos, const Color(0xFF059669));
            _checkCompletion();
            return;
          }
        }
      }
      if (_state.allScrewsOut && pt.dx.abs() < 160 && pt.dy.abs() < 100) {
        HapticFeedback.mediumImpact();
        setState(() => _state.caseOpen = true);
      }
      return;
    }

    // 2. BRUSH (tap or drag)
    if (_state.selectedTool == ToolType.brush && _state.caseOpen) {
      _scrubDust(pt, localPos);
      return;
    }

    // 3. MULTIMETER ($0 Diagnosis)
    if (_state.selectedTool == ToolType.multimeter && _state.caseOpen) {
      if ((pt - RepairGameState.springPos).distance < 44) {
        HapticFeedback.selectionClick();
        setState(() {
          if (!_state.springFixed) {
            _state.meterValue = '0.0 V (OPEN)';
            _state.meterNote = 'Battery spring disconnected!';
            _state.meterIsGood = false;
          } else {
            _state.meterValue = '3.0 V (OK)';
            _state.meterNote = 'Power rail connected!';
            _state.meterIsGood = true;
          }
        });
      } else if ((pt - RepairGameState.speakerPos).distance < 46) {
        HapticFeedback.selectionClick();
        setState(() {
          _state.meterValue = '8.0 Ω (OK)';
          _state.meterNote = 'Speaker coil is healthy.';
          _state.meterIsGood = true;
        });
      } else if ((pt - RepairGameState.capPos).distance < 30) {
        HapticFeedback.selectionClick();
        setState(() {
          _state.meterValue = '47 µF (OK)';
          _state.meterNote = 'Capacitor is healthy.';
          _state.meterIsGood = true;
        });
      }
      return;
    }

    // 4. FIX / SNAP (Tweezers)
    if (_state.selectedTool == ToolType.tweezers && _state.caseOpen) {
      if ((pt - RepairGameState.springPos).distance < 44 && !_state.springFixed) {
        HapticFeedback.mediumImpact();
        setState(() => _state.springFixed = true);
        _addToast('Spring Snapped! (\$0)', localPos, const Color(0xFF059669));
      } else if ((pt - RepairGameState.speakerPos).distance < 46 && !_state.speakerReplaced) {
        if (_state.budget >= 12) {
          HapticFeedback.heavyImpact();
          setState(() {
            _state.budget -= 12;
            _state.speakerReplaced = true;
          });
          _addToast('Replaced working speaker (-\$12)', localPos, const Color(0xFFDC2626));
        }
      } else if ((pt - RepairGameState.capPos).distance < 30 && !_state.capReplaced) {
        if (_state.budget >= 10) {
          HapticFeedback.heavyImpact();
          setState(() {
            _state.budget -= 10;
            _state.capReplaced = true;
          });
          _addToast('Replaced working capacitor (-\$10)', localPos, const Color(0xFFDC2626));
        }
      }
    }
  }

  void _scrubDust(Offset pt, Offset localPos) {
    for (final d in _state.dustSpots) {
      if (!d.isClean && (pt - d.pos).distance < d.radius + 18) {
        setState(() {
          d.cleanProgress = (d.cleanProgress + 0.25).clamp(0.0, 1.0);
          _state.spawnDustParticles(d.pos);
        });
        if (d.isClean) {
          HapticFeedback.lightImpact();
          _addToast('Sparkling clean!', localPos, const Color(0xFFD97706));
        }
      }
    }
  }

  void _showResultDialog({required bool failed}) {
    final stars = _state.earnedStars;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFFFFFDF8),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
          side: const BorderSide(color: Color(0xFFE6DFD1), width: 2),
        ),
        title: Column(
          children: [
            Text(
              failed ? '💥💥💥' : '${'⭐' * stars}${'☆' * (3 - stars)}',
              style: const TextStyle(fontSize: 34, letterSpacing: 4),
            ),
            const SizedBox(height: 8),
            Text(
              failed
                  ? 'Breaker Tripped!'
                  : (stars == 3 ? '3-Star Master Tech!' : 'Radio Restored!'),
              style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF3A332A)),
              textAlign: TextAlign.center,
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              failed
                  ? '3 short-circuit strikes! Snap the loose battery spring before testing power.'
                  : (stars == 3
                      ? 'Clean, zero wasted budget, tuned to 104.5 FM, and reassembled!'
                      : 'It works! Replay to hit all 3-Star objectives.'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: Color(0xFF6E6252)),
            ),
            const SizedBox(height: 12),
            if (!failed)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8F5EE),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE6DFD1)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _checkRow(true, 'Radio powers on & plays (⭐1)'),
                    const SizedBox(height: 4),
                    _checkRow(_state.strikes == 0 && _state.budget >= 15, '0 Strikes & Budget ≥ \$15 (⭐2)'),
                    const SizedBox(height: 4),
                    _checkRow(
                      _state.isAllClean && _state.tunedStation && !_state.caseOpen && _state.allScrewsIn,
                      'Cleaned + 104.5 FM + Reassembled (⭐3)',
                    ),
                  ],
                ),
              ),
          ],
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF10B981),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
            onPressed: () {
              Navigator.of(ctx).pop();
              _resetGame();
            },
            child: const Text('Play Again', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _checkRow(bool ok, String label) {
    return Row(
      children: [
        Icon(ok ? Icons.check_circle : Icons.cancel, size: 16, color: ok ? const Color(0xFF059669) : const Color(0xFFD97706)),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: ok ? const Color(0xFF065F46) : const Color(0xFFB45309),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final stars = _state.earnedStars;

    return Scaffold(
      body: CustomPaint(
        painter: CuttingMatPainter(),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isShortScreen = constraints.maxHeight < 460;
              final isPortrait = constraints.maxHeight > constraints.maxWidth * 0.95;

              final meterCard = _Pill3D(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                radius: 16,
                child: isPortrait
                    ? Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text(
                                'MULTIMETER',
                                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF047857)),
                              ),
                              Text(
                                _state.meterNote ?? 'Probe any part (\$0)',
                                style: const TextStyle(fontSize: 11, color: Color(0xFF6E6252)),
                              ),
                            ],
                          ),
                          Text(
                            _state.meterValue ?? '0.0 V',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              fontFamily: 'monospace',
                              color: _state.meterIsGood ? const Color(0xFF059669) : const Color(0xFFDC2626),
                            ),
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'MULTIMETER',
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF047857)),
                          ),
                          Text(
                            _state.meterValue ?? '0.0 V',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              fontFamily: 'monospace',
                              color: _state.meterIsGood ? const Color(0xFF059669) : const Color(0xFFDC2626),
                            ),
                          ),
                          Text(
                            _state.meterNote ?? 'Probe any part (\$0)',
                            style: const TextStyle(fontSize: 11, color: Color(0xFF6E6252)),
                          ),
                        ],
                      ),
              );

              final tunerCard = _Pill3D(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                radius: 16,
                child: SizedBox(
                  width: isPortrait ? double.infinity : 210,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'AM/FM TUNER',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF5B5143)),
                          ),
                          Text(
                            '${_state.frequency.toStringAsFixed(1)} FM',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w900,
                              fontFamily: 'monospace',
                              color: Color(0xFF059669),
                            ),
                          ),
                        ],
                      ),
                      SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 4,
                          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
                        ),
                        child: Slider(
                          value: _state.frequency,
                          min: 96.0,
                          max: 108.0,
                          divisions: 24,
                          activeColor: const Color(0xFF059669),
                          onChanged: _onFrequencyChanged,
                        ),
                      ),
                      const Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('96.0', style: TextStyle(fontSize: 10, color: Color(0xFF8A7E6D))),
                          Text('Target: 104.5', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFFD97706))),
                          Text('108.0', style: TextStyle(fontSize: 10, color: Color(0xFF8A7E6D))),
                        ],
                      ),
                    ],
                  ),
                ),
              );

              final workbenchWidget = LayoutBuilder(
                builder: (context, box) {
                  final canvasSize = Size(box.maxWidth, box.maxHeight);
                  return Stack(
                    children: [
                      GestureDetector(
                        onTapDown: (d) => _handleCanvasTap(d.localPosition, canvasSize),
                        onPanUpdate: (d) {
                          if (_state.selectedTool == ToolType.brush && _state.caseOpen) {
                            _scrubDust(WorkbenchPainter.toLocal(d.localPosition, canvasSize), d.localPosition);
                          }
                        },
                        child: CustomPaint(
                          size: canvasSize,
                          painter: WorkbenchPainter(
                            state: _state,
                            pulseValue: _animController.value,
                          ),
                        ),
                      ),

                      // Landscape Floating Overlays
                      if (!isPortrait && _state.selectedTool == ToolType.multimeter)
                        Positioned(top: 8, right: 12, child: meterCard),
                      if (!isPortrait && _state.poweredOn && _state.springFixed)
                        Positioned(bottom: 8, right: 12, child: tunerCard),

                      // Floating Toasts
                      ..._toasts.map(
                        (t) => Positioned(
                          left: (t.position.dx - 60).clamp(8.0, canvasSize.width - 140),
                          top: (t.position.dy - 36).clamp(8.0, canvasSize.height - 40),
                          child: IgnorePointer(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: t.color, width: 1.5),
                                boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 3))],
                              ),
                              child: Text(
                                t.text,
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: t.color),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              );

              final starsPill = _Pill3D(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: List.generate(
                    3,
                    (i) => Text(
                      i < stars ? '⭐' : '☆',
                      style: const TextStyle(fontSize: 16),
                    ),
                  ),
                ),
              );

              final levelPill = _Pill3D(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(radius: 4, backgroundColor: Color(0xFF10B981)),
                    SizedBox(width: 6),
                    Text(
                      'LVL 1: RADIO',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF5B5143)),
                    ),
                  ],
                ),
              );

              final budgetPill = _Pill3D(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('BUDGET ', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF8A7E6D))),
                    Text(
                      '\$${_state.budget}',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                        color: _state.budget >= 15 ? const Color(0xFF059669) : const Color(0xFFD97706),
                      ),
                    ),
                  ],
                ),
              );

              final breakerPill = _Pill3D(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('BREAKER ', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Color(0xFF8A7E6D))),
                    ...List.generate(
                      3,
                      (i) => Opacity(
                        opacity: i < (_state.maxStrikes - _state.strikes) ? 1.0 : 0.25,
                        child: const Text('⚡', style: TextStyle(fontSize: 15)),
                      ),
                    ),
                  ],
                ),
              );

              final retryPill = GestureDetector(
                onTap: _resetGame,
                child: _Pill3D(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  child: const Text(
                    '↺ Retry',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF5B5143)),
                  ),
                ),
              );

              final powerButton = GestureDetector(
                onTap: () => _togglePower(Offset.zero),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  width: isPortrait ? double.infinity : null,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF3A332A),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFF26211B), width: 2),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: isPortrait ? MainAxisSize.max : MainAxisSize.min,
                    children: [
                      Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _state.poweredOn ? const Color(0xFF34D399) : const Color(0xFFFB7185),
                        ),
                      ),
                      const SizedBox(width: 7),
                      Text(
                        _state.poweredOn ? 'Power: ON' : 'Test Power',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white),
                      ),
                    ],
                  ),
                ),
              );

              final content = Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // TOP HUD
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                    child: isPortrait
                        ? Column(
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [starsPill, const SizedBox(width: 6), levelPill],
                                  ),
                                  retryPill,
                                ],
                              ),
                              const SizedBox(height: 6),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [budgetPill, breakerPill],
                              ),
                            ],
                          )
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [starsPill, const SizedBox(width: 8), levelPill],
                              ),
                              budgetPill,
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [breakerPill, const SizedBox(width: 8), retryPill],
                              ),
                            ],
                          ),
                  ),

                  // GRANDMA'S NOTE
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Container(
                      width: isPortrait ? double.infinity : null,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFFDF8).withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: const Color(0xFFE6DFD1)),
                      ),
                      child: const Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: 'Grandma: ', style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFFD97706))),
                            TextSpan(text: '"Fell behind the radiator! Tune to ', style: TextStyle(color: Color(0xFF5B5143))),
                            TextSpan(text: '104.5 FM', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF3A332A))),
                            TextSpan(text: '."', style: TextStyle(color: Color(0xFF5B5143))),
                          ],
                        ),
                        style: TextStyle(fontSize: 12),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),

                  // WORKBENCH CANVAS
                  if (isShortScreen)
                    SizedBox(height: 260, width: double.infinity, child: workbenchWidget)
                  else
                    Expanded(child: workbenchWidget),

                  // PORTRAIT DOCKED READOUTS (never cover the radio!)
                  if (isPortrait && _state.selectedTool == ToolType.multimeter)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                      child: meterCard,
                    ),
                  if (isPortrait && _state.poweredOn && _state.springFixed)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                      child: tunerCard,
                    ),

                  // BOTTOM TOOL DOCK
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _Pill3D(
                          radius: 24,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          child: isPortrait
                              ? Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: _ToolButton(
                                            emoji: '🪛',
                                            label: 'Screwdriver',
                                            bg: const Color(0xFFE0F2FE),
                                            border: const Color(0xFF38BDF8),
                                            textColor: const Color(0xFF0C4A6E),
                                            active: _state.selectedTool == ToolType.screwdriver,
                                            stacked: true,
                                            onTap: () => _selectTool(ToolType.screwdriver),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: _ToolButton(
                                            emoji: '🖌️',
                                            label: 'Brush',
                                            bg: const Color(0xFFFEF3C7),
                                            border: const Color(0xFFFBBF24),
                                            textColor: const Color(0xFF78350F),
                                            active: _state.selectedTool == ToolType.brush,
                                            stacked: true,
                                            onTap: () => _selectTool(ToolType.brush),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: _ToolButton(
                                            emoji: '📟',
                                            label: 'Multimeter',
                                            bg: const Color(0xFFD1FAE5),
                                            border: const Color(0xFF34D399),
                                            textColor: const Color(0xFF064E3B),
                                            active: _state.selectedTool == ToolType.multimeter,
                                            stacked: true,
                                            onTap: () => _selectTool(ToolType.multimeter),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: _ToolButton(
                                            emoji: '🔧',
                                            label: 'Fix / Snap',
                                            bg: const Color(0xFFFFEDD5),
                                            border: const Color(0xFFFB923C),
                                            textColor: const Color(0xFF7C2D12),
                                            active: _state.selectedTool == ToolType.tweezers,
                                            stacked: true,
                                            onTap: () => _selectTool(ToolType.tweezers),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    powerButton,
                                  ],
                                )
                              : Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  alignment: WrapAlignment.center,
                                  children: [
                                    _ToolButton(
                                      emoji: '🪛',
                                      label: 'Screwdriver',
                                      bg: const Color(0xFFE0F2FE),
                                      border: const Color(0xFF38BDF8),
                                      textColor: const Color(0xFF0C4A6E),
                                      active: _state.selectedTool == ToolType.screwdriver,
                                      onTap: () => _selectTool(ToolType.screwdriver),
                                    ),
                                    _ToolButton(
                                      emoji: '🖌️',
                                      label: 'Brush',
                                      bg: const Color(0xFFFEF3C7),
                                      border: const Color(0xFFFBBF24),
                                      textColor: const Color(0xFF78350F),
                                      active: _state.selectedTool == ToolType.brush,
                                      onTap: () => _selectTool(ToolType.brush),
                                    ),
                                    _ToolButton(
                                      emoji: '📟',
                                      label: 'Multimeter',
                                      bg: const Color(0xFFD1FAE5),
                                      border: const Color(0xFF34D399),
                                      textColor: const Color(0xFF064E3B),
                                      active: _state.selectedTool == ToolType.multimeter,
                                      onTap: () => _selectTool(ToolType.multimeter),
                                    ),
                                    _ToolButton(
                                      emoji: '🔧',
                                      label: 'Fix / Snap',
                                      bg: const Color(0xFFFFEDD5),
                                      border: const Color(0xFFFB923C),
                                      textColor: const Color(0xFF7C2D12),
                                      active: _state.selectedTool == ToolType.tweezers,
                                      onTap: () => _selectTool(ToolType.tweezers),
                                    ),
                                    powerButton,
                                  ],
                                ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          _state.currentHint,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF7A6E5D)),
                        ),
                      ],
                    ),
                  ),
                ],
              );

              return isShortScreen
                  ? SingleChildScrollView(child: content)
                  : content;
            },
          ),
        ),
      ),
    );
  }
}

class _Pill3D extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  const _Pill3D({
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    this.radius = 999,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: const Color(0xFFFFFDF8),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: const Color(0xFFE6DFD1), width: 2),
        boxShadow: const [
          BoxShadow(color: Color(0xFFDCD3C1), offset: Offset(0, 4), blurRadius: 0),
          BoxShadow(color: Color(0x1A3C3223), offset: Offset(0, 8), blurRadius: 14),
        ],
      ),
      child: child,
    );
  }
}

class _ToolButton extends StatelessWidget {
  final String emoji;
  final String label;
  final Color bg;
  final Color border;
  final Color textColor;
  final bool active;
  final bool stacked;
  final VoidCallback onTap;

  const _ToolButton({
    required this.emoji,
    required this.label,
    required this.bg,
    required this.border,
    required this.textColor,
    required this.active,
    this.stacked = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        transform: Matrix4.translationValues(0, active ? -4 : 0, 0),
        padding: EdgeInsets.symmetric(horizontal: stacked ? 4 : 12, vertical: stacked ? 8 : 7),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: border, width: active ? 2.5 : 1.5),
          boxShadow: active
              ? [const BoxShadow(color: Color(0x26000000), offset: Offset(0, 5), blurRadius: 8)]
              : null,
        ),
        child: stacked
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(emoji, style: const TextStyle(fontSize: 18)),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: textColor),
                    ),
                  ),
                ],
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(emoji, style: const TextStyle(fontSize: 15)),
                  const SizedBox(width: 5),
                  Text(
                    label,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: textColor),
                  ),
                ],
              ),
      ),
    );
  }
}
