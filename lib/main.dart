import 'package:flutter/material.dart';
import 'src/theme/app_theme.dart';
import 'src/ui/screens/splash_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SmartAiHeightScannerApp());
}

class SmartAiHeightScannerApp extends StatelessWidget {
  const SmartAiHeightScannerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Smart AI Height Scanner',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: const SplashScreen(),
    );
  }
}
