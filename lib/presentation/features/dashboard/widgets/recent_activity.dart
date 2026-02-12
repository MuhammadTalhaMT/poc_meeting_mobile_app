import 'package:flutter/material.dart';
import 'package:burj/domain/entities/transcription_record.dart';
import 'package:burj/presentation/shared/app_theme.dart';

class RecentActivity extends StatelessWidget {
  final List<TranscriptionRecord> records;
  final void Function(TranscriptionRecord record)? onRecordTap;
  final VoidCallback? onViewAll;

  const RecentActivity({
    super.key,
    required this.records,
    this.onRecordTap,
    this.onViewAll,
  });

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final diff = now.difference(date);
    String relative;
    if (diff.inMinutes < 60) {
      relative = '${diff.inMinutes}m ago';
    } else if (diff.inHours < 24) {
      relative = 'Today, ${_timeStr(date)}';
    } else if (diff.inDays < 2) {
      relative = 'Yesterday, ${_timeStr(date)}';
    } else {
      relative = '${_monthName(date.month)} ${date.day}, ${_timeStr(date)}';
    }
    return relative;
  }

  String _timeStr(DateTime d) {
    final h = d.hour > 12 ? d.hour - 12 : (d.hour == 0 ? 12 : d.hour);
    final m = d.minute.toString().padLeft(2, '0');
    final ampm = d.hour >= 12 ? 'PM' : 'AM';
    return '$h:$m $ampm';
  }

  String _monthName(int m) {
    const names = [
      '', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    return names[m];
  }

  String _durationStr(int? seconds) {
    if (seconds == null || seconds <= 0) return '';
    if (seconds < 60) return '${seconds}s';
    final mins = seconds ~/ 60;
    if (mins < 60) return '${mins}m';
    final hrs = mins ~/ 60;
    final rm = mins % 60;
    return rm > 0 ? '${hrs}h ${rm}m' : '${hrs}h';
  }

  String _sentimentEmoji(String? sentiment) {
    if (sentiment == null) return '';
    switch (sentiment.toLowerCase()) {
      case 'positive':
        return '\u{1F4C8}'; // chart increasing
      case 'negative':
        return '\u{1F614}'; // pensive
      default:
        return '\u{1F610}'; // neutral
    }
  }

  @override
  Widget build(BuildContext context) {
    if (records.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Recent Sessions',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            if (onViewAll != null)
              GestureDetector(
                onTap: onViewAll,
                child: Text(
                  'See All',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: BurjColors.primary,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        ...records.asMap().entries.map((entry) {
          final i = entry.key;
          final record = entry.value;
          final isLast = i == records.length - 1;
          return Opacity(
            opacity: isLast && records.length > 2 ? 0.7 : 1.0,
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
              child: _buildSessionCard(record),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildSessionCard(TranscriptionRecord record) {
    final analysis = record.analysisResult;
    final score = analysis?.overallScore;
    final sentiment = analysis?.sentiment;
    final firstTopic =
        (analysis?.topics.isNotEmpty ?? false) ? analysis!.topics.first : null;
    final duration = _durationStr(record.audioDurationSeconds);
    final dateStr = _formatDate(record.createdAt);
    final subtitle = duration.isNotEmpty ? '$dateStr \u2022 $duration' : dateStr;

    return GestureDetector(
      onTap: onRecordTap != null ? () => onRecordTap!(record) : null,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: BurjColors.surface.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: BurjColors.surfaceBorder),
        ),
        child: Row(
          children: [
            // Icon
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: BurjColors.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                Icons.graphic_eq,
                color: BurjColors.primary,
                size: 24,
              ),
            ),
            const SizedBox(width: 16),
            // Title & subtitle
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _cleanFileName(record.audioFileName),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      color: BurjColors.textHint,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            // Score + tag + emoji
            if (score != null || firstTopic != null)
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (score != null)
                    Text(
                      (score * 10).toStringAsFixed(1),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  if (firstTopic != null) ...[
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: BurjColors.surfaceBorder,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        firstTopic,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w500,
                          color: BurjColors.textHint,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ],
              ),
            if (sentiment != null) ...[
              const SizedBox(width: 12),
              Text(
                _sentimentEmoji(sentiment),
                style: const TextStyle(fontSize: 20),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _cleanFileName(String name) {
    // Remove extension and underscores
    var clean = name;
    final dotIdx = clean.lastIndexOf('.');
    if (dotIdx > 0) clean = clean.substring(0, dotIdx);
    clean = clean.replaceAll('_', ' ').replaceAll('-', ' ');
    // Title case first letter
    if (clean.isNotEmpty) {
      clean = clean[0].toUpperCase() + clean.substring(1);
    }
    return clean;
  }
}
