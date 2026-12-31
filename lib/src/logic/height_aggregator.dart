import 'dart:math' as math;
import '../models/ar_telemetry.dart';

class HeightMeasurementResult {
  final double heightCm;
  final int feet;
  final double inches;
  final double confidencePercent;
  final int validFrameCount;
  final double stdDevCm;
  final bool accepted;
  final String? rejectionReason;

  const HeightMeasurementResult({
    required this.heightCm,
    required this.feet,
    required this.inches,
    required this.confidencePercent,
    required this.validFrameCount,
    required this.stdDevCm,
    required this.accepted,
    this.rejectionReason,
  });
}

class HeightAggregator {
  final int targetFrames;
  final double confidenceThreshold;
  final List<ArTelemetry> _samples = [];

  HeightAggregator({this.targetFrames = 20, this.confidenceThreshold = 70.0});

  int get sampleCount => _samples.length;
  double get progress => (_samples.length / targetFrames).clamp(0.0, 1.0);
  bool get isComplete => _samples.length >= targetFrames;

  void addSample(ArTelemetry t) {
    if (t.heightCm != null && t.tracking && t.personDetected && t.fullBodyVisible) {
      _samples.add(t);
    }
  }

  void clear() => _samples.clear();

  HeightMeasurementResult computeResult() {
    if (_samples.length < 10) {
      return const HeightMeasurementResult(
        heightCm: 0,
        feet: 0,
        inches: 0,
        confidencePercent: 0,
        validFrameCount: 0,
        stdDevCm: 0,
        accepted: false,
        rejectionReason: 'Insufficient valid frames. Please rescan.',
      );
    }

    final heights = _samples.map((e) => e.heightCm!).toList()..sort();
    final median = heights[heights.length ~/ 2];

    // MAD (Median Absolute Deviation) outlier rejection
    final absDevs = heights.map((h) => (h - median).abs()).toList()..sort();
    final mad = math.max(0.5, absDevs[absDevs.length ~/ 2]);

    final filtered = <ArTelemetry>[];
    for (final s in _samples) {
      if ((s.heightCm! - median).abs() <= 2.0 * mad) {
        filtered.add(s);
      }
    }

    if (filtered.length < 8) {
      return HeightMeasurementResult(
        heightCm: median,
        feet: 0,
        inches: 0,
        confidencePercent: 40,
        validFrameCount: filtered.length,
        stdDevCm: 99,
        accepted: false,
        rejectionReason: 'High frame variance. Hold steady and rescan.',
      );
    }

    final meanH = filtered.map((e) => e.heightCm!).reduce((a, b) => a + b) / filtered.length;
    final variance = filtered
            .map((e) => math.pow(e.heightCm! - meanH, 2))
            .reduce((a, b) => a + b) /
        filtered.length;
    final stdDev = math.sqrt(variance);

    final avgDepthConf =
        filtered.map((e) => e.depthConfidence).reduce((a, b) => a + b) / filtered.length;
    final avgPoseVis =
        filtered.map((e) => e.avgVisibility).reduce((a, b) => a + b) / filtered.length;

    // Composite confidence (0-100%)
    final stabilityScore = (1.0 - (stdDev / 3.0)).clamp(0.0, 1.0);
    final floorScore = filtered.every((e) => e.floorLocked) ? 1.0 : 0.4;
    final confidence = ((avgDepthConf * 0.35 +
                avgPoseVis * 0.25 +
                stabilityScore * 0.25 +
                floorScore * 0.15) *
            100.0)
        .clamp(0.0, 100.0);

    final totalInches = meanH / 2.54;
    final feet = totalInches ~/ 12;
    final inches = totalInches - (feet * 12);

    final accepted = confidence >= confidenceThreshold;
    return HeightMeasurementResult(
      heightCm: meanH,
      feet: feet,
      inches: inches,
      confidencePercent: confidence,
      validFrameCount: filtered.length,
      stdDevCm: stdDev,
      accepted: accepted,
      rejectionReason: accepted
          ? null
          : 'Low confidence (${confidence.toStringAsFixed(0)}%). Ensure good lighting & floor lock.',
    );
  }
}
