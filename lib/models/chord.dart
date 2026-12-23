import 'package:flutter/services.dart';

/// Metadata for a single chord pad button (label, keyboard shortcut, polarity).
class ChordPadData {
  const ChordPadData({
    required this.id,
    required this.keyLabel,
    required this.logicalKey,
    required this.isMinor,
    this.sharpId,
  });

  final String id;
  final String keyLabel;
  final LogicalKeyboardKey logicalKey;
  final bool isMinor;
  final String? sharpId;

  String displayId({required bool sharpMode}) =>
      sharpMode && sharpId != null ? sharpId! : id;

  int semitoneOffset({required bool sharpMode}) =>
      sharpMode && sharpId != null ? 1 : 0;
}

const List<ChordPadData> majorChords = [
  ChordPadData(
    id: 'A',
    keyLabel: '1',
    logicalKey: LogicalKeyboardKey.digit1,
    isMinor: false,
    sharpId: 'A#',
  ),
  ChordPadData(
    id: 'B',
    keyLabel: '2',
    logicalKey: LogicalKeyboardKey.digit2,
    isMinor: false,
  ),
  ChordPadData(
    id: 'C',
    keyLabel: '3',
    logicalKey: LogicalKeyboardKey.digit3,
    isMinor: false,
    sharpId: 'C#',
  ),
  ChordPadData(
    id: 'D',
    keyLabel: '4',
    logicalKey: LogicalKeyboardKey.digit4,
    isMinor: false,
    sharpId: 'D#',
  ),
  ChordPadData(
    id: 'E',
    keyLabel: '5',
    logicalKey: LogicalKeyboardKey.digit5,
    isMinor: false,
  ),
  ChordPadData(
    id: 'F',
    keyLabel: '6',
    logicalKey: LogicalKeyboardKey.digit6,
    isMinor: false,
    sharpId: 'F#',
  ),
  ChordPadData(
    id: 'G',
    keyLabel: '7',
    logicalKey: LogicalKeyboardKey.digit7,
    isMinor: false,
    sharpId: 'G#',
  ),
];

const List<ChordPadData> minorChords = [
  ChordPadData(
    id: 'Am',
    keyLabel: 'Q',
    logicalKey: LogicalKeyboardKey.keyQ,
    isMinor: true,
    sharpId: 'A#m',
  ),
  ChordPadData(
    id: 'Bm',
    keyLabel: 'W',
    logicalKey: LogicalKeyboardKey.keyW,
    isMinor: true,
  ),
  ChordPadData(
    id: 'Cm',
    keyLabel: 'E',
    logicalKey: LogicalKeyboardKey.keyE,
    isMinor: true,
    sharpId: 'C#m',
  ),
  ChordPadData(
    id: 'Dm',
    keyLabel: 'R',
    logicalKey: LogicalKeyboardKey.keyR,
    isMinor: true,
    sharpId: 'D#m',
  ),
  ChordPadData(
    id: 'Em',
    keyLabel: 'T',
    logicalKey: LogicalKeyboardKey.keyT,
    isMinor: true,
  ),
  ChordPadData(
    id: 'Fm',
    keyLabel: 'Y',
    logicalKey: LogicalKeyboardKey.keyY,
    isMinor: true,
    sharpId: 'F#m',
  ),
  ChordPadData(
    id: 'Gm',
    keyLabel: 'U',
    logicalKey: LogicalKeyboardKey.keyU,
    isMinor: true,
    sharpId: 'G#m',
  ),
];

final Map<LogicalKeyboardKey, ChordPadData> chordByLogicalKey = {
  for (final chord in [...majorChords, ...minorChords]) chord.logicalKey: chord,
};

/// Resolves any natural, sharp (`#`), or flat (`b`) chord ID into a preloaded
/// base stem (`A`–`G` / `Am`–`Gm`) plus semitone offset (`0` or `1`).
({String baseChordId, int extraSemitones}) resolveChordId(String chordId) {
  const Map<String, ({String base, int offset})> enharmonic = {
    'Db': (base: 'C', offset: 1),
    'Eb': (base: 'D', offset: 1),
    'Gb': (base: 'F', offset: 1),
    'Ab': (base: 'G', offset: 1),
    'Bb': (base: 'A', offset: 1),
    'Cb': (base: 'B', offset: 0),
    'Fb': (base: 'E', offset: 0),
    'B#': (base: 'C', offset: 0),
    'E#': (base: 'F', offset: 0),
    'C#': (base: 'C', offset: 1),
    'D#': (base: 'D', offset: 1),
    'F#': (base: 'F', offset: 1),
    'G#': (base: 'G', offset: 1),
    'A#': (base: 'A', offset: 1),
  };

  final bool isMinor = chordId.endsWith('m');
  final String root =
      isMinor ? chordId.substring(0, chordId.length - 1) : chordId;
  final mapped = enharmonic[root];
  if (mapped != null) {
    return (
      baseChordId: '${mapped.base}${isMinor ? 'm' : ''}',
      extraSemitones: mapped.offset,
    );
  }
  return (baseChordId: chordId, extraSemitones: 0);
}
