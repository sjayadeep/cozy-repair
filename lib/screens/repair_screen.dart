import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/repair_state.dart';
import '../widgets/tool_3d_icon.dart';
import '../widgets/workbench_painter.dart';

class RepairScreen extends StatefulWidget {
  const RepairScreen({super.key});

  @override
  State<RepairScreen> createState() => _RepairScreenState();
}

class _RepairScreenState extends State<RepairScreen> with SingleTickerProviderStateMixin {
  final RepairGameState _state = RepairGameState();
  final GlobalKey _workbenchKey = GlobalKey();
  late final AnimationController _animController;
  final List<ToastItem> _toasts = [];
  int _toastCounter = 0;

  Offset? _canvasDragTipPos;
  String? _lastProbedTarget;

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
      _canvasDragTipPos = null;
      _lastProbedTarget = null;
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

  void _handleGlobalToolDrag(ToolType tool, Offset globalTipPos, {required bool isDrop}) {
    final renderObj = _workbenchKey.currentContext?.findRenderObject();
    if (renderObj is! RenderBox) return;
    final localPos = renderObj.globalToLocal(globalTipPos);
    final size = renderObj.size;
    if (localPos.dx < 0 || localPos.dy < 0 || localPos.dx > size.width || localPos.dy > size.height) {
      return;
    }
    _applyToolAt(tool, localPos, size, isDrop: isDrop);
  }

  void _handleCanvasTap(Offset localPos, Size canvasSize) {
    _applyToolAt(_state.selectedTool, localPos, canvasSize, isDrop: true);
  }

  void _applyToolAt(ToolType tool, Offset localPos, Size canvasSize, {required bool isDrop}) {
    final pt = WorkbenchPainter.toLocal(localPos, canvasSize);

    // "Close & Reassemble" pill when open and spring is fixed (on tap/drop)
    if (isDrop && _state.caseOpen && _state.springFixed) {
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
    if (tool == ToolType.screwdriver && !_state.caseOpen) {
      for (int i = 0; i < RepairGameState.screwPositions.length; i++) {
        final s = RepairGameState.screwPositions[i];
        if ((pt - s).distance < 26) {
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
      if (isDrop && _state.allScrewsOut && pt.dx.abs() < 160 && pt.dy.abs() < 100) {
        HapticFeedback.mediumImpact();
        setState(() => _state.caseOpen = true);
      }
      return;
    }

    // 2. BRUSH (scrub continuously as you drag)
    if (tool == ToolType.brush && _state.caseOpen) {
      _scrubDust(pt, localPos);
      return;
    }

    // 3. MULTIMETER ($0 live probe while dragging or dropping)
    if (tool == ToolType.multimeter && _state.caseOpen) {
      if ((pt - RepairGameState.springPos).distance < 44) {
        if (_lastProbedTarget != 'spring' || isDrop) {
          _lastProbedTarget = 'spring';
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
        }
      } else if ((pt - RepairGameState.speakerPos).distance < 46) {
        if (_lastProbedTarget != 'speaker' || isDrop) {
          _lastProbedTarget = 'speaker';
          HapticFeedback.selectionClick();
          setState(() {
            _state.meterValue = '8.0 Ω (OK)';
            _state.meterNote = 'Speaker coil is healthy.';
            _state.meterIsGood = true;
          });
        }
      } else if ((pt - RepairGameState.capPos).distance < 30) {
        if (_lastProbedTarget != 'cap' || isDrop) {
          _lastProbedTarget = 'cap';
          HapticFeedback.selectionClick();
          setState(() {
            _state.meterValue = '47 µF (OK)';
            _state.meterNote = 'Capacitor is healthy.';
            _state.meterIsGood = true;
          });
        }
      } else {
        _lastProbedTarget = null;
      }
      return;
    }

    // 4. FIX / SNAP (Tweezers)
    if (tool == ToolType.tweezers && _state.caseOpen) {
      if ((pt - RepairGameState.springPos).distance < 44 && !_state.springFixed) {
        HapticFeedback.mediumImpact();
        setState(() => _state.springFixed = true);
        _addToast('Spring Snapped! (\$0)', localPos, const Color(0xFF059669));
      } else if (isDrop && (pt - RepairGameState.speakerPos).distance < 46 && !_state.speakerReplaced) {
        if (_state.budget >= 12) {
          HapticFeedback.heavyImpact();
          setState(() {
            _state.budget -= 12;
            _state.speakerReplaced = true;
          });
          _addToast('Replaced working speaker (-\$12)', localPos, const Color(0xFFDC2626));
        }
      } else if (isDrop && (pt - RepairGameState.capPos).distance < 30 && !_state.capReplaced) {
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
        backgroundColor: const Color(0xFF26234B),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.20), width: 2),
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
              style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.white),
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
              style: const TextStyle(fontSize: 13, color: Color(0xFFCBD5E1)),
            ),
            const SizedBox(height: 12),
            if (!failed)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF1A1838),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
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
              backgroundColor: const Color(0xFF289FD4),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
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
        Icon(ok ? Icons.check_circle : Icons.cancel, size: 16, color: ok ? const Color(0xFF34D399) : const Color(0xFFFBBF24)),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: ok ? const Color(0xFFA7F3D0) : const Color(0xFFFDE68A),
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
                                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF34D399)),
                              ),
                              Text(
                                _state.meterNote ?? 'Probe any part (\$0)',
                                style: const TextStyle(fontSize: 11, color: Color(0xFFCBD5E1)),
                              ),
                            ],
                          ),
                          Text(
                            _state.meterValue ?? '0.0 V',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              fontFamily: 'monospace',
                              color: _state.meterIsGood ? const Color(0xFF34D399) : const Color(0xFFFB7185),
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
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF34D399)),
                          ),
                          Text(
                            _state.meterValue ?? '0.0 V',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              fontFamily: 'monospace',
                              color: _state.meterIsGood ? const Color(0xFF34D399) : const Color(0xFFFB7185),
                            ),
                          ),
                          Text(
                            _state.meterNote ?? 'Probe any part (\$0)',
                            style: const TextStyle(fontSize: 11, color: Color(0xFFCBD5E1)),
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
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFFE2E8F0)),
                          ),
                          Text(
                            '${_state.frequency.toStringAsFixed(1)} FM',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w900,
                              fontFamily: 'monospace',
                              color: Color(0xFF34D399),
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
                          activeColor: const Color(0xFF34D399),
                          inactiveColor: Colors.white24,
                          onChanged: _onFrequencyChanged,
                        ),
                      ),
                      const Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('96.0', style: TextStyle(fontSize: 10, color: Color(0xFF94A3B8))),
                          Text('Target: 104.5', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFFFBBF24))),
                          Text('108.0', style: TextStyle(fontSize: 10, color: Color(0xFF94A3B8))),
                        ],
                      ),
                    ],
                  ),
                ),
              );

              final workbenchWidget = LayoutBuilder(
                key: _workbenchKey,
                builder: (context, box) {
                  final canvasSize = Size(box.maxWidth, box.maxHeight);
                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      GestureDetector(
                        onTapDown: (d) => _handleCanvasTap(d.localPosition, canvasSize),
                        onPanStart: (d) {
                          final tip = d.localPosition + const Offset(0, -34);
                          setState(() => _canvasDragTipPos = tip);
                          _applyToolAt(_state.selectedTool, tip, canvasSize, isDrop: false);
                        },
                        onPanUpdate: (d) {
                          final tip = d.localPosition + const Offset(0, -34);
                          setState(() => _canvasDragTipPos = tip);
                          _applyToolAt(_state.selectedTool, tip, canvasSize, isDrop: false);
                        },
                        onPanEnd: (_) {
                          if (_canvasDragTipPos != null) {
                            _applyToolAt(_state.selectedTool, _canvasDragTipPos!, canvasSize, isDrop: true);
                          }
                          setState(() {
                            _canvasDragTipPos = null;
                            _lastProbedTarget = null;
                          });
                        },
                        onPanCancel: () {
                          setState(() {
                            _canvasDragTipPos = null;
                            _lastProbedTarget = null;
                          });
                        },
                        child: CustomPaint(
                          size: canvasSize,
                          painter: WorkbenchPainter(
                            state: _state,
                            pulseValue: _animController.value,
                          ),
                        ),
                      ),

                      // Floating Active Tool when dragging on canvas
                      if (_canvasDragTipPos != null)
                        Positioned(
                          left: _canvasDragTipPos!.dx - 30,
                          top: _canvasDragTipPos!.dy -
                              ((_state.selectedTool == ToolType.screwdriver || _state.selectedTool == ToolType.brush)
                                  ? 4
                                  : 56),
                          child: IgnorePointer(
                            child: _FloatingTool(tool: _state.selectedTool),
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

              final starBar = _StarProgressBar(
                progress: _state.repairProgress,
                stars: stars,
              );

              final levelPill = _Pill3D(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.radio_rounded, size: 14, color: Color(0xFF38BDF8)),
                    SizedBox(width: 4),
                    Text(
                      'LVL 1: RADIO',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 0.3, color: Colors.white),
                    ),
                  ],
                ),
              );

              final statsCapsule = _Pill3D(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('🪙', style: TextStyle(fontSize: 13)),
                    const SizedBox(width: 3),
                    Text(
                      '\$${_state.budget}',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w900,
                        color: _state.budget >= 15 ? const Color(0xFF34D399) : const Color(0xFFFBBF24),
                      ),
                    ),
                    Container(
                      width: 1.5,
                      height: 14,
                      margin: const EdgeInsets.symmetric(horizontal: 7),
                      color: Colors.white.withValues(alpha: 0.16),
                    ),
                    ...List.generate(
                      3,
                      (i) => Opacity(
                        opacity: i < (_state.maxStrikes - _state.strikes) ? 1.0 : 0.22,
                        child: const Text('⚡', style: TextStyle(fontSize: 13.5)),
                      ),
                    ),
                  ],
                ),
              );

              final retryButton = GestureDetector(
                onTap: _resetGame,
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFF4DD0FF), Color(0xFF1A84C6)],
                    ),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.45), width: 1.8),
                    boxShadow: const [
                      BoxShadow(color: Color(0xFF0E4B75), offset: Offset(0, 4), blurRadius: 0),
                      BoxShadow(color: Color(0x44000000), offset: Offset(0, 7), blurRadius: 10),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: const Icon(Icons.refresh_rounded, color: Colors.white, size: 20),
                ),
              );

              final powerButton = GestureDetector(
                onTap: () => _togglePower(Offset.zero),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  width: isPortrait ? double.infinity : null,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: _state.poweredOn
                          ? const [Color(0xFF4ADE80), Color(0xFF059669)]
                          : const [Color(0xFF49C8F7), Color(0xFF197EC2)],
                    ),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.45), width: 1.8),
                    boxShadow: [
                      BoxShadow(
                        color: _state.poweredOn ? const Color(0xFF065F46) : const Color(0xFF0E4B75),
                        offset: const Offset(0, 4),
                        blurRadius: 0,
                      ),
                      const BoxShadow(color: Color(0x44000000), offset: Offset(0, 8), blurRadius: 12),
                    ],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: isPortrait ? MainAxisSize.max : MainAxisSize.min,
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _state.poweredOn ? Colors.white : const Color(0xFFFB7185),
                          boxShadow: [
                            BoxShadow(
                              color: (_state.poweredOn ? Colors.white : const Color(0xFFFB7185)).withValues(alpha: 0.9),
                              blurRadius: 7,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _state.poweredOn ? 'Power: ON' : 'Test Power',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.5,
                          color: Colors.white,
                          shadows: [Shadow(color: Colors.black26, offset: Offset(0, 1), blurRadius: 2)],
                        ),
                      ),
                    ],
                  ),
                ),
              );

              final content = Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // TOP GAME HUD
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                    child: isPortrait
                        ? Column(
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  levelPill,
                                  statsCapsule,
                                  retryButton,
                                ],
                              ),
                              const SizedBox(height: 8),
                              starBar,
                            ],
                          )
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              levelPill,
                              SizedBox(width: 220, child: starBar),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [statsCapsule, const SizedBox(width: 10), retryButton],
                              ),
                            ],
                          ),
                  ),

                  // GRANDMA CHARACTER SPEECH BUBBLE
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Color(0xFFFDE68A), Color(0xFFD97706)],
                            ),
                            border: Border.all(color: Colors.white.withValues(alpha: 0.5), width: 1.8),
                            boxShadow: const [
                              BoxShadow(color: Color(0xFF92400E), offset: Offset(0, 3), blurRadius: 0),
                            ],
                          ),
                          alignment: Alignment.center,
                          child: const Text('👵', style: TextStyle(fontSize: 18)),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Color(0xFF392E66), Color(0xFF28214B)],
                              ),
                              borderRadius: const BorderRadius.only(
                                topLeft: Radius.circular(6),
                                topRight: Radius.circular(18),
                                bottomLeft: Radius.circular(18),
                                bottomRight: Radius.circular(18),
                              ),
                              border: Border.all(color: Colors.white.withValues(alpha: 0.18), width: 1.4),
                              boxShadow: const [
                                BoxShadow(color: Color(0x33000000), offset: Offset(0, 4), blurRadius: 8),
                              ],
                            ),
                            child: const Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(text: '"Fell behind the radiator! Tune to ', style: TextStyle(color: Color(0xFFE2E8F0))),
                                  TextSpan(text: '104.5 FM', style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFFFBBF24))),
                                  TextSpan(text: '!"', style: TextStyle(color: Color(0xFFE2E8F0))),
                                ],
                              ),
                              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                      ],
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
                                            tool: ToolType.screwdriver,
                                            emoji: '🪛',
                                            label: 'Screwdriver',
                                            bg: const Color(0xFFE0F2FE),
                                            border: const Color(0xFF38BDF8),
                                            textColor: const Color(0xFF0C4A6E),
                                            active: _state.selectedTool == ToolType.screwdriver,
                                            stacked: true,
                                            onTap: () => _selectTool(ToolType.screwdriver),
                                            onDragUpdate: (pos) => _handleGlobalToolDrag(ToolType.screwdriver, pos, isDrop: false),
                                            onDragEnd: (pos) => _handleGlobalToolDrag(ToolType.screwdriver, pos, isDrop: true),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: _ToolButton(
                                            tool: ToolType.brush,
                                            emoji: '🖌️',
                                            label: 'Brush',
                                            bg: const Color(0xFFFEF3C7),
                                            border: const Color(0xFFFBBF24),
                                            textColor: const Color(0xFF78350F),
                                            active: _state.selectedTool == ToolType.brush,
                                            stacked: true,
                                            onTap: () => _selectTool(ToolType.brush),
                                            onDragUpdate: (pos) => _handleGlobalToolDrag(ToolType.brush, pos, isDrop: false),
                                            onDragEnd: (pos) => _handleGlobalToolDrag(ToolType.brush, pos, isDrop: true),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: _ToolButton(
                                            tool: ToolType.multimeter,
                                            emoji: '📟',
                                            label: 'Multimeter',
                                            bg: const Color(0xFFD1FAE5),
                                            border: const Color(0xFF34D399),
                                            textColor: const Color(0xFF064E3B),
                                            active: _state.selectedTool == ToolType.multimeter,
                                            stacked: true,
                                            onTap: () => _selectTool(ToolType.multimeter),
                                            onDragUpdate: (pos) => _handleGlobalToolDrag(ToolType.multimeter, pos, isDrop: false),
                                            onDragEnd: (pos) => _handleGlobalToolDrag(ToolType.multimeter, pos, isDrop: true),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: _ToolButton(
                                            tool: ToolType.tweezers,
                                            emoji: '🔧',
                                            label: 'Fix / Snap',
                                            bg: const Color(0xFFFFEDD5),
                                            border: const Color(0xFFFB923C),
                                            textColor: const Color(0xFF7C2D12),
                                            active: _state.selectedTool == ToolType.tweezers,
                                            stacked: true,
                                            onTap: () => _selectTool(ToolType.tweezers),
                                            onDragUpdate: (pos) => _handleGlobalToolDrag(ToolType.tweezers, pos, isDrop: false),
                                            onDragEnd: (pos) => _handleGlobalToolDrag(ToolType.tweezers, pos, isDrop: true),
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
                                      tool: ToolType.screwdriver,
                                      emoji: '🪛',
                                      label: 'Screwdriver',
                                      bg: const Color(0xFFE0F2FE),
                                      border: const Color(0xFF38BDF8),
                                      textColor: const Color(0xFF0C4A6E),
                                      active: _state.selectedTool == ToolType.screwdriver,
                                      onTap: () => _selectTool(ToolType.screwdriver),
                                      onDragUpdate: (pos) => _handleGlobalToolDrag(ToolType.screwdriver, pos, isDrop: false),
                                      onDragEnd: (pos) => _handleGlobalToolDrag(ToolType.screwdriver, pos, isDrop: true),
                                    ),
                                    _ToolButton(
                                      tool: ToolType.brush,
                                      emoji: '🖌️',
                                      label: 'Brush',
                                      bg: const Color(0xFFFEF3C7),
                                      border: const Color(0xFFFBBF24),
                                      textColor: const Color(0xFF78350F),
                                      active: _state.selectedTool == ToolType.brush,
                                      onTap: () => _selectTool(ToolType.brush),
                                      onDragUpdate: (pos) => _handleGlobalToolDrag(ToolType.brush, pos, isDrop: false),
                                      onDragEnd: (pos) => _handleGlobalToolDrag(ToolType.brush, pos, isDrop: true),
                                    ),
                                    _ToolButton(
                                      tool: ToolType.multimeter,
                                      emoji: '📟',
                                      label: 'Multimeter',
                                      bg: const Color(0xFFD1FAE5),
                                      border: const Color(0xFF34D399),
                                      textColor: const Color(0xFF064E3B),
                                      active: _state.selectedTool == ToolType.multimeter,
                                      onTap: () => _selectTool(ToolType.multimeter),
                                      onDragUpdate: (pos) => _handleGlobalToolDrag(ToolType.multimeter, pos, isDrop: false),
                                      onDragEnd: (pos) => _handleGlobalToolDrag(ToolType.multimeter, pos, isDrop: true),
                                    ),
                                    _ToolButton(
                                      tool: ToolType.tweezers,
                                      emoji: '🔧',
                                      label: 'Fix / Snap',
                                      bg: const Color(0xFFFFEDD5),
                                      border: const Color(0xFFFB923C),
                                      textColor: const Color(0xFF7C2D12),
                                      active: _state.selectedTool == ToolType.tweezers,
                                      onTap: () => _selectTool(ToolType.tweezers),
                                      onDragUpdate: (pos) => _handleGlobalToolDrag(ToolType.tweezers, pos, isDrop: false),
                                      onDragEnd: (pos) => _handleGlobalToolDrag(ToolType.tweezers, pos, isDrop: true),
                                    ),
                                    powerButton,
                                  ],
                                ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          _state.currentHint,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFFCBD5E1)),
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

class _StarProgressBar extends StatelessWidget {
  final double progress;
  final int stars;

  const _StarProgressBar({required this.progress, required this.stars});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 26,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF191638),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16), width: 1.5),
        boxShadow: const [
          BoxShadow(color: Color(0x44000000), offset: Offset(0, 3), blurRadius: 6),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth;
          return Stack(
            alignment: Alignment.centerLeft,
            children: [
              // Track background
              Container(
                height: 12,
                width: w,
                decoration: BoxDecoration(
                  color: const Color(0xFF282352),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              // Glossy Amber-Gold Fill
              AnimatedContainer(
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                height: 12,
                width: (w * progress).clamp(12.0, w),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFFFDE68A), Color(0xFFF59E0B), Color(0xFFD97706)],
                  ),
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFF59E0B).withValues(alpha: 0.55),
                      blurRadius: 8,
                    ),
                  ],
                ),
              ),
              // 3 Star Milestones along the bar
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const SizedBox(width: 2),
                  _starMilestone(stars >= 1),
                  _starMilestone(stars >= 2),
                  _starMilestone(stars >= 3),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _starMilestone(bool earned) {
    return AnimatedScale(
      scale: earned ? 1.2 : 1.0,
      duration: const Duration(milliseconds: 220),
      child: Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: earned
                ? const [Color(0xFFFEF08A), Color(0xFFF59E0B)]
                : const [Color(0xFF3E326E), Color(0xFF25204A)],
          ),
          border: Border.all(
            color: earned ? Colors.white : Colors.white.withValues(alpha: 0.22),
            width: 1.5,
          ),
          boxShadow: earned
              ? [BoxShadow(color: const Color(0xFFFBBF24).withValues(alpha: 0.7), blurRadius: 8)]
              : null,
        ),
        alignment: Alignment.center,
        child: Text(
          earned ? '★' : '☆',
          style: TextStyle(
            fontSize: 12,
            height: 1.1,
            color: earned ? const Color(0xFF78350F) : Colors.white.withValues(alpha: 0.45),
            fontWeight: FontWeight.w900,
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
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF423577), Color(0xFF28214F)],
        ),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: Colors.white.withValues(alpha: 0.20), width: 1.6),
        boxShadow: const [
          BoxShadow(color: Color(0xFF161233), offset: Offset(0, 4), blurRadius: 0),
          BoxShadow(color: Color(0x44000000), offset: Offset(0, 8), blurRadius: 12),
        ],
      ),
      child: child,
    );
  }
}

class _ToolButton extends StatelessWidget {
  final ToolType tool;
  final String emoji;
  final String label;
  final Color bg;
  final Color border;
  final Color textColor;
  final bool active;
  final bool stacked;
  final VoidCallback onTap;
  final ValueChanged<Offset> onDragUpdate;
  final ValueChanged<Offset> onDragEnd;

  const _ToolButton({
    required this.tool,
    required this.emoji,
    required this.label,
    required this.bg,
    required this.border,
    required this.textColor,
    required this.active,
    this.stacked = false,
    required this.onTap,
    required this.onDragUpdate,
    required this.onDragEnd,
  });

  Widget _buildButtonBody({bool faded = false}) {
    final (topGrad, botGrad, lipColor) = switch (tool) {
      ToolType.screwdriver => (const Color(0xFF4566B8), const Color(0xFF273B7A), const Color(0xFF16234D)),
      ToolType.brush => (const Color(0xFF7B5394), const Color(0xFF492E63), const Color(0xFF2B193D)),
      ToolType.multimeter => (const Color(0xFF2A7A88), const Color(0xFF194B57), const Color(0xFF0D2B33)),
      ToolType.tweezers => (const Color(0xFF8C497B), const Color(0xFF52284D), const Color(0xFF311530)),
    };

    return Opacity(
      opacity: faded ? 0.35 : 1.0,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        transform: Matrix4.translationValues(0, active ? -4 : 0, 0),
        padding: EdgeInsets.symmetric(horizontal: stacked ? 4 : 12, vertical: stacked ? 7 : 7),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: active ? [topGrad, botGrad] : [const Color(0xFF3A3168), const Color(0xFF241E46)],
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: active ? border : Colors.white.withValues(alpha: 0.22),
            width: active ? 2.2 : 1.4,
          ),
          boxShadow: [
            BoxShadow(
              color: active ? lipColor : const Color(0xFF161233),
              offset: const Offset(0, 4),
              blurRadius: 0,
            ),
            if (active)
              BoxShadow(color: border.withValues(alpha: 0.45), offset: const Offset(0, 6), blurRadius: 12),
          ],
        ),
        child: stacked
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Tool3DIcon(tool: tool, size: 30),
                  const SizedBox(height: 3),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Colors.white),
                    ),
                  ),
                ],
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Tool3DIcon(tool: tool, size: 22),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white),
                  ),
                ],
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pointsUp = tool == ToolType.screwdriver || tool == ToolType.brush;
    return Draggable<ToolType>(
      data: tool,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      onDragStarted: onTap,
      onDragUpdate: (details) => onDragUpdate(details.globalPosition + const Offset(0, -34)),
      onDragEnd: (details) => onDragEnd(details.offset + (pointsUp ? const Offset(30, 4) : const Offset(30, 56))),
      feedback: Material(
        color: Colors.transparent,
        child: Transform.translate(
          offset: pointsUp ? const Offset(-30, -38) : const Offset(-30, -90),
          child: _FloatingTool(tool: tool),
        ),
      ),
      childWhenDragging: _buildButtonBody(faded: true),
      child: GestureDetector(
        onTap: onTap,
        child: _buildButtonBody(),
      ),
    );
  }
}

class _FloatingTool extends StatelessWidget {
  final ToolType tool;

  const _FloatingTool({required this.tool});

  @override
  Widget build(BuildContext context) {
    final pointsUp = tool == ToolType.screwdriver || tool == ToolType.brush;
    return Tool3DIcon(
      tool: tool,
      size: 60,
      angle: pointsUp ? 0.0 : -0.35,
      showTipGlow: true,
    );
  }
}
