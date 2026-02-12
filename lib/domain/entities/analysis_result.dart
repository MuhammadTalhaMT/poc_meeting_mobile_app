import 'dart:convert';

class CriterionScore {
  final String name;
  final int score; // 1-10
  final String? reason;

  const CriterionScore({
    required this.name,
    required this.score,
    this.reason,
  });

  factory CriterionScore.fromJson(Map<String, dynamic> json) {
    return CriterionScore(
      name: json['name'] as String? ?? '',
      score: (json['score'] as num?)?.toInt() ?? 0,
      reason: json['reason'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'score': score,
        if (reason != null) 'reason': reason,
      };
}

class AnalysisResult {
  final String sentiment; // "positive", "neutral", "negative"
  final List<String> topics;
  final String summary;
  final List<String> actionItems;
  final List<String> suggestions;
  final List<CriterionScore> scores;
  final double overallScore; // computed client-side from weighted scores
  final String? rubricId;

  const AnalysisResult({
    required this.sentiment,
    required this.topics,
    required this.summary,
    required this.actionItems,
    required this.suggestions,
    required this.scores,
    required this.overallScore,
    this.rubricId,
  });

  /// Permissive JSON factory — missing fields get defaults.
  factory AnalysisResult.fromJson(Map<String, dynamic> json) {
    final scores = (json['scores'] as List<dynamic>?)
            ?.map((e) => CriterionScore.fromJson(e as Map<String, dynamic>))
            .toList() ??
        [];

    // Compute overall score as simple average of criterion scores
    final overallScore = scores.isEmpty
        ? 0.0
        : scores.fold<double>(0, (sum, s) => sum + s.score) / scores.length;

    return AnalysisResult(
      sentiment: json['sentiment'] as String? ?? 'neutral',
      topics: _toStringList(json['topics']),
      summary: json['summary'] as String? ?? '',
      actionItems: _toStringList(json['action_items']),
      suggestions: _toStringList(json['suggestions']),
      scores: scores,
      overallScore: overallScore,
      rubricId: json['rubric_id'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'sentiment': sentiment,
        'topics': topics,
        'summary': summary,
        'action_items': actionItems,
        'suggestions': suggestions,
        'scores': scores.map((s) => s.toJson()).toList(),
        if (rubricId != null) 'rubric_id': rubricId,
      };

  /// 3-strategy cascade parser:
  /// 1. Direct JSON decode
  /// 2. Extract {...} block
  /// 3. Fix common LLM JSON issues (single quotes, trailing commas)
  static AnalysisResult? tryParse(String raw) {
    // Strategy 1: direct decode
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return AnalysisResult.fromJson(decoded);
      }
    } catch (_) {}

    // Strategy 2: extract first {...} block
    final jsonMatch = RegExp(r'\{[\s\S]*\}').firstMatch(raw);
    if (jsonMatch != null) {
      final extracted = jsonMatch.group(0)!;
      try {
        final decoded = jsonDecode(extracted);
        if (decoded is Map<String, dynamic>) {
          return AnalysisResult.fromJson(decoded);
        }
      } catch (_) {}

      // Strategy 3: fix common LLM issues on extracted block
      try {
        var fixed = extracted;
        // Replace single quotes with double quotes (but not apostrophes in words)
        fixed = fixed.replaceAllMapped(
          RegExp(r"(?<=[\[{,:\s])'|'(?=[\]},:;\s])"),
          (m) => '"',
        );
        // Remove trailing commas before } or ]
        fixed = fixed.replaceAll(RegExp(r',\s*([}\]])'), r'$1');
        final decoded = jsonDecode(fixed);
        if (decoded is Map<String, dynamic>) {
          return AnalysisResult.fromJson(decoded);
        }
      } catch (_) {}
    }

    return null;
  }

  /// Compute overall score using rubric weights.
  double computeWeightedScore(Map<String, double> weights) {
    if (scores.isEmpty) return 0.0;
    double totalWeight = 0;
    double weightedSum = 0;
    for (final s in scores) {
      final w = weights[s.name] ?? 0.0;
      weightedSum += s.score * w;
      totalWeight += w;
    }
    if (totalWeight == 0) return overallScore;
    return weightedSum / totalWeight;
  }

  static List<String> _toStringList(dynamic value) {
    if (value is List) {
      return value.map((e) => e.toString()).toList();
    }
    return [];
  }
}
