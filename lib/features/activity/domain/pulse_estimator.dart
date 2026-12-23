import 'dart:math';

/// Works out a pulse from how the brightness of a fingertip changes over the
/// camera light. Pure.
///
/// Gives a number only when the beat is clear: a wrong pulse is worse than
/// none.
class PulseEstimator {
  final _samples = <({double t, double v})>[];

  static const minimum = 40, maximum = 200;

  /// Seconds needed for a steady answer.
  static const seconds = 20;
  static const _rate = 30;

  /// The regularity, from 0 to 1, below which there is no clear beat.
  static const _clear = .5;

  void add(Duration at, double brightness) =>
      _samples.add((t: at.inMicroseconds / 1e6, v: brightness));

  void clear() => _samples.clear();

  double get covered =>
      _samples.length < 2 ? 0 : _samples.last.t - _samples.first.t;

  /// Beats a minute, or null if it cannot tell.
  int? estimate() {
    if (covered < 8) return null;
    // The camera's timing wobbles, so read the signal at an even rate. The
    // first second is the light settling.
    final start = _samples.first.t + 1;
    final n = ((_samples.last.t - start) * _rate).floor();
    final even = List<double>.filled(n, 0);
    var j = 0;
    for (var i = 0; i < n; i++) {
      final t = start + i / _rate;
      while (j < _samples.length - 2 && _samples[j + 1].t < t) {
        j++;
      }
      final a = _samples[j], b = _samples[j + 1];
      final part = b.t == a.t ? 0.0 : ((t - a.t) / (b.t - a.t)).clamp(0, 1);
      even[i] = a.v + (b.v - a.v) * part;
    }
    // Remove the slow drift of pressure and light, then the fastest noise.
    final slow = _smooth(even, _rate);
    final signal = _smooth(
      [for (var i = 0; i < n; i++) even[i] - slow[i]],
      _rate ~/ 10,
    );
    final power = signal.fold<double>(0, (s, v) => s + v * v);
    if (power / n < 1e-5) return null; // flat: no finger, or no blood flow

    double alike(int lag) {
      var sum = 0.0, a = 0.0, b = 0.0;
      for (var i = 0; i + lag < n; i++) {
        sum += signal[i] * signal[i + lag];
        a += signal[i] * signal[i];
        b += signal[i + lag] * signal[i + lag];
      }
      return a == 0 || b == 0 ? 0 : sum / sqrt(a * b);
    }

    final low = _rate * 60 ~/ maximum, high = _rate * 60 ~/ minimum;
    final scores = [for (var lag = 0; lag <= high + 1; lag++) alike(lag)];
    var best = -1;
    for (var lag = low; lag <= high; lag++) {
      final peak =
          scores[lag] >= scores[lag - 1] && scores[lag] >= scores[lag + 1];
      if (peak && (best < 0 || scores[lag] > scores[best])) best = lag;
    }
    if (best < 0 || scores[best] < _clear) return null;
    // Two beats also look like a repeat; prefer the shortest clear one.
    for (var lag = low; lag < best; lag++) {
      final peak =
          scores[lag] >= scores[lag - 1] && scores[lag] >= scores[lag + 1];
      if (peak && scores[lag] > scores[best] * .85) {
        best = lag;
        break;
      }
    }
    // Between two readings lies a better answer than either.
    final l = scores[best - 1], c = scores[best], r = scores[best + 1];
    final bend = l - 2 * c + r;
    final exact = best + (bend == 0 ? 0 : .5 * (l - r) / bend);
    final bpm = (60 * _rate / exact).round();
    return bpm < minimum || bpm > maximum ? null : bpm;
  }

  static List<double> _smooth(List<double> x, int width) {
    final half = max(1, width ~/ 2);
    final sums = List<double>.filled(x.length + 1, 0);
    for (var i = 0; i < x.length; i++) {
      sums[i + 1] = sums[i] + x[i];
    }
    return [
      for (var i = 0; i < x.length; i++)
        (sums[min(x.length, i + half + 1)] - sums[max(0, i - half)]) /
            (min(x.length, i + half + 1) - max(0, i - half)),
    ];
  }
}
