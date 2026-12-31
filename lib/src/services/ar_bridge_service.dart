import 'package:flutter/services.dart';
import '../models/ar_telemetry.dart';

class ArSessionStartResult {
  final int textureId;
  final bool modelAvailable;
  final String? modelError;

  const ArSessionStartResult({
    required this.textureId,
    required this.modelAvailable,
    this.modelError,
  });
}

class ArBridgeService {
  static const _methodChannel = MethodChannel('smart_ai_height/ar_control');
  static const _eventChannel = EventChannel('smart_ai_height/ar_stream');

  Stream<ArTelemetry>? _telemetryStream;

  Future<DeviceCapabilities> checkCapabilities() async {
    final res = await _methodChannel.invokeMethod<Map<dynamic, dynamic>>('checkCapabilities');
    return DeviceCapabilities.fromMap(res ?? const {});
  }

  Future<ArSessionStartResult> startSession() async {
    final res = await _methodChannel.invokeMethod<Map<dynamic, dynamic>>('startSession');
    return ArSessionStartResult(
      textureId: (res?['textureId'] as num?)?.toInt() ?? -1,
      modelAvailable: res?['modelAvailable'] == true,
      modelError: res?['modelError']?.toString(),
    );
  }

  Future<void> stopSession() async {
    await _methodChannel.invokeMethod('stopSession');
  }

  Future<void> resetFloor() async {
    await _methodChannel.invokeMethod('resetFloor');
  }

  Future<void> speak(String text) async {
    await _methodChannel.invokeMethod('speak', {'text': text});
  }

  Stream<ArTelemetry> telemetryStream() {
    _telemetryStream ??= _eventChannel
        .receiveBroadcastStream()
        .map((event) => ArTelemetry.fromMap(event as Map<dynamic, dynamic>));
    return _telemetryStream!;
  }
}
