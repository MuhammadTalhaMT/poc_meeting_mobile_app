import 'package:burj/presentation/features/initialization/screens/initialization_screen.dart';
import 'package:burj/presentation/shared/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_gemma/flutter_gemma.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa_onnx;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  sherpa_onnx.initBindings();
  await FlutterGemma.initialize();
  runApp(const BurjApp());
}

class BurjApp extends StatelessWidget {
  const BurjApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Transcribe',
      theme: buildBurjTheme(),
      home: const InitializationScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}
