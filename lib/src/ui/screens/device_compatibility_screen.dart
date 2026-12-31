import 'package:flutter/material.dart';
import '../../models/ar_telemetry.dart';
import '../../theme/app_theme.dart';

class DeviceCompatibilityScreen extends StatelessWidget {
  final DeviceCapabilities capabilities;

  const DeviceCompatibilityScreen({super.key, required this.capabilities});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Device Compatibility')),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Hardware & AR Summary', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  const SizedBox(height: 12),
                  _row('Assigned Tier', capabilities.tier),
                  _row('ARCore Supported', capabilities.arSupported ? 'Yes' : 'No'),
                  _row('ARCore Availability', capabilities.availability),
                  _row('Raw Depth API', capabilities.rawDepthSupported ? 'Supported' : 'Not Supported'),
                  _row('Smooth Depth API', capabilities.smoothDepthSupported ? 'Supported' : 'Not Supported'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text('Accuracy Tiers Explained', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  SizedBox(height: 10),
                  Text('• Tier 1 (ARCore + Raw/Smooth Depth): Best precision (~1.0–3.0 cm under ideal lighting & floor lock).',
                      style: TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.4)),
                  SizedBox(height: 6),
                  Text('• Tier 2 (ARCore Plane Only): Standard precision (~2.5–4.5 cm) using floor-plane ray projection.',
                      style: TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.4)),
                  SizedBox(height: 6),
                  Text('• Tier 3 (No ARCore): Live uncalibrated measurement is disabled to avoid inaccurate readings.',
                      style: TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.4)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
        ],
      ),
    );
  }
}
