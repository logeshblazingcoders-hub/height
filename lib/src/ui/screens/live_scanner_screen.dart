import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../logic/height_aggregator.dart';
import '../../logic/positioning_guide.dart';
import '../../models/ar_telemetry.dart';
import '../../models/measurement_record.dart';
import '../../services/ar_bridge_service.dart';
import '../../theme/app_theme.dart';
import 'result_screen.dart';

class LiveScannerScreen extends StatefulWidget {
  final DeviceCapabilities capabilities;
  final AppSettings settings;

  const LiveScannerScreen({
    super.key,
    required this.capabilities,
    required this.settings,
  });

  @override
  State<LiveScannerScreen> createState() => _LiveScannerScreenState();
}

class _LiveScannerScreenState extends State<LiveScannerScreen> {
  final _bridge = ArBridgeService();
  late final HeightAggregator _aggregator;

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
  DateTime? _greenSince;
  bool _wasGreen = false;
  DateTime? _lastSpokenAt;

  @override
  void initState() {
    super.initState();
    _aggregator = HeightAggregator(
      targetFrames: 20,
      confidenceThreshold: widget.settings.confidenceThreshold,
    );
    _initAr();
  }

  Future<void> _initAr() async {
    try {
      final start = await _bridge.startSession();
      if (!mounted) return;
      setState(() {
        _textureId = start.textureId;
        if (!start.modelAvailable) {
          _errorText = start.modelError ?? 'Pose model missing in assets.';
        }
      });
      _sub = _bridge.telemetryStream().listen((telemetry) async {
        if (!mounted) return;
        final guide = PositioningEvaluator.evaluate(telemetry, settings: widget.settings);

        // Haptic + Voice cue when transitioning into GREEN
        if (guide.readyToScan && !_wasGreen) {
          _wasGreen = true;
          if (widget.settings.hapticFeedback) {
            HapticFeedback.mediumImpact();
          }
          final now = DateTime.now();
          if (widget.settings.voiceGuidance &&
              (_lastSpokenAt == null || now.difference(_lastSpokenAt!).inSeconds >= 4)) {
            _lastSpokenAt = now;
            _bridge.speak('Perfect position. Hold steady.');
          }
        } else if (!guide.readyToScan) {
          _wasGreen = false;
        }

        // Auto-capture after staying GREEN for 800 ms
        if (widget.settings.autoCapture && !_scanning) {
          if (guide.readyToScan) {
            _greenSince ??= DateTime.now();
            if (DateTime.now().difference(_greenSince!).inMilliseconds >= 800) {
              _aggregator.clear();
              _scanning = true;
            }
          } else {
            _greenSince = null;
          }
        }

        if (_scanning) {
          if (guide.readyToScan) {
            _aggregator.addSample(telemetry);
            if (_aggregator.isComplete) {
              _scanning = false;
              _greenSince = null;
              if (widget.settings.hapticFeedback) {
                HapticFeedback.heavyImpact();
              }
              if (widget.settings.voiceGuidance) {
                _bridge.speak('Scan complete.');
              }
              final result = _aggregator.computeResult();
              await _openResult(result);
              return;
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

  Future<void> _openResult(HeightMeasurementResult result) async {
    final rescan = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ResultScreen(
          result: result,
          deviceTier: widget.capabilities.tier,
          preferMetric: widget.settings.preferMetric,
        ),
      ),
    );
    if (!mounted) return;
    if (rescan == true) {
      _aggregator.clear();
      setState(() {
        _scanning = false;
        _greenSince = null;
      });
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _bridge.stopSession();
    super.dispose();
  }

  void _manualMeasure() {
    _aggregator.clear();
    setState(() => _scanning = true);
  }

  @override
  Widget build(BuildContext context) {
    final t = _latest;
    final bannerColor = switch (_guidance.status) {
      GuidanceStatus.green => AppColors.emeraldDark,
      GuidanceStatus.amber => AppColors.amber,
      GuidanceStatus.red => AppColors.red,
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
              const Center(child: CircularProgressIndicator(color: AppColors.emerald)),

            CustomPaint(painter: _TargetFramePainter(status: _guidance.status)),

            if (t != null) CustomPaint(painter: _PoseOverlayPainter(telemetry: t)),

            // Top Bar + Guidance Pill
            Positioned(
              top: 12,
              left: 14,
              right: 14,
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _glassCircleBtn(Icons.arrow_back_rounded, () => Navigator.of(context).pop()),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          widget.capabilities.tier.replaceAll('_', ' '),
                          style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600),
                        ),
                      ),
                      _glassCircleBtn(Icons.refresh_rounded, _bridge.resetFloor),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: bannerColor.withAlpha(230),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      _scanning
                          ? 'Scanning... Hold Steady (${_aggregator.sampleCount}/${_aggregator.targetFrames})'
                          : _guidance.message,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  if (_errorText != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.red.shade900,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(_errorText!, style: const TextStyle(color: Colors.white, fontSize: 12)),
                    ),
                  ],
                ],
              ),
            ),

            // Bottom Frosted Telemetry Pills + Measure CTA
            Positioned(
              bottom: 18,
              left: 16,
              right: 16,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_scanning) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: _aggregator.progress,
                        minHeight: 7,
                        backgroundColor: Colors.white24,
                        color: AppColors.emerald,
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _frostedMetric('Cam H', t?.cameraHeightM != null ? '${t!.cameraHeightM!.toStringAsFixed(2)}m' : '--'),
                      _frostedMetric('Dist', t?.personDistanceM != null ? '${t!.personDistanceM!.toStringAsFixed(2)}m' : '--'),
                      _frostedMetric('Tilt', t != null ? '${t.pitchDeg.toStringAsFixed(1)}°' : '--'),
                      _frostedMetric('Live', t?.heightCm != null ? '${t!.heightCm!.toStringAsFixed(1)}cm' : '--'),
                    ],
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _guidance.readyToScan && !_scanning ? _manualMeasure : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.emerald,
                        disabledBackgroundColor: Colors.white24,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                      child: Text(
                        _scanning ? 'Scanning (${_aggregator.sampleCount}/${_aggregator.targetFrames})' : 'Measure Height',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _glassCircleBtn(IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
        child: Icon(icon, color: Colors.white, size: 22),
      ),
    );
  }

  Widget _frostedMetric(String label, String value) {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
              decoration: BoxDecoration(
                color: Colors.black.withAlpha(135),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white24),
              ),
              child: Column(
                children: [
                  Text(label, style: const TextStyle(color: Colors.white60, fontSize: 11)),
                  const SizedBox(height: 2),
                  Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TargetFramePainter extends CustomPainter {
  final GuidanceStatus status;

  _TargetFramePainter({required this.status});

  @override
  void paint(Canvas canvas, Size size) {
    final frameRect = Rect.fromLTRB(
      size.width * 0.22,
      size.height * 0.08,
      size.width * 0.78,
      size.height * 0.92,
    );

    final borderColor = switch (status) {
      GuidanceStatus.green => AppColors.emerald,
      GuidanceStatus.amber => AppColors.amber,
      GuidanceStatus.red => AppColors.red,
    };

    final outerPath = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height))
      ..addRRect(RRect.fromRectAndRadius(frameRect, const Radius.circular(18)))
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(outerPath, Paint()..color = Colors.black.withAlpha(70));

    if (status == GuidanceStatus.green) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(frameRect, const Radius.circular(18)),
        Paint()
          ..color = borderColor.withAlpha(90)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8.0,
      );
    }

    canvas.drawRRect(
      RRect.fromRectAndRadius(frameRect, const Radius.circular(18)),
      Paint()
        ..color = borderColor.withAlpha(180)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );

    final bracketPaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.0
      ..strokeCap = StrokeCap.round;

    const cLen = 28.0;
    canvas.drawLine(frameRect.topLeft, frameRect.topLeft + const Offset(cLen, 0), bracketPaint);
    canvas.drawLine(frameRect.topLeft, frameRect.topLeft + const Offset(0, cLen), bracketPaint);
    canvas.drawLine(frameRect.topRight, frameRect.topRight + const Offset(-cLen, 0), bracketPaint);
    canvas.drawLine(frameRect.topRight, frameRect.topRight + const Offset(0, cLen), bracketPaint);
    canvas.drawLine(frameRect.bottomLeft, frameRect.bottomLeft + const Offset(cLen, 0), bracketPaint);
    canvas.drawLine(frameRect.bottomLeft, frameRect.bottomLeft + const Offset(0, -cLen), bracketPaint);
    canvas.drawLine(frameRect.bottomRight, frameRect.bottomRight + const Offset(-cLen, 0), bracketPaint);
    canvas.drawLine(frameRect.bottomRight, frameRect.bottomRight + const Offset(0, -cLen), bracketPaint);

    final guidePaint = Paint()
      ..color = borderColor.withAlpha(120)
      ..strokeWidth = 1.5;

    final headGuideY = frameRect.top + frameRect.height * 0.08;
    final footGuideY = frameRect.bottom - frameRect.height * 0.06;
    _drawDashedLine(canvas, Offset(frameRect.left + 16, headGuideY), Offset(frameRect.right - 16, headGuideY), guidePaint);
    _drawDashedLine(canvas, Offset(frameRect.left + 16, footGuideY), Offset(frameRect.right - 16, footGuideY), guidePaint);
  }

  void _drawDashedLine(Canvas canvas, Offset start, Offset end, Paint paint) {
    const dashWidth = 8.0;
    const dashSpace = 6.0;
    double x = start.dx;
    while (x < end.dx) {
      final nextX = (x + dashWidth).clamp(start.dx, end.dx);
      canvas.drawLine(Offset(x, start.dy), Offset(nextX, start.dy), paint);
      x += dashWidth + dashSpace;
    }
  }

  @override
  bool shouldRepaint(covariant _TargetFramePainter oldDelegate) => oldDelegate.status != status;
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
      canvas.drawCircle(Offset(x, y), 3.5, pointPaint);
    }

    if (telemetry.headTopY != null) {
      final headY = telemetry.headTopY! * size.height;
      canvas.drawLine(
        Offset(size.width * 0.22, headY),
        Offset(size.width * 0.78, headY),
        Paint()
          ..color = Colors.greenAccent
          ..strokeWidth = 2.0,
      );
    }

    if (telemetry.footBottomY != null) {
      final footY = telemetry.footBottomY! * size.height;
      canvas.drawLine(
        Offset(size.width * 0.22, footY),
        Offset(size.width * 0.78, footY),
        Paint()
          ..color = Colors.lightBlueAccent
          ..strokeWidth = 2.0,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PoseOverlayPainter oldDelegate) => true;
}
