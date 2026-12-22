import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_key_app/main.dart';
import 'package:music_key_app/models/genre.dart';
import 'package:music_key_app/services/audio_controller.dart';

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

    await tester.tap(find.byKey(const Key('mute_track_0')));
    await tester.pump();
    expect(engine.trackMuted[0], isTrue);
    expect(engine.calls.contains('mute:0:true'), isTrue);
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
}
