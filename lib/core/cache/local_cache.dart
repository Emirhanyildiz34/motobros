import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Çevrimdışı öncelikli (offline-first) hafif yerel önbellek ve senkron kuyruğu.
abstract final class LocalCache {
  static const _activeRideKey = 'motobros_active_ride_draft';
  static const _pendingRideLogsKey = 'motobros_pending_ride_logs';
  static const _cachedRideLogsKey = 'motobros_cached_ride_logs';

  static Future<void> saveActiveRideDraft(Map<String, dynamic>? draft) async {
    final prefs = await SharedPreferences.getInstance();
    if (draft == null) {
      await prefs.remove(_activeRideKey);
    } else {
      await prefs.setString(_activeRideKey, jsonEncode(draft));
    }
  }

  static Future<Map<String, dynamic>?> loadActiveRideDraft() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_activeRideKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return null;
    }
  }

  static Future<void> enqueuePendingRideLog(Map<String, dynamic> log) async {
    final prefs = await SharedPreferences.getInstance();
    final list = await loadPendingRideLogs();
    list.add(log);
    await prefs.setString(_pendingRideLogsKey, jsonEncode(list));
  }

  static Future<List<Map<String, dynamic>>> loadPendingRideLogs() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_pendingRideLogsKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> replacePendingRideLogs(
    List<Map<String, dynamic>> logs,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    if (logs.isEmpty) {
      await prefs.remove(_pendingRideLogsKey);
    } else {
      await prefs.setString(_pendingRideLogsKey, jsonEncode(logs));
    }
  }

  static Future<void> saveRideLogsCache(List<Map<String, dynamic>> logs) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_cachedRideLogsKey, jsonEncode(logs));
  }

  static Future<List<Map<String, dynamic>>> loadRideLogsCache() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_cachedRideLogsKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();
    } catch (_) {
      return [];
    }
  }
}
