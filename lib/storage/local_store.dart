import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/machine.dart';

class LocalStore {
  static const _machinesKey = 'mashinepulse.machines.v1';
  static const _logsKey = 'mashinepulse.logs.v1';
  Future<List<Machine>> loadMachines() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_machinesKey);
    if (raw == null) {
      await saveMachines(starterMachines);
      return starterMachines;
    }
    try {
      return (jsonDecode(raw) as List).map((e) => Machine.fromJson(Map<String, dynamic>.from(e as Map))).toList();
    } catch (_) {
      return starterMachines;
    }
  }
  Future<void> saveMachines(List<Machine> machines) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_machinesKey, jsonEncode(machines.map((m) => m.toJson()).toList()));
  }
  Future<List<Map<String, dynamic>>> loadLogs() async {
    final prefs = await SharedPreferences.getInstance();
    try { return (jsonDecode(prefs.getString(_logsKey) ?? '[]') as List).map((e) => Map<String, dynamic>.from(e as Map)).toList(); }
    catch (_) { return []; }
  }
  Future<void> clearLogs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_logsKey);
  }
  Future<void> addLog(Map<String, dynamic> log) async {
    final logs = await loadLogs();
    logs.insert(0, log);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_logsKey, jsonEncode(logs.take(300).toList()));
  }
}
