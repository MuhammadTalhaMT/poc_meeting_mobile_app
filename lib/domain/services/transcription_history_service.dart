import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';
import 'package:burj/core/utils/logger.dart';
import 'package:burj/domain/entities/transcription_record.dart';

/// SQLite-backed persistence for transcription records.
class TranscriptionHistoryService {
  static const String _dbName = 'transcription_history.db';
  static const int _dbVersion = 2;
  static const int maxRecords = 50;

  Database? _db;
  final _uuid = const Uuid();

  bool get isInitialized => _db != null;

  Future<void> initialize() async {
    if (_db != null) {
      logger.i('TranscriptionHistoryService already initialized');
      return;
    }

    try {
      logger.i('Initializing TranscriptionHistoryService...');
      final documentsDir = await getApplicationDocumentsDirectory();
      final dbPath = path.join(documentsDir.path, _dbName);

      _db = await openDatabase(
        dbPath,
        version: _dbVersion,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      );

      logger.i('TranscriptionHistoryService initialized');
    } catch (e) {
      logger.e('Failed to initialize TranscriptionHistoryService: $e');
      rethrow;
    }
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE transcriptions (
        id TEXT PRIMARY KEY,
        audio_file_name TEXT NOT NULL,
        audio_file_path TEXT,
        audio_duration_seconds INTEGER,
        transcription_text TEXT NOT NULL,
        summary_text TEXT,
        analysis_json TEXT,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');
    await db.execute(
        'CREATE INDEX idx_transcriptions_created ON transcriptions(created_at DESC)');
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute(
          'ALTER TABLE transcriptions ADD COLUMN analysis_json TEXT');
      logger.i('Database upgraded to v2: added analysis_json column');
    }
  }

  /// Save a new transcription record. Returns the created record.
  Future<TranscriptionRecord> saveTranscription({
    required String audioFileName,
    String? audioFilePath,
    int? audioDurationSeconds,
    required String transcriptionText,
    String? summaryText,
    String? analysisJson,
  }) async {
    _ensureInitialized();

    final now = DateTime.now();
    final record = TranscriptionRecord(
      id: _uuid.v4(),
      audioFileName: audioFileName,
      audioFilePath: audioFilePath,
      audioDurationSeconds: audioDurationSeconds,
      transcriptionText: transcriptionText,
      summaryText: summaryText,
      analysisJson: analysisJson,
      createdAt: now,
      updatedAt: now,
    );

    await _db!.insert('transcriptions', record.toMap());
    logger.i('Saved transcription: ${record.id}');

    await _enforceRecordLimit();
    return record;
  }

  /// Update the summary for an existing record.
  Future<void> updateSummary(String id, String summary) async {
    _ensureInitialized();

    await _db!.update(
      'transcriptions',
      {
        'summary_text': summary,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    logger.d('Updated summary for record: $id');
  }

  /// Update the analysis JSON for an existing record.
  Future<void> updateAnalysis(String id, String analysisJson) async {
    _ensureInitialized();

    await _db!.update(
      'transcriptions',
      {
        'analysis_json': analysisJson,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    logger.d('Updated analysis for record: $id');
  }

  /// List records ordered by most recent first.
  Future<List<TranscriptionRecord>> listRecords({
    int limit = 50,
    int offset = 0,
  }) async {
    _ensureInitialized();

    final results = await _db!.query(
      'transcriptions',
      orderBy: 'created_at DESC',
      limit: limit,
      offset: offset,
    );

    return results.map((row) => TranscriptionRecord.fromMap(row)).toList();
  }

  /// Get a single record by ID.
  Future<TranscriptionRecord?> getRecord(String id) async {
    _ensureInitialized();

    final results = await _db!.query(
      'transcriptions',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );

    if (results.isEmpty) return null;
    return TranscriptionRecord.fromMap(results.first);
  }

  /// Delete a record by ID.
  Future<void> deleteRecord(String id) async {
    _ensureInitialized();

    await _db!.delete(
      'transcriptions',
      where: 'id = ?',
      whereArgs: [id],
    );
    logger.i('Deleted transcription record: $id');
  }

  /// Clear all history.
  Future<void> clearAll() async {
    _ensureInitialized();
    await _db!.delete('transcriptions');
    logger.i('Cleared all transcription history');
  }

  /// Get total number of records.
  Future<int> getRecordCount() async {
    _ensureInitialized();
    final result =
        await _db!.rawQuery('SELECT COUNT(*) as count FROM transcriptions');
    return Sqflite.firstIntValue(result) ?? 0;
  }

  Future<void> _enforceRecordLimit() async {
    final count = await getRecordCount();
    if (count <= maxRecords) return;

    final excess = count - maxRecords;
    final oldest = await _db!.query(
      'transcriptions',
      columns: ['id'],
      orderBy: 'created_at ASC',
      limit: excess,
    );

    for (final row in oldest) {
      await _db!.delete(
        'transcriptions',
        where: 'id = ?',
        whereArgs: [row['id']],
      );
    }
    logger.i('Deleted $excess old records to maintain limit');
  }

  void _ensureInitialized() {
    if (_db == null) {
      throw StateError(
          'TranscriptionHistoryService not initialized. Call initialize() first.');
    }
  }

  Future<void> dispose() async {
    await _db?.close();
    _db = null;
    logger.i('TranscriptionHistoryService disposed');
  }
}
