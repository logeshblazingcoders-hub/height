class MeasurementRecord {
  final int? id;
  final String label;
  final double heightCm;
  final int feet;
  final double inches;
  final double confidencePercent;
  final double stdDevCm;
  final String deviceTier;
  final DateTime createdAt;

  const MeasurementRecord({
    this.id,
    required this.label,
    required this.heightCm,
    required this.feet,
    required this.inches,
    required this.confidencePercent,
    required this.stdDevCm,
    required this.deviceTier,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'label': label,
      'height_cm': heightCm,
      'feet': feet,
      'inches': inches,
      'confidence_percent': confidencePercent,
      'std_dev_cm': stdDevCm,
      'device_tier': deviceTier,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory MeasurementRecord.fromMap(Map<String, dynamic> map) {
    return MeasurementRecord(
      id: map['id'] as int?,
      label: (map['label'] ?? 'Scan').toString(),
      heightCm: (map['height_cm'] as num).toDouble(),
      feet: (map['feet'] as num).toInt(),
      inches: (map['inches'] as num).toDouble(),
      confidencePercent: (map['confidence_percent'] as num).toDouble(),
      stdDevCm: (map['std_dev_cm'] as num).toDouble(),
      deviceTier: (map['device_tier'] ?? '').toString(),
      createdAt: DateTime.parse(map['created_at'].toString()),
    );
  }
}

class AppSettings {
  final double targetCamHeightM;
  final double targetDistanceM;
  final double maxTiltDeg;
  final double confidenceThreshold;
  final bool preferMetric;
  final bool autoCapture;
  final bool voiceGuidance;
  final bool hapticFeedback;

  const AppSettings({
    this.targetCamHeightM = 1.0,
    this.targetDistanceM = 3.0,
    this.maxTiltDeg = 4.5,
    this.confidenceThreshold = 70.0,
    this.preferMetric = true,
    this.autoCapture = true,
    this.voiceGuidance = true,
    this.hapticFeedback = true,
  });

  AppSettings copyWith({
    double? targetCamHeightM,
    double? targetDistanceM,
    double? maxTiltDeg,
    double? confidenceThreshold,
    bool? preferMetric,
    bool? autoCapture,
    bool? voiceGuidance,
    bool? hapticFeedback,
  }) {
    return AppSettings(
      targetCamHeightM: targetCamHeightM ?? this.targetCamHeightM,
      targetDistanceM: targetDistanceM ?? this.targetDistanceM,
      maxTiltDeg: maxTiltDeg ?? this.maxTiltDeg,
      confidenceThreshold: confidenceThreshold ?? this.confidenceThreshold,
      preferMetric: preferMetric ?? this.preferMetric,
      autoCapture: autoCapture ?? this.autoCapture,
      voiceGuidance: voiceGuidance ?? this.voiceGuidance,
      hapticFeedback: hapticFeedback ?? this.hapticFeedback,
    );
  }
}
