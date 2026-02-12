import 'package:flutter/material.dart';
import 'package:burj/domain/entities/transcription_record.dart';
import 'package:burj/domain/services/transcription_history_service.dart';
import 'package:burj/presentation/features/dashboard/widgets/performance_gauge.dart';
import 'package:burj/presentation/features/dashboard/widgets/score_trend_chart.dart';
import 'package:burj/presentation/features/dashboard/widgets/topic_distribution.dart';
import 'package:burj/presentation/features/dashboard/widgets/recent_activity.dart';
import 'package:burj/presentation/shared/app_theme.dart';
import 'package:burj/presentation/shared/widgets/gradient_button.dart';

class ScoreDataPoint {
  final DateTime date;
  final double score;

  const ScoreDataPoint({required this.date, required this.score});
}

class DashboardStats {
  final int totalSessions;
  final int analyzedSessions;
  final double averageScore;
  final double bestScore;
  final int totalAudioSeconds;
  final List<ScoreDataPoint> scoreTimeline;
  final Map<String, double> criterionAverages;
  final Map<String, int> sentimentCounts;
  final Map<String, int> topicCounts;

  const DashboardStats({
    required this.totalSessions,
    required this.analyzedSessions,
    required this.averageScore,
    required this.bestScore,
    required this.totalAudioSeconds,
    required this.scoreTimeline,
    required this.criterionAverages,
    required this.sentimentCounts,
    required this.topicCounts,
  });

  factory DashboardStats.fromRecords(List<TranscriptionRecord> records) {
    final totalSessions = records.length;
    int analyzedCount = 0;
    double scoreSum = 0;
    double best = 0;
    int audioSeconds = 0;
    final timeline = <ScoreDataPoint>[];
    final criterionSums = <String, double>{};
    final criterionCounts = <String, int>{};
    final sentiments = <String, int>{};
    final topics = <String, int>{};

    for (final record in records) {
      audioSeconds += record.audioDurationSeconds ?? 0;

      final analysis = record.analysisResult;
      if (analysis == null) continue;

      analyzedCount++;
      final score = analysis.overallScore;
      scoreSum += score;
      if (score > best) best = score;

      timeline.add(ScoreDataPoint(date: record.createdAt, score: score));

      for (final cs in analysis.scores) {
        criterionSums[cs.name] = (criterionSums[cs.name] ?? 0) + cs.score;
        criterionCounts[cs.name] = (criterionCounts[cs.name] ?? 0) + 1;
      }

      final s = analysis.sentiment.toLowerCase();
      sentiments[s] = (sentiments[s] ?? 0) + 1;

      for (final topic in analysis.topics) {
        final t = topic.trim();
        if (t.isNotEmpty) {
          topics[t] = (topics[t] ?? 0) + 1;
        }
      }
    }

    timeline.sort((a, b) => a.date.compareTo(b.date));

    final avgMap = <String, double>{};
    for (final name in criterionSums.keys) {
      avgMap[name] = criterionSums[name]! / criterionCounts[name]!;
    }

    return DashboardStats(
      totalSessions: totalSessions,
      analyzedSessions: analyzedCount,
      averageScore: analyzedCount > 0 ? scoreSum / analyzedCount : 0,
      bestScore: best,
      totalAudioSeconds: audioSeconds,
      scoreTimeline: timeline,
      criterionAverages: avgMap,
      sentimentCounts: sentiments,
      topicCounts: topics,
    );
  }
}

class DashboardScreen extends StatefulWidget {
  final VoidCallback? onNavigateToTranscription;
  final void Function(TranscriptionRecord record)? onRecordSelected;
  final VoidCallback? onViewAllHistory;
  final VoidCallback? onNavigateToSettings;

  const DashboardScreen({
    super.key,
    this.onNavigateToTranscription,
    this.onRecordSelected,
    this.onViewAllHistory,
    this.onNavigateToSettings,
  });

  @override
  DashboardScreenState createState() => DashboardScreenState();
}

class DashboardScreenState extends State<DashboardScreen> {
  final TranscriptionHistoryService _historyService =
      TranscriptionHistoryService();
  List<TranscriptionRecord> _records = [];
  DashboardStats? _stats;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      if (!_historyService.isInitialized) {
        await _historyService.initialize();
      }
      final records = await _historyService.listRecords(limit: 50);
      final stats = DashboardStats.fromRecords(records);
      setState(() {
        _records = records;
        _stats = stats;
        _isLoading = false;
      });
    } catch (_) {
      setState(() => _isLoading = false);
    }
  }

  Future<void> refreshData() => _loadData();

  @override
  void dispose() {
    _historyService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: _isLoading
          ? Center(
              child: CircularProgressIndicator(
                valueColor:
                    AlwaysStoppedAnimation<Color>(BurjColors.primary),
              ),
            )
          : _records.isEmpty
              ? _buildEmptyState()
              : _buildDashboard(),
    );
  }

  Widget _buildHeader() {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Analysis',
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: BurjColors.success,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'ON-DEVICE PROCESSING ACTIVE',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: BurjColors.textHint,
                        letterSpacing: 1,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            Row(
              children: [
                _headerButton(Icons.search, () {}),
                const SizedBox(width: 10),
                _headerButton(
                  Icons.settings,
                  widget.onNavigateToSettings,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _headerButton(IconData icon, VoidCallback? onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: BurjColors.surfaceBorder,
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: BurjColors.textSecondary, size: 20),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Column(
      children: [
        _buildHeader(),
        Expanded(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 40),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.insights,
                      color: BurjColors.primary, size: 72),
                  const SizedBox(height: 24),
                  const Text(
                    'Welcome to Burj',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Transcribe and analyze audio conversations.\nYour performance dashboard will appear here.',
                    style: TextStyle(
                      fontSize: 14,
                      color: BurjColors.textSecondary,
                      height: 1.5,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 32),
                  GradientButton(
                    onPressed: widget.onNavigateToTranscription,
                    icon: const Icon(Icons.mic),
                    label: const Text('Start Transcribing'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDashboard() {
    final stats = _stats!;

    return RefreshIndicator(
      onRefresh: _loadData,
      color: BurjColors.primary,
      backgroundColor: BurjColors.deepNavy,
      child: CustomScrollView(
        slivers: [
          // Header
          SliverToBoxAdapter(child: _buildHeader()),
          // Content
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 120),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                // Performance Gauge (always visible)
                PerformanceGauge(
                  score: stats.averageScore,
                  topCriteria: _topCriteria(stats, 3),
                ),
                const SizedBox(height: 24),

                // Score Trend
                if (stats.scoreTimeline.length >= 2) ...[
                  ScoreTrendChart(dataPoints: stats.scoreTimeline),
                  const SizedBox(height: 24),
                ],

                // Topic Distribution
                if (stats.topicCounts.isNotEmpty) ...[
                  const Text(
                    'Primary Topics',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 16),
                  TopicDistribution(topicCounts: stats.topicCounts),
                  const SizedBox(height: 24),
                ],

                // Recent Sessions
                RecentActivity(
                  records: _records.take(3).toList(),
                  onRecordTap: widget.onRecordSelected,
                  onViewAll: widget.onViewAllHistory,
                ),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  Map<String, double> _topCriteria(DashboardStats stats, int count) {
    final sorted = stats.criterionAverages.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return Map.fromEntries(sorted.take(count));
  }
}
