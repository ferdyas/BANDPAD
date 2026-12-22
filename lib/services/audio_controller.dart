import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_soloud/flutter_soloud.dart';

import '../models/chord.dart';
import '../models/genre.dart';

typedef AudioLoadProgress = void Function(double progress, String status);

/// Interface so widget tests can inject a lightweight fake without native FFI.
abstract class MusicAudioEngine {
  MusicGenre get genre;
  bool get isReady;
  bool get isLoading;
  bool get usingFallbackSynth;
  int get transposeSemitones;
  int get bpm;
  List<double> get trackVolumes;
  List<bool> get trackMuted;

  Future<void> init(MusicGenre initialGenre, {AudioLoadProgress? onProgress});
  Future<void> setGenre(MusicGenre newGenre, {AudioLoadProgress? onProgress});
  void playChord(String chordId, {required bool loop});
  void stopCurrent({bool immediate = false});
  void setLooping(bool loop);
  void setTrackVolume(int trackIndex, double volume);
  void setTrackMuted(int trackIndex, bool muted);
  void setTranspose(int semitones);
  void setBpm(int bpm);
  Future<void> dispose();
}

/// Multi-track low-latency audio controller backed by `flutter_soloud`.
///
/// Preloads 4 stems (`track_1`..`track_4`) for all 14 chords into RAM whenever
/// the genre changes so all 4 tracks start synchronously with zero disk delay.
/// Falls back to tuned SoLoud waveforms if `.ogg` assets are unavailable.
class AudioController implements MusicAudioEngine {
  AudioController({
    this.fadeInDuration = const Duration(milliseconds: 80),
    this.fadeOutDuration = const Duration(milliseconds: 250),
    SoLoud? soloud,
  }) : _soloud = soloud ?? SoLoud.instance;

  static const int trackCount = 4;
  static const int minTranspose = -12;
  static const int maxTranspose = 12;
  static const int minBpm = 60;
  static const int maxBpm = 180;
  static const int defaultBpm = 120;

  final Duration fadeInDuration;
  final Duration fadeOutDuration;
  final SoLoud _soloud;

  MusicGenre _genre = MusicGenre.pop;
  bool _isReady = false;
  bool _isLoading = false;
  bool _usingFallbackSynth = false;
  int _transposeSemitones = 0;
  int _bpm = defaultBpm;

  final List<double> _trackVolumes = List<double>.filled(trackCount, 0.8);
  final List<bool> _trackMuted = List<bool>.filled(trackCount, false);

  // Preloaded sources: chordId -> [track_1, track_2, track_3, track_4].
  final Map<String, List<AudioSource>> _loadedChords = {};

  // Active handles for the currently sounding chord.
  final List<SoundHandle> _activeHandles = [];

  @override
  MusicGenre get genre => _genre;

  @override
  bool get isReady => _isReady;

  @override
  bool get isLoading => _isLoading;

  @override
  bool get usingFallbackSynth => _usingFallbackSynth;

  @override
  int get transposeSemitones => _transposeSemitones;

  @override
  int get bpm => _bpm;

  @override
  List<double> get trackVolumes => List<double>.unmodifiable(_trackVolumes);

  @override
  List<bool> get trackMuted => List<bool>.unmodifiable(_trackMuted);

  @override
  Future<void> init(
    MusicGenre initialGenre, {
    AudioLoadProgress? onProgress,
  }) async {
    _genre = initialGenre;
    onProgress?.call(0.05, 'Initializing audio engine...');
    try {
      if (!_soloud.isInitialized) {
        await _soloud.init();
      }
      _enableSubtleReverb();
      _isReady = true;
      await setGenre(initialGenre, onProgress: onProgress);
    } catch (e) {
      debugPrint('[AUDIO] Failed to init SoLoud: $e');
      _isReady = false;
      onProgress?.call(1.0, 'Audio engine unavailable (UI mode)');
    }
  }

  /// Adds a light global room reverb so chord transitions feel natural.
  void _enableSubtleReverb() {
    try {
      final reverb = _soloud.filters.freeverbFilter;
      if (!reverb.isActive) {
        reverb.activate();
      }
      reverb.wet.value = 0.22;
      reverb.roomSize.value = 0.55;
      reverb.damp.value = 0.6;
    } catch (e) {
      debugPrint('[AUDIO] Reverb unavailable: $e');
    }
  }

  @override
  Future<void> setGenre(
    MusicGenre newGenre, {
    AudioLoadProgress? onProgress,
  }) async {
    _genre = newGenre;
    if (!_isReady) {
      onProgress?.call(1.0, 'Ready');
      return;
    }
    _isLoading = true;
    stopCurrent(immediate: true);
    await _disposeLoadedSources();

    const int allChordsCount = 14;
    const int totalSteps = allChordsCount * trackCount;
    int loadedSteps = 0;

    bool usedFallback = false;
    for (final chord in [...majorChords, ...minorChords]) {
      final List<AudioSource> sources = [];
      for (int t = 0; t < trackCount; t++) {
        final String assetPath = newGenre.trackAssetPath(t, chord.id);
        try {
          final AudioSource src = await _soloud.loadAsset(assetPath);
          sources.add(src);
        } catch (_) {
          usedFallback = true;
          final AudioSource synth =
              await _createFallbackTrack(newGenre, chord, t);
          sources.add(synth);
        }
        loadedSteps++;
        if (loadedSteps % 4 == 0 || loadedSteps == totalSteps) {
          final double pct = 0.1 + 0.9 * (loadedSteps / totalSteps);
          onProgress?.call(
            pct.clamp(0.0, 1.0),
            'Loading audio stems & instruments... ($loadedSteps/$totalSteps)',
          );
        }
      }
      _loadedChords[chord.id] = sources;
    }

    _usingFallbackSynth = usedFallback;
    _isLoading = false;
    onProgress?.call(1.0, 'Ready');
    debugPrint(
      '[AUDIO] Preloaded ${newGenre.displayName} '
      '(${_loadedChords.length} chords x $trackCount tracks'
      '${usedFallback ? ', synth fallback' : ''})',
    );
  }

  /// Creates a genre-flavored waveform placeholder for one stem track.
  Future<AudioSource> _createFallbackTrack(
    MusicGenre genre,
    ChordPadData chord,
    int trackIndex,
  ) async {
    final WaveForm wave = _waveformFor(genre, trackIndex);
    final double baseFreq = _chordStemFrequency(chord, trackIndex);
    final double scale = switch (trackIndex) {
      0 => 0.16, // percussion / low pulse
      1 => 0.24, // bass
      2 => 0.20, // harmony core
      _ => 0.14, // pad / strings
    };
    final AudioSource src =
        await _soloud.loadWaveform(wave, false, scale, 0.0);
    _soloud.setWaveformFreq(src, baseFreq);
    return src;
  }

  WaveForm _waveformFor(MusicGenre genre, int trackIndex) {
    return switch ((genre, trackIndex)) {
      (_, 0) => WaveForm.square,
      (_, 1) => WaveForm.triangle,
      (MusicGenre.pop, 2) => WaveForm.sin,
      (MusicGenre.pop, 3) => WaveForm.saw,
      (MusicGenre.reggae, 2) => WaveForm.square,
      (MusicGenre.reggae, 3) => WaveForm.sin,
      (MusicGenre.akustik, 2) => WaveForm.triangle,
      (MusicGenre.akustik, 3) => WaveForm.sin,
      (MusicGenre.orchestra, 2) => WaveForm.triangle,
      _ => WaveForm.saw,
    };
  }

  double _chordStemFrequency(ChordPadData chord, int trackIndex) {
    const Map<String, double> rootHz = {
      'A': 220.00,
      'B': 246.94,
      'C': 261.63,
      'D': 293.66,
      'E': 329.63,
      'F': 349.23,
      'G': 392.00,
    };
    final String rootName = chord.id[0];
    final double root = rootHz[rootName] ?? 261.63;
    final int thirdSemitones = chord.isMinor ? 3 : 4;
    return switch (trackIndex) {
      0 => root * 0.5, // octave below pulse
      1 => root * 0.5, // bass root
      2 => root, // chord root
      _ => root * math.pow(2, thirdSemitones / 12.0), // 3rd harmony
    };
  }

  double get _playSpeed => math.pow(2, _transposeSemitones / 12.0).toDouble();

  double _effectiveVolume(int trackIndex) {
    return _trackMuted[trackIndex] ? 0.0 : _trackVolumes[trackIndex];
  }

  @override
  void playChord(String chordId, {required bool loop}) {
    if (!_isReady || _isLoading) {
      return;
    }
    final List<AudioSource>? tracks = _loadedChords[chordId];
    if (tracks == null || tracks.length != trackCount) {
      return;
    }

    // Preserve groove position so switching chords mid-bar never resets the beat.
    Duration resumePos = Duration.zero;
    if (_activeHandles.isNotEmpty) {
      try {
        final Duration pos = _soloud.getPosition(_activeHandles.first);
        if (!pos.isNegative) {
          resumePos = pos;
        }
      } catch (_) {
        resumePos = Duration.zero;
      }
    }

    // Smoothly crossfade out the previous chord (250 ms) while fading in (80 ms).
    stopCurrent();

    final double speed = _playSpeed;
    for (int t = 0; t < trackCount; t++) {
      final SoundHandle handle = _soloud.play(
        tracks[t],
        volume: _effectiveVolume(t),
        looping: loop,
        fadeIn: fadeInDuration,
      );
      if (resumePos > Duration.zero) {
        // Clamp modulo bar length (2 s) for safe loop-locked seeking.
        final Duration clamped = Duration(
          milliseconds: resumePos.inMilliseconds % 2000,
        );
        if (clamped > Duration.zero) {
          _soloud.seek(handle, clamped).catchError((_) {});
        }
      }
      if (speed != 1.0) {
        _soloud.setRelativePlaySpeed(handle, speed);
      }
      _activeHandles.add(handle);
    }
  }

  @override
  void stopCurrent({bool immediate = false}) {
    if (!_isReady || _activeHandles.isEmpty) {
      _activeHandles.clear();
      return;
    }
    final List<SoundHandle> toStop = List<SoundHandle>.from(_activeHandles);
    _activeHandles.clear();
    for (final handle in toStop) {
      if (immediate) {
        _soloud.stop(handle);
      } else {
        _soloud.fadeVolume(handle, 0.0, fadeOutDuration, thenStop: true);
      }
    }
  }

  @override
  void setLooping(bool loop) {
    if (!_isReady) {
      return;
    }
    for (final handle in _activeHandles) {
      _soloud.setLooping(handle, loop);
    }
  }

  @override
  void setTrackVolume(int trackIndex, double volume) {
    final double clamped = volume.clamp(0.0, 1.0);
    _trackVolumes[trackIndex] = clamped;
    if (_isReady && trackIndex < _activeHandles.length) {
      _soloud.setVolume(
        _activeHandles[trackIndex],
        _effectiveVolume(trackIndex),
      );
    }
  }

  @override
  void setTrackMuted(int trackIndex, bool muted) {
    _trackMuted[trackIndex] = muted;
    if (_isReady && trackIndex < _activeHandles.length) {
      _soloud.setVolume(
        _activeHandles[trackIndex],
        _effectiveVolume(trackIndex),
      );
    }
  }

  @override
  void setTranspose(int semitones) {
    _transposeSemitones = semitones.clamp(minTranspose, maxTranspose);
    if (!_isReady) {
      return;
    }
    final double speed = _playSpeed;
    for (final handle in _activeHandles) {
      _soloud.setRelativePlaySpeed(handle, speed);
    }
  }

  @override
  void setBpm(int bpm) {
    _bpm = bpm.clamp(minBpm, maxBpm);
    // BPM is stored here; avoid altering fallback synth pitch via play speed.
  }

  Future<void> _disposeLoadedSources() async {
    for (final sources in _loadedChords.values) {
      for (final src in sources) {
        try {
          await _soloud.disposeSource(src);
        } catch (_) {
          // Ignore already-disposed sources during genre switches.
        }
      }
    }
    _loadedChords.clear();
  }

  @override
  Future<void> dispose() async {
    stopCurrent(immediate: true);
    if (_isReady) {
      await _disposeLoadedSources();
      if (_soloud.isInitialized) {
        _soloud.deinit();
      }
    }
    _isReady = false;
  }
}
