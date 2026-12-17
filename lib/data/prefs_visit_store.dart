import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/visit.dart';
import 'visit_store.dart';

/// Fallback store backed by [SharedPreferences] (used on web targets where
/// `dart:io` files are unavailable).
class PrefsVisitStore implements VisitStore {
  static const String _storageKey = 'field_visits_v1';

  @override
  Future<List<Visit>> loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw == null || raw.trim().isEmpty) {
      return const <Visit>[];
    }

    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final items = decoded['visits'] as List<dynamic>? ?? const <dynamic>[];
      return items
          .map((item) => Visit.fromJson(item as Map<String, dynamic>))
          .toList(growable: false);
    } on FormatException {
      return const <Visit>[];
    }
  }

  @override
  Future<void> saveAll(List<Visit> visits) async {
    final prefs = await SharedPreferences.getInstance();
    final payload = jsonEncode(<String, dynamic>{
      'schemaVersion': 1,
      'visits': visits.map((visit) => visit.toJson()).toList(growable: false),
    });
    await prefs.setString(_storageKey, payload);
  }
}
