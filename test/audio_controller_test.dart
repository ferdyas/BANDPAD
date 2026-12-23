import 'package:flutter_test/flutter_test.dart';
import 'package:music_key_app/models/genre.dart';
import 'package:music_key_app/services/audio_controller.dart';

void main() {
  group('MusicGenre.isUnpitchedTrack', () {
    test('has 6 trackLabels per genre and trackCount == 6', () {
      expect(AudioController.trackCount, 6);
      for (final genre in MusicGenre.values) {
        expect(genre.trackLabels.length, 6, reason: genre.name);
      }
    });

    test('marks unpitched percussion tracks for pop, reggae, and akustik', () {
      for (final genre in [MusicGenre.pop, MusicGenre.akustik]) {
        expect(genre.isUnpitchedTrack(0), isTrue, reason: '${genre.name} t0');
        for (int t = 1; t < 6; t++) {
          expect(genre.isUnpitchedTrack(t), isFalse, reason: '${genre.name} t$t');
        }
      }
      expect(MusicGenre.reggae.isUnpitchedTrack(0), isTrue);
      expect(MusicGenre.reggae.isUnpitchedTrack(5), isTrue);
      for (final t in [1, 2, 3, 4]) {
        expect(MusicGenre.reggae.isUnpitchedTrack(t), isFalse);
      }
    });

    test('treats all orchestra tracks including timpani as pitched', () {
      for (int t = 0; t < AudioController.trackCount; t++) {
        expect(MusicGenre.orchestra.isUnpitchedTrack(t), isFalse);
      }
    });
  });

  group('AudioController tempo & transpose decoupling', () {
    test('tempoScale reflects BPM and clamps to minBpm..maxBpm', () {
      final controller = AudioController();
      expect(controller.bpm, AudioController.defaultBpm);
      expect(controller.tempoScale, 1.0);

      controller.setBpm(60);
      expect(controller.bpm, 60);
      expect(controller.tempoScale, 0.5);

      controller.setBpm(180);
      expect(controller.bpm, 180);
      expect(controller.tempoScale, 1.5);

      controller.setBpm(30);
      expect(controller.bpm, AudioController.minBpm);
      expect(controller.tempoScale, 0.5);

      controller.setBpm(250);
      expect(controller.bpm, AudioController.maxBpm);
      expect(controller.tempoScale, 1.5);
    });

    test('transpose and BPM remain independent', () {
      final controller = AudioController();

      controller.setBpm(150);
      expect(controller.tempoScale, 1.25);

      controller.setTranspose(-5);
      expect(controller.tempoScale, 1.25);
      expect(controller.bpm, 150);

      controller.setTranspose(7);
      expect(controller.tempoScale, 1.25);

      controller.setBpm(90);
      expect(controller.tempoScale, 0.75);
      expect(controller.transposeSemitones, 7);
      expect(controller.pitchShiftForTrack(1), 7.0);
    });

    test('pitchShiftForTrack skips unpitched drum track except orchestra',
        () async {
      final controller = AudioController();

      expect(controller.isPitchShiftActive, isFalse);
      for (int t = 0; t < AudioController.trackCount; t++) {
        expect(controller.pitchShiftForTrack(t), 0.0);
      }

      controller.setTranspose(4);
      expect(controller.isPitchShiftActive, isTrue);
      expect(controller.pitchShiftForTrack(0), 0.0);
      expect(controller.pitchShiftForTrack(1), 4.0);
      expect(controller.pitchShiftForTrack(2), 4.0);
      expect(controller.pitchShiftForTrack(3), 4.0);

      await controller.setGenre(MusicGenre.orchestra);
      controller.setTranspose(-3);
      expect(controller.isPitchShiftActive, isTrue);
      for (int t = 0; t < AudioController.trackCount; t++) {
        expect(controller.pitchShiftForTrack(t), -3.0);
      }
    });
  });

  group('AudioController mixer solo, master volume, reverb, and reset', () {
    test('effectiveVolumeForTrack applies mute, solo, and masterVolume', () {
      final controller = AudioController();
      controller.setMasterVolume(0.5);
      expect(controller.masterVolume, 0.5);
      expect(controller.effectiveVolumeForTrack(0), closeTo(0.4, 1e-6));

      controller.setTrackMuted(0, true);
      expect(controller.effectiveVolumeForTrack(0), 0.0);

      controller.setTrackMuted(0, false);
      controller.setTrackSolo(2, true);
      expect(controller.effectiveVolumeForTrack(2), closeTo(0.4, 1e-6));
      expect(controller.effectiveVolumeForTrack(0), 0.0);
      expect(controller.effectiveVolumeForTrack(1), 0.0);
      expect(controller.effectiveVolumeForTrack(3), 0.0);

      // Muted + soloed still produces 0.0.
      controller.setTrackMuted(2, true);
      expect(controller.effectiveVolumeForTrack(2), 0.0);
    });

    test('setMasterVolume and setReverbWet clamp to 0.0..1.0', () {
      final controller = AudioController();
      controller.setMasterVolume(-0.3);
      expect(controller.masterVolume, 0.0);
      controller.setMasterVolume(1.7);
      expect(controller.masterVolume, 1.0);

      controller.setReverbWet(-0.2);
      expect(controller.reverbWet, 0.0);
      controller.setReverbWet(1.5);
      expect(controller.reverbWet, 1.0);
    });

    test('resetMixer restores volumes, mutes, solos, masterVolume, and reverbWet',
        () {
      final controller = AudioController();
      controller.setTrackVolume(1, 0.25);
      controller.setTrackMuted(0, true);
      controller.setTrackSolo(3, true);
      controller.setMasterVolume(0.4);
      controller.setReverbWet(0.8);

      controller.resetMixer();

      for (int t = 0; t < AudioController.trackCount; t++) {
        expect(controller.trackVolumes[t], 0.8);
        expect(controller.trackMuted[t], isFalse);
        expect(controller.trackSolo[t], isFalse);
      }
      expect(controller.masterVolume, 1.0);
      expect(controller.reverbWet, AudioController.defaultReverbWet);
    });
  });
}
