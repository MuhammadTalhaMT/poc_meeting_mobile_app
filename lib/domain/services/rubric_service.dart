import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:burj/domain/entities/scoring_rubric.dart';
import 'package:burj/domain/entities/rubric_presets.dart';

/// Manages scoring rubrics: built-in presets + custom user rubrics.
/// Persists custom rubrics and selected rubric ID via SharedPreferences.
class RubricService {
  static const String _keyCustomRubrics = 'custom_rubrics';
  static const String _keySelectedRubricId = 'selected_rubric_id';
  static const String defaultRubricId = 'general';

  List<ScoringRubric>? _cachedCustomRubrics;

  /// Get all rubrics (built-in + custom).
  Future<List<ScoringRubric>> getAllRubrics() async {
    final custom = await _loadCustomRubrics();
    return [...RubricPresets.all, ...custom];
  }

  /// Get a rubric by ID (searches built-in first, then custom).
  Future<ScoringRubric?> getRubricById(String id) async {
    // Check built-in presets first
    final builtIn = RubricPresets.getById(id);
    if (builtIn != null) return builtIn;

    // Check custom rubrics
    final custom = await _loadCustomRubrics();
    for (final rubric in custom) {
      if (rubric.id == id) return rubric;
    }
    return null;
  }

  /// Save a custom rubric (creates or updates by ID).
  Future<void> saveCustomRubric(ScoringRubric rubric) async {
    final custom = await _loadCustomRubrics();
    final index = custom.indexWhere((r) => r.id == rubric.id);
    if (index >= 0) {
      custom[index] = rubric;
    } else {
      custom.add(rubric);
    }
    await _saveCustomRubrics(custom);
  }

  /// Delete a custom rubric by ID. Cannot delete built-in rubrics.
  Future<bool> deleteCustomRubric(String id) async {
    if (RubricPresets.getById(id) != null) return false;

    final custom = await _loadCustomRubrics();
    final removed = custom.removeWhere((r) => r.id == id);
    await _saveCustomRubrics(custom);

    // If the deleted rubric was selected, reset to default
    final selectedId = await getSelectedRubricId();
    if (selectedId == id) {
      await setSelectedRubricId(defaultRubricId);
    }
    return true;
  }

  /// Get the currently selected rubric ID.
  Future<String> getSelectedRubricId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keySelectedRubricId) ?? defaultRubricId;
  }

  /// Set the selected rubric ID.
  Future<void> setSelectedRubricId(String id) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keySelectedRubricId, id);
  }

  /// Get the currently selected rubric.
  Future<ScoringRubric> getSelectedRubric() async {
    final id = await getSelectedRubricId();
    final rubric = await getRubricById(id);
    // Fallback to general if selected rubric was deleted
    return rubric ?? RubricPresets.general;
  }

  Future<List<ScoringRubric>> _loadCustomRubrics() async {
    if (_cachedCustomRubrics != null) return _cachedCustomRubrics!;

    final prefs = await SharedPreferences.getInstance();
    final jsonStr = prefs.getString(_keyCustomRubrics);
    if (jsonStr == null || jsonStr.isEmpty) {
      _cachedCustomRubrics = [];
      return _cachedCustomRubrics!;
    }

    try {
      final list = jsonDecode(jsonStr) as List<dynamic>;
      _cachedCustomRubrics = list
          .map((e) => ScoringRubric.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      _cachedCustomRubrics = [];
    }
    return _cachedCustomRubrics!;
  }

  Future<void> _saveCustomRubrics(List<ScoringRubric> rubrics) async {
    _cachedCustomRubrics = rubrics;
    final prefs = await SharedPreferences.getInstance();
    final jsonStr = jsonEncode(rubrics.map((r) => r.toJson()).toList());
    await prefs.setString(_keyCustomRubrics, jsonStr);
  }
}
