import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';

class PositioningGuideScreen extends StatelessWidget {
  final VoidCallback onStartScan;

  const PositioningGuideScreen({super.key, required this.onStartScan});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Camera Positioning Guide')),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          _guideItem(
            icon: Icons.height_rounded,
            title: '1. Camera Height (~1.0 m)',
            desc: 'Hold the phone around waist/chest level (~1 meter above the floor).',
          ),
          _guideItem(
            icon: Icons.social_distance_rounded,
            title: '2. Distance (~3.0 m)',
            desc: 'Stand about 3 meters away so your full body fits comfortably inside the frame.',
          ),
          _guideItem(
            icon: Icons.screen_rotation_rounded,
            title: '3. Straight & Level Phone',
            desc: 'Keep the phone upright (0° tilt). Follow the live RED / GREEN frame guide.',
          ),
          _guideItem(
            icon: Icons.accessibility_new_rounded,
            title: '4. Posture & Floor Calibration',
            desc: 'Stand straight, barefoot, facing the camera. Move the phone slightly at the floor first to lock AR depth.',
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.of(context).pop();
              onStartScan();
            },
            icon: const Icon(Icons.camera_alt_rounded),
            label: const Text('Open Live Scanner', style: TextStyle(fontWeight: FontWeight.w700)),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.emerald,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 15),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _guideItem({required IconData icon, required String title, required String desc}) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.emerald.withAlpha(25),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: AppColors.emeraldDark),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  const SizedBox(height: 4),
                  Text(desc, style: const TextStyle(color: AppColors.textSecondary, fontSize: 13, height: 1.4)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
