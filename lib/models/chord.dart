import 'package:flutter/services.dart';

/// Metadata for a single chord pad button (label, keyboard shortcut, polarity).
class ChordPadData {
  const ChordPadData({
    required this.id,
    required this.keyLabel,
    required this.logicalKey,
    required this.isMinor,
  });

  final String id;
  final String keyLabel;
  final LogicalKeyboardKey logicalKey;
  final bool isMinor;
}

const List<ChordPadData> majorChords = [
  ChordPadData(
    id: 'A',
    keyLabel: '1',
    logicalKey: LogicalKeyboardKey.digit1,
    isMinor: false,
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
  ),
  ChordPadData(
    id: 'D',
    keyLabel: '4',
    logicalKey: LogicalKeyboardKey.digit4,
    isMinor: false,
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
  ),
  ChordPadData(
    id: 'G',
    keyLabel: '7',
    logicalKey: LogicalKeyboardKey.digit7,
    isMinor: false,
  ),
];

const List<ChordPadData> minorChords = [
  ChordPadData(
    id: 'Am',
    keyLabel: 'Q',
    logicalKey: LogicalKeyboardKey.keyQ,
    isMinor: true,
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
  ),
  ChordPadData(
    id: 'Dm',
    keyLabel: 'R',
    logicalKey: LogicalKeyboardKey.keyR,
    isMinor: true,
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
  ),
  ChordPadData(
    id: 'Gm',
    keyLabel: 'U',
    logicalKey: LogicalKeyboardKey.keyU,
    isMinor: true,
  ),
];

final Map<LogicalKeyboardKey, ChordPadData> chordByLogicalKey = {
  for (final chord in [...majorChords, ...minorChords]) chord.logicalKey: chord,
};
