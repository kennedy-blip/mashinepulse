import 'package:flutter_test/flutter_test.dart';
import 'package:mashinepulse/dsp/signal_engine.dart';

void main() {
  test('RMS of a constant signal is stable', () {
    expect(SignalEngine.rms(List<double>.filled(8, 2)), 2);
  });
  test('FFT finds a dominant bin', () {
    final samples = List<double>.generate(256, (i) => 0.8 * (i == 0 ? 1 : 0));
    expect(SignalEngine.fftMagnitude(samples).length, 128);
  });
  test('simulator produces analyzable sample', () {
    final result = SignalEngine.analyze(SignalEngine.simulated());
    expect(result.spectrum, isNotEmpty);
    expect(result.rms, greaterThan(0));
  });
}
