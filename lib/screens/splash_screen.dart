import 'dart:async';

import 'package:flutter/material.dart';

import '../models/genre.dart';
import '../services/audio_controller.dart';
import '../widgets/gold_grid_background.dart';

/// Landscape-first BANDPAD loading screen tied to real `flutter_soloud`
/// preloading with a minimum 3-second display duration across all platforms.
class SplashScreen extends StatefulWidget {
  const SplashScreen({
    super.key,
    required this.audioEngine,
    required this.onReady,
    this.initialGenre = MusicGenre.pop,
    this.minDuration = const Duration(seconds: 3),
  });

  final MusicAudioEngine audioEngine;
  final MusicGenre initialGenre;
  final VoidCallback onReady;
  final Duration minDuration;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fadeController;
  late final Animation<double> _fadeAnimation;

  double _audioProgress = 0.0;
  double _displayProgress = 0.0;
  String _status = 'Loading audio stems & instruments...';
  bool _audioDone = false;

  Timer? _progressTimer;
  DateTime? _startedAt;

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeOut,
    );
    _fadeController.forward();
    _startPreload();
  }

  Future<void> _startPreload() async {
    _startedAt = DateTime.now();
    _progressTimer = Timer.periodic(const Duration(milliseconds: 60), (_) {
      if (!mounted || _startedAt == null) {
        return;
      }
      final double elapsedMs =
          DateTime.now().difference(_startedAt!).inMilliseconds.toDouble();
      final double minMs = widget.minDuration.inMilliseconds.toDouble();
      final double timeRatio = minMs > 0 ? (elapsedMs / minMs).clamp(0.0, 1.0) : 1.0;

      // Progress bar stays smooth over >=3s while never outrunning real preload.
      final double target = _audioDone ? timeRatio : timeRatio.clamp(0.0, _audioProgress);
      setState(() {
        _displayProgress = target.clamp(0.0, 1.0);
        if (_audioDone && timeRatio >= 1.0) {
          _status = 'Ready';
        }
      });
    });

    final Future<void> minDelay = Future<void>.delayed(widget.minDuration);
    final Future<void> preload = widget.audioEngine.init(
      widget.initialGenre,
      onProgress: (progress, status) {
        if (!mounted) {
          return;
        }
        setState(() {
          _audioProgress = progress.clamp(0.0, 1.0);
          _status = status;
        });
      },
    ).then((_) {
      _audioDone = true;
      _audioProgress = 1.0;
    });

    await Future.wait([preload, minDelay]);
    _progressTimer?.cancel();

    if (!mounted) {
      return;
    }
    setState(() {
      _displayProgress = 1.0;
      _status = 'Ready';
    });
    widget.onReady();
  }

  @override
  void dispose() {
    _progressTimer?.cancel();
    _fadeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF080808),
      body: GoldGridBackground(
        child: SafeArea(
          child: FadeTransition(
            opacity: _fadeAnimation,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 18),
              child: Column(
                children: [
                  Expanded(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 760),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            _buildLogo(),
                            const SizedBox(width: 40),
                            Expanded(child: _buildBrandAndProgress()),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'v0.0.1-beta',
                        style: TextStyle(
                          fontSize: 11,
                          color: Color(0xFF757575),
                        ),
                      ),
                      Text(
                        '  •  ',
                        style: TextStyle(
                          fontSize: 11,
                          color: Color(0xFF555555),
                        ),
                      ),
                      Text(
                        '© 2026 @yacchan',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFFBDBDBD),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLogo() {
    return Container(
      width: 148,
      height: 148,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(32),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFFFD54F).withValues(alpha: 0.3),
            blurRadius: 42,
            spreadRadius: 5,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(30),
        child: Image.asset(
          'assets/images/logo.png',
          fit: BoxFit.cover,
        ),
      ),
    );
  }

  Widget _buildBrandAndProgress() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'BAND',
              style: TextStyle(
                fontSize: 44,
                fontWeight: FontWeight.w900,
                letterSpacing: 3.5,
                color: Colors.white,
              ),
            ),
            ShaderMask(
              shaderCallback: (bounds) => const LinearGradient(
                colors: [Color(0xFFFFD54F), Color(0xFFFFA000)],
              ).createShader(bounds),
              child: const Text(
                'PAD',
                style: TextStyle(
                  fontSize: 44,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 3.5,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          'Live Chord & Multi-Genre Music Pad',
          style: TextStyle(
            fontSize: 14,
            letterSpacing: 0.4,
            color: Color(0xFFBDBDBD),
          ),
        ),
        const SizedBox(height: 24),
        Container(
          height: 9,
          decoration: BoxDecoration(
            color: const Color(0xFF1F1F1F),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: const Color(0xFFFFD54F).withValues(alpha: 0.22),
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: Align(
              alignment: Alignment.centerLeft,
              child: AnimatedFractionallySizedBox(
                duration: const Duration(milliseconds: 90),
                widthFactor: _displayProgress.clamp(0.02, 1.0),
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xFFFFD54F), Color(0xFFFFA000)],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          _status,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 12,
            color: Color(0xFFBDBDBD),
          ),
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xFF161616),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: const Color(0xFFFFD54F).withValues(alpha: 0.28),
            ),
          ),
          child: const Text(
            'POP  •  REGGAE  •  ACOUSTIC  •  ORCHESTRA',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
              color: Color(0xFFFFD54F),
            ),
          ),
        ),
      ],
    );
  }
}
