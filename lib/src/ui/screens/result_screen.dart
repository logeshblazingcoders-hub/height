import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../logic/height_aggregator.dart';
import '../../models/measurement_record.dart';
import '../../services/local_storage_service.dart';
import '../../theme/app_theme.dart';

class ResultScreen extends StatefulWidget {
  final HeightMeasurementResult result;
  final String deviceTier;
  final bool preferMetric;

  const ResultScreen({
    super.key,
    required this.result,
    required this.deviceTier,
    required this.preferMetric,
  });

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  final _labelController = TextEditingController(text: 'Me');
  bool _saved = false;

  @override
  void dispose() {
    _labelController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saved) return;
    final record = MeasurementRecord(
      label: _labelController.text.trim().isEmpty ? 'Scan' : _labelController.text.trim(),
      heightCm: widget.result.heightCm,
      feet: widget.result.feet,
      inches: widget.result.inches,
      confidencePercent: widget.result.confidencePercent,
      stdDevCm: widget.result.stdDevCm,
      deviceTier: widget.deviceTier,
      createdAt: DateTime.now(),
    );
    await LocalStorageService.instance.insertMeasurement(record);
    if (!mounted) return;
    setState(() => _saved = true);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Measurement saved to offline history')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.result;

    return Scaffold(
      appBar: AppBar(title: const Text('Measurement Result')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (!r.accepted)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    const Icon(Icons.warning_amber_rounded, color: AppColors.red, size: 52),
                    const SizedBox(height: 14),
                    const Text(
                      'Low Confidence Scan',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      r.rejectionReason ?? 'Please rescan in better lighting with full body visible.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 14),
                    ),
                  ],
                ),
              ),
            )
          else ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Text(
                      widget.preferMetric
                          ? '${r.heightCm.toStringAsFixed(1)} cm'
                          : '${r.feet}\' ${r.inches.toStringAsFixed(1)}"',
                      style: const TextStyle(
                        fontSize: 44,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                        letterSpacing: -1,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.preferMetric
                          ? '${r.feet}\' ${r.inches.toStringAsFixed(1)}"'
                          : '${r.heightCm.toStringAsFixed(1)} cm',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: 132,
                      height: 132,
                      child: CustomPaint(
                        painter: _ConfidenceGaugePainter(percent: r.confidencePercent),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${r.confidencePercent.toStringAsFixed(0)}%',
                                style: const TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.emeraldDark,
                                ),
                              ),
                              const Text(
                                'Confidence',
                                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _stat('Frames', '${r.validFrameCount}'),
                        _stat('Stability SD', '${r.stdDevCm.toStringAsFixed(2)} cm'),
                        _stat('Tier', widget.deviceTier.startsWith('TIER_1') ? 'Tier 1' : 'Tier 2'),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _labelController,
              decoration: InputDecoration(
                labelText: 'Profile / Label (e.g., Me, John)',
                filled: true,
                fillColor: AppColors.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _saved ? null : _save,
              icon: Icon(_saved ? Icons.check_rounded : Icons.bookmark_add_rounded),
              label: Text(_saved ? 'Saved to History' : 'Save to History',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.emerald,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ],
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).pop(true),
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Rescan', style: TextStyle(fontWeight: FontWeight.w700)),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 15),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _stat(String label, String value) {
    return Column(
      children: [
        Text(label, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
        const SizedBox(height: 2),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
      ],
    );
  }
}

class _ConfidenceGaugePainter extends CustomPainter {
  final double percent;

  _ConfidenceGaugePainter({required this.percent});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width / 2) - 8;

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = AppColors.border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10,
    );

    final sweep = (percent.clamp(0, 100) / 100) * 2 * math.pi;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      sweep,
      false,
      Paint()
        ..color = AppColors.emerald
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _ConfidenceGaugePainter oldDelegate) => oldDelegate.percent != percent;
}
