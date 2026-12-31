class DeviceCapabilities {
  final bool arSupported;
  final String availability;
  final bool rawDepthSupported;
  final bool smoothDepthSupported;
  final String tier;

  const DeviceCapabilities({
    required this.arSupported,
    required this.availability,
    required this.rawDepthSupported,
    required this.smoothDepthSupported,
    required this.tier,
  });

  factory DeviceCapabilities.fromMap(Map<dynamic, dynamic> map) {
    return DeviceCapabilities(
      arSupported: map['arSupported'] == true,
      availability: (map['availability'] ?? 'UNKNOWN').toString(),
      rawDepthSupported: map['rawDepthSupported'] == true,
      smoothDepthSupported: map['smoothDepthSupported'] == true,
      tier: (map['tier'] ?? 'TIER_3_NO_ARCORE').toString(),
    );
  }
}

class ArTelemetry {
  final bool tracking;
  final bool floorLocked;
  final double? cameraHeightM;
  final double? personDistanceM;
  final double depthConfidence;
  final double pitchDeg;
  final double rollDeg;
  final double? heightCm;
  final bool personDetected;
  final bool fullBodyVisible;
  final bool postureValid;
  final double? headTopX;
  final double? headTopY;
  final double? footBottomX;
  final double? footBottomY;
  final double avgVisibility;
  final List<double> landmarks; // [x, y, visibility] * 33

  const ArTelemetry({
    required this.tracking,
    required this.floorLocked,
    this.cameraHeightM,
    this.personDistanceM,
    required this.depthConfidence,
    required this.pitchDeg,
    required this.rollDeg,
    this.heightCm,
    required this.personDetected,
    required this.fullBodyVisible,
    required this.postureValid,
    this.headTopX,
    this.headTopY,
    this.footBottomX,
    this.footBottomY,
    required this.avgVisibility,
    required this.landmarks,
  });

  factory ArTelemetry.fromMap(Map<dynamic, dynamic> map) {
    final rawLm = map['landmarks'] as List<dynamic>? ?? const [];
    return ArTelemetry(
      tracking: map['tracking'] == true,
      floorLocked: map['floorLocked'] == true,
      cameraHeightM: (map['cameraHeightM'] as num?)?.toDouble(),
      personDistanceM: (map['personDistanceM'] as num?)?.toDouble(),
      depthConfidence: (map['depthConfidence'] as num?)?.toDouble() ?? 0.0,
      pitchDeg: (map['pitchDeg'] as num?)?.toDouble() ?? 0.0,
      rollDeg: (map['rollDeg'] as num?)?.toDouble() ?? 0.0,
      heightCm: (map['heightCm'] as num?)?.toDouble(),
      personDetected: map['personDetected'] == true,
      fullBodyVisible: map['fullBodyVisible'] == true,
      postureValid: map['postureValid'] == true,
      headTopX: (map['headTopX'] as num?)?.toDouble(),
      headTopY: (map['headTopY'] as num?)?.toDouble(),
      footBottomX: (map['footBottomX'] as num?)?.toDouble(),
      footBottomY: (map['footBottomY'] as num?)?.toDouble(),
      avgVisibility: (map['avgVisibility'] as num?)?.toDouble() ?? 0.0,
      landmarks: rawLm.map((e) => (e as num).toDouble()).toList(),
    );
  }
}
