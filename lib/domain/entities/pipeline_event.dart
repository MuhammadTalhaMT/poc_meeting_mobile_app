import 'package:burj/domain/entities/analysis_result.dart';

/// Events emitted by [ChunkedPipelineService] for progressive UI updates.
sealed class PipelineEvent {
  const PipelineEvent();
}

/// Pipeline has started — provides total info for progress display.
class PipelineStarted extends PipelineEvent {
  final double totalDurationSeconds;
  final int totalChunks;

  const PipelineStarted({
    required this.totalDurationSeconds,
    required this.totalChunks,
  });
}

/// A chunk's transcription has begun in the background isolate.
class ChunkTranscriptionStarted extends PipelineEvent {
  final int chunkIndex;
  final int totalChunks;
  final double chunkStartSeconds;
  final double chunkEndSeconds;

  const ChunkTranscriptionStarted({
    required this.chunkIndex,
    required this.totalChunks,
    required this.chunkStartSeconds,
    required this.chunkEndSeconds,
  });
}

/// Progress within a chunk's transcription (VAD segment completed).
class ChunkTranscriptionProgress extends PipelineEvent {
  final int chunkIndex;
  final int completedSegments;
  final int totalSegments;

  const ChunkTranscriptionProgress({
    required this.chunkIndex,
    required this.completedSegments,
    required this.totalSegments,
  });
}

/// Interim partial text from a streaming transcription (ML Kit).
/// Each event replaces the previous partial — it's the full in-progress segment.
class ChunkTranscriptionPartialText extends PipelineEvent {
  final int chunkIndex;
  final String text;

  const ChunkTranscriptionPartialText({
    required this.chunkIndex,
    required this.text,
  });
}

/// A chunk's transcription is complete — text available.
class ChunkTranscriptionCompleted extends PipelineEvent {
  final int chunkIndex;
  final String chunkText;
  final String cumulativeText;

  const ChunkTranscriptionCompleted({
    required this.chunkIndex,
    required this.chunkText,
    required this.cumulativeText,
  });
}

/// LLM analysis has started for a chunk.
class ChunkAnalysisStarted extends PipelineEvent {
  final int chunkIndex;

  const ChunkAnalysisStarted({required this.chunkIndex});
}

/// A streaming token from LLM analysis.
class ChunkAnalysisToken extends PipelineEvent {
  final int chunkIndex;
  final String token;

  const ChunkAnalysisToken({
    required this.chunkIndex,
    required this.token,
  });
}

/// LLM analysis for a chunk is complete — merged result available.
///
/// When [isIntermediate] is true, this is a progressive update from on-device
/// AI (e.g. after 1 of 3 Gemini Nano calls). The UI should update the display
/// but not increment completion counters.
class ChunkAnalysisCompleted extends PipelineEvent {
  final int chunkIndex;
  final AnalysisResult? chunkResult;
  final AnalysisResult runningMergedResult;
  final bool isIntermediate;

  const ChunkAnalysisCompleted({
    required this.chunkIndex,
    this.chunkResult,
    required this.runningMergedResult,
    this.isIntermediate = false,
  });
}

/// The entire pipeline has completed.
class PipelineCompleted extends PipelineEvent {
  final String fullTranscription;
  final AnalysisResult? finalMergedResult;

  const PipelineCompleted({
    required this.fullTranscription,
    this.finalMergedResult,
  });
}

/// A lightweight pulse analysis result emitted during ML Kit transcription.
/// Provides live sentiment/topic/quality feedback while transcription is ongoing.
class PulseAnalysisResult extends PipelineEvent {
  final String sentiment;
  final String topic;
  final int quality;
  final int analyzedCharCount;

  const PulseAnalysisResult({
    required this.sentiment,
    required this.topic,
    required this.quality,
    required this.analyzedCharCount,
  });
}

/// A single observation extracted from a transcription chunk.
/// Accumulates in the UI as a growing list of insights.
class SegmentObservation extends PipelineEvent {
  final int chunkIndex;
  final String observation;

  const SegmentObservation({
    required this.chunkIndex,
    required this.observation,
  });
}

/// An error occurred during the pipeline.
class PipelineError extends PipelineEvent {
  final String message;
  final int? failedChunkIndex;

  const PipelineError({
    required this.message,
    this.failedChunkIndex,
  });
}
