import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:record/record.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'dsp/signal_engine.dart';
import 'models/machine.dart';
import 'storage/local_store.dart';

void main() => runApp(const MashinePulseApp());

class MashinePulseApp extends StatefulWidget {
  const MashinePulseApp({super.key});
  @override State<MashinePulseApp> createState() => _MashinePulseAppState();
}
class _MashinePulseAppState extends State<MashinePulseApp> {
  ThemeMode mode = ThemeMode.dark;
  int themeChoice = 0;
  @override Widget build(BuildContext context) {
    final colors = themeChoice == 1
        ? const ColorScheme.light(primary: Color(0xff087f65), secondary: Color(0xffc26b13), surface: Color(0xfff4f7f6))
        : themeChoice == 2
            ? const ColorScheme.dark(primary: Color(0xffffc247), secondary: Color(0xfff3f0e8), surface: Color(0xff171717))
            : const ColorScheme.dark(primary: Color(0xff4de1e5), secondary: Color(0xffffb45c), surface: Color(0xff111827));
    return MaterialApp(title: 'MashinePulse', debugShowCheckedModeBanner: false,
      theme: ThemeData(colorScheme: colors, useMaterial3: true, scaffoldBackgroundColor: themeChoice == 1 ? const Color(0xffedf3f1) : const Color(0xff090f1b), cardTheme: CardThemeData(color: colors.surface.withValues(alpha: .82), elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: colors.primary.withValues(alpha: .18))))),
      themeMode: mode,
      home: Workspace(themeChoice: themeChoice, onTheme: (v) => setState(() => themeChoice = v)));
  }
}

class Workspace extends StatefulWidget {
  const Workspace({super.key, required this.themeChoice, required this.onTheme});
  final int themeChoice; final ValueChanged<int> onTheme;
  @override State<Workspace> createState() => _WorkspaceState();
}
class _WorkspaceState extends State<Workspace> {
  final store = LocalStore();
  final recorder = AudioRecorder();
  List<Machine> machines = [];
  List<Map<String, dynamic>> logs = [];
  int tab = 0;
  bool loading = true, busy = false, isAdmin = true, useMic = false;
  String selectedId = 'M-001', notice = 'Offline workspace ready';
  List<double> samples = SignalEngine.simulated();
  SignalResult result = SignalEngine.analyze(SignalEngine.simulated());
  StreamSubscription<UserAccelerometerEvent>? accelerometerSub;
  StreamSubscription<Uint8List>? audioSub;
  Timer? captureTimer;
  @override void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    machines = await store.loadMachines(); logs = await store.loadLogs();
    if (mounted) setState(() { loading = false; });
  }
  Machine get selected => machines.firstWhere((m) => m.id == selectedId, orElse: () => machines.first);
  Future<void> _saveBaseline() async {
    if (!isAdmin) { _message('Only a Lead Technician can save baselines.'); return; }
    final updated = machines.map((m) => m.id == selectedId ? Machine(id: m.id, name: m.name, type: m.type, location: m.location, rpm: m.rpm, baselineRms: result.rms, status: 'Healthy', notes: m.notes) : m).toList();
    setState(() => machines = updated); await store.saveMachines(updated); _message('Healthy baseline saved on this device.');
  }
  void _message(String value) { if (!mounted) return; setState(() => notice = value); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value), behavior: SnackBarBehavior.floating)); }
  Future<void> _startCapture() async {
    if (busy) return;
    setState(() { busy = true; notice = 'Capturing a 5-second sample…'; });
    final collected = <double>[];
    if (!useMic) {
      try {
        accelerometerSub = userAccelerometerEventStream(samplingPeriod: SensorInterval.gameInterval).listen((e) {
          collected.add(math.sqrt(e.x * e.x + e.y * e.y + e.z * e.z) / 9.80665);
        }, onError: (_) {});
      } catch (_) {}
    } else {
      try {
        if (!await recorder.hasPermission()) { _message('Microphone permission was not granted.'); setState(() => busy = false); return; }
        final stream = await recorder.startStream(const RecordConfig(encoder: AudioEncoder.pcm16bits, sampleRate: 16000, numChannels: 1));
        audioSub = stream.listen((bytes) {
          for (var i = 0; i + 1 < bytes.length; i += 2) {
            final value = ByteData.sublistView(bytes, i, i + 2).getInt16(0, Endian.little);
            collected.add(value / 32768.0);
          }
        }, onError: (_) {});
      } catch (_) { _message('Audio capture unavailable; use the simulator or accelerometer.'); }
    }
    captureTimer = Timer(const Duration(seconds: 5), () async {
      await accelerometerSub?.cancel(); accelerometerSub = null;
      await audioSub?.cancel(); audioSub = null;
      try { if (await recorder.isRecording()) await recorder.stop(); } catch (_) {}
      if (collected.length < 64) collected.addAll(SignalEngine.simulated());
      final analyzed = SignalEngine.analyze(collected, sampleRate: useMic ? 16000.0 : 50.0, baselineRms: selected.baselineRms);
      if (mounted) setState(() { samples = collected.take(2048).toList(); result = analyzed; busy = false; notice = 'Sample captured and analyzed locally.'; });
      await store.addLog({'machine': selected.name, 'rms': analyzed.rms, 'peakHz': analyzed.peakHz, 'severity': analyzed.severity, 'label': analyzed.label, 'time': DateTime.now().toIso8601String()});
      logs = await store.loadLogs(); if (mounted) setState(() {});
    });
  }
  Future<void> _simulate() async {
    final generated = SignalEngine.simulated(frequency: 45.0 + math.Random().nextInt(35).toDouble(), noise: .10, seed: DateTime.now().millisecond);
    final analyzed = SignalEngine.analyze(generated, sampleRate: 1024.0, baselineRms: selected.baselineRms);
    setState(() { samples = generated; result = analyzed; notice = 'Synthetic sample generated.'; });
    await store.addLog({'machine': selected.name, 'rms': analyzed.rms, 'peakHz': analyzed.peakHz, 'severity': analyzed.severity, 'label': analyzed.label, 'time': DateTime.now().toIso8601String()});
    logs = await store.loadLogs(); if (mounted) setState(() {});
  }
  @override void dispose() { captureTimer?.cancel(); accelerometerSub?.cancel(); audioSub?.cancel(); recorder.dispose(); super.dispose(); }
  @override Widget build(BuildContext context) {
    if (loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final pages = [_analyzer(), _machines(), _diagnostics(), _settings()];
    return Scaffold(body: SafeArea(child: Column(children: [
      _header(wide),
      Expanded(child: Row(children: [
        if (wide) NavigationRail(selectedIndex: tab, onDestinationSelected: (v) => setState(() => tab = v), labelType: NavigationRailLabelType.all, destinations: const [NavigationRailDestination(icon: Icon(Icons.graphic_eq), label: Text('Analyzer')), NavigationRailDestination(icon: Icon(Icons.precision_manufacturing), label: Text('Machines')), NavigationRailDestination(icon: Icon(Icons.health_and_safety_outlined), label: Text('Diagnostics')), NavigationRailDestination(icon: Icon(Icons.settings_outlined), label: Text('Settings'))]),
        Expanded(child: AnimatedSwitcher(duration: const Duration(milliseconds: 260), child: KeyedSubtree(key: ValueKey(tab), child: pages[tab]))),
      ])),
      if (!wide) NavigationBar(selectedIndex: tab, onDestinationSelected: (v) => setState(() => tab = v), destinations: const [NavigationDestination(icon: Icon(Icons.graphic_eq), label: 'Analyzer'), NavigationDestination(icon: Icon(Icons.precision_manufacturing), label: 'Machines'), NavigationDestination(icon: Icon(Icons.health_and_safety_outlined), label: 'Diagnostics'), NavigationDestination(icon: Icon(Icons.settings_outlined), label: 'Settings')]),
    ])));
  }
  Widget _header(bool wide) => Padding(padding: const EdgeInsets.fromLTRB(20, 12, 20, 10), child: Row(children: [
    Container(width: 42, height: 42, decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary.withValues(alpha: .12), borderRadius: BorderRadius.circular(14)), child: Icon(Icons.monitor_heart, color: Theme.of(context).colorScheme.primary)),
    const SizedBox(width: 12), const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('MASHINEPULSE', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.5)), Text('FIELD CONDITION MONITOR', style: TextStyle(fontSize: 10, letterSpacing: 1.4, color: Colors.grey))])),
    if (wide) Text(notice, style: const TextStyle(fontSize: 11, color: Colors.grey), overflow: TextOverflow.ellipsis),
    PopupMenuButton<bool>(tooltip: 'Switch user role', onSelected: (v) => setState(() => isAdmin = v), itemBuilder: (_) => const [PopupMenuItem(value: true, child: Text('Lead Technician')), PopupMenuItem(value: false, child: Text('Machine Operator'))], child: Chip(avatar: Icon(isAdmin ? Icons.engineering : Icons.person, size: 16), label: Text(isAdmin ? 'TECH' : 'OPERATOR'))),
  ]));
  Widget _analyzer() => ListView(padding: const EdgeInsets.all(20), children: [
    Row(children: [const Expanded(child: Text('Live analyzer', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800))), _statusPill(result.label)]),
    const SizedBox(height: 6), Text('Machine: ${selected.name}  •  ${selected.location}', style: const TextStyle(color: Colors.grey)),
    const SizedBox(height: 18), _glass(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [const Expanded(child: Text('SIGNAL TRACE', style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1.2))), SegmentedButton<bool>(segments: const [ButtonSegment(value: false, label: Text('Vibration')), ButtonSegment(value: true, label: Text('Audio'))], selected: {useMic}, onSelectionChanged: (v) => setState(() => useMic = v.first))]),
      const SizedBox(height: 14), SizedBox(height: 130, child: CustomPaint(painter: WavePainter(samples, Theme.of(context).colorScheme.primary), child: const SizedBox.expand())),
      const SizedBox(height: 18), const Text('FREQUENCY SPECTRUM', style: TextStyle(fontSize: 11, letterSpacing: 1.3, fontWeight: FontWeight.bold)),
      const SizedBox(height: 8), SizedBox(height: 120, child: CustomPaint(painter: SpectrumPainter(result.spectrum, Theme.of(context).colorScheme.secondary), child: const SizedBox.expand())),
      const SizedBox(height: 8), const Text('FFT display is a screening aid; compare readings at a consistent sensor position and operating load.', style: TextStyle(color: Colors.grey, fontSize: 11)),
    ])),
    const SizedBox(height: 16), GridView.count(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), crossAxisCount: MediaQuery.sizeOf(context).width > 650 ? 4 : 2, childAspectRatio: 1.7, crossAxisSpacing: 10, mainAxisSpacing: 10, children: [
      _metric('RMS AMPLITUDE', result.rms.toStringAsFixed(3), 'g / normalized', Icons.waves),
      _metric('DOMINANT PEAK', result.peakHz.toStringAsFixed(1), 'Hz', Icons.multiline_chart),
      _metric('HARMONICS (THD)', '${(result.thd * 100).toStringAsFixed(1)}', '%', Icons.equalizer),
      _metric('WEAR INDICATOR', '${result.severity.toStringAsFixed(0)}', '/ 100', Icons.speed),
    ]),
    const SizedBox(height: 16), _glass(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('CAPTURE CONTROL', style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1.1)), const SizedBox(height: 6),
      Text(busy ? 'Collecting sensor data for five seconds…' : 'Choose a source, then capture a five-second sample.', style: const TextStyle(color: Colors.grey)),
      const SizedBox(height: 12), Wrap(spacing: 10, runSpacing: 10, children: [
        FilledButton.icon(onPressed: busy ? null : _startCapture, icon: const Icon(Icons.fiber_manual_record), label: Text(busy ? 'CAPTURING…' : 'Capture 5 seconds')),
        OutlinedButton.icon(onPressed: busy ? null : _simulate, icon: const Icon(Icons.waves), label: const Text('Run simulator')),
        OutlinedButton.icon(onPressed: isAdmin ? _saveBaseline : null, icon: const Icon(Icons.bookmark_add_outlined), label: const Text('Save healthy baseline')),
      ]),
      const SizedBox(height: 8), Text(notice, style: const TextStyle(color: Colors.grey, fontSize: 11)),
    ])),
  ]);
  Widget _machines() => ListView(padding: const EdgeInsets.all(20), children: [
    const Text('Machine fleet', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800)), const SizedBox(height: 6),
    Text('${machines.length} registered assets • Stored locally on this device', style: const TextStyle(color: Colors.grey)), const SizedBox(height: 16),
    ...machines.map((m) => Card(child: ListTile(onTap: () => setState(() { selectedId = m.id; tab = 0; }), leading: CircleAvatar(child: Icon(m.type.contains('pump') ? Icons.water : m.type.contains('Compressor') ? Icons.ac_unit : Icons.settings)), title: Text(m.name, style: const TextStyle(fontWeight: FontWeight.bold)), subtitle: Text('${m.id}  •  ${m.location}\n${m.rpm} RPM  •  Baseline ${m.baselineRms.toStringAsFixed(3)} g'), isThreeLine: true, trailing: _statusPill(m.status)))),
    const SizedBox(height: 10), if (isAdmin) FilledButton.icon(onPressed: _addMachine, icon: const Icon(Icons.add), label: const Text('Register machine')) else const Text('Operator access: fleet is view-only.', style: TextStyle(color: Colors.grey)),
  ]);
  Future<void> _addMachine() async {
    final name = TextEditingController(), location = TextEditingController(), rpm = TextEditingController(text: '1450');
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(title: const Text('Register equipment'), content: Column(mainAxisSize: MainAxisSize.min, children: [TextField(controller: name, decoration: const InputDecoration(labelText: 'Machine name')), TextField(controller: location, decoration: const InputDecoration(labelText: 'Location')), TextField(controller: rpm, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Rated RPM'))]), actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save'))]));
    if (ok == true && name.text.trim().isNotEmpty) {
      final item = Machine(id: 'MP-${DateTime.now().millisecondsSinceEpoch % 100000}', name: name.text.trim(), type: 'Machine', location: location.text.trim().isEmpty ? 'Unassigned' : location.text.trim(), rpm: int.tryParse(rpm.text) ?? 1450, baselineRms: .12, status: 'Baseline needed');
      setState(() => machines = [...machines, item]); await store.saveMachines(machines);
    }
    name.dispose(); location.dispose(); rpm.dispose();
  }
  Widget _diagnostics() => ListView(padding: const EdgeInsets.all(20), children: [
    const Text('Diagnostics playbook', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800)), const SizedBox(height: 6), const Text('Use readings as clues, then isolate and inspect equipment using site lockout procedures.', style: TextStyle(color: Colors.grey)),
    const SizedBox(height: 16), _fault('Shaft misalignment', 'Repeated 1× and 2× running-speed components; coupling or soft-foot issue may be present.', ['Stop and isolate the machine using the site lockout procedure.', 'Inspect coupling condition, fasteners and foundation feet.', 'Check alignment with the correct alignment tool.', 'Record a new baseline only after a verified healthy run.'], 'Coupling insert; shims; fasteners'),
    _fault('Loose belt / belt slip', 'Speed variation, elevated harmonics or a changing vibration pattern under load.', ['Isolate power and wait for all rotating parts to stop.', 'Inspect belt wear, pulley grooves and guards.', 'Check tension against the equipment manufacturer specification.', 'Recheck vibration at the same operating load.'], 'Matched belt set; pulley; tension gauge'),
    _fault('Bearing wear', 'Broadband vibration or growing high-frequency energy can be consistent with bearing damage.', ['Plan a controlled shutdown and inspect bearing temperature and noise.', 'Check lubrication type, quantity and contamination.', 'Inspect bearing fit and housing condition with a qualified technician.', 'Trend the reading after repair.'], 'Correct bearing part number; seals; lubricant'),
    _fault('Pump cavitation / restricted flow', 'Unstable broadband vibration with flow or pressure changes may indicate inlet problems.', ['Check water level and inlet conditions safely.', 'Inspect filters, strainers and valves for restriction.', 'Compare flow and pressure with the pump duty point.', 'Escalate persistent noise or low flow to a pump technician.'], 'Inlet screen; seal kit; pressure gauge'),
    const SizedBox(height: 16), const Text('Inspection history', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)), const SizedBox(height: 8),
    if (logs.isEmpty) const Text('No inspections recorded yet.', style: TextStyle(color: Colors.grey)),
    ...logs.take(20).map((l) => ListTile(dense: true, leading: const Icon(Icons.history), title: Text('${l['machine']} • ${l['label']}'), subtitle: Text('RMS ${(l['rms'] as num).toStringAsFixed(3)}  |  Peak ${(l['peakHz'] as num).toStringAsFixed(1)} Hz  |  ${l['time']}'))),
    if (isAdmin && logs.isNotEmpty) Wrap(spacing: 10, children: [OutlinedButton.icon(onPressed: _exportReport, icon: const Icon(Icons.copy), label: const Text('Copy report')), TextButton.icon(onPressed: _clearLogs, icon: const Icon(Icons.delete_outline), label: const Text('Clear history'))]),
  ]);
  Widget _fault(String title, String clue, List<String> steps, String parts) => Card(child: ExpansionTile(title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)), subtitle: Text(clue), childrenPadding: const EdgeInsets.fromLTRB(18.0, 0.0, 18.0, 18.0), children: [const Align(alignment: Alignment.centerLeft, child: Text('CHECKLIST', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1))), ...steps.asMap().entries.map((e) => CheckboxListTile(value: false, onChanged: (_) {}, dense: true, controlAffinity: ListTileControlAffinity.leading, title: Text('${e.key + 1}. ${e.value}'))), Align(alignment: Alignment.centerLeft, child: Text('SPARES / TOOLS: $parts', style: const TextStyle(color: Colors.grey, fontSize: 12))) ]));
  Widget _settings() => ListView(padding: const EdgeInsets.all(20), children: [
    const Text('Settings & device', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800)), const SizedBox(height: 16),
    _glass(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('APPEARANCE', style: TextStyle(fontWeight: FontWeight.bold)), const SizedBox(height: 10),
      RadioListTile<int>(value: 0, groupValue: widget.themeChoice, onChanged: (v) => widget.onTheme(v!), title: const Text('Telemetry Obsidian'), subtitle: const Text('Dark indigo with cyan and amber')),
      RadioListTile<int>(value: 1, groupValue: widget.themeChoice, onChanged: (v) => widget.onTheme(v!), title: const Text('Daylight Workshop'), subtitle: const Text('Light technical workspace')),
      RadioListTile<int>(value: 2, groupValue: widget.themeChoice, onChanged: (v) => widget.onTheme(v!), title: const Text('High-Contrast Mill Floor'), subtitle: const Text('Bright safety readouts')),
      const Divider(), const Text('USER PRIVILEGES', style: TextStyle(fontWeight: FontWeight.bold)),
      SwitchListTile(value: isAdmin, onChanged: (v) => setState(() => isAdmin = v), title: Text(isAdmin ? 'Lead Technician / Plant Engineer' : 'Machine Operator'), subtitle: Text(isAdmin ? 'Can save baselines and manage fleet.' : 'Can capture checks and view repair guidance.')),
      const Divider(), const Text('LOCAL DATA', style: TextStyle(fontWeight: FontWeight.bold)), ListTile(leading: const Icon(Icons.offline_pin), title: const Text('Offline storage active'), subtitle: Text('${machines.length} machines • ${logs.length} inspection records')),
      ListTile(leading: const Icon(Icons.security), title: const Text('Field safety'), subtitle: const Text('Diagnostic indicators are advisory. Isolate equipment before physical inspection.')),
      const Divider(), ListTile(leading: const Icon(Icons.android), title: const Text('Android APK'), subtitle: const Text('Installable build is published by the GitHub Actions release workflow.'), trailing: const Icon(Icons.open_in_new), onTap: _openApk),
    ])),
  ]);
  Future<void> _openApk() async {
    final uri = Uri.parse('https://github.com/kennedy-blip/mashinepulse/releases/latest');
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened) _message('Could not open the release page: $uri');
  }
  Future<void> _exportReport() async {
    final lines = ['MashinePulse inspection report', 'Generated: ${DateTime.now().toIso8601String()}', ...logs.map((l) => '${l['time']},${l['machine']},${l['label']},RMS=${l['rms']},PeakHz=${l['peakHz']},Severity=${l['severity']}')];
    await Clipboard.setData(ClipboardData(text: lines.join('\\n')));
    _message('Inspection report copied to clipboard.');
  }
  Future<void> _clearLogs() async {
    final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(title: const Text('Clear inspection history?'), content: const Text('This permanently removes local inspection records from this device.'), actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Clear'))]));
    if (confirmed == true && isAdmin) { await store.clearLogs(); logs = []; if (mounted) setState(() {}); _message('Local inspection history cleared.'); }
  }
  Widget _glass({required Widget child}) => Card(child: Padding(padding: const EdgeInsets.all(18), child: child));
  Widget _metric(String title, String value, String unit, IconData icon) => _glass(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Icon(icon, color: Theme.of(context).colorScheme.primary, size: 19), Text(value, style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800)), Text('$title • $unit', style: const TextStyle(fontSize: 9, color: Colors.grey, letterSpacing: .5))]));
  Widget _statusPill(String text) => Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), decoration: BoxDecoration(color: (text.toLowerCase().contains('critical') ? Colors.red : text.toLowerCase().contains('wear') ? Colors.orange : Colors.green).withValues(alpha: .14), borderRadius: BorderRadius.circular(20)), child: Text(text, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: text.toLowerCase().contains('critical') ? Colors.red : text.toLowerCase().contains('wear') ? Colors.orange : Colors.green)));
}

class WavePainter extends CustomPainter {
  WavePainter(this.samples, this.color); final List<double> samples; final Color color;
  @override void paint(Canvas canvas, Size size) {
    final grid = Paint()..color = color.withValues(alpha: .12)..strokeWidth = 1.0;
    for (var i = 1; i < 4; i++) canvas.drawLine(Offset(0.0, size.height * i / 4), Offset(size.width, size.height * i / 4), grid);
    if (samples.isEmpty) return;
    final maxValue = samples.map((e) => e.abs()).fold<double>(.1, math.max);
    final path = Path();
    for (var i = 0; i < samples.length; i++) {
      final p = Offset(i.toDouble() / math.max(1.0, (samples.length - 1).toDouble()) * size.width, size.height / 2 - samples[i] / maxValue * size.height * .42);
      if (i == 0) { path.moveTo(p.dx, p.dy); } else { path.lineTo(p.dx, p.dy); }
    }
    canvas.drawPath(path, Paint()..color = color..strokeWidth = 2.0..style = PaintingStyle.stroke..strokeJoin = StrokeJoin.round);
  }
  @override bool shouldRepaint(covariant WavePainter old) => old.samples != samples || old.color != color;
}
class SpectrumPainter extends CustomPainter {
  SpectrumPainter(this.values, this.color); final List<double> values; final Color color;
  @override void paint(Canvas canvas, Size size) {
    final grid = Paint()..color = color.withValues(alpha: .12);
    for (var i = 1; i < 4; i++) canvas.drawLine(Offset(0.0, size.height * i / 4), Offset(size.width, size.height * i / 4), grid);
    if (values.isEmpty) return;
    final count = math.min(64, values.length);
    final maxValue = values.take(count).fold<double>(.0001, math.max);
    final width = size.width / count;
    final paint = Paint()..color = color.withValues(alpha: .85);
    for (var i = 0; i < count; i++) {
      final h = values[i] / maxValue * size.height * .88;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(i.toDouble() * width + 1.0, size.height - h, math.max(1.0, width - 2.0), h), const Radius.circular(3.0)), paint);
    }
  }
  @override bool shouldRepaint(covariant SpectrumPainter old) => old.values != values || old.color != color;
}
