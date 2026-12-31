import 'dart:async';
import 'package:flutter/material.dart';
import '../logic/height_aggregator.dart';
import '../logic/positioning_guide.dart';
import '../models/ar_telemetry.dart';
import '../services/ar_bridge_service.dart';

class PocScannerScreen extends StatefulWidget {
  final DeviceCapabilities capabilities;

  const PocScannerScreen({super.key, required this.capabilities});

  @override
  State<PocScannerScreen> createState() => _PocScannerScreenState();
}

class _PocScannerScreenState extends State<PocScannerScreen> {
  final _bridge = ArBridgeService();
  final _aggregator = HeightAggregator(targetFrames: 20);

  int? _textureId;
  String? _errorText;
  StreamSubscription<ArTelemetry>? _sub;
  ArTelemetry? _latest;
  PositioningGuidance _guidance = const PositioningGuidance(
    status: GuidanceStatus.red,
    message: 'Initializing ARCore & MediaPipe...',
    readyToScan: false,
  );
  bool _scanning = false;
  HeightMeasurementResult? _result;

  @override
  void initState() {
    super.initState();
    _initAr();
  }

  Future<void> _initAr() async {
    try {
      final start = await _bridge.startSession();
      if (!mounted) return;
      setState(() {
        _textureId = start.textureId;
        if (!start.modelAvailable) {
          _errorText = start.modelError ?? 'pose_landmarker_full.task missing in android/app/src/main/assets/';
        }
      });
      _sub = _bridge.telemetryStream().listen((telemetry) {
        if (!mounted) return;
        final guide = PositioningEvaluator.evaluate(telemetry);

        if (_scanning && _result == null) {
          if (guide.readyToScan) {
            _aggregator.addSample(telemetry);
            if (_aggregator.isComplete) {
              _result = _aggregator.computeResult();
              _scanning = false;
            }
          }
        }

        setState(() {
          _latest = telemetry;
          _guidance = guide;
        });
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorText = 'Failed to start AR session: $e');
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _bridge.stopSession();
    super.dispose();
  }

  void _startScan() {
    _aggregator.clear();
    setState(() {
      _result = null;
      _scanning = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = _latest;
    final bannerColor = switch (_guidance.status) {
      GuidanceStatus.green => Colors.green.shade700,
      GuidanceStatus.amber => Colors.orange.shade700,
      GuidanceStatus.red => Colors.red.shade700,
    };

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_textureId != null && _textureId! >= 0)
              Texture(textureId: _textureId!)
            else
              const Center(child: CircularProgressIndicator()),

            if (t != null)
              CustomPaint(
                painter: _PoseOverlayPainter(telemetry: t),
              ),

            // Top Guidance Banner + Tier Badge
            Positioned(
              top: 12,
              left: 12,
              right: 12,
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.black87,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      'PoC Mode • ${widget.capabilities.tier}',
                      style: const TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: bannerColor.withAlpha(230),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _guidance.message,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  if (_errorText != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.red.shade900,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        _errorText!,
                        style: const TextStyle(color: Colors.white, fontSize: 12),
                      ),
                    ),
                  ],
                ],
              ),
            ),

            // Bottom Telemetry & Controls
            Positioned(
              bottom: 16,
              left: 16,
              right: 16,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_result != null) _buildResultCard(_result!),
                  if (_scanning) ...[
                    LinearProgressIndicator(value: _aggregator.progress),
                    const SizedBox(height: 8),
                    Text(
                      'Capturing frames: ${_aggregator.sampleCount} / ${_aggregator.targetFrames}',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                  ],
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.black87,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _metricChip('Cam H', t?.cameraHeightM != null ? '${t!.cameraHeightM!.toStringAsFixed(2)}m' : '--'),
                        _metricChip('Dist', t?.personDistanceM != null ? '${t!.personDistanceM!.toStringAsFixed(2)}m' : '--'),
                        _metricChip('Tilt', t != null ? '${t.pitchDeg.toStringAsFixed(1)}°' : '--'),
                        _metricChip('Live H', t?.heightCm != null ? '${t!.heightCm!.toStringAsFixed(1)}cm' : '--'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _bridge.resetFloor,
                          style: OutlinedButton.styleFrom(foregroundColor: Colors.white),
                          child: const Text('Reset Floor'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: ElevatedButton(
                          onPressed: _guidance.readyToScan && !_scanning ? _startScan : null,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          child: Text(_scanning ? 'Scanning...' : 'Measure Height'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _metricChip(String label, String value) {
    return Column(
      children: [
        Text(label, style: const TextStyle(color: Colors.white54, fontSize: 11)),
        const SizedBox(height: 2),
        Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
      ],
    );
  }

  Widget _buildResultCard(HeightMeasurementResult r) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: r.accepted ? Colors.green.shade900.withAlpha(235) : Colors.red.shade900.withAlpha(235),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          if (r.accepted) ...[
            Text(
              '${r.heightCm.toStringAsFixed(1)} cm  (${r.feet}\' ${r.inches.toStringAsFixed(1)}")',
              style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              'Confidence: ${r.confidencePercent.toStringAsFixed(0)}% • SD: ${r.stdDevCm.toStringAsFixed(2)} cm (${r.validFrameCount} frames)',
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ] else
            Text(
              r.rejectionReason ?? 'Scan rejected. Please try again.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
            ),
        ],
      ),
    );
  }
}

class _PoseOverlayPainter extends CustomPainter {
  final ArTelemetry telemetry;

  _PoseOverlayPainter({required this.telemetry});

  @override
  void paint(Canvas canvas, Size size) {
    final pointPaint = Paint()
      ..color = Colors.cyanAccent
      ..style = PaintingStyle.fill;

    for (int i = 0; i + 2 < telemetry.landmarks.length; i += 3) {
      final vis = telemetry.landmarks[i + 2];
      if (vis < 0.5) continue;
      final x = telemetry.landmarks[i] * size.width;
      final y = telemetry.landmarks[i + 1] * size.height;
      canvas.drawCircle(Offset(x, y), 4.0, pointPaint);
    }

    if (telemetry.headTopY != null) {
      final headY = telemetry.headTopY! * size.height;
      final headPaint = Paint()
        ..color = Colors.greenAccent
        ..strokeWidth = 2.5;
      canvas.drawLine(Offset(0, headY), Offset(size.width, headY), headPaint);
    }

    if (telemetry.footBottomY != null) {
      final footY = telemetry.footBottomY! * size.height;
      final footPaint = Paint()
        ..color = Colors.lightBlueAccent
        ..strokeWidth = 2.5;
      canvas.drawLine(Offset(0, footY), Offset(size.width, footY), footPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _PoseOverlayPainter oldDelegate) => true;
}
