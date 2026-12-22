/// Supported musical styles with dynamic mixer track labels (track_1..track_4).
enum MusicGenre {
  pop(
    displayName: 'Pop',
    folderName: 'pop',
    trackLabels: ['Drum', 'Bass', 'Piano', 'Synth'],
  ),
  reggae(
    displayName: 'Reggae',
    folderName: 'reggae',
    trackLabels: ['Drum', 'Bass', 'Gitar', 'Organ'],
  ),
  akustik(
    displayName: 'Akustik',
    folderName: 'akustik',
    trackLabels: [
      'Kajon / Perkusi',
      'Bass Akustik',
      'Gitar Akustik',
      'Biola / Strings',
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
    ],
  );

  const MusicGenre({
    required this.displayName,
    required this.folderName,
    required this.trackLabels,
  });

  final String displayName;
  final String folderName;
  final List<String> trackLabels;

  /// Asset path for pre-rendered `.ogg` stems.
  String trackAssetPath(int trackIndex, String chordId) {
    return 'assets/audio/$folderName/track_${trackIndex + 1}_$chordId.ogg';
  }
}
