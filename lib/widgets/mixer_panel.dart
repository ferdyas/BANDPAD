import 'package:flutter/material.dart';

import '../models/genre.dart';

/// Compact 6-track mixer strip displaying genre-specific instrument names
/// with Mute, Solo, Volume sliders, Master Volume, Reverb, and Reset controls.
class MixerPanel extends StatelessWidget {
  const MixerPanel({
    super.key,
    required this.genre,
    required this.volumes,
    required this.muted,
    required this.solo,
    required this.masterVolume,
    required this.reverbWet,
    required this.onVolumeChanged,
    required this.onMuteToggled,
    required this.onSoloToggled,
    required this.onMasterVolumeChanged,
    required this.onReverbWetChanged,
    required this.onResetMixer,
  });

  final MusicGenre genre;
  final List<double> volumes;
  final List<bool> muted;
  final List<bool> solo;
  final double masterVolume;
  final double reverbWet;
  final void Function(int trackIndex, double volume) onVolumeChanged;
  final void Function(int trackIndex) onMuteToggled;
  final void Function(int trackIndex) onSoloToggled;
  final void Function(double volume) onMasterVolumeChanged;
  final void Function(double wet) onReverbWetChanged;
  final VoidCallback onResetMixer;

  @override
  Widget build(BuildContext context) {
    final labels = genre.trackLabels;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF141414),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFFFFD54F).withValues(alpha: 0.16),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 6,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.tune_rounded,
                    size: 16,
                    color: Color(0xFFFFD54F),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Mixer Instrumen — ${genre.displayName}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                runSpacing: 4,
                children: [
                  _buildCompactKnob(
                    key: const Key('master_volume_slider'),
                    label: 'Master',
                    value: masterVolume,
                    onChanged: onMasterVolumeChanged,
                  ),
                  _buildCompactKnob(
                    key: const Key('reverb_slider'),
                    label: 'Reverb',
                    value: reverbWet,
                    onChanged: onReverbWetChanged,
                  ),
                  TextButton.icon(
                    key: const Key('reset_mixer_button'),
                    onPressed: onResetMixer,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      foregroundColor: const Color(0xFFFFD54F),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    icon: const Icon(Icons.restart_alt_rounded, size: 15),
                    label: const Text('Reset', style: TextStyle(fontSize: 11)),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          LayoutBuilder(
            builder: (context, constraints) {
              final bool twoColumn = constraints.maxWidth >= 600;
              if (!twoColumn) {
                return Column(
                  children: [
                    for (int i = 0; i < labels.length; i++)
                      _buildChannelRow(i, labels[i]),
                  ],
                );
              }
              return Column(
                children: [
                  for (int i = 0; i < labels.length; i += 2)
                    Row(
                      children: [
                        Expanded(child: _buildChannelRow(i, labels[i])),
                        const SizedBox(width: 16),
                        if (i + 1 < labels.length)
                          Expanded(
                            child: _buildChannelRow(i + 1, labels[i + 1]),
                          )
                        else
                          const Spacer(),
                      ],
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildCompactKnob({
    required Key key,
    required String label,
    required double value,
    required void Function(double) onChanged,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$label ${(value * 100).round()}%',
          style: const TextStyle(fontSize: 11, color: Colors.white70),
        ),
        SizedBox(
          width: 72,
          child: SliderTheme(
            data: const SliderThemeData(
              trackHeight: 2.5,
              thumbShape: RoundSliderThumbShape(enabledThumbRadius: 6),
              overlayShape: RoundSliderOverlayShape(overlayRadius: 12),
            ),
            child: Slider(
              key: key,
              value: value,
              min: 0.0,
              max: 1.0,
              activeColor: const Color(0xFFFFD54F),
              inactiveColor: Colors.white12,
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildChannelRow(int index, String label) {
    final bool isMuted = muted[index];
    final bool isSolo = solo[index];
    final double vol = volumes[index];
    return SizedBox(
      height: 32,
      child: Row(
        children: [
        IconButton(
          key: Key('mute_track_$index'),
          tooltip: isMuted ? 'Unmute $label' : 'Mute $label',
          visualDensity: VisualDensity.compact,
          onPressed: () => onMuteToggled(index),
          icon: Icon(
            isMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
            size: 17,
            color: isMuted ? const Color(0xFFEF5350) : const Color(0xFFFFD54F),
          ),
        ),
        InkWell(
          key: Key('solo_track_$index'),
          onTap: () => onSoloToggled(index),
          borderRadius: BorderRadius.circular(5),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: isSolo ? const Color(0xFFFFD54F) : const Color(0xFF222222),
              borderRadius: BorderRadius.circular(5),
              border: Border.all(
                color: isSolo ? const Color(0xFFFFF8E1) : Colors.white12,
              ),
            ),
            child: Text(
              'S',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: isSolo ? const Color(0xFF0D0D0D) : Colors.white60,
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        SizedBox(
          width: 112,
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: isMuted ? Colors.white38 : Colors.white,
            ),
          ),
        ),
        Expanded(
          child: SliderTheme(
            data: const SliderThemeData(
              trackHeight: 3,
              thumbShape: RoundSliderThumbShape(enabledThumbRadius: 7),
              overlayShape: RoundSliderOverlayShape(overlayRadius: 14),
            ),
            child: Slider(
              key: Key('volume_track_$index'),
              value: vol,
              min: 0.0,
              max: 1.0,
              activeColor:
                  isMuted ? Colors.white24 : const Color(0xFFFFD54F),
              inactiveColor: Colors.white12,
              onChanged: (value) => onVolumeChanged(index, value),
            ),
          ),
        ),
        SizedBox(
          width: 34,
          child: Text(
            '${(vol * 100).round()}%',
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: 11, color: Colors.white60),
          ),
        ),
      ],
      ),
    );
  }
}
