import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/repair_levels.dart';
import '../models/repair_state.dart';
import '../services/radio_audio.dart';
import '../widgets/tool_3d_icon.dart';
import '../widgets/workbench_painter.dart';

class RepairScreen extends StatefulWidget {
  const RepairScreen({super.key});

  @override
  State<RepairScreen> createState() => _RepairScreenState();
}

class _RepairScreenState extends State<RepairScreen> with SingleTickerProviderStateMixin {
  final RepairGameState _state = RepairGameState();
  final RadioAudioService _radioAudio = RadioAudioService();
  final GlobalKey _workbenchKey = GlobalKey();
  late final AnimationController _animController;
  final List<ToastItem> _toasts = [];
  int _toastCounter = 0;

  Offset? _canvasDragTipPos;
  String? _lastProbedTarget;
  Offset? _wireDragStart;
  Offset? _wireDragCurrent;
  String? _wireDragFaultKey;
  bool _drawerOpen = false;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..addListener(() {
        if (!mounted) return;
        if (_state.particles.isNotEmpty || _state.shakeTicks > 0 || (_state.caseOpen && !_state.allFaultsFixed)) {
          _state.stepParticles();
          setState(() {});
        }
      });
    _animController.repeat();
  }

  @override
  void dispose() {
    _radioAudio.dispose();
    _animController.dispose();
    super.dispose();
  }

  void _syncRadioAudio() {
    final level = _state.level;
    _radioAudio.update(
      poweredOn: _state.poweredOn && level.hasAudio,
      springFixed: _state.allFaultsFixed,
      frequency: _state.frequency,
      tunedStation: _state.tunedStation,
      targetDial: level.targetDial,
      dialSpan: level.maxDial - level.minDial,
    );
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

  void _resetGame({int? levelIndex}) {
    HapticFeedback.selectionClick();
    setState(() {
      _state.reset(levelIndex: levelIndex);
      _toasts.clear();
      _canvasDragTipPos = null;
      _lastProbedTarget = null;
      _wireDragStart = null;
      _wireDragCurrent = null;
      _wireDragFaultKey = null;
      _drawerOpen = false;
    });
    _syncRadioAudio();
  }

  void _selectTool(ToolType tool) {
    HapticFeedback.selectionClick();
    setState(() {
      _state.selectedTool = tool;
    });
  }

  void _togglePower(Offset globalBtnCenter) {
    if (!_state.allFaultsFixed) {
      HapticFeedback.heavyImpact();
      setState(() {
        _state.strikes++;
        _state.shakeTicks = 18;
      });
      final faultMsg = !_state.springFixed
          ? '⚡ SHORT! Loose spring!'
          : (!(_state.secondFaultFixed) ? '⚡ SHORT! ${_state.level.secondFaultName}!' : '⚡ SHORT! ${_state.level.thirdFaultName}!');
      _addToast(faultMsg, const Offset(180, 120), const Color(0xFFDC2626));
      if (_state.isBreakerTripped) {
        _showResultDialog(failed: true);
      }
      return;
    }

    HapticFeedback.mediumImpact();
    setState(() {
      _state.poweredOn = !_state.poweredOn;
    });
    _syncRadioAudio();
  }

  void _onFrequencyChanged(double val) {
    setState(() {
      _state.frequency = val;
      if (_state.level.isDialLocked(val) && !_state.tunedStation) {
        _state.tunedStation = true;
        HapticFeedback.mediumImpact();
        _addToast('🎵 ${_state.level.targetHighlight} Locked!', const Offset(200, 140), const Color(0xFF059669));
      }
    });
    _syncRadioAudio();
    _checkCompletion();
  }

  void _checkCompletion() {
    if (_state.completed) return;
    if (_state.allFaultsFixed && _state.poweredOn && _state.tunedStation && !_state.caseOpen && _state.allScrewsIn) {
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

    // "Close & Reassemble" pill when open and all faults are fixed (on tap/drop)
    if (isDrop && _state.caseOpen && _state.allFaultsFixed) {
      final ry = -_state.level.bodySize.height / 2;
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
      final screws = _state.level.screwPositions;
      for (int i = 0; i < screws.length; i++) {
        final s = screws[i];
        if ((pt - s).distance < 26) {
          if (!_state.screwsRemoved[i] && !_state.allFaultsFixed) {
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
          } else if (_state.screwsRemoved[i] && _state.allFaultsFixed) {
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
      final level = _state.level;
      if ((pt - level.faultPos).distance < 40) {
        if (_lastProbedTarget != 'fault' || isDrop) {
          _lastProbedTarget = 'fault';
          HapticFeedback.selectionClick();
          setState(() {
            if (!_state.springFixed) {
              _state.meterValue = level.faultBrokenReading;
              _state.meterNote = level.faultBrokenNote;
              _state.meterIsGood = false;
            } else {
              _state.meterValue = level.faultFixedReading;
              _state.meterNote = level.faultFixedNote;
              _state.meterIsGood = true;
            }
          });
        }
      } else if (level.hasSecondFault && (pt - level.secondFaultPos!).distance < 36) {
        if (_lastProbedTarget != 'fault2' || isDrop) {
          _lastProbedTarget = 'fault2';
          HapticFeedback.selectionClick();
          setState(() {
            if (!_state.secondFaultFixed) {
              _state.meterValue = level.secondFaultBrokenReading ?? 'FAULT';
              _state.meterNote = level.secondFaultBrokenNote ?? 'Faulty part!';
              _state.meterIsGood = false;
            } else {
              _state.meterValue = level.secondFaultFixedReading ?? 'OK';
              _state.meterNote = '${level.secondFaultName} working!';
              _state.meterIsGood = true;
            }
          });
        }
      } else if (level.hasThirdFault && (pt - level.thirdFaultPos!).distance < 34) {
        if (_lastProbedTarget != 'fault3' || isDrop) {
          _lastProbedTarget = 'fault3';
          HapticFeedback.selectionClick();
          setState(() {
            if (!_state.thirdFaultFixed) {
              _state.meterValue = level.thirdFaultBrokenReading ?? 'FAULT';
              _state.meterNote = level.thirdFaultBrokenNote ?? 'Faulty part!';
              _state.meterIsGood = false;
            } else {
              _state.meterValue = level.thirdFaultFixedReading ?? 'OK';
              _state.meterNote = '${level.thirdFaultName} working!';
              _state.meterIsGood = true;
            }
          });
        }
      } else if ((pt - level.part1Pos).distance < 42) {
        if (_lastProbedTarget != 'part1' || isDrop) {
          _lastProbedTarget = 'part1';
          HapticFeedback.selectionClick();
          setState(() {
            _state.meterValue = level.part1Reading;
            _state.meterNote = '${level.part1Name} is healthy.';
            _state.meterIsGood = true;
          });
        }
      } else if ((pt - level.part2Pos).distance < 34) {
        if (_lastProbedTarget != 'part2' || isDrop) {
          _lastProbedTarget = 'part2';
          HapticFeedback.selectionClick();
          setState(() {
            _state.meterValue = level.part2Reading;
            _state.meterNote = '${level.part2Name} is healthy.';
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
      final level = _state.level;
      if ((pt - level.faultPos).distance < 40 && !_state.springFixed) {
        if (level.faultDrawerPart != null) {
          _addToast('Grab ${level.faultDrawerPart!.label} from Parts Drawer!', localPos, const Color(0xFFF59E0B));
        } else {
          HapticFeedback.mediumImpact();
          setState(() => _state.springFixed = true);
          _addToast(level.faultFixToast, localPos, const Color(0xFF059669));
        }
      } else if (level.hasSecondFault && (pt - level.secondFaultPos!).distance < 36 && !_state.secondFaultFixed) {
        if (level.secondFaultDrawerPart != null) {
          _addToast('Grab ${level.secondFaultDrawerPart!.label} from Parts Drawer!', localPos, const Color(0xFFF59E0B));
        } else {
          final cost = level.secondFaultCost;
          if (_state.budget >= cost) {
            HapticFeedback.mediumImpact();
            setState(() {
              _state.budget -= cost;
              _state.secondFaultFixed = true;
            });
            _addToast(level.secondFaultFixToast ?? 'Fixed!', localPos, const Color(0xFF059669));
          } else {
            _addToast('Not enough budget (\$$cost)!', localPos, const Color(0xFFDC2626));
          }
        }
      } else if (level.hasThirdFault && (pt - level.thirdFaultPos!).distance < 34 && !_state.thirdFaultFixed) {
        if (level.thirdFaultDrawerPart != null) {
          _addToast('Grab ${level.thirdFaultDrawerPart!.label} from Parts Drawer!', localPos, const Color(0xFFF59E0B));
        } else {
          final cost = level.thirdFaultCost;
          if (_state.budget >= cost) {
            HapticFeedback.mediumImpact();
            setState(() {
              _state.budget -= cost;
              _state.thirdFaultFixed = true;
            });
            _addToast(level.thirdFaultFixToast ?? 'Fixed!', localPos, const Color(0xFF059669));
          } else {
            _addToast('Not enough budget (\$$cost)!', localPos, const Color(0xFFDC2626));
          }
        }
      } else if (isDrop && (pt - level.part1Pos).distance < 42 && !_state.speakerReplaced) {
        if (_state.budget >= 12) {
          HapticFeedback.heavyImpact();
          setState(() {
            _state.budget -= 12;
            _state.speakerReplaced = true;
          });
          _addToast('Replaced working ${level.part1Name.toLowerCase()} (-\$12)', localPos, const Color(0xFFDC2626));
        }
      } else if (isDrop && (pt - level.part2Pos).distance < 34 && !_state.capReplaced) {
        if (_state.budget >= 10) {
          HapticFeedback.heavyImpact();
          setState(() {
            _state.budget -= 10;
            _state.capReplaced = true;
          });
          _addToast('Replaced working ${level.part2Name.toLowerCase()} (-\$10)', localPos, const Color(0xFFDC2626));
        }
      }
    }
  }

  bool _tryStartWireDrag(Offset localPos, Size canvasSize) {
    if (!_state.caseOpen) return false;
    final pt = WorkbenchPainter.toLocal(localPos, canvasSize);
    final level = _state.level;
    if (!_state.springFixed && level.faultDrawerPart == null && (pt - level.faultPos).distance < 38) {
      setState(() {
        _wireDragStart = level.faultPos;
        _wireDragCurrent = pt;
        _wireDragFaultKey = 'fault1';
      });
      return true;
    }
    if (level.hasSecondFault && !_state.secondFaultFixed && level.secondFaultDrawerPart == null && (pt - level.secondFaultPos!).distance < 36) {
      setState(() {
        _wireDragStart = level.secondFaultPos;
        _wireDragCurrent = pt;
        _wireDragFaultKey = 'fault2';
      });
      return true;
    }
    if (level.hasThirdFault && !_state.thirdFaultFixed && level.thirdFaultDrawerPart == null && (pt - level.thirdFaultPos!).distance < 36) {
      setState(() {
        _wireDragStart = level.thirdFaultPos;
        _wireDragCurrent = pt;
        _wireDragFaultKey = 'fault3';
      });
      return true;
    }
    return false;
  }

  void _finishWireDrag(Offset localPos) {
    if (_wireDragStart != null && _wireDragCurrent != null) {
      final target = _wireDragStart! + const Offset(16, 0);
      if ((_wireDragCurrent! - target).distance < 34) {
        final level = _state.level;
        HapticFeedback.mediumImpact();
        setState(() {
          if (_wireDragFaultKey == 'fault1') {
            _state.springFixed = true;
            _addToast(level.faultFixToast, localPos, const Color(0xFF059669));
          } else if (_wireDragFaultKey == 'fault2') {
            _state.secondFaultFixed = true;
            _addToast(level.secondFaultFixToast ?? 'Wire Connected!', localPos, const Color(0xFF059669));
          } else if (_wireDragFaultKey == 'fault3') {
            _state.thirdFaultFixed = true;
            _addToast(level.thirdFaultFixToast ?? 'Wire Connected!', localPos, const Color(0xFF059669));
          }
        });
      }
    }
    setState(() {
      _wireDragStart = null;
      _wireDragCurrent = null;
      _wireDragFaultKey = null;
      _drawerOpen = false;
    });
  }

  void _handleDrawerPartDrop(SparePartType part, Offset globalPos) {
    final renderObj = _workbenchKey.currentContext?.findRenderObject();
    if (renderObj is! RenderBox) return;
    final localPos = renderObj.globalToLocal(globalPos);
    final size = renderObj.size;
    if (localPos.dx < 0 || localPos.dy < 0 || localPos.dx > size.width || localPos.dy > size.height) return;
    if (!_state.caseOpen) {
      _addToast('Open the cover first!', localPos, const Color(0xFFF59E0B));
      return;
    }

    final pt = WorkbenchPainter.toLocal(localPos, size);
    final level = _state.level;

    void applyToFault({
      required SparePartType? expected,
      required int cost,
      required String toast,
      required VoidCallback onFix,
    }) {
      if (expected == null) {
        _addToast('Drag the wire directly or use Fix/Snap!', localPos, const Color(0xFF38BDF8));
        return;
      }
      if (expected != part) {
        _addToast('Needs ${expected.label}, not ${part.label}!', localPos, const Color(0xFFDC2626));
        return;
      }
      if (_state.budget < cost) {
        _addToast('Not enough budget (\$$cost)!', localPos, const Color(0xFFDC2626));
        return;
      }
      HapticFeedback.mediumImpact();
      setState(() {
        _state.budget -= cost;
        onFix();
      });
      _addToast(toast, localPos, const Color(0xFF059669));
    }

    if (!_state.springFixed && (pt - level.faultPos).distance < 46) {
      applyToFault(
        expected: level.faultDrawerPart,
        cost: 0,
        toast: level.faultFixToast,
        onFix: () => _state.springFixed = true,
      );
    } else if (level.hasSecondFault && !_state.secondFaultFixed && (pt - level.secondFaultPos!).distance < 44) {
      applyToFault(
        expected: level.secondFaultDrawerPart,
        cost: level.secondFaultCost,
        toast: level.secondFaultFixToast ?? '${part.label} Fitted!',
        onFix: () => _state.secondFaultFixed = true,
      );
    } else if (level.hasThirdFault && !_state.thirdFaultFixed && (pt - level.thirdFaultPos!).distance < 44) {
      applyToFault(
        expected: level.thirdFaultDrawerPart,
        cost: level.thirdFaultCost,
        toast: level.thirdFaultFixToast ?? '${part.label} Fitted!',
        onFix: () => _state.thirdFaultFixed = true,
      );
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

  void _showLevelSelectSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF201C42),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Select Repair Level (1–11)',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Colors.white),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: repairLevels.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final lvl = repairLevels[i];
                    final isCurrent = i == _state.currentLevelIndex;
                    final earned = _state.levelStars[i];
                    return ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(
                          color: isCurrent ? lvl.accentColor : Colors.white12,
                          width: isCurrent ? 1.8 : 1,
                        ),
                      ),
                      tileColor: isCurrent ? const Color(0xFF2E275D) : const Color(0xFF191636),
                      leading: CircleAvatar(
                        backgroundColor: lvl.accentColor.withValues(alpha: 0.2),
                        child: Text(lvl.customerAvatar, style: const TextStyle(fontSize: 18)),
                      ),
                      title: Text(
                        'LVL ${lvl.number}: ${lvl.deviceName}',
                        style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.white, fontSize: 13.5),
                      ),
                      subtitle: Text(
                        '${lvl.tunerLabel} • Target ${lvl.targetHighlight}',
                        style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5),
                      ),
                      trailing: Text(
                        earned > 0 ? '${'⭐' * earned}${'☆' * (3 - earned)}' : '☆☆☆',
                        style: const TextStyle(fontSize: 13),
                      ),
                      onTap: () {
                        Navigator.of(ctx).pop();
                        _resetGame(levelIndex: i);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showResultDialog({required bool failed}) {
    final stars = _state.earnedStars;
    final level = _state.level;
    if (!failed && stars > _state.levelStars[_state.currentLevelIndex]) {
      _state.levelStars[_state.currentLevelIndex] = stars;
    }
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
                  : (stars == 3 ? '3-Star Master Tech!' : '${level.deviceName} Restored!'),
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
                  ? '3 short-circuit strikes! Snap the ${level.faultPartName} before testing power.'
                  : (stars == 3
                      ? 'Clean, zero wasted budget, calibrated to ${level.targetHighlight}, and reassembled!'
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
                    _checkRow(true, '${level.deviceName} powers on & works (⭐1)'),
                    const SizedBox(height: 4),
                    _checkRow(_state.strikes == 0 && _state.budget >= level.twoStarMinBudget, '0 Strikes & Budget ≥ \$${level.twoStarMinBudget} (⭐2)'),
                    const SizedBox(height: 4),
                    _checkRow(
                      _state.isAllClean && _state.tunedStation && !_state.caseOpen && _state.allScrewsIn,
                      'Cleaned + ${level.targetHighlight} + Reassembled (⭐3)',
                    ),
                  ],
                ),
              ),
          ],
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFFCBD5E1),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            ),
            onPressed: () {
              Navigator.of(ctx).pop();
              _resetGame();
            },
            child: const Text('Play Again', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
          if (!failed && _state.hasNextLevel)
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              ),
              onPressed: () {
                Navigator.of(ctx).pop();
                _resetGame(levelIndex: _state.currentLevelIndex + 1);
              },
              child: const Text('Next Level →', style: TextStyle(fontWeight: FontWeight.bold)),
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
                          Text(
                            _state.level.tunerLabel,
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFFE2E8F0)),
                          ),
                          Text(
                            _state.level.formatDial(_state.frequency),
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
                          value: _state.frequency.clamp(_state.level.minDial, _state.level.maxDial),
                          min: _state.level.minDial,
                          max: _state.level.maxDial,
                          divisions: _state.level.dialDivisions,
                          activeColor: const Color(0xFF34D399),
                          inactiveColor: Colors.white24,
                          onChanged: _onFrequencyChanged,
                        ),
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            _state.level.minDial.toStringAsFixed(_state.level.dialDecimals),
                            style: const TextStyle(fontSize: 10, color: Color(0xFF94A3B8)),
                          ),
                          Text(
                            'Target: ${_state.level.targetHighlight}',
                            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFFFBBF24)),
                          ),
                          Text(
                            _state.level.maxDial.toStringAsFixed(_state.level.dialDecimals),
                            style: const TextStyle(fontSize: 10, color: Color(0xFF94A3B8)),
                          ),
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
                          if (_tryStartWireDrag(d.localPosition, canvasSize)) return;
                          final tip = d.localPosition + const Offset(0, -34);
                          setState(() => _canvasDragTipPos = tip);
                          _applyToolAt(_state.selectedTool, tip, canvasSize, isDrop: false);
                        },
                        onPanUpdate: (d) {
                          if (_wireDragStart != null) {
                            setState(() => _wireDragCurrent = WorkbenchPainter.toLocal(d.localPosition, canvasSize));
                            return;
                          }
                          final tip = d.localPosition + const Offset(0, -34);
                          setState(() => _canvasDragTipPos = tip);
                          _applyToolAt(_state.selectedTool, tip, canvasSize, isDrop: false);
                        },
                        onPanEnd: (d) {
                          if (_wireDragStart != null) {
                            _finishWireDrag(d.localPosition);
                            return;
                          }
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
                            _wireDragStart = null;
                            _wireDragCurrent = null;
                            _wireDragFaultKey = null;
                          });
                        },
                        child: CustomPaint(
                          size: canvasSize,
                          painter: WorkbenchPainter(
                            state: _state,
                            pulseValue: _animController.value,
                            wireDragStart: _wireDragStart,
                            wireDragCurrent: _wireDragCurrent,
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
                      if (!isPortrait && _state.poweredOn && _state.allFaultsFixed)
                        Positioned(bottom: 8, right: 12, child: tunerCard),

                      // Right-Edge Side Parts Drawer (when case is open)
                      if (_state.caseOpen)
                        Positioned(
                          right: 0,
                          top: 0,
                          bottom: 0,
                          child: Center(
                            child: _PartsDrawer(
                              isOpen: _drawerOpen,
                              onToggle: () => setState(() => _drawerOpen = !_drawerOpen),
                              onStartDrag: () => setState(() => _drawerOpen = false),
                              onPartDrop: _handleDrawerPartDrop,
                            ),
                          ),
                        ),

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

              final levelPill = Flexible(
                child: GestureDetector(
                  onTap: _showLevelSelectSheet,
                  child: _Pill3D(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(_state.level.icon, size: 14, color: _state.level.accentColor),
                          const SizedBox(width: 4),
                          Text(
                            'LVL ${_state.level.number}: ${_state.level.shortTitle}',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 0.3, color: Colors.white),
                          ),
                          const SizedBox(width: 2),
                          const Icon(Icons.expand_more_rounded, size: 14, color: Color(0xFF94A3B8)),
                        ],
                      ),
                    ),
                  ),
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

              final powerButton = Tooltip(
                message: _state.poweredOn ? 'Power: ON' : 'Test Power',
                child: GestureDetector(
                  onTap: () => _togglePower(Offset.zero),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: 58,
                    height: 32,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: _state.poweredOn
                            ? const [Color(0xFF4ADE80), Color(0xFF059669)]
                            : const [Color(0xFF3A3168), Color(0xFF241E46)],
                      ),
                      border: Border.all(
                        color: _state.poweredOn
                            ? Colors.white.withValues(alpha: 0.7)
                            : Colors.white.withValues(alpha: 0.3),
                        width: 1.6,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: _state.poweredOn
                              ? const Color(0xFF10B981).withValues(alpha: 0.5)
                              : const Color(0x44000000),
                          offset: const Offset(0, 4),
                          blurRadius: 10,
                        ),
                      ],
                    ),
                    child: AnimatedAlign(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutBack,
                      alignment: _state.poweredOn ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white,
                          boxShadow: [
                            BoxShadow(color: Color(0x33000000), offset: Offset(0, 2), blurRadius: 4),
                          ],
                        ),
                        child: Icon(
                          Icons.power_settings_new_rounded,
                          size: 15,
                          color: _state.poweredOn ? const Color(0xFF059669) : const Color(0xFF475569),
                        ),
                      ),
                    ),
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
                          child: Text(_state.level.customerAvatar, style: const TextStyle(fontSize: 18)),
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
                            child: Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(text: _state.level.quotePrefix, style: const TextStyle(color: Color(0xFFE2E8F0))),
                                  TextSpan(text: _state.level.targetHighlight, style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFFFBBF24))),
                                  TextSpan(text: _state.level.quoteSuffix, style: const TextStyle(color: Color(0xFFE2E8F0))),
                                ],
                              ),
                              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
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
                  if (isPortrait && _state.poweredOn && _state.allFaultsFixed)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                      child: tunerCard,
                    ),

                  // BOTTOM FLOATING TOOLS
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        isPortrait
                            ? Row(
                                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                                children: [
                                  _ToolButton(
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
                                  _ToolButton(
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
                                  _ToolButton(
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
                                  _ToolButton(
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
                                  powerButton,
                                ],
                              )
                            : Wrap(
                                spacing: 14,
                                runSpacing: 8,
                                alignment: WrapAlignment.center,
                                crossAxisAlignment: WrapCrossAlignment.center,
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
                        const SizedBox(height: 6),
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
    final iconSize = stacked ? 44.0 : 38.0;

    return Tooltip(
      message: label,
      child: Opacity(
        opacity: faded ? 0.35 : 1.0,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          transform: Matrix4.translationValues(0, active ? -6 : 0, 0),
          padding: const EdgeInsets.all(6),
          decoration: active
              ? BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: border.withValues(alpha: 0.45),
                      blurRadius: 16,
                      spreadRadius: 1,
                    ),
                  ],
                )
              : null,
          child: Tool3DIcon(
            tool: tool,
            size: iconSize,
            showTipGlow: active,
          ),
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

class _PartsDrawer extends StatelessWidget {
  final bool isOpen;
  final VoidCallback onToggle;
  final VoidCallback onStartDrag;
  final void Function(SparePartType part, Offset globalPos) onPartDrop;

  const _PartsDrawer({
    required this.isOpen,
    required this.onToggle,
    required this.onStartDrag,
    required this.onPartDrop,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.centerRight,
      children: [
        if (!isOpen)
          GestureDetector(
            onTap: onToggle,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
              decoration: BoxDecoration(
                color: const Color(0xFF1E1B3A).withValues(alpha: 0.94),
                borderRadius: const BorderRadius.horizontal(left: Radius.circular(18)),
                border: Border.all(color: Colors.white.withValues(alpha: 0.25), width: 1.4),
                boxShadow: const [
                  BoxShadow(color: Color(0x55000000), offset: Offset(-2, 4), blurRadius: 10),
                ],
              ),
              child: const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('🧰', style: TextStyle(fontSize: 18)),
                  SizedBox(height: 4),
                  Icon(Icons.chevron_left_rounded, size: 18, color: Color(0xFF94A3B8)),
                ],
              ),
            ),
          ),
        // Keep Draggables mounted with maintainState so onDragEnd always fires after auto-close!
        Visibility(
          visible: isOpen,
          maintainState: true,
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 10, 8, 10),
            decoration: BoxDecoration(
              color: const Color(0xFF1E1B3A).withValues(alpha: 0.96),
              borderRadius: const BorderRadius.horizontal(left: Radius.circular(20)),
              border: Border.all(color: Colors.white.withValues(alpha: 0.25), width: 1.4),
              boxShadow: const [
                BoxShadow(color: Color(0x66000000), offset: Offset(-4, 4), blurRadius: 14),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                GestureDetector(
                  onTap: onToggle,
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('🧰', style: TextStyle(fontSize: 14)),
                      SizedBox(width: 4),
                      Text(
                        'PARTS',
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 0.8, color: Color(0xFFE2E8F0)),
                      ),
                      SizedBox(width: 2),
                      Icon(Icons.chevron_right_rounded, size: 16, color: Color(0xFF94A3B8)),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                for (final part in SparePartType.values)
                  Draggable<SparePartType>(
                    data: part,
                    dragAnchorStrategy: pointerDragAnchorStrategy,
                    onDragStarted: onStartDrag,
                    onDragEnd: (details) => onPartDrop(part, details.offset + const Offset(24, 24)),
                    feedback: Material(
                      color: Colors.transparent,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFF28214B),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: part.color, width: 2),
                          boxShadow: [BoxShadow(color: part.color.withValues(alpha: 0.45), blurRadius: 12)],
                        ),
                        child: Icon(part.icon, color: part.color, size: 24),
                      ),
                    ),
                    child: Container(
                      width: 92,
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2B2552),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: part.color.withValues(alpha: 0.55), width: 1.2),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(part.icon, size: 15, color: part.color),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              part.label,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
