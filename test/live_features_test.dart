import 'package:flutter_test/flutter_test.dart';
import 'package:music_key_app/models/chord.dart';
import 'package:music_key_app/services/audio_controller.dart';
import 'package:music_key_app/services/tap_tempo.dart';

void main() {
  group('TapTempoCalculator', () {
    test('returns null on first tap and computes BPM from intervals', () {
      final calc = TapTempoCalculator(
        minBpm: AudioController.minBpm,
        maxBpm: AudioController.maxBpm,
      );
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);

      expect(calc.tap(t0), isNull);
      // 500 ms apart -> 120 BPM
      expect(calc.tap(t0.add(const Duration(milliseconds: 500))), 120);
      // 400 ms apart -> rolling avg: (500 + 400)/2 = 450 ms -> 133 BPM
      expect(calc.tap(t0.add(const Duration(milliseconds: 900))), 133);
    });

    test('resets history after resetTimeout gap', () {
      final calc = TapTempoCalculator(
        minBpm: AudioController.minBpm,
        maxBpm: AudioController.maxBpm,
      );
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);

      expect(calc.tap(t0), isNull);
      expect(calc.tap(t0.add(const Duration(milliseconds: 500))), 120);

      // Gap > 2000 ms resets history.
      final tLater = t0.add(const Duration(milliseconds: 3000));
      expect(calc.tap(tLater), isNull);
      expect(calc.tap(tLater.add(const Duration(milliseconds: 400))), 150);
    });

    test('clamps computed BPM to minBpm..maxBpm', () {
      final calc = TapTempoCalculator(
        minBpm: AudioController.minBpm,
        maxBpm: AudioController.maxBpm,
      );
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);

      expect(calc.tap(t0), isNull);
      // 1500 ms -> 40 BPM -> clamped to 60
      expect(calc.tap(t0.add(const Duration(milliseconds: 1500))), 60);

      calc.reset();
      expect(calc.tap(t0), isNull);
      // 200 ms -> 300 BPM -> clamped to 180
      expect(calc.tap(t0.add(const Duration(milliseconds: 200))), 180);
    });
  });

  group('Chord sharp/flat mode and resolveChordId', () {
    test('ChordPadData sharpMode shifts A/C/D/F/G but keeps B and E', () {
      final chordA = majorChords.firstWhere((c) => c.id == 'A');
      final chordB = majorChords.firstWhere((c) => c.id == 'B');
      final chordE = majorChords.firstWhere((c) => c.id == 'E');
      final chordCm = minorChords.firstWhere((c) => c.id == 'Cm');

      expect(chordA.displayId(sharpMode: false), 'A');
      expect(chordA.semitoneOffset(sharpMode: false), 0);
      expect(chordA.displayId(sharpMode: true), 'A#');
      expect(chordA.semitoneOffset(sharpMode: true), 1);

      expect(chordB.displayId(sharpMode: true), 'B');
      expect(chordB.semitoneOffset(sharpMode: true), 0);
      expect(chordE.displayId(sharpMode: true), 'E');
      expect(chordE.semitoneOffset(sharpMode: true), 0);

      expect(chordCm.displayId(sharpMode: true), 'C#m');
      expect(chordCm.semitoneOffset(sharpMode: true), 1);
    });

    test('resolveChordId normalizes sharps and flats to base chord + offset', () {
      expect(resolveChordId('G'), (baseChordId: 'G', extraSemitones: 0));
      expect(resolveChordId('C#m'), (baseChordId: 'Cm', extraSemitones: 1));
      expect(resolveChordId('Bb'), (baseChordId: 'A', extraSemitones: 1));
      expect(resolveChordId('Ebm'), (baseChordId: 'Dm', extraSemitones: 1));
      expect(resolveChordId('E#'), (baseChordId: 'F', extraSemitones: 0));
      expect(resolveChordId('Cb'), (baseChordId: 'B', extraSemitones: 0));
    });
  });

  group('AudioController chord semitone offset', () {
    test('adds chord offset to pitched tracks but keeps unpitched tracks at 0',
        () {
      final controller = AudioController();
      controller.setTranspose(2);
      controller.playChord('C#m', loop: true);

      // Even when !_isReady, playChord updates chord semitone offset safely?
      // Wait: if !_isReady, let's ensure effectiveTranspose / pitchShiftForTrack
      // reflects setChordOffset or playChord resolution.
      expect(controller.pitchShiftForTrack(0), 0.0);
      expect(controller.pitchShiftForTrack(1), 3.0);
    });
  });
}
