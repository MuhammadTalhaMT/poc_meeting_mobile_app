import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:burj/domain/entities/transcription_record.dart';
import 'package:burj/domain/services/transcription_history_service.dart';
import 'package:burj/presentation/features/transcription/widgets/transcription_record_tile.dart';
import 'package:burj/presentation/shared/app_theme.dart';
import 'package:burj/core/utils/logger.dart';

class TranscriptionHistoryDrawer extends StatefulWidget {
  final TranscriptionHistoryService historyService;
  final void Function(TranscriptionRecord record) onRecordSelected;
  final VoidCallback? onClearAll;

  const TranscriptionHistoryDrawer({
    super.key,
    required this.historyService,
    required this.onRecordSelected,
    this.onClearAll,
  });

  @override
  State<TranscriptionHistoryDrawer> createState() =>
      TranscriptionHistoryDrawerState();
}

class TranscriptionHistoryDrawerState
    extends State<TranscriptionHistoryDrawer> {
  List<TranscriptionRecord> _records = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    loadRecords();
  }

  Future<void> loadRecords() async {
    setState(() => _isLoading = true);
    try {
      final records = await widget.historyService.listRecords();
      if (mounted) {
        setState(() {
          _records = records;
          _isLoading = false;
        });
      }
    } catch (e) {
      logger.e('Failed to load transcription history: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _deleteRecord(String id) async {
    try {
      await widget.historyService.deleteRecord(id);
      await loadRecords();
    } catch (e) {
      logger.e('Failed to delete record: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Drawer(
      backgroundColor: Colors.transparent,
      child: ClipRRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Container(
            decoration: BoxDecoration(
              color: BurjColors.deepNavy.withOpacity(0.85),
              border: Border(
                right: BorderSide(
                  color: Colors.white.withOpacity(0.08),
                  width: 0.5,
                ),
              ),
            ),
            child: SafeArea(
              child: Column(
                children: [
                  // Header
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: Colors.white.withOpacity(0.06),
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.history,
                            color: Colors.white, size: 24),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Text(
                            'History',
                            style: BurjTypography.headline,
                          ),
                        ),
                        if (_records.isNotEmpty)
                          IconButton(
                            icon: Icon(Icons.delete_sweep,
                                color: BurjColors.textHint, size: 22),
                            onPressed: () {
                              widget.onClearAll?.call();
                              loadRecords();
                            },
                            tooltip: 'Clear All',
                          ),
                      ],
                    ),
                  ),

                  // Records list
                  Expanded(
                    child: _isLoading
                        ? Center(
                            child: CircularProgressIndicator(
                              valueColor: AlwaysStoppedAnimation<Color>(
                                  BurjColors.accentCyan),
                            ),
                          )
                        : _records.isEmpty
                            ? Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.mic_off,
                                        color: BurjColors.textHint, size: 48),
                                    const SizedBox(height: 16),
                                    Text(
                                      'No transcriptions yet',
                                      style: BurjTypography.body.copyWith(
                                        color: BurjColors.textHint,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            : ListView.builder(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 8),
                                itemCount: _records.length,
                                itemBuilder: (context, index) {
                                  final record = _records[index];
                                  return TranscriptionRecordTile(
                                    record: record,
                                    onTap: () {
                                      widget.onRecordSelected(record);
                                      Navigator.pop(context);
                                    },
                                    onDelete: () => _deleteRecord(record.id),
                                  );
                                },
                              ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
