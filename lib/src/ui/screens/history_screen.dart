import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../models/measurement_record.dart';
import '../../services/local_storage_service.dart';
import '../../theme/app_theme.dart';

class HistoryScreen extends StatefulWidget {
  final bool preferMetric;

  const HistoryScreen({super.key, required this.preferMetric});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  List<MeasurementRecord> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await LocalStorageService.instance.getMeasurements();
    if (!mounted) return;
    setState(() {
      _items = list;
      _loading = false;
    });
  }

  Future<void> _deleteItem(int id) async {
    await LocalStorageService.instance.deleteMeasurement(id);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Measurement History'),
        actions: [
          if (_items.isNotEmpty)
            IconButton(
              tooltip: 'Clear All',
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: () async {
                await LocalStorageService.instance.clearAllMeasurements();
                _load();
              },
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? const Center(
                  child: Text('No saved measurements yet.', style: TextStyle(color: AppColors.textSecondary)),
                )
              : ListView(
                  padding: const EdgeInsets.all(18),
                  children: [
                    if (_items.length >= 2) ...[
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Height Trend (cm)',
                                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                              const SizedBox(height: 12),
                              SizedBox(
                                height: 140,
                                width: double.infinity,
                                child: CustomPaint(
                                  painter: _TrendChartPainter(
                                    values: _items.reversed.map((e) => e.heightCm).toList(),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    ..._items.map((m) {
                      final dateStr =
                          '${m.createdAt.year}-${m.createdAt.month.toString().padLeft(2, '0')}-${m.createdAt.day.toString().padLeft(2, '0')} '
                          '${m.createdAt.hour.toString().padLeft(2, '0')}:${m.createdAt.minute.toString().padLeft(2, '0')}';
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          title: Text(
                            widget.preferMetric
                                ? '${m.heightCm.toStringAsFixed(1)} cm (${m.feet}\' ${m.inches.toStringAsFixed(1)}")'
                                : '${m.feet}\' ${m.inches.toStringAsFixed(1)}" (${m.heightCm.toStringAsFixed(1)} cm)',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text('${m.label} • $dateStr • Conf ${m.confidencePercent.toStringAsFixed(0)}%'),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline_rounded, color: AppColors.textSecondary),
                            onPressed: m.id == null ? null : () => _deleteItem(m.id!),
                          ),
                        ),
                      );
                    }),
                  ],
                ),
    );
  }
}

class _TrendChartPainter extends CustomPainter {
  final List<double> values;

  _TrendChartPainter({required this.values});

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final minV = values.reduce(math.min) - 1.0;
    final maxV = values.reduce(math.max) + 1.0;
    final range = math.max(1.0, maxV - minV);

    final linePaint = Paint()
      ..color = AppColors.emerald
      ..strokeWidth = 3.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final path = Path();
    final points = <Offset>[];
    for (int i = 0; i < values.length; i++) {
      final x = (i / (values.length - 1)) * (size.width - 16) + 8;
      final normY = (values[i] - minV) / range;
      final y = size.height - 12 - normY * (size.height - 24);
      final pt = Offset(x, y);
      points.add(pt);
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }

    canvas.drawPath(path, linePaint);
    final dotPaint = Paint()..color = AppColors.emeraldDark;
    for (final p in points) {
      canvas.drawCircle(p, 4.5, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _TrendChartPainter oldDelegate) => oldDelegate.values != values;
}
