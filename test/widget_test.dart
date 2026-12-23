import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_key_app/main.dart';
import 'package:music_key_app/models/genre.dart';
import 'package:music_key_app/services/audio_controller.dart';
import 'package:music_key_app/services/chord_parser.dart';
import 'package:music_key_app/widgets/chord_browser_panel.dart';

class FakeAudioEngine implements MusicAudioEngine {
  @override
  MusicGenre genre = MusicGenre.pop;

  @override
  bool isReady = true;

  @override
  bool isLoading = false;

  @override
  bool usingFallbackSynth = true;

  @override
  int transposeSemitones = 0;

  @override
  int bpm = AudioController.defaultBpm;

  @override
  final List<double> trackVolumes =
      List<double>.filled(AudioController.trackCount, 0.8);

  @override
  final List<bool> trackMuted =
      List<bool>.filled(AudioController.trackCount, false);

  @override
  final List<bool> trackSolo =
      List<bool>.filled(AudioController.trackCount, false);

  @override
  double masterVolume = 1.0;

  @override
  double reverbWet = AudioController.defaultReverbWet;

  final List<String> calls = [];
  bool lastLoop = false;
  bool lastImmediateStop = false;

  @override
  Future<void> init(
    MusicGenre initialGenre, {
    AudioLoadProgress? onProgress,
  }) async {
    genre = initialGenre;
    onProgress?.call(0.5, 'Loading audio stems & instruments... (28/56)');
    onProgress?.call(1.0, 'Ready');
    calls.add('init:${initialGenre.name}');
  }

  @override
  Future<void> setGenre(
    MusicGenre newGenre, {
    AudioLoadProgress? onProgress,
  }) async {
    genre = newGenre;
    onProgress?.call(1.0, 'Ready');
    calls.add('genre:${newGenre.name}');
  }

  @override
  void playChord(String chordId, {required bool loop}) {
    lastLoop = loop;
    calls.add('play:$chordId:loop=$loop');
  }

  @override
  void stopCurrent({bool immediate = false}) {
    lastImmediateStop = immediate;
    calls.add('stop:immediate=$immediate');
  }

  @override
  void setLooping(bool loop) {
    lastLoop = loop;
    calls.add('loop:$loop');
  }

  @override
  void setTrackVolume(int trackIndex, double volume) {
    trackVolumes[trackIndex] = volume;
    calls.add('vol:$trackIndex:${volume.toStringAsFixed(2)}');
  }

  @override
  void setTrackMuted(int trackIndex, bool muted) {
    trackMuted[trackIndex] = muted;
    calls.add('mute:$trackIndex:$muted');
  }

  @override
  void setTrackSolo(int trackIndex, bool solo) {
    trackSolo[trackIndex] = solo;
    calls.add('solo:$trackIndex:$solo');
  }

  @override
  void setMasterVolume(double volume) {
    masterVolume = volume.clamp(0.0, 1.0);
    calls.add('master:${masterVolume.toStringAsFixed(2)}');
  }

  @override
  void setReverbWet(double wet) {
    reverbWet = wet.clamp(0.0, 1.0);
    calls.add('reverb:${reverbWet.toStringAsFixed(2)}');
  }

  @override
  void resetMixer() {
    for (int i = 0; i < AudioController.trackCount; i++) {
      trackVolumes[i] = 0.8;
      trackMuted[i] = false;
      trackSolo[i] = false;
    }
    masterVolume = 1.0;
    reverbWet = AudioController.defaultReverbWet;
    calls.add('resetMixer');
  }

  @override
  void setTranspose(int semitones) {
    transposeSemitones = semitones;
    calls.add('transpose:$semitones');
  }

  @override
  void setBpm(int newBpm) {
    bpm = newBpm;
    calls.add('bpm:$newBpm');
  }

  @override
  void playMetronomeClick({required bool accent}) {
    calls.add('metro:$accent');
  }

  @override
  Future<void> dispose() async {
    calls.add('dispose');
  }
}

void main() {
  testWidgets('splash screen shows BANDPAD branding and fades to pad screen',
      (tester) async {
    final engine = FakeAudioEngine();
    await tester.pumpWidget(MusicKeyApp(audioEngine: engine));

    expect(find.text('BAND'), findsOneWidget);
    expect(find.text('PAD'), findsOneWidget);
    expect(find.text('Live Chord & Multi-Genre Music Pad'), findsOneWidget);
    expect(
      find.text('POP  •  REGGAE  •  ACOUSTIC  •  ORCHESTRA'),
      findsOneWidget,
    );
    expect(find.text('v0.0.1-beta'), findsOneWidget);
    expect(find.text('© 2026 @yacchan'), findsOneWidget);

    // Must remain visible before the 3-second minimum duration elapses.
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('BAND'), findsOneWidget);

    // Complete the 3-second minimum splash delay and fade transition.
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    expect(find.text('Aktif: —'), findsOneWidget);
    expect(find.text('© 2026 @yacchan'), findsOneWidget);
  });

  testWidgets('renders all 14 chord pads and Pop mixer labels', (tester) async {
    final engine = FakeAudioEngine();
    await tester.pumpWidget(MusicKeyApp(audioEngine: engine, showSplash: false));
    await tester.pumpAndSettle();

    for (final label in [
      'A', 'B', 'C', 'D', 'E', 'F', 'G',
      'Am', 'Bm', 'Cm', 'Dm', 'Em', 'Fm', 'Gm',
    ]) {
      // 'E' appears both as the E Major label and as the key badge on Cm.
      expect(find.text(label), label == 'E' ? findsNWidgets(2) : findsOneWidget);
    }
    expect(find.text('Aktif: —'), findsOneWidget);
    expect(find.text('Drum'), findsOneWidget);
    expect(find.text('Bass'), findsOneWidget);
    expect(find.text('Piano'), findsOneWidget);
    expect(find.text('Synth'), findsOneWidget);
    expect(find.text('Electric Guitar'), findsOneWidget);
    expect(find.text('Brass'), findsOneWidget);
  });

  testWidgets('keyboard 1-7 and Q-U replace active chord and ignore repeats',
      (tester) async {
    final engine = FakeAudioEngine();
    await tester.pumpWidget(MusicKeyApp(audioEngine: engine, showSplash: false));
    await tester.pumpAndSettle();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.digit1);
    await tester.pump();
    expect(find.text('Aktif: A'), findsOneWidget);
    expect(engine.calls.where((c) => c == 'play:A:loop=true').length, 1);

    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.digit1);
    await tester.pump();
    expect(engine.calls.where((c) => c == 'play:A:loop=true').length, 1);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyQ);
    await tester.pump();
    expect(find.text('Aktif: Am'), findsOneWidget);
    expect(engine.calls.last, 'play:Am:loop=true');

    await tester.sendKeyUpEvent(LogicalKeyboardKey.digit1);
    await tester.pump();
    expect(find.text('Aktif: Am'), findsOneWidget);

    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyQ);
    await tester.pump();
    expect(find.text('Aktif: —'), findsOneWidget);
    expect(engine.calls.last, 'stop:immediate=false');
  });

  testWidgets('Space toggles Sustain (loop + replace) and Esc stops immediately',
      (tester) async {
    final engine = FakeAudioEngine();
    await tester.pumpWidget(MusicKeyApp(audioEngine: engine, showSplash: false));
    await tester.pumpAndSettle();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(find.text('Sustain: ON (Space)'), findsOneWidget);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.digit1);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.digit1);
    await tester.pump();
    expect(find.text('Aktif: A'), findsOneWidget);
    expect(engine.calls.contains('play:A:loop=true'), isTrue);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.digit2);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.digit2);
    await tester.pump();
    expect(find.text('Aktif: B'), findsOneWidget);
    expect(engine.calls.contains('play:B:loop=true'), isTrue);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.text('Aktif: —'), findsOneWidget);
    expect(engine.lastImmediateStop, isTrue);
  });

  testWidgets('multi-touch tracks pointer IDs independently without stuck notes',
      (tester) async {
    final engine = FakeAudioEngine();
    await tester.pumpWidget(MusicKeyApp(audioEngine: engine, showSplash: false));
    await tester.pumpAndSettle();

    final Offset posA = tester.getCenter(find.text('A'));
    final Offset posC = tester.getCenter(find.text('C'));

    final TestGesture finger1 = await tester.startGesture(posA, pointer: 1);
    await tester.pump();
    expect(find.text('Aktif: A'), findsOneWidget);

    final TestGesture finger2 = await tester.startGesture(posC, pointer: 2);
    await tester.pump();
    expect(find.text('Aktif: C'), findsOneWidget);

    await finger1.up();
    await tester.pump();
    expect(find.text('Aktif: C'), findsOneWidget);

    await finger2.cancel();
    await tester.pump();
    expect(find.text('Aktif: —'), findsOneWidget);
  });

  testWidgets('switching genre updates mixer instrument labels and mute works',
      (tester) async {
    final engine = FakeAudioEngine();
    await tester.pumpWidget(MusicKeyApp(audioEngine: engine, showSplash: false));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('genre_dropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Orchestra').last);
    await tester.pumpAndSettle();

    expect(engine.genre, MusicGenre.orchestra);
    expect(find.text('Timpani / Perkusi'), findsOneWidget);
    expect(find.text('Cello & Bass'), findsOneWidget);
    expect(find.text('Piano / Harp'), findsOneWidget);
    expect(find.text('Strings (Biola)'), findsOneWidget);
    expect(find.text('Brass (Horn)'), findsOneWidget);
    expect(find.text('Woodwinds (Flute)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('mute_track_0')));
    await tester.pump();
    expect(engine.trackMuted[0], isTrue);
    expect(engine.calls.contains('mute:0:true'), isTrue);

    await tester.tap(find.byKey(const Key('solo_track_1')));
    await tester.pump();
    expect(engine.trackSolo[1], isTrue);
    expect(engine.calls.contains('solo:1:true'), isTrue);

    await tester.tap(find.byKey(const Key('reset_mixer_button')));
    await tester.pump();
    expect(engine.trackMuted[0], isFalse);
    expect(engine.trackSolo[1], isFalse);
    expect(engine.calls.contains('resetMixer'), isTrue);
  });

  testWidgets('transpose buttons update semitones and engine state',
      (tester) async {
    final engine = FakeAudioEngine();
    await tester.pumpWidget(MusicKeyApp(audioEngine: engine, showSplash: false));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('transpose_up')));
    await tester.pump();
    expect(find.text('+1 st'), findsOneWidget);
    expect(engine.transposeSemitones, 1);

    await tester.tap(find.byKey(const Key('transpose_down')));
    await tester.tap(find.byKey(const Key('transpose_down')));
    await tester.pump();
    expect(find.text('-1 st'), findsOneWidget);
    expect(engine.transposeSemitones, -1);

    await tester.tap(find.byKey(const Key('octave_up')));
    await tester.pump();
    expect(find.text('+11 st'), findsOneWidget);
    expect(engine.transposeSemitones, 11);

    await tester.tap(find.byKey(const Key('octave_down')));
    await tester.pump();
    expect(find.text('-1 st'), findsOneWidget);
    expect(engine.transposeSemitones, -1);
  });

  testWidgets('BPM buttons update tempo and engine state', (tester) async {
    final engine = FakeAudioEngine();
    await tester.pumpWidget(MusicKeyApp(audioEngine: engine, showSplash: false));
    await tester.pumpAndSettle();

    expect(find.text('120 BPM'), findsOneWidget);

    await tester.tap(find.byKey(const Key('bpm_up')));
    await tester.pump();
    expect(find.text('125 BPM'), findsOneWidget);
    expect(engine.bpm, 125);

    await tester.tap(find.byKey(const Key('bpm_down')));
    await tester.tap(find.byKey(const Key('bpm_down')));
    await tester.pump();
    expect(find.text('115 BPM'), findsOneWidget);
    expect(engine.bpm, 115);
  });

  testWidgets('sharp mode toggle switches pads and metronome/tap tempo work',
      (tester) async {
    final engine = FakeAudioEngine();
    await tester.pumpWidget(MusicKeyApp(audioEngine: engine, showSplash: false));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('sharp_mode_button')));
    await tester.pump();
    expect(find.text('A#'), findsOneWidget);
    expect(find.text('C#m'), findsOneWidget);
    expect(find.text('B'), findsOneWidget);
    expect(find.text('E'), findsNWidgets(2));

    await tester.sendKeyDownEvent(LogicalKeyboardKey.digit1);
    await tester.pump();
    expect(find.text('Aktif: A#'), findsOneWidget);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.digit1);
    await tester.pump();

    await tester.tap(find.byKey(const Key('metronome_button')));
    await tester.pump();
    expect(engine.calls.contains('metro:true'), isTrue);

    await tester.tap(find.byKey(const Key('metronome_button')));
    await tester.pump();
  });

  testWidgets('browser panel toggles and Clean Reader Mode steps chords',
      (tester) async {
    final engine = FakeAudioEngine();
    await tester.pumpWidget(
      MusicKeyApp(
        audioEngine: engine,
        showSplash: false,
        browserWebViewBuilder: (_) => const Center(child: Text('MockWebView')),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('toggle_browser_button')));
    await tester.pumpAndSettle();
    expect(find.text('MockWebView'), findsOneWidget);

    await tester.tap(find.byKey(const Key('close_browser_button')));
    await tester.pumpAndSettle();
    expect(find.text('MockWebView'), findsNothing);

    // Verify Clean Reader Mode widget renders scanned song and steps chords.
    final song = ChordParser.parseRawText('Am   F\nCinta\nC   G\nBali', title: 'Test Song');
    int activeIdx = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => ChordBrowserPanel(
              parsedSong: song,
              activeChordIndex: activeIdx,
              autoPlayEnabled: false,
              beatsPerChord: 4,
              onSongScanned: (_) {},
              onClearSong: () {},
              onSelectChordIndex: (i) => setState(() => activeIdx = i),
              onToggleAutoPlay: () {},
              onChangeBeatsPerChord: (_) {},
              onPrevChord: () => setState(() => activeIdx = (activeIdx - 1).clamp(0, 3)),
              onNextChord: () => setState(() => activeIdx = (activeIdx + 1).clamp(0, 3)),
              onClose: () {},
            ),
          ),
        ),
      ),
    );
    expect(find.text('Test Song'), findsOneWidget);
    expect(find.text('1/4 (Am)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('next_chord_button')));
    await tester.pump();
    expect(find.text('2/4 (F)'), findsOneWidget);
  });

  testWidgets('Paste Chord dialog parses pasted text into Clean Reader Mode',
      (tester) async {
    ParsedSong? scanned;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChordBrowserPanel(
            parsedSong: null,
            activeChordIndex: 0,
            autoPlayEnabled: false,
            beatsPerChord: 4,
            onSongScanned: (song) => scanned = song,
            onClearSong: () {},
            onSelectChordIndex: (_) {},
            onToggleAutoPlay: () {},
            onChangeBeatsPerChord: (_) {},
            onPrevChord: () {},
            onNextChord: () {},
            onClose: () {},
            webViewBuilder: (_) => const SizedBox(),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('paste_chord_button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('paste_chord_input')),
      'Am   F\nLirik',
    );
    await tester.tap(find.byKey(const Key('paste_chord_submit')));
    await tester.pumpAndSettle();

    expect(scanned, isNotNull);
    expect(scanned!.chords.map((c) => c.playableChordId).toList(), ['Am', 'F']);
  });
}
