# MashinePulse

**Offline Acoustic & Vibration Condition Monitoring OS** — a Flutter/Dart field workspace for rural mills, pumps, chillers and workshop motors.

## Included
- Pure Dart radix-2 FFT, RMS, harmonic indicator and trend severity screening.
- Five-second Android accelerometer or PCM microphone capture; synthetic signal generator for web/desktop.
- Offline machine fleet, baseline signatures and inspection history using SharedPreferences.
- Fault investigation playbooks for alignment, belt slip, bearing wear and pump cavitation.
- Lead Technician / Machine Operator role switch, three visual themes and responsive navigation.
- GitHub Actions builds WebAssembly Flutter Web and a release Android APK.

## Run locally
```bash
flutter create --platforms=web,android --project-name mashinepulse .
flutter pub get
flutter run
```

## Build
```bash
flutter analyze
flutter test
flutter build web --release --wasm
flutter build apk --release
```

## Vercel
Import this repository into Vercel. The root `vercel.json` invokes `scripts/build_web.sh`, which installs stable Flutter if needed, generates the web platform scaffold, fetches dependencies and builds `build/web` with Wasm.

## Android APK
Push a version tag to publish a GitHub Release:
```bash
git tag v1.0.0
git push origin v1.0.0
```
The APK is also uploaded as a workflow artifact on normal successful builds. Download the latest release from the in-app Android APK entry.

## Field measurement notes
The web build uses the simulator. Android vibration capture uses the phone accelerometer; audio capture uses the microphone PCM stream. Phone sensors are not calibrated industrial accelerometers. Sampling rate, mounting, orientation, motor load and sensor bandwidth affect measurements. Compare repeatable readings against a known healthy baseline on the same device and mounting point. Severity is a heuristic screening indicator, not a diagnosis or safety certification. Isolate machinery using site procedures before inspection and involve a qualified technician for critical findings.
