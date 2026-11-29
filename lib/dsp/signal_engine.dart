import 'dart:math' as math;

class SignalResult {
  const SignalResult({required this.rms, required this.peakHz, required this.peakAmplitude, required this.spectrum, required this.severity, required this.label, required this.thd, required this.diagnosis});
  final double rms, peakHz, peakAmplitude, thd, severity;
  final String diagnosis;
  final List<double> spectrum;
  final String label;
}

class SignalEngine {
  static double rms(List<double> samples) {
    if (samples.isEmpty) return 0;
    final sum = samples.fold<double>(0, (a, b) => a + b * b);
    return math.sqrt(sum / samples.length);
  }

  static List<double> fftMagnitude(List<double> input) {
    final n = input.length;
    if (n < 2 || (n & (n - 1)) != 0) return const [];
    final real = List<double>.from(input);
    final imag = List<double>.filled(n, 0);
    var j = 0;
    for (var i = 1; i < n; i++) {
      var bit = n >> 1;
      while ((j & bit) != 0) { j ^= bit; bit >>= 1; }
      j ^= bit;
      if (i < j) {
        final t = real[i]; real[i] = real[j]; real[j] = t;
      }
    }
    for (var len = 2; len <= n; len <<= 1) {
      final angle = -2 * math.pi / len;
      final wr0 = math.cos(angle), wi0 = math.sin(angle);
      for (var start = 0; start < n; start += len) {
        var wr = 1.0, wi = 0.0;
        for (var k = 0; k < len ~/ 2; k++) {
          final even = start + k, odd = even + len ~/ 2;
          final tr = wr * real[odd] - wi * imag[odd];
          final ti = wr * imag[odd] + wi * real[odd];
          real[odd] = real[even] - tr; imag[odd] = imag[even] - ti;
          real[even] += tr; imag[even] += ti;
          final next = wr * wr0 - wi * wi0;
          wi = wr * wi0 + wi * wr0; wr = next;
        }
      }
    }
    return List<double>.generate(n ~/ 2, (i) => math.sqrt(real[i] * real[i] + imag[i] * imag[i]) / n);
  }

  static SignalResult analyze(List<double> samples, {double sampleRate = 16000, double baselineRms = .12}) {
    if (samples.length < 8) {
      return SignalResult(rms: 0, peakHz: 0, peakAmplitude: 0, spectrum: const [], severity: 0, label: 'Insufficient sample', thd: 0, diagnosis: 'Capture a longer, stable sample before interpreting this machine.');
    }
    var size = 1;
    while (size * 2 <= samples.length && size < 2048) { size <<= 1; }
    final windowed = List<double>.generate(size, (i) {
      final hann = .5 * (1 - math.cos(2 * math.pi * i / (size - 1)));
      return samples[i] * hann;
    });
    final spectrum = fftMagnitude(windowed);
    var peakIndex = 1;
    for (var i = 2; i < spectrum.length; i++) {
      if (spectrum[i] > spectrum[peakIndex]) peakIndex = i;
    }
    final peak = spectrum.isEmpty ? 0.0 : spectrum[peakIndex];
    final peakHz = peakIndex * sampleRate / size;
    final fundamentalPower = peak * peak;
    var harmonicPower = 0.0;
    for (var harmonic = 2; harmonic <= 5; harmonic++) {
      final index = peakIndex * harmonic;
      if (index < spectrum.length) harmonicPower += spectrum[index] * spectrum[index];
    }
    final thd = fundamentalPower == 0 ? 0.0 : math.sqrt(harmonicPower / fundamentalPower);
    final measuredRms = rms(samples);
    final ratio = baselineRms <= 0 ? 1.0 : measuredRms / baselineRms;
    final severity = ((ratio - 1) / 2.0 * 100 + thd * 35).clamp(0, 100).toDouble();
    final label = severity >= 70 ? 'Critical review' : severity >= 35 ? 'Early wear' : 'Within baseline';
    final diagnosis = thd >= .65
        ? 'Elevated harmonic content: inspect coupling alignment, belt condition and mounting after safe isolation.'
        : peakHz >= 300
            ? 'High-frequency energy: review bearing lubrication, seals and housing condition with a technician.'
            : severity >= 70
                ? 'Vibration is well above the saved baseline: inspect mounting, load and the rotating assembly.'
                : severity >= 35
                    ? 'Trend is rising: repeat the test at the same load and inspect fasteners, lubrication and belt tension.'
                    : 'No strong anomaly in this sample. Continue routine checks and compare repeat readings with baseline.';
    return SignalResult(rms: measuredRms, peakHz: peakHz, peakAmplitude: peak, spectrum: spectrum, severity: severity, label: label, thd: thd, diagnosis: diagnosis);
  }

  static List<double> simulated({int count = 1024, double frequency = 50, double noise = .06, int seed = 7}) {
    final random = math.Random(seed);
    return List<double>.generate(count, (i) {
      final t = i / count;
      return .42 * math.sin(2 * math.pi * frequency * t) +
          .13 * math.sin(2 * math.pi * frequency * 2 * t) +
          .05 * math.sin(2 * math.pi * frequency * 3 * t) +
          (random.nextDouble() - .5) * noise;
    });
  }
}
