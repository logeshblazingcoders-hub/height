import '../models/ar_telemetry.dart';
import '../models/measurement_record.dart';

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
  static PositioningGuidance evaluate(ArTelemetry t, {AppSettings settings = const AppSettings()}) {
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

    if (t.pitchDeg.abs() > settings.maxTiltDeg || t.rollDeg.abs() > settings.maxTiltDeg) {
      return const PositioningGuidance(
        status: GuidanceStatus.red,
        message: 'RED – Straighten Camera (Keep Level)',
        readyToScan: false,
      );
    }

    final minCamH = settings.targetCamHeightM - 0.22;
    final maxCamH = settings.targetCamHeightM + 0.25;
    final camH = t.cameraHeightM;
    if (camH != null && camH < minCamH) {
      return PositioningGuidance(
        status: GuidanceStatus.red,
        message: 'RED – Raise Camera (~${settings.targetCamHeightM.toStringAsFixed(1)} m)',
        readyToScan: false,
      );
    }
    if (camH != null && camH > maxCamH) {
      return PositioningGuidance(
        status: GuidanceStatus.red,
        message: 'RED – Lower Camera (~${settings.targetCamHeightM.toStringAsFixed(1)} m)',
        readyToScan: false,
      );
    }

    final minDist = settings.targetDistanceM - 0.75;
    final maxDist = settings.targetDistanceM + 0.80;
    final dist = t.personDistanceM;
    if (dist != null && dist < minDist) {
      return PositioningGuidance(
        status: GuidanceStatus.red,
        message: 'RED – Move Back (~${settings.targetDistanceM.toStringAsFixed(1)} m)',
        readyToScan: false,
      );
    }
    if (dist != null && dist > maxDist) {
      return PositioningGuidance(
        status: GuidanceStatus.red,
        message: 'RED – Move Closer (~${settings.targetDistanceM.toStringAsFixed(1)} m)',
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
