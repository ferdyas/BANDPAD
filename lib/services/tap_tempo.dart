/// Computes rolling BPM from user tap timestamps.
class TapTempoCalculator {
  TapTempoCalculator({
    required this.minBpm,
    required this.maxBpm,
    this.resetTimeout = const Duration(milliseconds: 2000),
    this.maxTaps = 4,
  });

  final int minBpm;
  final int maxBpm;
  final Duration resetTimeout;
  final int maxTaps;

  final List<DateTime> _taps = [];

  void reset() => _taps.clear();

  /// Records a tap at [now] and returns the updated BPM, or `null` on the first tap.
  int? tap([DateTime? now]) {
    final DateTime ts = now ?? DateTime.now();
    if (_taps.isNotEmpty && ts.difference(_taps.last) > resetTimeout) {
      _taps.clear();
    }
    _taps.add(ts);
    if (_taps.length > maxTaps) {
      _taps.removeAt(0);
    }
    if (_taps.length < 2) {
      return null;
    }
    final int totalMs = _taps.last.difference(_taps.first).inMilliseconds;
    if (totalMs <= 0) {
      return null;
    }
    final double avgMs = totalMs / (_taps.length - 1);
    return (60000.0 / avgMs).round().clamp(minBpm, maxBpm);
  }
}
