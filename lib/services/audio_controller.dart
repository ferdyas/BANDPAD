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
  List<bool> get trackSolo;
  double get masterVolume;
  double get reverbWet;

  Future<void> init(MusicGenre initialGenre, {AudioLoadProgress? onProgress});
  Future<void> setGenre(MusicGenre newGenre, {AudioLoadProgress? onProgress});
  void playChord(String chordId, {required bool loop});
  void stopCurrent({bool immediate = false});
  void setLooping(bool loop);
  void setTrackVolume(int trackIndex, double volume);
  void setTrackMuted(int trackIndex, bool muted);
  void setTrackSolo(int trackIndex, bool solo);
  void setMasterVolume(double volume);
  void setReverbWet(double wet);
  void resetMixer();
  void setTranspose(int semitones);
  void setBpm(int bpm);
  void playMetronomeClick({required bool accent});
  Future<void> dispose();
}

/// Multi-track low-latency audio controller backed by `flutter_soloud`.
///
/// Preloads 6 stems (`track_1`..`track_6`) for all 14 chords into RAM whenever
/// the genre changes so all 6 tracks start synchronously with zero disk delay.
/// Falls back to tuned SoLoud waveforms if `.ogg` assets are unavailable.
class AudioController implements MusicAudioEngine {
  AudioController({
    this.fadeInDuration = const Duration(milliseconds: 80),
    this.fadeOutDuration = const Duration(milliseconds: 250),
    SoLoud? soloud,
  }) : _soloud = soloud ?? SoLoud.instance;

  static const int trackCount = 6;
  static const int minTranspose = -12;
  static const int maxTranspose = 12;
  static const int minBpm = 60;
  static const int maxBpm = 180;
  static const int defaultBpm = 120;
  static const double defaultReverbWet = 0.22;

  final Duration fadeInDuration;
  final Duration fadeOutDuration;
  final SoLoud _soloud;

  MusicGenre _genre = MusicGenre.pop;
  bool _isReady = false;
  bool _isLoading = false;
  bool _usingFallbackSynth = false;
  int _transposeSemitones = 0;
  int _chordSemitoneOffset = 0;
  int _bpm = defaultBpm;
  double _masterVolume = 1.0;
  double _reverbWet = defaultReverbWet;

  AudioSource? _metronomeAccentSrc;
  AudioSource? _metronomeTickSrc;

  final List<double> _trackVolumes = List<double>.filled(trackCount, 0.8);
  final List<bool> _trackMuted = List<bool>.filled(trackCount, false);
  final List<bool> _trackSolo = List<bool>.filled(trackCount, false);

  // Preloaded sources: chordId -> [track_1, track_2, track_3, track_4].
  final Map<String, List<AudioSource>> _loadedChords = {};

  // Active handles and sources for the currently sounding chord.
  final List<SoundHandle> _activeHandles = [];
  final List<AudioSource> _activeSources = [];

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
  List<bool> get trackSolo => List<bool>.unmodifiable(_trackSolo);

  @override
  double get masterVolume => _masterVolume;

  @override
  double get reverbWet => _reverbWet;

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
      try {
        _soloud.setMaxActiveVoiceCount(32);
      } catch (e) {
        debugPrint('[AUDIO] Failed to set max active voice count: $e');
      }
      _enableSubtleReverb();
      await _initMetronomeSources();
      _isReady = true;
      await setGenre(initialGenre, onProgress: onProgress);
    } catch (e) {
      debugPrint('[AUDIO] Failed to init SoLoud: $e');
      _isReady = false;
      onProgress?.call(1.0, 'Audio engine unavailable (UI mode)');
    }
  }

  Future<void> _initMetronomeSources() async {
    try {
      _metronomeAccentSrc =
          await _soloud.loadWaveform(WaveForm.sin, false, 0.28, 0.0);
      _soloud.setWaveformFreq(_metronomeAccentSrc!, 1000.0);
      _metronomeTickSrc =
          await _soloud.loadWaveform(WaveForm.sin, false, 0.20, 0.0);
      _soloud.setWaveformFreq(_metronomeTickSrc!, 750.0);
    } catch (e) {
      debugPrint('[AUDIO] Metronome init unavailable: $e');
    }
  }

  @override
  void playMetronomeClick({required bool accent}) {
    if (!_isReady) {
      return;
    }
    final AudioSource? src = accent ? _metronomeAccentSrc : _metronomeTickSrc;
    if (src == null) {
      return;
    }
    try {
      final SoundHandle handle = _soloud.play(
        src,
        volume: (accent ? 0.45 : 0.30) * _masterVolume,
      );
      _soloud.fadeVolume(
        handle,
        0.0,
        const Duration(milliseconds: 45),
        thenStop: true,
      );
    } catch (e) {
      debugPrint('[AUDIO] Metronome click failed: $e');
    }
  }
  /// Adds a light global room reverb so chord transitions feel natural.
  void _enableSubtleReverb() {
    try {
      final reverb = _soloud.filters.freeverbFilter;
      if (_reverbWet <= 0.0) {
        if (reverb.isActive) {
          reverb.deactivate();
        }
        return;
      }
      if (!reverb.isActive) {
        reverb.activate();
      }
      reverb.wet.value = _reverbWet;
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
      3 => 0.14, // pad / strings
      4 => 0.15, // layer 5
      _ => 0.14, // layer 6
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
      (MusicGenre.pop, 4) => WaveForm.triangle,
      (MusicGenre.pop, 5) => WaveForm.saw,
      (MusicGenre.reggae, 2) => WaveForm.square,
      (MusicGenre.reggae, 3) => WaveForm.sin,
      (MusicGenre.reggae, 4) => WaveForm.saw,
      (MusicGenre.reggae, 5) => WaveForm.square,
      (MusicGenre.akustik, 2) => WaveForm.triangle,
      (MusicGenre.akustik, 3) => WaveForm.sin,
      (MusicGenre.akustik, 4) => WaveForm.triangle,
      (MusicGenre.akustik, 5) => WaveForm.sin,
      (MusicGenre.orchestra, 2) => WaveForm.triangle,
      (MusicGenre.orchestra, 4) => WaveForm.saw,
      (MusicGenre.orchestra, 5) => WaveForm.sin,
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
      3 => root * math.pow(2, thirdSemitones / 12.0), // 3rd harmony
      4 => root * math.pow(2, 7 / 12.0), // 5th harmony
      _ => root * 2.0, // octave upper layer
    };
  }

  double get tempoScale => _bpm / defaultBpm;

  int get effectiveTranspose =>
      (_transposeSemitones + _chordSemitoneOffset).clamp(
        minTranspose,
        maxTranspose,
      );

  bool get isPitchShiftActive => effectiveTranspose != 0;

  double pitchShiftForTrack(int trackIndex) =>
      _genre.isUnpitchedTrack(trackIndex) ? 0.0 : effectiveTranspose.toDouble();

  void _applyPitchShift(
    AudioSource source,
    int trackIndex, {
    SoundHandle? handle,
  }) {
    try {
      final filter = source.filters.pitchShiftFilter;
      if (!isPitchShiftActive) {
        if (filter.isActive) {
          filter.deactivate();
        }
        return;
      }
      if (!filter.isActive) {
        filter.activate();
      }
      final double st = pitchShiftForTrack(trackIndex);
      filter.wet(soundHandle: handle).value = 1.0;
      filter.semitones(soundHandle: handle).value = st;
    } catch (e) {
      debugPrint('[AUDIO] PitchShift unavailable: $e');
    }
  }

  double effectiveVolumeForTrack(int trackIndex) {
    if (_trackMuted[trackIndex]) {
      return 0.0;
    }
    final bool anySolo = _trackSolo.any((s) => s);
    if (anySolo && !_trackSolo[trackIndex]) {
      return 0.0;
    }
    return (_trackVolumes[trackIndex] * _masterVolume).clamp(0.0, 1.0);
  }

  void _syncActiveVolumes() {
    if (!_isReady) {
      return;
    }
    for (int t = 0; t < _activeHandles.length && t < trackCount; t++) {
      _soloud.setVolume(_activeHandles[t], effectiveVolumeForTrack(t));
    }
  }

  @override
  void playChord(String chordId, {required bool loop}) {
    final resolved = resolveChordId(chordId);
    _chordSemitoneOffset = resolved.extraSemitones;
    if (!_isReady || _isLoading) {
      return;
    }
    final List<AudioSource>? tracks = _loadedChords[resolved.baseChordId];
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

    final double speed = tempoScale;
    final PreservePitchMode? pitchMode =
        _usingFallbackSynth ? null : PreservePitchMode.music;
    for (int t = 0; t < trackCount; t++) {
      _applyPitchShift(tracks[t], t);
      final SoundHandle handle = _soloud.play(
        tracks[t],
        volume: effectiveVolumeForTrack(t),
        looping: loop,
        fadeIn: fadeInDuration,
        scale: speed,
        preservePitch: pitchMode,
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
      if (isPitchShiftActive) {
        _applyPitchShift(tracks[t], t, handle: handle);
      }
      _activeHandles.add(handle);
      _activeSources.add(tracks[t]);
    }
  }

  @override
  void stopCurrent({bool immediate = false}) {
    if (!_isReady || _activeHandles.isEmpty) {
      _activeHandles.clear();
      _activeSources.clear();
      return;
    }
    final List<SoundHandle> toStop = List<SoundHandle>.from(_activeHandles);
    _activeHandles.clear();
    _activeSources.clear();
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
    _trackVolumes[trackIndex] = volume.clamp(0.0, 1.0);
    _syncActiveVolumes();
  }

  @override
  void setTrackMuted(int trackIndex, bool muted) {
    _trackMuted[trackIndex] = muted;
    _syncActiveVolumes();
  }

  @override
  void setTrackSolo(int trackIndex, bool solo) {
    _trackSolo[trackIndex] = solo;
    _syncActiveVolumes();
  }

  @override
  void setMasterVolume(double volume) {
    _masterVolume = volume.clamp(0.0, 1.0);
    _syncActiveVolumes();
  }

  @override
  void setReverbWet(double wet) {
    _reverbWet = wet.clamp(0.0, 1.0);
    if (!_isReady) {
      return;
    }
    _enableSubtleReverb();
  }

  @override
  void resetMixer() {
    for (int t = 0; t < trackCount; t++) {
      _trackVolumes[t] = 0.8;
      _trackMuted[t] = false;
      _trackSolo[t] = false;
    }
    _masterVolume = 1.0;
    _reverbWet = defaultReverbWet;
    _syncActiveVolumes();
    if (_isReady) {
      _enableSubtleReverb();
    }
  }

  @override
  void setTranspose(int semitones) {
    _transposeSemitones = semitones.clamp(minTranspose, maxTranspose);
    if (!_isReady) {
      return;
    }
    for (int t = 0; t < _activeHandles.length && t < _activeSources.length; t++) {
      _applyPitchShift(_activeSources[t], t, handle: _activeHandles[t]);
    }
  }

  @override
  void setBpm(int bpm) {
    _bpm = bpm.clamp(minBpm, maxBpm);
    if (!_isReady) {
      return;
    }
    final double speed = tempoScale;
    for (final handle in _activeHandles) {
      _soloud.setRelativePlaySpeed(handle, speed);
    }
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
      for (final src in [_metronomeAccentSrc, _metronomeTickSrc]) {
        if (src != null) {
          try {
            await _soloud.disposeSource(src);
          } catch (_) {}
        }
      }
      _metronomeAccentSrc = null;
      _metronomeTickSrc = null;
      if (_soloud.isInitialized) {
        _soloud.deinit();
      }
    }
    _isReady = false;
  }
}
