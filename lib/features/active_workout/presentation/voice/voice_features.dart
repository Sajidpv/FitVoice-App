import 'dart:math';
import 'dart:typed_data';

/// Turns short pieces of speech into shapes that can be compared, so a
/// command can be recognised by how the user says it. Pure.
///
/// Classic speech features (12 cepstral values and how they change, 100
/// times a second), normalised so loudness and microphone matter less.
class SpeechShape {
  SpeechShape._(this.frames, this.values);

  factory SpeechShape.stored(Float32List values) =>
      SpeechShape._(values.length ~/ size, values);

  factory SpeechShape.of(Float32List audio) {
    final minimum = _window + _hop * 8;
    final x = Float64List(max(audio.length, minimum));
    for (var i = audio.length - 1; i > 0; i--) {
      x[i] = audio[i] - .97 * audio[i - 1];
    }
    if (audio.isNotEmpty) x[0] = audio[0];

    final frames = (x.length - _window) ~/ _hop + 1;
    final out = Float32List(frames * size);
    final re = Float64List(_fft), im = Float64List(_fft);
    final bands = Float64List(_bands);
    for (var f = 0; f < frames; f++) {
      re.fillRange(0, _fft, 0);
      im.fillRange(0, _fft, 0);
      for (var i = 0; i < _window; i++) {
        re[i] = x[f * _hop + i] * _hamming[i];
      }
      _transform(re, im);
      for (var b = 0; b < _bands; b++) {
        var sum = 0.0;
        final filter = _filters[b];
        for (var i = 0; i < filter.weights.length; i++) {
          final k = filter.start + i;
          sum += (re[k] * re[k] + im[k] * im[k]) * filter.weights[i];
        }
        bands[b] = log(sum + 1e-6);
      }
      for (var c = 0; c < _half; c++) {
        var sum = 0.0;
        for (var b = 0; b < _bands; b++) {
          sum += bands[b] * _cosines[c * _bands + b];
        }
        out[f * size + c] = sum;
      }
    }
    for (var c = 0; c < _half; c++) {
      var mean = 0.0, spread = 0.0;
      for (var f = 0; f < frames; f++) {
        mean += out[f * size + c] / frames;
      }
      for (var f = 0; f < frames; f++) {
        spread += pow(out[f * size + c] - mean, 2) / frames;
      }
      final scale = sqrt(spread) + 1e-3;
      for (var f = 0; f < frames; f++) {
        out[f * size + c] = (out[f * size + c] - mean) / scale;
      }
    }
    // Movement: the slope across two frames each way.
    double at(int f, int c) => out[f * size + c];
    for (var f = 0; f < frames; f++) {
      for (var c = 0; c < _half; c++) {
        final slope = f == 0
            ? (at(1, c) - at(0, c)) / 2
            : f == frames - 1
                ? (at(f, c) - at(f - 1, c)) / 2
                : (at(f + 1, c) - at(f - 1, c)) / 4;
        out[f * size + _half + c] = slope * 1.5;
      }
    }
    return SpeechShape._(frames, out);
  }

  /// Values per frame.
  static const size = 24;
  static const _half = 12;
  static const _window = 400, _hop = 160, _fft = 512, _bands = 26;

  final int frames;
  final Float32List values;

  /// How differently two pieces were said: about 0.6 for the same words by
  /// the same person, and 0.75 or more otherwise. Stretches time to fit.
  double distance(SpeechShape other) {
    final a = this, b = other;
    if (a.frames > 2.2 * b.frames || b.frames > 2.2 * a.frames) return 9;
    var previous = Float64List(b.frames + 1)
      ..fillRange(0, b.frames + 1, 1e9)
      ..[0] = 0;
    var row = Float64List(b.frames + 1);
    for (var i = 0; i < a.frames; i++) {
      row[0] = 1e9;
      for (var j = 0; j < b.frames; j++) {
        var sum = 0.0;
        for (var k = 0; k < size; k++) {
          final d = a.values[i * size + k] - b.values[j * size + k];
          sum += d * d;
        }
        final cost = sqrt(sum / size);
        row[j + 1] = min(
          previous[j] + 2 * cost,
          min(previous[j + 1], row[j]) + cost,
        );
      }
      final swap = previous;
      previous = row;
      row = swap;
    }
    return previous[b.frames] / (a.frames + b.frames);
  }

  static final _hamming = Float64List.fromList([
    for (var i = 0; i < _window; i++)
      .54 - .46 * cos(2 * pi * i / (_window - 1)),
  ]);

  static final _cosines = Float64List.fromList([
    for (var c = 1; c <= _half; c++)
      for (var b = 0; b < _bands; b++)
        sqrt(2 / _bands) * cos(pi * c * (b + .5) / _bands),
  ]);

  static final _filters = () {
    double mel(double hz) => 2595 * log(1 + hz / 700) / ln10;
    double hertz(double mel) => 700 * (pow(10, mel / 2595) - 1).toDouble();
    final low = mel(80), high = mel(7600);
    final edges = [
      for (var i = 0; i < _bands + 2; i++)
        ((_fft + 1) *
                hertz(low + (high - low) * i / (_bands + 1)) /
                16000)
            .floor(),
    ];
    return [
      for (var b = 0; b < _bands; b++)
        (
          start: edges[b],
          weights: [
            for (var k = edges[b]; k < edges[b + 1]; k++)
              (k - edges[b]) / max(1, edges[b + 1] - edges[b]),
            for (var k = edges[b + 1]; k < edges[b + 2]; k++)
              (edges[b + 2] - k) / max(1, edges[b + 2] - edges[b + 1]),
          ],
        ),
    ];
  }();

  /// In-place FFT; the length is a power of two.
  static void _transform(Float64List re, Float64List im) {
    final n = re.length;
    for (var i = 1, j = 0; i < n; i++) {
      var bit = n >> 1;
      for (; j & bit != 0; bit >>= 1) {
        j ^= bit;
      }
      j ^= bit;
      if (i < j) {
        final r = re[i], m = im[i];
        re[i] = re[j];
        im[i] = im[j];
        re[j] = r;
        im[j] = m;
      }
    }
    for (var length = 2; length <= n; length <<= 1) {
      final angle = -2 * pi / length;
      final stepRe = cos(angle), stepIm = sin(angle);
      for (var i = 0; i < n; i += length) {
        var wRe = 1.0, wIm = 0.0;
        for (var k = i; k < i + length ~/ 2; k++) {
          final o = k + length ~/ 2;
          final r = re[o] * wRe - im[o] * wIm;
          final m = re[o] * wIm + im[o] * wRe;
          re[o] = re[k] - r;
          im[o] = im[k] - m;
          re[k] += r;
          im[k] += m;
          final next = wRe * stepRe - wIm * stepIm;
          wIm = wRe * stepIm + wIm * stepRe;
          wRe = next;
        }
      }
    }
  }
}

/// [speech] with soft, fan-like noise [decibels] below it, so a voice taught
/// in a quiet room is still known in a noisier one.
Float32List withNoise(Float32List speech, double decibels, Random random) {
  var loud = 0.0;
  var count = 0;
  for (final v in speech) {
    if (v.abs() > .02) {
      loud += v * v;
      count++;
    }
  }
  if (count == 0) return speech;
  final noise = Float64List(speech.length);
  // Paul Kellet's filter: white noise in, roughly equal energy per octave out.
  var a = 0.0, b = 0.0, c = 0.0, power = 0.0;
  for (var i = 0; i < noise.length; i++) {
    final white = random.nextDouble() * 2 - 1;
    a = .99765 * a + white * .0990460;
    b = .96300 * b + white * .2965164;
    c = .57000 * c + white * 1.0526913;
    noise[i] = a + b + c + white * .1848;
    power += noise[i] * noise[i];
  }
  final scale = sqrt(loud / count) /
      sqrt(power / noise.length) /
      pow(10, decibels / 20);
  return Float32List.fromList([
    for (var i = 0; i < speech.length; i++) speech[i] + noise[i] * scale,
  ]);
}

/// [speech] as it arrives from across a room: with the walls answering.
Float32List inRoom(Float32List speech, Random random) {
  const length = 3200;
  final echo = Float64List(length);
  var power = 0.0;
  for (var i = 0; i < length; i++) {
    echo[i] = (random.nextDouble() * 2 - 1) * exp(-6.9 * i / 6400);
    power += echo[i] * echo[i];
  }
  final scale = .85 / sqrt(power);
  final out = Float32List.fromList(speech);
  for (var i = 0; i < speech.length; i++) {
    final v = speech[i] * scale;
    if (v.abs() < 1e-4) continue;
    final end = min(length, speech.length - i);
    for (var j = 1; j < end; j++) {
      out[i + j] += v * echo[j];
    }
  }
  return out;
}
