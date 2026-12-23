/// A single parsed chord occurrence inside a song.
class ChordToken {
  const ChordToken({
    required this.index,
    required this.displayText,
    required this.playableChordId,
    required this.lineIndex,
  });

  final int index;
  final String displayText;
  final String playableChordId;
  final int lineIndex;
}

/// One display line in Clean Reader Mode.
class SongLine {
  const SongLine({
    required this.text,
    required this.chords,
  });

  final String text;
  final List<ChordToken> chords;
}

/// Complete locally-parsed song for Clean Reader Mode & Auto-Play.
class ParsedSong {
  const ParsedSong({
    required this.title,
    required this.lines,
    required this.chords,
  });

  final String title;
  final List<SongLine> lines;
  final List<ChordToken> chords;
}

/// Zero-AI local parser for ChordTela, Ultimate Guitar, and generic chord pages.
class ChordParser {
  static final RegExp _chordPattern = RegExp(
    r'^([A-G])(#|b)?(m(?!aj)|maj|min|dim|aug|sus|add)?([0-9a-zA-Z#+-]*)(?:/[A-G](?:#|b)?)?$',
  );

  static final RegExp _allowedSuffixPattern = RegExp(
    r'^(?:\d+|maj\d*|min\d*|m\d*|sus\d*|add\d*|dim\d*|aug\d*|b5|#5|b9|#9|#11|b13)*$',
  );

  static final RegExp _ugTagPattern = RegExp(r'\[ch\](.*?)\[/ch\]');
  static final RegExp _inlineBracketPattern = RegExp(r'\[([^\]]+)\]');

  static const Map<String, String> _flatToSharp = {
    'Db': 'C#',
    'Eb': 'D#',
    'Gb': 'F#',
    'Ab': 'G#',
    'Bb': 'A#',
    'Cb': 'B',
    'Fb': 'E',
    'E#': 'F',
    'B#': 'C',
  };

  /// Local JS snippet run inside InAppWebView to extract chord/lyric text + title.
  static const String extractScriptJs = r'''
(function() {
  var title = document.title || '';
  var ugPres = document.querySelectorAll('pre, code, .js-tab-content, #chordtela, .chord');
  var bestText = '';
  for (var i = 0; i < ugPres.length; i++) {
    var txt = (ugPres[i].innerText || ugPres[i].textContent || '').trim();
    if (txt.length > bestText.length && txt.length > 40) {
      bestText = txt;
    }
  }
  if (!bestText && document.body) {
    bestText = document.body.innerText || '';
  }
  return JSON.stringify({ title: title, text: bestText });
})();
''';

  /// Normalizes a chord string (e.g. `F#m7`, `Bb`, `Cmaj7`, `G/B`) to a
  /// playable BANDPAD chord ID (`A`–`G`, `Am`–`Gm`, `A#`–`G#`, `A#m`–`G#m`),
  /// or returns `null` if the token is not a valid chord.
  static String? normalizeToPlayableChord(String raw) {
    final String cleaned =
        raw.trim().replaceAll(RegExp(r'^[\(\[\|\*~]+|[\)\],.:;\|\*~]+$'), '');
    if (cleaned.isEmpty) {
      return null;
    }
    final Match? match = _chordPattern.firstMatch(cleaned);
    if (match == null) {
      return null;
    }
    final String letter = match.group(1)!;
    final String accidental = match.group(2) ?? '';
    final String quality = match.group(3) ?? '';
    final String suffix = match.group(4) ?? '';
    if (suffix.isNotEmpty && !_allowedSuffixPattern.hasMatch(suffix)) {
      return null;
    }

    final bool isMinor = quality == 'm' || quality == 'min';
    final String rawRoot = '$letter$accidental';
    final String root = _flatToSharp[rawRoot] ?? rawRoot;
    return '$root${isMinor ? 'm' : ''}';
  }

  /// Parses raw page/preformatted text into structured [SongLine]s & [ChordToken]s.
  static ParsedSong parseRawText(String rawText, {String title = 'Untitled'}) {
    final List<String> rawLines = rawText
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n');

    final List<SongLine> songLines = [];
    final List<ChordToken> allChords = [];

    for (final String rawLine in rawLines) {
      final String lineText = rawLine.trimRight();
      if (lineText.trim().isEmpty) {
        if (songLines.isNotEmpty && songLines.last.text.isNotEmpty) {
          songLines.add(const SongLine(text: '', chords: []));
        }
        continue;
      }

      // Case 1: Ultimate Guitar [ch]...[/ch] tags.
      if (_ugTagPattern.hasMatch(lineText)) {
        final List<ChordToken> lineChords = [];
        final String cleanText = lineText.replaceAllMapped(_ugTagPattern, (m) {
          final String tokenText = m.group(1) ?? '';
          final String? playable = normalizeToPlayableChord(tokenText);
          if (playable != null) {
            final token = ChordToken(
              index: allChords.length,
              displayText: tokenText.trim(),
              playableChordId: playable,
              lineIndex: songLines.length,
            );
            allChords.add(token);
            lineChords.add(token);
          }
          return tokenText;
        });
        songLines.add(SongLine(text: cleanText, chords: lineChords));
        continue;
      }

      // Case 2: Inline bracket chords like `[Am]Cinta di [G]pantai Bali`.
      if (_inlineBracketPattern.hasMatch(lineText)) {
        final List<ChordToken> lineChords = [];
        bool foundChord = false;
        final String cleanText =
            lineText.replaceAllMapped(_inlineBracketPattern, (m) {
          final String inner = (m.group(1) ?? '').trim();
          final String? playable = normalizeToPlayableChord(inner);
          if (playable != null) {
            foundChord = true;
            final token = ChordToken(
              index: allChords.length,
              displayText: inner,
              playableChordId: playable,
              lineIndex: songLines.length,
            );
            allChords.add(token);
            lineChords.add(token);
            return '';
          }
          return m.group(0)!;
        });
        if (foundChord) {
          songLines.add(SongLine(text: cleanText.trim(), chords: lineChords));
          continue;
        }
      }

      // Case 3: Chord-over-lyric line (e.g. `Intro : C G Am F` or `Am   F   C   G`).
      final List<ChordToken> extracted = _extractChordLine(
        lineText,
        lineIndex: songLines.length,
        startIndex: allChords.length,
      );
      if (extracted.isNotEmpty) {
        allChords.addAll(extracted);
        songLines.add(SongLine(text: lineText, chords: extracted));
      } else {
        songLines.add(SongLine(text: lineText, chords: const []));
      }
    }

    return ParsedSong(
      title: title.trim().isEmpty ? 'Untitled' : title.trim(),
      lines: songLines,
      chords: allChords,
    );
  }

  static List<ChordToken> _extractChordLine(
    String line, {
    required int lineIndex,
    required int startIndex,
  }) {
    String working = line.trim();
    // Strip common prefixes like `Intro :` or `Reff:`.
    working = working.replaceFirst(
      RegExp(r'^(Intro|Outro|Reff|Chorus|Verse|Bridge|Pre-Chorus)\s*:?\s*',
          caseSensitive: false),
      '',
    );
    final List<String> words = working
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty && w != '|' && w != '-' && w != 'x2')
        .toList();
    if (words.isEmpty) {
      return const [];
    }

    final List<ChordToken> tokens = [];
    int chordWordCount = 0;
    for (final word in words) {
      final String? playable = normalizeToPlayableChord(word);
      if (playable != null) {
        chordWordCount++;
        tokens.add(
          ChordToken(
            index: startIndex + tokens.length,
            displayText: word,
            playableChordId: playable,
            lineIndex: lineIndex,
          ),
        );
      }
    }

    // Require majority of tokens to be valid chords so normal lyrics aren't misparsed.
    if (chordWordCount == 0 || chordWordCount * 2 < words.length) {
      return const [];
    }
    return tokens;
  }
}
