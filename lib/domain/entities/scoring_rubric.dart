class ScoringCriterion {
  final String name;
  final String description; // one-line, injected into LLM prompt
  final double weight; // 0.0-1.0, all weights in a rubric sum to ~1.0

  const ScoringCriterion({
    required this.name,
    required this.description,
    required this.weight,
  });

  factory ScoringCriterion.fromJson(Map<String, dynamic> json) {
    return ScoringCriterion(
      name: json['name'] as String,
      description: json['description'] as String,
      weight: (json['weight'] as num).toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'description': description,
        'weight': weight,
      };

  ScoringCriterion copyWith({
    String? name,
    String? description,
    double? weight,
  }) {
    return ScoringCriterion(
      name: name ?? this.name,
      description: description ?? this.description,
      weight: weight ?? this.weight,
    );
  }
}

class ScoringRubric {
  final String id;
  final String name;
  final String description;
  final bool isBuiltIn;
  final List<ScoringCriterion> criteria;

  const ScoringRubric({
    required this.id,
    required this.name,
    required this.description,
    required this.isBuiltIn,
    required this.criteria,
  });

  factory ScoringRubric.fromJson(Map<String, dynamic> json) {
    return ScoringRubric(
      id: json['id'] as String,
      name: json['name'] as String,
      description: json['description'] as String,
      isBuiltIn: json['is_built_in'] as bool? ?? false,
      criteria: (json['criteria'] as List<dynamic>)
          .map((e) => ScoringCriterion.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'is_built_in': isBuiltIn,
        'criteria': criteria.map((c) => c.toJson()).toList(),
      };

  /// Returns a map of criterion name → weight for weighted score calculation.
  Map<String, double> get weightMap =>
      {for (final c in criteria) c.name: c.weight};
}
