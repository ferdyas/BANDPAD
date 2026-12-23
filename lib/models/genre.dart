/// Supported musical styles with dynamic mixer track labels (track_1..track_6).
enum MusicGenre {
  pop(
    displayName: 'Pop',
    folderName: 'pop',
    trackLabels: [
      'Drum',
      'Bass',
      'Piano',
      'Synth',
      'Electric Guitar',
      'Brass',
    ],
  ),
  reggae(
    displayName: 'Reggae',
    folderName: 'reggae',
    trackLabels: [
      'Drum',
      'Bass',
      'Gitar',
      'Organ',
      'Horns / Brass',
      'Perkusi (Conga)',
    ],
    unpitchedTrackIndices: {0, 5},
  ),
  akustik(
    displayName: 'Akustik',
    folderName: 'akustik',
    trackLabels: [
      'Kajon / Perkusi',
      'Bass Akustik',
      'Gitar Akustik',
      'Biola / Strings',
      'Piano Akustik',
      'Flute',
    ],
  ),
  orchestra(
    displayName: 'Orchestra',
    folderName: 'orchestra',
    trackLabels: [
      'Timpani / Perkusi',
      'Cello & Bass',
      'Piano / Harp',
      'Strings (Biola)',
      'Brass (Horn)',
      'Woodwinds (Flute)',
    ],
    unpitchedTrackIndices: {},
  );

  const MusicGenre({
    required this.displayName,
    required this.folderName,
    required this.trackLabels,
    this.unpitchedTrackIndices = const {0},
  });

  final String displayName;
  final String folderName;
  final List<String> trackLabels;
  final Set<int> unpitchedTrackIndices;

  bool isUnpitchedTrack(int trackIndex) =>
      unpitchedTrackIndices.contains(trackIndex);

  /// Asset path for pre-rendered `.ogg` stems.
  String trackAssetPath(int trackIndex, String chordId) {
    return 'assets/audio/$folderName/track_${trackIndex + 1}_$chordId.ogg';
  }
}
