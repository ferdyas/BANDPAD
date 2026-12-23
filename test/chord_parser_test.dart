import 'package:flutter_test/flutter_test.dart';
import 'package:music_key_app/services/chord_parser.dart';

void main() {
  group('ChordParser.normalizeToPlayableChord', () {
    test('normalizes major, minor, 7th, sus, slash, and flat chords', () {
      expect(ChordParser.normalizeToPlayableChord('Am'), 'Am');
      expect(ChordParser.normalizeToPlayableChord('Am7'), 'Am');
      expect(ChordParser.normalizeToPlayableChord('Cmaj7'), 'C');
      expect(ChordParser.normalizeToPlayableChord('F#m7'), 'F#m');
      expect(ChordParser.normalizeToPlayableChord('Bb'), 'A#');
      expect(ChordParser.normalizeToPlayableChord('Eb'), 'D#');
      expect(ChordParser.normalizeToPlayableChord('G/B'), 'G');
      expect(ChordParser.normalizeToPlayableChord('Dsus4'), 'D');
      expect(ChordParser.normalizeToPlayableChord('E7sus4'), 'E');
      expect(ChordParser.normalizeToPlayableChord('Bm7b5'), 'Bm');
      expect(ChordParser.normalizeToPlayableChord('|C|'), 'C');
    });

    test('returns null for non-chord words', () {
      expect(ChordParser.normalizeToPlayableChord('hello'), isNull);
      expect(ChordParser.normalizeToPlayableChord('Verse'), isNull);
      expect(ChordParser.normalizeToPlayableChord('Intro:'), isNull);
      expect(ChordParser.normalizeToPlayableChord(''), isNull);
    });
  });

  group('ChordParser.parseRawText', () {
    test('parses ChordTela chord-over-lyric blocks', () {
      const sample = '''
Intro : C G Am F

C            G
Cinta di pantai Bali
Am           F
Bersama dirimu kasih
''';
      final song = ChordParser.parseRawText(sample, title: 'Pantai Bali');
      expect(song.title, 'Pantai Bali');
      expect(
        song.chords.map((c) => c.playableChordId).toList(),
        ['C', 'G', 'Am', 'F', 'C', 'G', 'Am', 'F'],
      );
      expect(song.lines.any((l) => l.text.contains('Cinta di pantai Bali')), isTrue);
    });

    test('parses Ultimate Guitar [ch]...[/ch] format', () {
      const ugSample = '''
[Verse 1]
[ch]Am[/ch]        [ch]Fmaj7[/ch]
Aku ingin berjalan
[ch]C[/ch]         [ch]G/B[/ch]
Menyusuri malam
''';
      final song = ChordParser.parseRawText(ugSample, title: 'UG Song');
      expect(
        song.chords.map((c) => c.playableChordId).toList(),
        ['Am', 'F', 'C', 'G'],
      );
      expect(song.lines.any((l) => l.text.contains('[ch]')), isFalse);
    });

    test('parses inline bracket chords [Am]lyric [G]lyric', () {
      const inlineSample = '[Am]Cinta di [G]pantai [F#m7]Bali';
      final song = ChordParser.parseRawText(inlineSample);
      expect(
        song.chords.map((c) => c.playableChordId).toList(),
        ['Am', 'G', 'F#m'],
      );
      expect(song.lines.first.text, 'Cinta di pantai Bali');
    });
  });
}
