import 'package:flutter/material.dart';
import '../../models/ar_telemetry.dart';
import '../../models/measurement_record.dart';
import '../../services/ar_bridge_service.dart';
import '../../services/local_storage_service.dart';
import '../../theme/app_theme.dart';
import 'home_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  final _bridge = ArBridgeService();

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    final results = await Future.wait([
      _bridge.checkCapabilities(),
      LocalStorageService.instance.loadSettings(),
      Future.delayed(const Duration(milliseconds: 900)),
    ]);

    if (!mounted) return;
    final caps = results[0] as DeviceCapabilities;
    final settings = results[1] as AppSettings;

    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => HomeScreen(capabilities: caps, initialSettings: settings),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.heroNavy,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: AppColors.emerald.withAlpha(35),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: AppColors.emerald, width: 2),
              ),
              child: const Icon(Icons.height_rounded, color: AppColors.emerald, size: 42),
            ),
            const SizedBox(height: 20),
            const Text(
              'Smart AI Height Scanner',
              style: TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              '100% Offline • ARCore + MediaPipe',
              style: TextStyle(color: Colors.white60, fontSize: 13),
            ),
            const SizedBox(height: 32),
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.emerald),
            ),
          ],
        ),
      ),
    );
  }
}
