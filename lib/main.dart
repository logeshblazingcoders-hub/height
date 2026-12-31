import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'src/models/ar_telemetry.dart';
import 'src/services/ar_bridge_service.dart';
import 'src/ui/poc_scanner_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SmartHeightPocApp());
}

class SmartHeightPocApp extends StatelessWidget {
  const SmartHeightPocApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Smart AI Height Scanner PoC',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true),
      home: const _PocBootstrapScreen(),
    );
  }
}

class _PocBootstrapScreen extends StatefulWidget {
  const _PocBootstrapScreen();

  @override
  State<_PocBootstrapScreen> createState() => _PocBootstrapScreenState();
}

class _PocBootstrapScreenState extends State<_PocBootstrapScreen> {
  final _bridge = ArBridgeService();
  DeviceCapabilities? _caps;
  String? _statusMsg;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  Future<void> _prepare() async {
    final camStatus = await Permission.camera.request();
    if (!camStatus.isGranted) {
      setState(() => _statusMsg = 'Camera permission is required for height scanning.');
      return;
    }

    final caps = await _bridge.checkCapabilities();
    if (!mounted) return;
    setState(() => _caps = caps);
  }

  @override
  Widget build(BuildContext context) {
    final caps = _caps;
    return Scaffold(
      appBar: AppBar(title: const Text('Smart AI Height Scanner (Phase 1 & 2 PoC)')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: caps == null
            ? Center(
                child: _statusMsg != null
                    ? Text(_statusMsg!, textAlign: TextAlign.center)
                    : const CircularProgressIndicator(),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Device Tier: ${caps.tier}',
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 8),
                          Text('ARCore Supported: ${caps.arSupported} (${caps.availability})'),
                          Text('Raw Depth API: ${caps.rawDepthSupported}'),
                          Text('Smooth Depth API: ${caps.smoothDepthSupported}'),
                        ],
                      ),
                    ),
                  ),
                  const Spacer(),
                  ElevatedButton(
                    onPressed: caps.arSupported
                        ? () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => PocScannerScreen(capabilities: caps),
                              ),
                            );
                          }
                        : null,
                    style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
                    child: Text(
                      caps.arSupported
                          ? 'Launch Phase 1 & 2 Live PoC'
                          : 'ARCore Not Supported on This Device',
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
