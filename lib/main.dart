import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'models/chord.dart';
import 'models/genre.dart';
import 'screens/splash_screen.dart';
import 'services/audio_controller.dart';
import 'services/chord_parser.dart';
import 'services/tap_tempo.dart';
import 'widgets/chord_browser_panel.dart';
import 'widgets/chord_pad.dart';
import 'widgets/gold_grid_background.dart';
import 'widgets/mixer_panel.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations(const [
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  runApp(const MusicKeyApp());
}

class MusicKeyApp extends StatefulWidget {
  const MusicKeyApp({
    super.key,
    this.audioEngine,
    this.showSplash = true,
    this.browserWebViewBuilder,
  });

  /// Optional injection point for widget tests.
  final MusicAudioEngine? audioEngine;

  /// Allows widget tests to jump straight to the pad screen when desired.
  final bool showSplash;

  /// Optional override for embedded WebView in widget tests.
  final Widget Function(BuildContext)? browserWebViewBuilder;

  @override
  State<MusicKeyApp> createState() => _MusicKeyAppState();
}

class _MusicKeyAppState extends State<MusicKeyApp> {
  late final MusicAudioEngine _audioEngine;
  late final bool _ownsAudio;
  late bool _isShowingSplash;

  @override
  void initState() {
    super.initState();
    _ownsAudio = widget.audioEngine == null;
    _audioEngine = widget.audioEngine ?? AudioController();
    _isShowingSplash = widget.showSplash;
  }

  @override
  void dispose() {
    if (_ownsAudio) {
      _audioEngine.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BANDPAD',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorSchemeSeed: const Color(0xFFFFD54F),
        scaffoldBackgroundColor: const Color(0xFF0D0D0D),
      ),
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 450),
        switchInCurve: Curves.easeOut,
        switchOutCurve: Curves.easeIn,
        child: _isShowingSplash
            ? SplashScreen(
                key: const ValueKey('splash'),
                audioEngine: _audioEngine,
                onReady: () {
                  if (mounted) {
                    setState(() => _isShowingSplash = false);
                  }
                },
              )
            : ChordPadScreen(
                key: const ValueKey('pad_screen'),
                audioEngine: _audioEngine,
                skipInit: widget.showSplash,
                browserWebViewBuilder: widget.browserWebViewBuilder,
              ),
      ),
    );
  }
}

class ChordPadScreen extends StatefulWidget {
  const ChordPadScreen({
    super.key,
    required this.audioEngine,
    this.skipInit = false,
    this.browserWebViewBuilder,
  });

  final MusicAudioEngine audioEngine;
  final bool skipInit;
  final Widget Function(BuildContext)? browserWebViewBuilder;

  @override
  State<ChordPadScreen> createState() => _ChordPadScreenState();
}

class _ChordPadScreenState extends State<ChordPadScreen> {
  final FocusNode _focusNode = FocusNode(debugLabel: 'ChordPadKeyboardFocus');

  // Independent tracking per input source prevents stuck notes on multi-touch.
  final Map<int, String> _activePointers = {};
  final Set<String> _activeKeys = {};

  // Single sounding chord: pressing a new chord replaces the previous one.
  String? _currentChord;
  bool _sustainEnabled = false;
  bool _showMixer = true;
  bool _sharpMode = false;
  bool _metronomeEnabled = false;
  bool _showBrowser = false;
  ParsedSong? _parsedSong;
  int _readerChordIndex = 0;
  bool _autoPlayEnabled = false;
  int _beatsPerChord = 4;
  int _autoPlayBeatCounter = 0;
  int _currentBeat = 0; // 0 = idle, 1..4 = active beat
  Timer? _beatTimer;
  final TapTempoCalculator _tapTempo = TapTempoCalculator(
    minBpm: AudioController.minBpm,
    maxBpm: AudioController.maxBpm,
  );

  MusicGenre _selectedGenre = MusicGenre.pop;
  int _transpose = 0;
  int _bpm = AudioController.defaultBpm;
  List<double> _volumes = List<double>.filled(AudioController.trackCount, 0.8);
  List<bool> _muted = List<bool>.filled(AudioController.trackCount, false);
  List<bool> _solo = List<bool>.filled(AudioController.trackCount, false);
  double _masterVolume = 1.0;
  double _reverbWet = AudioController.defaultReverbWet;
  bool _isLoadingGenre = false;

  // Ordered newest-first for a quick on-screen console log preview.
  final List<String> _eventLogs = [];

  MusicAudioEngine get _audio => widget.audioEngine;

  @override
  void initState() {
    super.initState();
    _syncFromEngine();
    if (!widget.skipInit) {
      _initAudio();
    } else {
      final String mode = _audio.isReady
          ? (_audio.usingFallbackSynth ? 'synth placeholder' : 'assets .ogg')
          : 'log only';
      _logEvent('[AUDIO] Ready (${_selectedGenre.displayName}, $mode)');
    }
  }

  void _syncFromEngine() {
    _selectedGenre = _audio.genre;
    _volumes = List<double>.from(_audio.trackVolumes);
    _muted = List<bool>.from(_audio.trackMuted);
    _solo = List<bool>.from(_audio.trackSolo);
    _masterVolume = _audio.masterVolume;
    _reverbWet = _audio.reverbWet;
    _transpose = _audio.transposeSemitones;
    _bpm = _audio.bpm;
  }

  Future<void> _initAudio() async {
    setState(() => _isLoadingGenre = true);
    await _audio.init(_selectedGenre);
    if (!mounted) {
      return;
    }
    setState(() {
      _isLoadingGenre = false;
      _syncFromEngine();
      final String mode = _audio.isReady
          ? (_audio.usingFallbackSynth ? 'synth placeholder' : 'assets .ogg')
          : 'log only';
      _logEvent('[AUDIO] Ready (${_selectedGenre.displayName}, $mode)');
    });
  }

  @override
  void dispose() {
    _beatTimer?.cancel();
    _focusNode.dispose();
    super.dispose();
  }

  void _syncBeatTimer({bool resetBeat = false}) {
    final bool shouldRun =
        _metronomeEnabled || _currentChord != null || _autoPlayEnabled;
    if (!shouldRun) {
      _beatTimer?.cancel();
      _beatTimer = null;
      _currentBeat = 0;
      _autoPlayBeatCounter = 0;
      return;
    }
    if (resetBeat || _beatTimer == null) {
      _beatTimer?.cancel();
      _currentBeat = 1;
      _autoPlayBeatCounter = 0;
      if (_metronomeEnabled) {
        _audio.playMetronomeClick(accent: true);
      }
      final Duration interval = Duration(
        milliseconds: (60000 / _bpm).round(),
      );
      _beatTimer = Timer.periodic(interval, (_) {
        if (!mounted) {
          return;
        }
        setState(() {
          _currentBeat = (_currentBeat % 4) + 1;
          if (_autoPlayEnabled && _parsedSong != null) {
            _autoPlayBeatCounter++;
            if (_autoPlayBeatCounter >= _beatsPerChord) {
              _autoPlayBeatCounter = 0;
              _stepReaderChord(1, source: 'autoplay');
            }
          }
        });
        if (_metronomeEnabled) {
          _audio.playMetronomeClick(accent: _currentBeat == 1);
        }
      });
    }
  }

  void _logEvent(String message) {
    debugPrint(message);
    _eventLogs.insert(0, message);
    if (_eventLogs.length > 6) {
      _eventLogs.removeLast();
    }
  }

  void _playChord(String chordId, String source) {
    final bool wasIdle = _currentChord == null;
    if (_currentChord != null && _currentChord != chordId) {
      _logEvent('[STOP] $_currentChord (replaced by $chordId)');
    }
    if (_currentChord != chordId) {
      _currentChord = chordId;
      // Always loop while held or sustained so chords never cut out mid-hold.
      _audio.playChord(chordId, loop: true);
      _logEvent('[PLAY] $chordId ($source)');
      _syncBeatTimer(resetBeat: wasIdle && !_metronomeEnabled);
    }
  }

  bool _isChordHeld(String chordId) {
    return _activeKeys.contains(chordId) ||
        _activePointers.values.contains(chordId);
  }

  String? _latestHeldChord() {
    if (_activePointers.isNotEmpty) {
      return _activePointers.values.last;
    }
    if (_activeKeys.isNotEmpty) {
      return _activeKeys.last;
    }
    return null;
  }

  void _handleChordPress(String chordId, String source) {
    setState(() {
      _playChord(chordId, source);
    });
  }

  void _handleChordRelease(String source) {
    setState(() {
      if (_sustainEnabled) {
        return;
      }
      final String? current = _currentChord;
      if (current != null && !_isChordHeld(current)) {
        _logEvent('[STOP] $current ($source)');
        final String? fallback = _latestHeldChord();
        if (fallback != null) {
          _currentChord = fallback;
          _audio.playChord(fallback, loop: true);
          _logEvent('[PLAY] $fallback (fallback held)');
        } else {
          _audio.stopCurrent();
          _currentChord = null;
          _syncBeatTimer();
        }
      }
    });
  }

  void _onPointerDown(int pointerId, String chordId) {
    _activePointers[pointerId] = chordId;
    _handleChordPress(chordId, 'pointer #$pointerId');
  }

  void _onPointerRelease(int pointerId, String chordId, String reason) {
    final removed = _activePointers.remove(pointerId);
    if (removed == null) {
      return;
    }
    _handleChordRelease('$reason #$pointerId');
  }

  void _toggleSustain({String source = 'ui'}) {
    setState(() {
      _sustainEnabled = !_sustainEnabled;
      _logEvent('[SUSTAIN] ${_sustainEnabled ? 'ON' : 'OFF'} ($source)');
      if (!_sustainEnabled &&
          _currentChord != null &&
          !_isChordHeld(_currentChord!)) {
        _audio.stopCurrent();
        _logEvent('[STOP] $_currentChord (sustain released)');
        _currentChord = null;
        _syncBeatTimer();
      }
    });
  }

  void _stopAllPanic({String source = 'ui'}) {
    setState(() {
      _activePointers.clear();
      _activeKeys.clear();
      _currentChord = null;
      _autoPlayEnabled = false;
      _audio.stopCurrent(immediate: true);
      _logEvent('[PANIC] All stopped ($source)');
      _syncBeatTimer();
    });
  }

  Future<void> _changeGenre(MusicGenre newGenre) async {
    if (newGenre == _selectedGenre) {
      return;
    }
    setState(() {
      _selectedGenre = newGenre;
      _currentChord = null;
      _activeKeys.clear();
      _activePointers.clear();
      _isLoadingGenre = true;
    });
    await _audio.setGenre(newGenre);
    if (!mounted) {
      return;
    }
    setState(() {
      _isLoadingGenre = false;
      _logEvent('[GENRE] ${newGenre.displayName}');
    });
  }

  void _shiftTranspose(int delta, {String source = 'ui'}) {
    final int next = (_transpose + delta).clamp(
      AudioController.minTranspose,
      AudioController.maxTranspose,
    );
    if (next == _transpose) {
      return;
    }
    setState(() {
      _transpose = next;
      _audio.setTranspose(next);
      final String formatted = next > 0 ? '+$next' : '$next';
      _logEvent('[TRANSPOSE] $formatted st ($source)');
    });
  }

  void _setBpm(int value, {String source = 'ui'}) {
    final int next = value.clamp(
      AudioController.minBpm,
      AudioController.maxBpm,
    );
    if (next == _bpm) {
      return;
    }
    setState(() {
      _bpm = next;
      _audio.setBpm(next);
      _logEvent('[BPM] $next ($source)');
      if (_beatTimer != null) {
        _beatTimer?.cancel();
        _beatTimer = null;
        _syncBeatTimer();
      }
    });
  }

  void _onTapTempo() {
    final int? nextBpm = _tapTempo.tap();
    if (nextBpm != null) {
      _setBpm(nextBpm, source: 'tap');
    } else {
      _logEvent('[BPM] Tap...');
    }
  }

  void _toggleMetronome() {
    setState(() {
      _metronomeEnabled = !_metronomeEnabled;
      _syncBeatTimer(resetBeat: _metronomeEnabled && _currentBeat == 0);
      _logEvent('[METRO] ${_metronomeEnabled ? 'ON' : 'OFF'}');
    });
  }

  void _toggleSharpMode() {
    setState(() {
      _sharpMode = !_sharpMode;
      _logEvent('[CHORD] ${_sharpMode ? '#/b ON' : 'Natural'}');
    });
  }

  void _toggleBrowser(double viewportWidth) {
    setState(() {
      _showBrowser = !_showBrowser;
      if (_showBrowser && viewportWidth < 900) {
        _showMixer = false;
      }
    });
  }

  void _onSongScanned(ParsedSong song) {
    setState(() {
      _parsedSong = song;
      _readerChordIndex = 0;
      _autoPlayEnabled = false;
      _autoPlayBeatCounter = 0;
      _logEvent('[READER] ${song.chords.length} chords scanned');
    });
  }

  void _selectReaderChord(int index, {String source = 'reader'}) {
    final song = _parsedSong;
    if (song == null || song.chords.isEmpty) {
      return;
    }
    final int clamped = index.clamp(0, song.chords.length - 1);
    _readerChordIndex = clamped;
    _sustainEnabled = true;
    _playChord(song.chords[clamped].playableChordId, source);
  }

  void _stepReaderChord(int delta, {String source = 'step'}) {
    final song = _parsedSong;
    if (song == null || song.chords.isEmpty) {
      return;
    }
    final int next = (_readerChordIndex + delta).clamp(0, song.chords.length - 1);
    _selectReaderChord(next, source: source);
  }

  void _toggleAutoPlay() {
    if (_parsedSong == null || _parsedSong!.chords.isEmpty) {
      return;
    }
    setState(() {
      _autoPlayEnabled = !_autoPlayEnabled;
      if (_autoPlayEnabled) {
        _sustainEnabled = true;
        _selectReaderChord(_readerChordIndex, source: 'autoplay');
        _syncBeatTimer(resetBeat: true);
      } else {
        _syncBeatTimer();
      }
      _logEvent('[AUTOPLAY] ${_autoPlayEnabled ? 'ON' : 'OFF'}');
    });
  }

  void _onVolumeChanged(int trackIndex, double value) {
    setState(() {
      _volumes[trackIndex] = value;
      _audio.setTrackVolume(trackIndex, value);
    });
  }

  void _onMuteToggled(int trackIndex) {
    setState(() {
      final bool nextMuted = !_muted[trackIndex];
      _muted[trackIndex] = nextMuted;
      _audio.setTrackMuted(trackIndex, nextMuted);
      final String label = _selectedGenre.trackLabels[trackIndex];
      _logEvent('[MIXER] $label ${nextMuted ? 'MUTED' : 'UNMUTED'}');
    });
  }

  void _onSoloToggled(int trackIndex) {
    setState(() {
      final bool nextSolo = !_solo[trackIndex];
      _solo[trackIndex] = nextSolo;
      _audio.setTrackSolo(trackIndex, nextSolo);
      final String label = _selectedGenre.trackLabels[trackIndex];
      _logEvent('[MIXER] $label ${nextSolo ? 'SOLO' : 'UNSOLO'}');
    });
  }

  void _onMasterVolumeChanged(double value) {
    setState(() {
      _masterVolume = value;
      _audio.setMasterVolume(value);
    });
  }

  void _onReverbWetChanged(double value) {
    setState(() {
      _reverbWet = value;
      _audio.setReverbWet(value);
    });
  }

  void _onResetMixer() {
    setState(() {
      _audio.resetMixer();
      _syncFromEngine();
      _logEvent('[MIXER] Reset');
    });
  }

  void _handleKeyEvent(KeyEvent event) {
    // Do not steal typing when user is editing URL in the browser panel.
    if (FocusManager.instance.primaryFocus?.context?.widget is EditableText) {
      return;
    }
    // Ignore repeats so holding a key never stutters the chord trigger.
    if (event is KeyRepeatEvent) {
      return;
    }

    final LogicalKeyboardKey key = event.logicalKey;

    if (event is KeyDownEvent) {
      if (key == LogicalKeyboardKey.arrowRight && _parsedSong != null) {
        setState(() => _stepReaderChord(1, source: 'key →'));
        return;
      }
      if (key == LogicalKeyboardKey.arrowLeft && _parsedSong != null) {
        setState(() => _stepReaderChord(-1, source: 'key ←'));
        return;
      }
      if (key == LogicalKeyboardKey.space) {
        _toggleSustain(source: 'key Space');
        return;
      }
      if (key == LogicalKeyboardKey.escape) {
        _stopAllPanic(source: 'key Esc');
        return;
      }
      if (key == LogicalKeyboardKey.minus ||
          key == LogicalKeyboardKey.numpadSubtract) {
        _shiftTranspose(-1, source: 'key -');
        return;
      }
      if (key == LogicalKeyboardKey.equal ||
          key == LogicalKeyboardKey.add ||
          key == LogicalKeyboardKey.numpadAdd) {
        _shiftTranspose(1, source: 'key +');
        return;
      }
      final ChordPadData? chord = chordByLogicalKey[key];
      if (chord == null) {
        return;
      }
      final String targetId = chord.displayId(sharpMode: _sharpMode);
      if (_activeKeys.add(targetId)) {
        _handleChordPress(targetId, 'key ${chord.keyLabel}');
      }
      return;
    }

    if (event is KeyUpEvent) {
      final ChordPadData? chord = chordByLogicalKey[key];
      if (chord == null) {
        return;
      }
      final String baseId = chord.id;
      final String sharpId = chord.displayId(sharpMode: true);
      final bool removed =
          _activeKeys.remove(sharpId) | _activeKeys.remove(baseId);
      if (removed) {
        _handleChordRelease('keyUp ${chord.keyLabel}');
      }
    }
  }

  Widget _buildPadRow(List<ChordPadData> chords) {
    return Expanded(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (int i = 0; i < chords.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: Builder(
                builder: (context) {
                  final String label =
                      chords[i].displayId(sharpMode: _sharpMode);
                  return ChordPad(
                    chord: chords[i],
                    displayLabel: label,
                    isActive: _currentChord == label,
                    onPointerDownId: _onPointerDown,
                    onPointerReleaseId: _onPointerRelease,
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF080808),
      body: GoldGridBackground(
        child: SafeArea(
          child: KeyboardListener(
            focusNode: _focusNode,
            autofocus: true,
            onKeyEvent: _handleKeyEvent,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildToolbar(),
                  if (_isLoadingGenre) ...[
                    const SizedBox(height: 6),
                    const LinearProgressIndicator(
                      minHeight: 2.5,
                      color: Color(0xFFFFD54F),
                      backgroundColor: Color(0xFF1F1F1F),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final Widget leftArea = Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _buildPadRow(majorChords),
                                  const SizedBox(height: 10),
                                  _buildPadRow(minorChords),
                                ],
                              ),
                            ),
                            if (_showMixer) ...[
                              const SizedBox(height: 10),
                              MixerPanel(
                                genre: _selectedGenre,
                                volumes: _volumes,
                                muted: _muted,
                                solo: _solo,
                                masterVolume: _masterVolume,
                                reverbWet: _reverbWet,
                                onVolumeChanged: _onVolumeChanged,
                                onMuteToggled: _onMuteToggled,
                                onSoloToggled: _onSoloToggled,
                                onMasterVolumeChanged: _onMasterVolumeChanged,
                                onReverbWetChanged: _onReverbWetChanged,
                                onResetMixer: _onResetMixer,
                              ),
                            ],
                          ],
                        );
                        if (!_showBrowser) {
                          return leftArea;
                        }
                        final bool wide = constraints.maxWidth >= 900;
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              flex: wide ? 6 : 5,
                              child: leftArea,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              flex: wide ? 4 : 5,
                              child: ChordBrowserPanel(
                                parsedSong: _parsedSong,
                                activeChordIndex: _readerChordIndex,
                                autoPlayEnabled: _autoPlayEnabled,
                                beatsPerChord: _beatsPerChord,
                                onSongScanned: _onSongScanned,
                                onClearSong: () => setState(() {
                                  _parsedSong = null;
                                  _autoPlayEnabled = false;
                                  _syncBeatTimer();
                                }),
                                onSelectChordIndex: (idx) => setState(
                                  () => _selectReaderChord(idx),
                                ),
                                onToggleAutoPlay: _toggleAutoPlay,
                                onChangeBeatsPerChord: (b) =>
                                    setState(() => _beatsPerChord = b),
                                onPrevChord: () =>
                                    setState(() => _stepReaderChord(-1)),
                                onNextChord: () =>
                                    setState(() => _stepReaderChord(1)),
                                onClose: () => setState(() {
                                  _showBrowser = false;
                                  _autoPlayEnabled = false;
                                  _syncBeatTimer();
                                }),
                                webViewBuilder: widget.browserWebViewBuilder,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                  _buildFooter(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBrandTitle() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.asset(
            'assets/images/logo.png',
            width: 28,
            height: 28,
            fit: BoxFit.cover,
          ),
        ),
        const SizedBox(width: 8),
        const Text(
          'BAND',
          style: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.4,
            color: Colors.white,
          ),
        ),
        ShaderMask(
          shaderCallback: (bounds) => const LinearGradient(
            colors: [Color(0xFFFFD54F), Color(0xFFFFA000)],
          ).createShader(bounds),
          child: const Text(
            'PAD',
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.4,
              color: Colors.white,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildToolbar() {
    final String statusText = _currentChord ?? '—';
    final String transposeText =
        _transpose > 0 ? '+$_transpose st' : '$_transpose st';

    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 10,
      runSpacing: 8,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 6,
          children: [
            _buildBrandTitle(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFF161616),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: _currentChord != null
                      ? const Color(0xFFFFD54F)
                      : Colors.white12,
                ),
              ),
              child: Text(
                'Aktif: $statusText',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            DropdownButtonHideUnderline(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFF161616),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white12),
                ),
                child: DropdownButton<MusicGenre>(
                  key: const Key('genre_dropdown'),
                  value: _selectedGenre,
                  isDense: true,
                  dropdownColor: const Color(0xFF1A1A1A),
                  items: [
                    for (final genre in MusicGenre.values)
                      DropdownMenuItem(
                        value: genre,
                        child: Text(
                          genre.displayName,
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      _changeGenre(value);
                    }
                  },
                ),
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFF161616),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white12),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    key: const Key('octave_down'),
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Octave -1 (-12 st)',
                    onPressed: () => _shiftTranspose(-12, source: 'oct -'),
                    icon: const Text(
                      '-8va',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    key: const Key('transpose_down'),
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Transpose -1 (-)',
                    onPressed: () => _shiftTranspose(-1),
                    icon: const Icon(Icons.remove_rounded, size: 16),
                  ),
                  Text(
                    transposeText,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  IconButton(
                    key: const Key('transpose_up'),
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Transpose +1 (+)',
                    onPressed: () => _shiftTranspose(1),
                    icon: const Icon(Icons.add_rounded, size: 16),
                  ),
                  IconButton(
                    key: const Key('octave_up'),
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Octave +1 (+12 st)',
                    onPressed: () => _shiftTranspose(12, source: 'oct +'),
                    icon: const Text(
                      '+8va',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: const Color(0xFF161616),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white12),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    key: const Key('bpm_down'),
                    visualDensity: VisualDensity.compact,
                    tooltip: 'BPM -5',
                    onPressed: () => _setBpm(_bpm - 5, source: 'ui -'),
                    icon: const Icon(Icons.remove_rounded, size: 16),
                  ),
                  Text(
                    '$_bpm BPM',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  SizedBox(
                    width: 84,
                    child: SliderTheme(
                      data: const SliderThemeData(
                        trackHeight: 2.5,
                        thumbShape: RoundSliderThumbShape(
                          enabledThumbRadius: 6,
                        ),
                        overlayShape: RoundSliderOverlayShape(
                          overlayRadius: 12,
                        ),
                      ),
                      child: Slider(
                        key: const Key('bpm_slider'),
                        value: _bpm.toDouble(),
                        min: AudioController.minBpm.toDouble(),
                        max: AudioController.maxBpm.toDouble(),
                        divisions: (AudioController.maxBpm -
                                AudioController.minBpm) ~/
                            5,
                        activeColor: const Color(0xFFFFD54F),
                        inactiveColor: Colors.white12,
                        onChanged: (value) =>
                            _setBpm(value.round(), source: 'slider'),
                      ),
                    ),
                  ),
                  IconButton(
                    key: const Key('bpm_up'),
                    visualDensity: VisualDensity.compact,
                    tooltip: 'BPM +5',
                    onPressed: () => _setBpm(_bpm + 5, source: 'ui +'),
                    icon: const Icon(Icons.add_rounded, size: 16),
                  ),
                  TextButton(
                    key: const Key('tap_tempo_button'),
                    onPressed: _onTapTempo,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      minimumSize: const Size(36, 28),
                      foregroundColor: const Color(0xFFFFD54F),
                    ),
                    child: const Text(
                      'Tap',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFF161616),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: _metronomeEnabled
                      ? const Color(0xFFFFD54F)
                      : Colors.white12,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (int b = 1; b <= 4; b++) ...[
                    if (b > 1) const SizedBox(width: 4),
                    Container(
                      key: Key('beat_dot_$b'),
                      width: b == 1 ? 9 : 7,
                      height: b == 1 ? 9 : 7,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _currentBeat == b
                            ? (b == 1
                                ? const Color(0xFFFFA000)
                                : const Color(0xFFFFD54F))
                            : Colors.white12,
                      ),
                    ),
                  ],
                  const SizedBox(width: 6),
                  InkWell(
                    key: const Key('metronome_button'),
                    onTap: _toggleMetronome,
                    borderRadius: BorderRadius.circular(6),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      child: Icon(
                        _metronomeEnabled
                            ? Icons.timer_rounded
                            : Icons.timer_outlined,
                        size: 16,
                        color: _metronomeEnabled
                            ? const Color(0xFFFFD54F)
                            : Colors.white60,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            FilledButton.tonal(
              key: const Key('sharp_mode_button'),
              onPressed: _toggleSharpMode,
              style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                backgroundColor: _sharpMode
                    ? const Color(0xFFFFD54F)
                    : const Color(0xFF161616),
                foregroundColor:
                    _sharpMode ? const Color(0xFF0D0D0D) : Colors.white,
                side: BorderSide(
                  color: _sharpMode ? const Color(0xFFFFF8E1) : Colors.white12,
                ),
              ),
              child: const Text(
                '#/b',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            IconButton.filledTonal(
              key: const Key('toggle_browser_button'),
              tooltip: _showBrowser ? 'Tutup Chord Browser' : 'Buka Chord Browser',
              style: IconButton.styleFrom(
                backgroundColor: _showBrowser
                    ? const Color(0xFFFFD54F)
                    : const Color(0xFF1F1F1F),
                foregroundColor: _showBrowser
                    ? const Color(0xFF0D0D0D)
                    : const Color(0xFFFFD54F),
              ),
              onPressed: () =>
                  _toggleBrowser(MediaQuery.sizeOf(context).width),
              icon: const Icon(Icons.public_rounded, size: 18),
            ),
            IconButton.filledTonal(
              key: const Key('toggle_mixer_button'),
              tooltip: _showMixer ? 'Sembunyikan Mixer' : 'Tampilkan Mixer',
              style: IconButton.styleFrom(
                backgroundColor: const Color(0xFF1F1F1F),
                foregroundColor: const Color(0xFFFFD54F),
              ),
              onPressed: () => setState(() => _showMixer = !_showMixer),
              icon: const Icon(Icons.tune_rounded, size: 18),
            ),
            FilledButton.tonalIcon(
              key: const Key('sustain_button'),
              onPressed: _toggleSustain,
              style: FilledButton.styleFrom(
                backgroundColor: _sustainEnabled
                    ? const Color(0xFFFFA000)
                    : const Color(0xFF1F1F1F),
                foregroundColor:
                    _sustainEnabled ? const Color(0xFF0D0D0D) : Colors.white,
              ),
              icon: Icon(
                _sustainEnabled ? Icons.lock_rounded : Icons.lock_open_rounded,
                size: 18,
              ),
              label: Text(
                'Sustain: ${_sustainEnabled ? 'ON' : 'OFF'} (Space)',
              ),
            ),
            FilledButton.icon(
              key: const Key('panic_button'),
              onPressed: _stopAllPanic,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFC62828),
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.stop_circle_outlined, size: 18),
              label: const Text('Stop All (Esc)'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildFooter() {
    final String latest = _eventLogs.isEmpty
        ? 'Siap. Tekan 1–7, Q–U, atau sentuh pad.'
        : _eventLogs.join('  •  ');
    return Row(
      children: [
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: const Color(0xFF0A0A0A),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: const Color(0xFFFFD54F).withValues(alpha: 0.12),
              ),
            ),
            child: Text(
              latest,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                color: Color(0xFFBDBDBD),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        const Text(
          '© 2026 @yacchan',
          style: TextStyle(
            fontSize: 11,
            color: Color(0xFFBDBDBD),
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
