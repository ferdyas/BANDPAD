import 'package:flutter/material.dart';

import '../models/genre.dart';

/// Compact 4-track mixer strip displaying genre-specific instrument names
/// with independent Mute toggles and Volume sliders (0.0 - 1.0).
class MixerPanel extends StatelessWidget {
  const MixerPanel({
    super.key,
    required this.genre,
    required this.volumes,
    required this.muted,
    required this.onVolumeChanged,
    required this.onMuteToggled,
  });

  final MusicGenre genre;
  final List<double> volumes;
  final List<bool> muted;
  final void Function(int trackIndex, double volume) onVolumeChanged;
  final void Function(int trackIndex) onMuteToggled;

  @override
  Widget build(BuildContext context) {
    final labels = genre.trackLabels;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
          Row(
            children: [
              const Icon(Icons.tune_rounded, size: 16, color: Color(0xFFFFD54F)),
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
          const SizedBox(height: 8),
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
                  Row(
                    children: [
                      Expanded(child: _buildChannelRow(0, labels[0])),
                      const SizedBox(width: 16),
                      Expanded(child: _buildChannelRow(1, labels[1])),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(child: _buildChannelRow(2, labels[2])),
                      const SizedBox(width: 16),
                      Expanded(child: _buildChannelRow(3, labels[3])),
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

  Widget _buildChannelRow(int index, String label) {
    final bool isMuted = muted[index];
    final double vol = volumes[index];
    return Row(
      children: [
        IconButton(
          key: Key('mute_track_$index'),
          tooltip: isMuted ? 'Unmute $label' : 'Mute $label',
          visualDensity: VisualDensity.compact,
          onPressed: () => onMuteToggled(index),
          icon: Icon(
            isMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
            size: 18,
            color: isMuted ? const Color(0xFFEF5350) : const Color(0xFFFFD54F),
          ),
        ),
        SizedBox(
          width: 120,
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
    );
  }
}
