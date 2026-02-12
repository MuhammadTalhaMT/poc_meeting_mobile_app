import 'package:flutter/material.dart';
import 'package:burj/domain/entities/analysis_result.dart';
import 'package:burj/presentation/features/transcription/widgets/pulse_card.dart';
import 'package:burj/presentation/shared/app_theme.dart';

/// Full-screen split-panel view shown during pipeline processing.
///
/// Matches the mockup design: header with on-device badge, file info,
/// progress bar, controls, and a side-by-side transcript + AI insights layout.
class LiveAnalysisPanel extends StatefulWidget {
  final String? fileName;
  final String phase;
  final double progress;
  final List<String> transcriptSegments;
  final String partialText;
  final String? pulseSentiment;
  final String? pulseTopic;
  final int? pulseQuality;
  final List<String> observations;
  final AnalysisResult? analysisResult;
  final VoidCallback? onCancel;
  final VoidCallback? onStopAndAnalyze;

  const LiveAnalysisPanel({
    super.key,
    this.fileName,
    required this.phase,
    required this.progress,
    required this.transcriptSegments,
    required this.partialText,
    this.pulseSentiment,
    this.pulseTopic,
    this.pulseQuality,
    this.observations = const [],
    this.analysisResult,
    this.onCancel,
    this.onStopAndAnalyze,
  });

  @override
  State<LiveAnalysisPanel> createState() => _LiveAnalysisPanelState();
}

class _LiveAnalysisPanelState extends State<LiveAnalysisPanel> {
  final ScrollController _transcriptScroll = ScrollController();
  final ScrollController _insightsScroll = ScrollController();

  @override
  void didUpdateWidget(LiveAnalysisPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Auto-scroll transcript when new content arrives.
    if (widget.transcriptSegments.length > oldWidget.transcriptSegments.length ||
        widget.partialText != oldWidget.partialText) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_transcriptScroll.hasClients) {
          _transcriptScroll.animateTo(
            _transcriptScroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
      });
    }
    // Auto-scroll insights when new observations arrive.
    if (widget.observations.length > oldWidget.observations.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_insightsScroll.hasClients) {
          _insightsScroll.animateTo(
            _insightsScroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
      });
    }
  }

  @override
  void dispose() {
    _transcriptScroll.dispose();
    _insightsScroll.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.of(context).padding.top;

    return Column(
      children: [
        SizedBox(height: topPadding + 8),
        _buildHeader(),
        const SizedBox(height: 12),
        if (widget.fileName != null) ...[
          _buildFileInfo(),
          const SizedBox(height: 12),
        ],
        _buildProgressSection(),
        const SizedBox(height: 12),
        _buildControls(),
        const SizedBox(height: 8),
        // Split panel fills remaining space.
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: BurjColors.glassBorder)),
            ),
            child: Row(
              children: [
                Expanded(child: _buildTranscriptPanel()),
                Container(width: 1, color: BurjColors.glassBorder),
                Expanded(child: _buildInsightsPanel()),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Header
  // ---------------------------------------------------------------------------

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          // On-device badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: BurjColors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: BurjColors.primary.withValues(alpha: 0.2),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.shield_outlined, size: 13, color: BurjColors.primary),
                const SizedBox(width: 5),
                Text(
                  'ON-DEVICE PROCESSING',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    color: BurjColors.primary,
                    letterSpacing: 0.4,
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          // Processing status
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'PROCESSING...',
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  color: BurjColors.textHint,
                  letterSpacing: 1.0,
                ),
              ),
              const SizedBox(width: 6),
              PulsingDot(color: BurjColors.primary, size: 6),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // File info
  // ---------------------------------------------------------------------------

  Widget _buildFileInfo() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: BurjColors.glassFillNested,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: BurjColors.glassBorder.withValues(alpha: 0.5),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: BurjColors.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(Icons.description_outlined,
                  color: BurjColors.primary, size: 18),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.fileName!,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: BurjColors.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 1),
                  Text(
                    widget.phase,
                    style: TextStyle(
                      fontSize: 9,
                      color: BurjColors.textHint,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Progress
  // ---------------------------------------------------------------------------

  Widget _buildProgressSection() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        children: [
          // Labels
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${(widget.progress * 100).toInt()}%',
                style: TextStyle(
                  fontSize: 10,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w700,
                  color: BurjColors.primary,
                ),
              ),
              Text(
                '${widget.transcriptSegments.length} segment${widget.transcriptSegments.length == 1 ? '' : 's'}',
                style: TextStyle(
                  fontSize: 10,
                  fontFamily: 'monospace',
                  color: BurjColors.textHint,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          // Bar
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: SizedBox(
              height: 5,
              child: Stack(
                children: [
                  Container(color: BurjColors.glassFillNested),
                  FractionallySizedBox(
                    widthFactor: widget.progress.clamp(0.0, 1.0),
                    child: Container(
                      decoration: BoxDecoration(
                        color: BurjColors.primary,
                        borderRadius: BorderRadius.circular(3),
                        boxShadow: [
                          BoxShadow(
                            color: BurjColors.primary.withValues(alpha: 0.5),
                            blurRadius: 8,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Controls
  // ---------------------------------------------------------------------------

  Widget _buildControls() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (widget.onCancel != null)
            _ControlButton(
              icon: Icons.close,
              onTap: widget.onCancel!,
              color: BurjColors.textHint,
            ),
          if (widget.onStopAndAnalyze != null) ...[
            const SizedBox(width: 32),
            _ControlButton(
              icon: Icons.stop_rounded,
              onTap: widget.onStopAndAnalyze!,
              color: BurjColors.primary,
              size: 40,
              iconSize: 22,
            ),
            const SizedBox(width: 32),
          ],
          // Spacer to balance when both buttons are shown
          if (widget.onCancel != null && widget.onStopAndAnalyze != null)
            const SizedBox(width: 32),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Transcript panel (left)
  // ---------------------------------------------------------------------------

  Widget _buildTranscriptPanel() {
    return Column(
      children: [
        // Section header
        _SectionHeader(label: 'TRANSCRIPT', trailingIcon: Icons.graphic_eq),
        Container(
            height: 1,
            color: BurjColors.glassBorder.withValues(alpha: 0.5)),
        // Scrollable content
        Expanded(
          child: widget.transcriptSegments.isEmpty &&
                  widget.partialText.isEmpty
              ? _buildTranscriptEmpty()
              : _buildTranscriptList(),
        ),
        // Typing indicator
        if (widget.phase.contains('Transcribing') ||
            widget.partialText.isNotEmpty)
          _buildTypingIndicator(),
      ],
    );
  }

  Widget _buildTranscriptEmpty() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.graphic_eq,
                size: 24,
                color: BurjColors.textHint.withValues(alpha: 0.3)),
            const SizedBox(height: 8),
            Text(
              'Transcript will appear\nas audio is processed',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 9,
                color: BurjColors.textHint.withValues(alpha: 0.5),
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTranscriptList() {
    final itemCount = widget.transcriptSegments.length +
        (widget.partialText.isNotEmpty ? 1 : 0);

    return ListView.builder(
      controller: _transcriptScroll,
      padding: const EdgeInsets.all(10),
      itemCount: itemCount,
      itemBuilder: (context, index) {
        if (index < widget.transcriptSegments.length) {
          final isLast = index == widget.transcriptSegments.length - 1 &&
              widget.partialText.isEmpty;
          return _TranscriptEntry(
            text: widget.transcriptSegments[index],
            segmentIndex: index,
            opacity: _segmentOpacity(index),
            isCurrent: isLast,
          );
        }
        // Partial (live) text
        return _TranscriptEntry(
          text: widget.partialText,
          segmentIndex: widget.transcriptSegments.length,
          opacity: 1.0,
          isCurrent: true,
          isPartial: true,
        );
      },
    );
  }

  double _segmentOpacity(int index) {
    final total = widget.transcriptSegments.length;
    if (total <= 4) return 1.0;
    final fromEnd = total - 1 - index;
    if (fromEnd < 3) return 1.0;
    if (fromEnd < 5) return 0.6;
    return 0.4;
  }

  Widget _buildTypingIndicator() {
    return Padding(
      padding: const EdgeInsets.only(left: 12, bottom: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _dot(BurjColors.primary.withValues(alpha: 0.3)),
          const SizedBox(width: 3),
          _dot(BurjColors.primary.withValues(alpha: 0.55)),
          const SizedBox(width: 3),
          _dot(BurjColors.primary),
        ],
      ),
    );
  }

  Widget _dot(Color color) =>
      Container(width: 4, height: 4, decoration: BoxDecoration(color: color, shape: BoxShape.circle));

  // ---------------------------------------------------------------------------
  // Insights panel (right)
  // ---------------------------------------------------------------------------

  Widget _buildInsightsPanel() {
    return Container(
      color: BurjColors.surface.withValues(alpha: 0.3),
      child: Column(
        children: [
          _SectionHeader(
            label: 'AI INSIGHTS',
            trailingIcon: Icons.auto_awesome,
            trailingColor: BurjColors.primary,
          ),
          Container(
              height: 1,
              color: BurjColors.glassBorder.withValues(alpha: 0.5)),
          Expanded(
            child: SingleChildScrollView(
              controller: _insightsScroll,
              padding: const EdgeInsets.all(8),
              child: _buildInsightsContent(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInsightsContent() {
    final hasObservations = widget.observations.isNotEmpty;
    final hasPulse = widget.pulseSentiment != null;
    final hasAnalysis = widget.analysisResult != null;

    if (!hasObservations && !hasPulse && !hasAnalysis) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 32),
        child: Column(
          children: [
            Icon(Icons.auto_awesome,
                size: 24,
                color: BurjColors.textHint.withValues(alpha: 0.3)),
            const SizedBox(height: 8),
            Text(
              'Insights will appear\nas text is transcribed',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 9,
                color: BurjColors.textHint.withValues(alpha: 0.5),
                height: 1.5,
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Observations — accumulating bullet list
        if (hasObservations) ...[
          _InsightCard(
            label: 'OBSERVATIONS',
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: BurjColors.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                '${widget.observations.length}',
                style: TextStyle(
                  fontSize: 8,
                  fontWeight: FontWeight.w700,
                  color: BurjColors.primary,
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: widget.observations.indexed.map((entry) {
                final (i, obs) = entry;
                final isLatest = i == widget.observations.length - 1;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.lightbulb_outline,
                        size: 12,
                        color: isLatest
                            ? BurjColors.primary
                            : BurjColors.textHint.withValues(alpha: 0.5),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          obs,
                          style: TextStyle(
                            fontSize: 9,
                            height: 1.4,
                            color: isLatest
                                ? BurjColors.textPrimary
                                : BurjColors.textSecondary,
                            fontWeight:
                                isLatest ? FontWeight.w500 : FontWeight.w400,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 8),
        ],

        // Pulse cards (for ML Kit path — sentiment, quality, topic)
        if (hasPulse && !hasObservations) ...[
          _InsightCard(
            label: 'SENTIMENT',
            trailing: Icon(_sentimentTrendIcon, size: 12, color: _sentimentColor),
            child: Row(
              children: [
                Container(
                  width: 6, height: 6,
                  decoration: BoxDecoration(
                    color: _sentimentColor, shape: BoxShape.circle),
                ),
                const SizedBox(width: 6),
                Text(
                  _sentimentLabel,
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w600,
                    color: _sentimentColor,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          if (widget.pulseQuality != null) ...[
            _InsightCard(
              label: 'QUALITY',
              trailing: Text(
                '${widget.pulseQuality}/10',
                style: TextStyle(
                  fontSize: 8,
                  fontWeight: FontWeight.w700,
                  color: _qualityColor,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: SizedBox(
                  height: 4,
                  child: LinearProgressIndicator(
                    value: widget.pulseQuality!.clamp(1, 10) / 10.0,
                    backgroundColor: BurjColors.glassFillNested,
                    valueColor: AlwaysStoppedAnimation<Color>(_qualityColor),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          if (widget.pulseTopic != null && widget.pulseTopic!.isNotEmpty) ...[
            _InsightCard(
              label: 'TOPIC',
              child: Text(
                widget.pulseTopic!,
                style: TextStyle(
                  fontSize: 9,
                  height: 1.4,
                  color: BurjColors.textSecondary,
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ],

        // Full analysis results (when available)
        if (hasAnalysis) ..._buildAnalysisCards(),
      ],
    );
  }

  List<Widget> _buildAnalysisCards() {
    final a = widget.analysisResult!;
    return [
      // Summary
      if (a.summary.isNotEmpty)
        _InsightCard(
          label: 'SUMMARY',
          child: Text(
            a.summary,
            style: TextStyle(
              fontSize: 9,
              height: 1.4,
              color: BurjColors.textSecondary,
            ),
          ),
        ),
      const SizedBox(height: 8),

      // Score
      _InsightCard(
        label: 'SCORE',
        trailing: Text(
          '${a.overallScore.toStringAsFixed(1)}/10',
          style: TextStyle(
            fontSize: 8,
            fontWeight: FontWeight.w700,
            color: BurjColors.primary,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: SizedBox(
            height: 4,
            child: LinearProgressIndicator(
              value: a.overallScore.clamp(0, 10) / 10.0,
              backgroundColor: BurjColors.glassFillNested,
              valueColor: AlwaysStoppedAnimation<Color>(BurjColors.primary),
            ),
          ),
        ),
      ),
      const SizedBox(height: 8),

      // Action items
      if (a.actionItems.isNotEmpty)
        _InsightCard(
          label: 'ACTION ITEMS',
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
              color: BurjColors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              '${a.actionItems.length}',
              style: TextStyle(
                fontSize: 8,
                fontWeight: FontWeight.w700,
                color: BurjColors.primary,
              ),
            ),
          ),
          child: Column(
            children: a.actionItems.take(4).indexed.map((entry) {
              final (i, item) = entry;
              return Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      i == 0
                          ? Icons.check_circle
                          : Icons.radio_button_unchecked,
                      size: 12,
                      color: i == 0
                          ? BurjColors.primary
                          : BurjColors.textHint.withValues(alpha: 0.5),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        item,
                        style: TextStyle(
                          fontSize: 9,
                          height: 1.3,
                          color: BurjColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ),
      const SizedBox(height: 8),

      // Key topics
      if (a.topics.isNotEmpty)
        _InsightCard(
          label: 'KEY TOPICS',
          child: Wrap(
            spacing: 4,
            runSpacing: 4,
            children: a.topics.take(4).map((topic) {
              return Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: BurjColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  topic,
                  style: TextStyle(
                    fontSize: 8,
                    color: BurjColors.primary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              );
            }).toList(),
          ),
        ),
    ];
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  Color get _sentimentColor {
    switch (widget.pulseSentiment?.toLowerCase()) {
      case 'positive':
        return BurjColors.success;
      case 'negative':
        return BurjColors.error;
      default:
        return BurjColors.info;
    }
  }

  String get _sentimentLabel {
    switch (widget.pulseSentiment?.toLowerCase()) {
      case 'positive':
        return 'Constructive';
      case 'negative':
        return 'Critical';
      default:
        return 'Neutral';
    }
  }

  IconData get _sentimentTrendIcon {
    switch (widget.pulseSentiment?.toLowerCase()) {
      case 'positive':
        return Icons.trending_up;
      case 'negative':
        return Icons.trending_down;
      default:
        return Icons.trending_flat;
    }
  }

  Color get _qualityColor {
    final q = (widget.pulseQuality ?? 5).clamp(1, 10);
    if (q >= 8) return BurjColors.success;
    if (q >= 5) return BurjColors.warning;
    return BurjColors.error;
  }
}

// =============================================================================
// Sub-widgets
// =============================================================================

/// Section header used at the top of each panel column.
class _SectionHeader extends StatelessWidget {
  final String label;
  final IconData trailingIcon;
  final Color? trailingColor;

  const _SectionHeader({
    required this.label,
    required this.trailingIcon,
    this.trailingColor,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w800,
              color: BurjColors.textHint,
              letterSpacing: 1.2,
            ),
          ),
          const Spacer(),
          Icon(trailingIcon,
              size: 13, color: trailingColor ?? BurjColors.textHint),
        ],
      ),
    );
  }
}

/// A single transcript entry with segment label, text, and highlight border.
class _TranscriptEntry extends StatelessWidget {
  final String text;
  final int segmentIndex;
  final double opacity;
  final bool isCurrent;
  final bool isPartial;

  const _TranscriptEntry({
    required this.text,
    required this.segmentIndex,
    required this.opacity,
    required this.isCurrent,
    this.isPartial = false,
  });

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: opacity,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: isCurrent
            ? BoxDecoration(
                color: BurjColors.primary.withValues(alpha: 0.05),
                border: Border(
                  left: BorderSide(color: BurjColors.primary, width: 2),
                ),
              )
            : null,
        padding: isCurrent
            ? const EdgeInsets.only(left: 8, top: 4, bottom: 4)
            : EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'SEG ${segmentIndex + 1}',
              style: TextStyle(
                fontSize: 8,
                fontFamily: 'monospace',
                fontWeight: FontWeight.w700,
                color: BurjColors.primary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              text,
              style: TextStyle(
                fontSize: 10,
                height: 1.5,
                color: BurjColors.textPrimary,
                fontWeight: isCurrent ? FontWeight.w500 : FontWeight.w400,
                fontStyle: isPartial ? FontStyle.italic : FontStyle.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Compact circular control button (cancel, stop & analyze).
class _ControlButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final Color color;
  final double size;
  final double iconSize;

  const _ControlButton({
    required this.icon,
    required this.onTap,
    required this.color,
    this.size = 32,
    this.iconSize = 18,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: iconSize, color: color),
      ),
    );
  }
}

/// Compact insight card used in the AI Insights panel.
class _InsightCard extends StatelessWidget {
  final String label;
  final Widget? trailing;
  final Widget child;

  const _InsightCard({
    required this.label,
    this.trailing,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: BurjColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: BurjColors.glassBorder.withValues(alpha: 0.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 8,
                  fontWeight: FontWeight.w700,
                  color: BurjColors.textHint,
                  letterSpacing: 0.5,
                ),
              ),
              const Spacer(),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 6),
          child,
        ],
      ),
    );
  }
}
