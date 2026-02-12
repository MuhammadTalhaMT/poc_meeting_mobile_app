import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:burj/core/utils/toast_helper.dart';
import 'package:burj/domain/entities/analysis_result.dart';
import 'package:burj/domain/entities/scoring_rubric.dart';
import 'package:burj/presentation/features/transcription/widgets/score_indicator.dart';
import 'package:burj/presentation/shared/app_theme.dart';
import 'package:burj/presentation/shared/widgets/glass_card.dart';

/// Structured analysis display with sections for score, sentiment, topics,
/// criteria breakdown, action items, and suggestions.
class AnalysisResultCard extends StatelessWidget {
  final AnalysisResult analysis;
  final ScoringRubric? rubric;

  const AnalysisResultCard({
    super.key,
    required this.analysis,
    this.rubric,
  });

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header with title and copy button
          Row(
            children: [
              const Icon(Icons.analytics, color: Colors.white, size: 24),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Analysis',
                  style: BurjTypography.title,
                ),
              ),
              IconButton(
                icon: Icon(Icons.copy, color: BurjColors.textHint, size: 20),
                onPressed: () => _copyAnalysis(context),
                tooltip: 'Copy',
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Score Header — Large score + sentiment badge
          _buildScoreHeader(),

          _buildDivider(),

          // Summary
          if (analysis.summary.isNotEmpty) ...[
            _buildSectionTitle('Summary'),
            const SizedBox(height: 8),
            Text(
              analysis.summary,
              style: BurjTypography.body.copyWith(
                color: BurjColors.textPrimary,
              ),
            ),
            _buildDivider(),
          ],

          // Key Topics
          if (analysis.topics.isNotEmpty) ...[
            _buildSectionTitle('Key Topics'),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: analysis.topics
                  .map((topic) => _buildTopicChip(topic))
                  .toList(),
            ),
            _buildDivider(),
          ],

          // Criteria Breakdown
          if (analysis.scores.isNotEmpty) ...[
            _buildSectionTitle('Criteria Breakdown'),
            const SizedBox(height: 12),
            ...analysis.scores.map(_buildCriterionRow),
          ],

          // Action Items
          if (analysis.actionItems.isNotEmpty) ...[
            _buildDivider(),
            _buildSectionTitle('Action Items'),
            const SizedBox(height: 10),
            ...analysis.actionItems.map(_buildBulletItem),
          ],

          // Suggestions
          if (analysis.suggestions.isNotEmpty) ...[
            _buildDivider(),
            _buildSectionTitle('Suggestions'),
            const SizedBox(height: 10),
            ...analysis.suggestions.map(_buildBulletItem),
          ],
        ],
      ),
    );
  }

  Widget _buildDivider() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Divider(
        color: Colors.white.withOpacity(0.08),
        height: 1,
      ),
    );
  }

  Widget _buildScoreHeader() {
    final hasRubric = rubric != null && rubric!.criteria.isNotEmpty;
    final weightedScore = hasRubric
        ? analysis.computeWeightedScore(rubric!.weightMap)
        : analysis.overallScore;
    final showUnweighted = hasRubric &&
        (weightedScore - analysis.overallScore).abs() > 0.05;

    return Row(
      children: [
        ScoreIndicator(score: weightedScore, size: 64),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                hasRubric ? 'Weighted Score' : 'Overall Score',
                style: BurjTypography.caption.copyWith(
                  color: BurjColors.textSecondary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${weightedScore.toStringAsFixed(1)} / 10',
                style: BurjTypography.headline,
              ),
              if (showUnweighted) ...[
                const SizedBox(height: 2),
                Text(
                  'Unweighted: ${analysis.overallScore.toStringAsFixed(1)}',
                  style: BurjTypography.small.copyWith(
                    color: BurjColors.textHint,
                  ),
                ),
              ],
            ],
          ),
        ),
        _buildSentimentBadge(analysis.sentiment),
      ],
    );
  }

  Widget _buildSentimentBadge(String sentiment) {
    Color color;
    IconData icon;
    switch (sentiment.toLowerCase()) {
      case 'positive':
        color = BurjColors.success;
        icon = Icons.sentiment_satisfied;
        break;
      case 'negative':
        color = BurjColors.error;
        icon = Icons.sentiment_dissatisfied;
        break;
      default:
        color = BurjColors.warning;
        icon = Icons.sentiment_neutral;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(BurjRadius.chip),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 16),
          const SizedBox(width: 4),
          Text(
            sentiment[0].toUpperCase() + sentiment.substring(1),
            style: BurjTypography.caption.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: BurjTypography.subtitle.copyWith(
        color: BurjColors.textSecondary,
        fontSize: 13,
        letterSpacing: 0.5,
      ),
    );
  }

  Widget _buildTopicChip(String topic) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: BurjColors.accentCyan.withOpacity(0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: BurjColors.accentCyan.withOpacity(0.25),
        ),
      ),
      child: Text(
        topic,
        style: BurjTypography.caption.copyWith(
          color: BurjColors.accentCyan,
        ),
      ),
    );
  }

  Widget _buildCriterionRow(CriterionScore criterion) {
    final scoreColor = criterion.score >= 8
        ? BurjColors.success
        : criterion.score >= 5
            ? BurjColors.warning
            : BurjColors.error;

    // Find weight for this criterion from rubric
    double? weight;
    if (rubric != null) {
      final w = rubric!.weightMap[criterion.name];
      if (w != null && w > 0) weight = w;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (weight != null) ...[
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: BurjColors.accentCyan.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '${(weight * 100).round()}%',
                    style: BurjTypography.small.copyWith(
                      color: BurjColors.accentCyan,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  criterion.name,
                  style: BurjTypography.subtitle.copyWith(
                    fontSize: 13,
                  ),
                ),
              ),
              Text(
                '${criterion.score}/10',
                style: BurjTypography.subtitle.copyWith(
                  color: scoreColor,
                  fontSize: 14,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Score bar
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: criterion.score / 10.0,
              backgroundColor: Colors.white.withOpacity(0.08),
              valueColor: AlwaysStoppedAnimation<Color>(scoreColor),
              minHeight: 6,
            ),
          ),
          if (criterion.reason != null && criterion.reason!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              criterion.reason!,
              style: BurjTypography.small.copyWith(
                color: BurjColors.textHint,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBulletItem(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 7),
            child: Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: BurjColors.accentCyan,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: BurjTypography.body.copyWith(
                color: BurjColors.textPrimary,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _copyAnalysis(BuildContext context) {
    final buffer = StringBuffer();
    buffer.writeln('Overall Score: ${analysis.overallScore.toStringAsFixed(1)}/10');
    buffer.writeln('Sentiment: ${analysis.sentiment}');
    if (analysis.summary.isNotEmpty) {
      buffer.writeln('\nSummary:\n${analysis.summary}');
    }
    if (analysis.topics.isNotEmpty) {
      buffer.writeln('\nTopics: ${analysis.topics.join(', ')}');
    }
    if (analysis.scores.isNotEmpty) {
      buffer.writeln('\nCriteria:');
      for (final s in analysis.scores) {
        buffer.writeln('  ${s.name}: ${s.score}/10${s.reason != null ? ' — ${s.reason}' : ''}');
      }
    }
    if (analysis.actionItems.isNotEmpty) {
      buffer.writeln('\nAction Items:');
      for (final item in analysis.actionItems) {
        buffer.writeln('  - $item');
      }
    }
    if (analysis.suggestions.isNotEmpty) {
      buffer.writeln('\nSuggestions:');
      for (final s in analysis.suggestions) {
        buffer.writeln('  - $s');
      }
    }

    Clipboard.setData(ClipboardData(text: buffer.toString()));
    ToastHelper.showSuccess(context, 'Analysis copied to clipboard');
  }
}
