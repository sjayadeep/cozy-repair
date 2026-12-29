import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';

/// Synthesizes and plays looping radio static and cozy 104.5 FM music.
class RadioAudioService {
  final AudioPlayer _staticPlayer = AudioPlayer();
  final AudioPlayer _musicPlayer = AudioPlayer();

  late final Uint8List _staticWav = _buildStaticWav();
  late final Uint8List _musicWav = _buildMusicWav();

  bool _staticStarted = false;
  bool _musicStarted = false;
  bool _disposed = false;

  /// Updates playback state and mix based on power, spring fix, and frequency.
  Future<void> update({
    required bool poweredOn,
    required bool springFixed,
    required double frequency,
    required bool tunedStation,
    double targetDial = 104.5,
    double dialSpan = 12.0,
  }) async {
    if (_disposed) return;

    if (!poweredOn || !springFixed) {
      await _pauseAll();
      return;
    }

    final dist = (frequency - targetDial).abs();
    final fadeRange = (dialSpan * 0.15).clamp(0.5, 4.0);
    final isLocked = tunedStation || dist <= dialSpan * 0.015;

    final double staticVol;
    final double musicVol;
    if (isLocked) {
      staticVol = 0.0;
      musicVol = 0.85;
    } else if (dist < fadeRange) {
      final clarity = (1.0 - dist / fadeRange).clamp(0.0, 1.0);
      staticVol = 0.35 * (1.0 - clarity * 0.7);
      musicVol = 0.65 * clarity * clarity;
    } else {
      staticVol = 0.35;
      musicVol = 0.0;
    }

    try {
      await _syncPlayer(
        player: _staticPlayer,
        wav: _staticWav,
        volume: staticVol,
        started: _staticStarted,
        onStarted: () => _staticStarted = true,
      );
      await _syncPlayer(
        player: _musicPlayer,
        wav: _musicWav,
        volume: musicVol,
        started: _musicStarted,
        onStarted: () => _musicStarted = true,
      );
    } catch (_) {
      // Ignore platform channel errors in headless/widget-test environments.
    }
  }

  Future<void> _syncPlayer({
    required AudioPlayer player,
    required Uint8List wav,
    required double volume,
    required bool started,
    required void Function() onStarted,
  }) async {
    if (volume <= 0.01) {
      if (started) {
        await player.setVolume(0);
        await player.pause();
      }
      return;
    }

    if (!started) {
      await player.setReleaseMode(ReleaseMode.loop);
      await player.setVolume(volume);
      await player.play(BytesSource(wav, mimeType: 'audio/wav'));
      onStarted();
    } else {
      await player.setVolume(volume);
      if (player.state != PlayerState.playing) {
        await player.resume();
      }
    }
  }

  Future<void> _pauseAll() async {
    try {
      if (_staticStarted && _staticPlayer.state == PlayerState.playing) {
        await _staticPlayer.pause();
      }
      if (_musicStarted && _musicPlayer.state == PlayerState.playing) {
        await _musicPlayer.pause();
      }
    } catch (_) {
      // Ignore platform channel errors in headless/widget-test environments.
    }
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    try {
      await _staticPlayer.dispose();
      await _musicPlayer.dispose();
    } catch (_) {
      // Ignore platform channel errors in headless/widget-test environments.
    }
  }

  /// Generates a 1.5-second warm, soft-filtered radio static WAV loop.
  static Uint8List _buildStaticWav() {
    const sampleRate = 22050;
    const durationSec = 1.5;
    final sampleCount = (sampleRate * durationSec).toInt();
    final pcm = Int16List(sampleCount);
    final rng = math.Random(42);

    double lp = 0.0;
    for (var i = 0; i < sampleCount; i++) {
      final white = rng.nextDouble() * 2.0 - 1.0;
      lp = lp * 0.72 + white * 0.28;
      final crackle = rng.nextDouble() < 0.004 ? (rng.nextDouble() * 2.0 - 1.0) * 0.7 : 0.0;
      final sample = ((lp * 0.45 + crackle) * 18000).clamp(-32767, 32767).toInt();
      pcm[i] = sample;
    }
    return _encodeWav(pcm, sampleRate);
  }

  /// Generates a 4.0-second cozy lo-fi FM radio chord progression WAV loop.
  static Uint8List _buildMusicWav() {
    const sampleRate = 22050;
    const durationSec = 4.0;
    final sampleCount = (sampleRate * durationSec).toInt();
    final pcm = Int16List(sampleCount);

    // 4 chords, 1 second each: Cmaj7 -> Am7 -> Fmaj7 -> G6
    const chords = [
      [261.63, 329.63, 392.00, 493.88],
      [220.00, 261.63, 329.63, 392.00],
      [174.61, 220.00, 261.63, 329.63],
      [196.00, 246.94, 293.66, 329.63],
    ];
    // Gentle melody notes (8 eighth-notes per 2 seconds, 16 notes total = 4s)
    const melody = [
      523.25, 659.25, 587.33, 523.25,
      440.00, 523.25, 493.88, 392.00,
      349.23, 440.00, 523.25, 440.00,
      392.00, 493.88, 587.33, 493.88,
    ];

    for (var i = 0; i < sampleCount; i++) {
      final t = i / sampleRate;
      final chordIdx = (t ~/ 1.0) % chords.length;
      final chordLocalT = t % 1.0;
      final chordEnv = math.sin(math.pi * chordLocalT.clamp(0.0, 1.0));

      var chordSum = 0.0;
      for (final freq in chords[chordIdx]) {
        chordSum += math.sin(2 * math.pi * freq * t) * 0.14;
      }

      final noteIdx = (t ~/ 0.25) % melody.length;
      final noteLocalT = t % 0.25;
      final noteEnv = math.exp(-noteLocalT * 6.5) * math.min(1.0, noteLocalT / 0.015);
      final mFreq = melody[noteIdx];
      final melodyWave =
          (math.sin(2 * math.pi * mFreq * t) + 0.25 * math.sin(4 * math.pi * mFreq * t)) *
              0.24 *
              noteEnv;

      final mix = (chordSum * (0.45 + 0.55 * chordEnv) + melodyWave) * 24000;
      pcm[i] = mix.clamp(-32767, 32767).toInt();
    }
    return _encodeWav(pcm, sampleRate);
  }

  static Uint8List _encodeWav(Int16List pcm, int sampleRate) {
    final dataBytes = pcm.length * 2;
    final buffer = ByteData(44 + dataBytes);

    // RIFF header
    buffer.setUint8(0, 0x52); // R
    buffer.setUint8(1, 0x49); // I
    buffer.setUint8(2, 0x46); // F
    buffer.setUint8(3, 0x46); // F
    buffer.setUint32(4, 36 + dataBytes, Endian.little);
    buffer.setUint8(8, 0x57); // W
    buffer.setUint8(9, 0x41); // A
    buffer.setUint8(10, 0x56); // V
    buffer.setUint8(11, 0x45); // E

    // fmt chunk
    buffer.setUint8(12, 0x66); // f
    buffer.setUint8(13, 0x6D); // m
    buffer.setUint8(14, 0x74); // t
    buffer.setUint8(15, 0x20); // space
    buffer.setUint32(16, 16, Endian.little); // PCM chunk size
    buffer.setUint16(20, 1, Endian.little); // PCM format
    buffer.setUint16(22, 1, Endian.little); // Mono
    buffer.setUint32(24, sampleRate, Endian.little);
    buffer.setUint32(28, sampleRate * 2, Endian.little); // Byte rate
    buffer.setUint16(32, 2, Endian.little); // Block align
    buffer.setUint16(34, 16, Endian.little); // Bits per sample

    // data chunk
    buffer.setUint8(36, 0x64); // d
    buffer.setUint8(37, 0x61); // a
    buffer.setUint8(38, 0x74); // t
    buffer.setUint8(39, 0x61); // a
    buffer.setUint32(40, dataBytes, Endian.little);

    for (var i = 0; i < pcm.length; i++) {
      buffer.setInt16(44 + i * 2, pcm[i], Endian.little);
    }
    return buffer.buffer.asUint8List();
  }
}
