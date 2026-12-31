import '../models/ar_telemetry.dart';

enum GuidanceStatus { red, amber, green }

class PositioningGuidance {
  final GuidanceStatus status;
  final String message;
  final bool readyToScan;

  const PositioningGuidance({
    required this.status,
    required this.message,
    required this.readyToScan,
  });
}

class PositioningEvaluator {
  // Configurable targets from implementation plan
  static const double targetCamHeightMin = 0.80;
  static const double targetCamHeightMax = 1.25;
  static const double targetDistMin = 2.20;
  static const double targetDistMax = 3.80;
  static const double maxPitchErrorDeg = 4.5;
  static const double maxRollErrorDeg = 3.5;

  static PositioningGuidance evaluate(ArTelemetry t) {
    if (!t.tracking || !t.floorLocked) {
      return const PositioningGuidance(
        status: GuidanceStatus.red,
        message: 'RED – Point Slowly at Floor to Calibrate',
        readyToScan: false,
      );
    }

    if (!t.personDetected) {
      return const PositioningGuidance(
        status: GuidanceStatus.red,
        message: 'RED – Stand in Front of Camera',
        readyToScan: false,
      );
    }

    if (!t.fullBodyVisible) {
      return const PositioningGuidance(
        status: GuidanceStatus.red,
        message: 'RED – Fit Full Body Inside Frame',
        readyToScan: false,
      );
    }

    final hx = t.headTopX ?? 0.5;
    final fx = t.footBottomX ?? 0.5;
    if (hx < 0.22 || hx > 0.78 || fx < 0.22 || fx > 0.78) {
      return const PositioningGuidance(
        status: GuidanceStatus.red,
        message: 'RED – Center Yourself Inside Frame',
        readyToScan: false,
      );
    }

    if (t.pitchDeg.abs() > maxPitchErrorDeg || t.rollDeg.abs() > maxRollErrorDeg) {
      return const PositioningGuidance(
        status: GuidanceStatus.red,
        message: 'RED – Straighten Camera (Keep Level)',
        readyToScan: false,
      );
    }

    final camH = t.cameraHeightM;
    if (camH != null && camH < targetCamHeightMin) {
      return const PositioningGuidance(
        status: GuidanceStatus.red,
        message: 'RED – Raise Camera (~1.0 m)',
        readyToScan: false,
      );
    }
    if (camH != null && camH > targetCamHeightMax) {
      return const PositioningGuidance(
        status: GuidanceStatus.red,
        message: 'RED – Lower Camera (~1.0 m)',
        readyToScan: false,
      );
    }

    final dist = t.personDistanceM;
    if (dist != null && dist < targetDistMin) {
      return const PositioningGuidance(
        status: GuidanceStatus.red,
        message: 'RED – Move Back (~3.0 m)',
        readyToScan: false,
      );
    }
    if (dist != null && dist > targetDistMax) {
      return const PositioningGuidance(
        status: GuidanceStatus.red,
        message: 'RED – Move Closer (~3.0 m)',
        readyToScan: false,
      );
    }

    if (!t.postureValid) {
      return const PositioningGuidance(
        status: GuidanceStatus.amber,
        message: 'AMBER – Stand Straight & Face Camera',
        readyToScan: false,
      );
    }

    if (t.heightCm == null) {
      return const PositioningGuidance(
        status: GuidanceStatus.amber,
        message: 'AMBER – Move Slightly to Refresh Depth',
        readyToScan: false,
      );
    }

    return const PositioningGuidance(
      status: GuidanceStatus.green,
      message: 'GREEN – Perfect Position',
      readyToScan: true,
    );
  }
}
