import 'package:burj/domain/entities/analysis_result.dart';

/// Represents a saved transcription with optional summary and analysis.
class TranscriptionRecord {
  final String id;
  final String audioFileName;
  final String? audioFilePath;
  final int? audioDurationSeconds;
  final String transcriptionText;
  final String? summaryText;
  final String? analysisJson;
  final DateTime createdAt;
  final DateTime updatedAt;

  TranscriptionRecord({
    required this.id,
    required this.audioFileName,
    this.audioFilePath,
    this.audioDurationSeconds,
    required this.transcriptionText,
    this.summaryText,
    this.analysisJson,
    required this.createdAt,
    required this.updatedAt,
  });

  /// Whether this record has a stored analysis.
  bool get hasAnalysis => analysisJson != null && analysisJson!.isNotEmpty;

  /// Parse the stored analysis JSON on demand.
  AnalysisResult? get analysisResult {
    if (!hasAnalysis) return null;
    return AnalysisResult.tryParse(analysisJson!);
  }

  /// Quick score for badge display (overall score from analysis).
  double? get quickScore => analysisResult?.overallScore;

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'audio_file_name': audioFileName,
      'audio_file_path': audioFilePath,
      'audio_duration_seconds': audioDurationSeconds,
      'transcription_text': transcriptionText,
      'summary_text': summaryText,
      'analysis_json': analysisJson,
      'created_at': createdAt.millisecondsSinceEpoch,
      'updated_at': updatedAt.millisecondsSinceEpoch,
    };
  }

  factory TranscriptionRecord.fromMap(Map<String, dynamic> map) {
    return TranscriptionRecord(
      id: map['id'] as String,
      audioFileName: map['audio_file_name'] as String,
      audioFilePath: map['audio_file_path'] as String?,
      audioDurationSeconds: map['audio_duration_seconds'] as int?,
      transcriptionText: map['transcription_text'] as String,
      summaryText: map['summary_text'] as String?,
      analysisJson: map['analysis_json'] as String?,
      createdAt:
          DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
      updatedAt:
          DateTime.fromMillisecondsSinceEpoch(map['updated_at'] as int),
    );
  }

  TranscriptionRecord copyWith({
    String? id,
    String? audioFileName,
    String? audioFilePath,
    int? audioDurationSeconds,
    String? transcriptionText,
    String? summaryText,
    String? analysisJson,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return TranscriptionRecord(
      id: id ?? this.id,
      audioFileName: audioFileName ?? this.audioFileName,
      audioFilePath: audioFilePath ?? this.audioFilePath,
      audioDurationSeconds: audioDurationSeconds ?? this.audioDurationSeconds,
      transcriptionText: transcriptionText ?? this.transcriptionText,
      summaryText: summaryText ?? this.summaryText,
      analysisJson: analysisJson ?? this.analysisJson,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// Preview of transcription text (first 100 chars).
  String get transcriptionPreview {
    final trimmed = transcriptionText.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.length <= 100) return trimmed;
    return '${trimmed.substring(0, 97)}...';
  }
}
