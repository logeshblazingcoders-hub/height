import 'package:flutter/material.dart';
import '../../models/measurement_record.dart';
import '../../services/local_storage_service.dart';
import '../../theme/app_theme.dart';

class SettingsScreen extends StatefulWidget {
  final AppSettings initialSettings;

  const SettingsScreen({super.key, required this.initialSettings});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late AppSettings _s;

  @override
  void initState() {
    super.initState();
    _s = widget.initialSettings;
  }

  Future<void> _saveAndPop() async {
    await LocalStorageService.instance.saveSettings(_s);
    if (!mounted) return;
    Navigator.of(context).pop(_s);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scanner Settings'),
        actions: [
          TextButton(
            onPressed: _saveAndPop,
            child: const Text('Save', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _sliderTile(
                    title: 'Target Camera Height',
                    valueText: '${_s.targetCamHeightM.toStringAsFixed(2)} m',
                    value: _s.targetCamHeightM,
                    min: 0.8,
                    max: 1.3,
                    divisions: 10,
                    onChanged: (v) => setState(() => _s = _s.copyWith(targetCamHeightM: v)),
                  ),
                  _sliderTile(
                    title: 'Target Person Distance',
                    valueText: '${_s.targetDistanceM.toStringAsFixed(1)} m',
                    value: _s.targetDistanceM,
                    min: 2.2,
                    max: 4.0,
                    divisions: 9,
                    onChanged: (v) => setState(() => _s = _s.copyWith(targetDistanceM: v)),
                  ),
                  _sliderTile(
                    title: 'Max Tilt Tolerance',
                    valueText: '±${_s.maxTiltDeg.toStringAsFixed(1)}°',
                    value: _s.maxTiltDeg,
                    min: 2.0,
                    max: 8.0,
                    divisions: 12,
                    onChanged: (v) => setState(() => _s = _s.copyWith(maxTiltDeg: v)),
                  ),
                  _sliderTile(
                    title: 'Confidence Threshold',
                    valueText: '${_s.confidenceThreshold.toStringAsFixed(0)}%',
                    value: _s.confidenceThreshold,
                    min: 55.0,
                    max: 90.0,
                    divisions: 7,
                    onChanged: (v) => setState(() => _s = _s.copyWith(confidenceThreshold: v)),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Prefer Metric Units (cm)'),
                  subtitle: const Text('Primary readout in cm (secondary in ft/in)'),
                  value: _s.preferMetric,
                  activeThumbColor: AppColors.emerald,
                  onChanged: (v) => setState(() => _s = _s.copyWith(preferMetric: v)),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Auto-Capture on Green Position'),
                  subtitle: const Text('Automatically scan after holding Green for 0.8s'),
                  value: _s.autoCapture,
                  activeThumbColor: AppColors.emerald,
                  onChanged: (v) => setState(() => _s = _s.copyWith(autoCapture: v)),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Voice Guidance (Offline TTS)'),
                  subtitle: const Text('Speak cue on Green position & scan completion'),
                  value: _s.voiceGuidance,
                  activeThumbColor: AppColors.emerald,
                  onChanged: (v) => setState(() => _s = _s.copyWith(voiceGuidance: v)),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Haptic Vibration Feedback'),
                  subtitle: const Text('Vibrate when aligned and when scan finishes'),
                  value: _s.hapticFeedback,
                  activeThumbColor: AppColors.emerald,
                  onChanged: (v) => setState(() => _s = _s.copyWith(hapticFeedback: v)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sliderTile({
    required String title,
    required String valueText,
    required double value,
    required double min,
    required double max,
    required int divisions,
    required ValueChanged<double> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
            Text(valueText, style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.emeraldDark)),
          ],
        ),
        Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          divisions: divisions,
          activeColor: AppColors.emerald,
          onChanged: onChanged,
        ),
      ],
    );
  }
}
