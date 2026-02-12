import 'package:burj/domain/entities/analysis_result.dart';

/// Accumulates per-chunk [AnalysisResult] objects and merges them into one
/// aggregate result suitable for display.
///
/// - **Scores**: weighted average per criterion by chunk word count
/// - **Topics**: union, case-insensitive dedup, limit 10
/// - **Action items / Suggestions**: concatenate, exact-match dedup, limit 10
/// - **Summary**: join chunk summaries (truncate if >500 chars)
/// - **Sentiment**: word-count-weighted majority vote
class MergedAnalysisResult {
  final List<_ChunkEntry> _entries = [];

  int get chunksProcessed => _entries.length;

  /// Add a chunk's parsed analysis result along with its text (for word count).
  void addChunkResult(
      int chunkIndex, AnalysisResult result, String chunkText) {
    _entries.add(_ChunkEntry(
      chunkIndex: chunkIndex,
      result: result,
      wordCount: chunkText.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length,
    ));
  }

  /// Produce a single merged [AnalysisResult] from all accumulated chunks.
  AnalysisResult toAnalysisResult() {
    if (_entries.isEmpty) {
      return const AnalysisResult(
        sentiment: 'neutral',
        topics: [],
        summary: '',
        actionItems: [],
        suggestions: [],
        scores: [],
        overallScore: 0,
      );
    }

    // Single chunk — return as-is
    if (_entries.length == 1) return _entries.first.result;

    return AnalysisResult(
      sentiment: _mergedSentiment(),
      topics: _mergedTopics(),
      summary: _mergedSummary(),
      actionItems: _mergedList((r) => r.actionItems, 10),
      suggestions: _mergedList((r) => r.suggestions, 10),
      scores: _mergedScores(),
      overallScore: _mergedOverallScore(),
      rubricId: _entries.first.result.rubricId,
    );
  }

  /// Word-count-weighted majority vote for sentiment.
  String _mergedSentiment() {
    final weightMap = <String, int>{};
    for (final e in _entries) {
      weightMap[e.result.sentiment] =
          (weightMap[e.result.sentiment] ?? 0) + e.wordCount;
    }
    return weightMap.entries
        .reduce((a, b) => a.value >= b.value ? a : b)
        .key;
  }

  /// Union of topics, case-insensitive dedup, limit 10.
  List<String> _mergedTopics() {
    final seen = <String>{};
    final result = <String>[];
    for (final e in _entries) {
      for (final topic in e.result.topics) {
        final key = topic.toLowerCase().trim();
        if (seen.add(key)) {
          result.add(topic);
          if (result.length >= 10) return result;
        }
      }
    }
    return result;
  }

  /// Join chunk summaries, truncate to 500 chars.
  String _mergedSummary() {
    final parts = _entries
        .where((e) => e.result.summary.isNotEmpty)
        .map((e) => e.result.summary)
        .toList();
    var joined = parts.join(' ');
    if (joined.length > 500) {
      joined = '${joined.substring(0, 497)}...';
    }
    return joined;
  }

  /// Concatenate + exact-match dedup for list fields (action items, suggestions).
  List<String> _mergedList(
      List<String> Function(AnalysisResult) extractor, int limit) {
    final seen = <String>{};
    final result = <String>[];
    for (final e in _entries) {
      for (final item in extractor(e.result)) {
        if (seen.add(item)) {
          result.add(item);
          if (result.length >= limit) return result;
        }
      }
    }
    return result;
  }

  /// Weighted average per criterion by word count.
  List<CriterionScore> _mergedScores() {
    // Collect all criterion names in order of first appearance
    final criteriaNames = <String>[];
    final criteriaNameSet = <String>{};
    for (final e in _entries) {
      for (final s in e.result.scores) {
        if (criteriaNameSet.add(s.name)) {
          criteriaNames.add(s.name);
        }
      }
    }

    final result = <CriterionScore>[];
    for (final name in criteriaNames) {
      double weightedSum = 0;
      int totalWeight = 0;
      String? lastReason;

      for (final e in _entries) {
        final score = e.result.scores
            .where((s) => s.name == name)
            .firstOrNull;
        if (score != null) {
          weightedSum += score.score * e.wordCount;
          totalWeight += e.wordCount;
          if (score.reason != null) lastReason = score.reason;
        }
      }

      if (totalWeight > 0) {
        result.add(CriterionScore(
          name: name,
          score: (weightedSum / totalWeight).round(),
          reason: lastReason,
        ));
      }
    }

    return result;
  }

  double _mergedOverallScore() {
    final scores = _mergedScores();
    if (scores.isEmpty) return 0;
    return scores.fold<double>(0, (sum, s) => sum + s.score) / scores.length;
  }
}

class _ChunkEntry {
  final int chunkIndex;
  final AnalysisResult result;
  final int wordCount;

  const _ChunkEntry({
    required this.chunkIndex,
    required this.result,
    required this.wordCount,
  });
}
