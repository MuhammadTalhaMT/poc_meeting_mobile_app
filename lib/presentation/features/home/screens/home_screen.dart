import 'package:flutter/material.dart';
import 'package:burj/domain/entities/transcription_record.dart';
import 'package:burj/presentation/features/dashboard/screens/dashboard_screen.dart';
import 'package:burj/presentation/features/transcription/screens/transcription_screen.dart';
import 'package:burj/presentation/features/settings/screens/settings_screen.dart';
import 'package:burj/presentation/shared/widgets/gradient_background.dart';
import 'package:burj/presentation/shared/widgets/glass_nav_bar.dart';

class HomeScreen extends StatefulWidget {
  final bool whisperReady;
  final bool llmReady;

  const HomeScreen({
    super.key,
    required this.whisperReady,
    required this.llmReady,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentIndex = 0; // Default to Dashboard
  final GlobalKey<DashboardScreenState> _dashboardKey = GlobalKey();
  final GlobalKey<TranscriptionScreenState> _transcriptionKey = GlobalKey();

  void _onModelsChanged() {
    _transcriptionKey.currentState?.reloadModels();
  }

  void _navigateToTranscription() {
    setState(() => _currentIndex = 1);
  }

  void _navigateToSettings() {
    setState(() => _currentIndex = 2);
  }

  void _onRecordSelectedFromDashboard(TranscriptionRecord record) {
    setState(() => _currentIndex = 1);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _transcriptionKey.currentState?.loadRecord(record);
    });
  }

  void _onViewAllHistory() {
    setState(() => _currentIndex = 1);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _transcriptionKey.currentState?.openHistoryDrawer();
    });
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      DashboardScreen(
        key: _dashboardKey,
        onNavigateToTranscription: _navigateToTranscription,
        onRecordSelected: _onRecordSelectedFromDashboard,
        onViewAllHistory: _onViewAllHistory,
        onNavigateToSettings: _navigateToSettings,
      ),
      TranscriptionScreen(
        key: _transcriptionKey,
        onNavigateToModels: _navigateToSettings,
        onNavigateToSettings: _navigateToSettings,
      ),
      SettingsScreen(
        onNavigateToTranscription: _navigateToTranscription,
        onSettingsSaved: _onModelsChanged,
      ),
    ];

    return GradientBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: IndexedStack(
          index: _currentIndex,
          children: pages,
        ),
        bottomNavigationBar: GlassNavBar(
          currentIndex: _currentIndex,
          onTap: (index) {
            setState(() => _currentIndex = index);
            if (index == 0) {
              _dashboardKey.currentState?.refreshData();
            }
          },
          items: const [
            GlassNavBarItem(icon: Icons.dashboard, label: 'Dashboard'),
            GlassNavBarItem(icon: Icons.mic, label: 'Record'),
            GlassNavBarItem(icon: Icons.settings, label: 'Settings'),
          ],
        ),
      ),
    );
  }
}
