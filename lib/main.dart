import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'models/chord.dart';
import 'models/genre.dart';
import 'screens/splash_screen.dart';
import 'services/audio_controller.dart';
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
  });

  /// Optional injection point for widget tests.
  final MusicAudioEngine? audioEngine;

  /// Allows widget tests to jump straight to the pad screen when desired.
  final bool showSplash;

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
  });

  final MusicAudioEngine audioEngine;
  final bool skipInit;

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

  MusicGenre _selectedGenre = MusicGenre.pop;
  int _transpose = 0;
  int _bpm = AudioController.defaultBpm;
  List<double> _volumes = List<double>.filled(AudioController.trackCount, 0.8);
  List<bool> _muted = List<bool>.filled(AudioController.trackCount, false);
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
    _focusNode.dispose();
    super.dispose();
  }

  void _logEvent(String message) {
    debugPrint(message);
    _eventLogs.insert(0, message);
    if (_eventLogs.length > 6) {
      _eventLogs.removeLast();
    }
  }

  void _playChord(String chordId, String source) {
    if (_currentChord != null && _currentChord != chordId) {
      _logEvent('[STOP] $_currentChord (replaced by $chordId)');
    }
    if (_currentChord != chordId) {
      _currentChord = chordId;
      // Always loop while held or sustained so chords never cut out mid-hold.
      _audio.playChord(chordId, loop: true);
      _logEvent('[PLAY] $chordId ($source)');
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
      }
    });
  }

  void _stopAllPanic({String source = 'ui'}) {
    setState(() {
      _activePointers.clear();
      _activeKeys.clear();
      _currentChord = null;
      _audio.stopCurrent(immediate: true);
      _logEvent('[PANIC] All stopped ($source)');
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

  void _handleKeyEvent(KeyEvent event) {
    // Ignore repeats so holding a key never stutters the chord trigger.
    if (event is KeyRepeatEvent) {
      return;
    }

    final LogicalKeyboardKey key = event.logicalKey;

    if (event is KeyDownEvent) {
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
      if (_activeKeys.add(chord.id)) {
        _handleChordPress(chord.id, 'key ${chord.keyLabel}');
      }
      return;
    }

    if (event is KeyUpEvent) {
      final ChordPadData? chord = chordByLogicalKey[key];
      if (chord == null) {
        return;
      }
      if (_activeKeys.remove(chord.id)) {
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
              child: ChordPad(
                chord: chords[i],
                isActive: _currentChord == chords[i].id,
                onPointerDownId: _onPointerDown,
                onPointerReleaseId: _onPointerRelease,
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
                      onVolumeChanged: _onVolumeChanged,
                      onMuteToggled: _onMuteToggled,
                    ),
                  ],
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
                ],
              ),
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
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
