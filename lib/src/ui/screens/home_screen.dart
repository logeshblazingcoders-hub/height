import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../models/ar_telemetry.dart';
import '../../models/measurement_record.dart';
import '../../services/local_storage_service.dart';
import '../../theme/app_theme.dart';
import 'device_compatibility_screen.dart';
import 'history_screen.dart';
import 'live_scanner_screen.dart';
import 'positioning_guide_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  final DeviceCapabilities capabilities;
  final AppSettings initialSettings;

  const HomeScreen({
    super.key,
    required this.capabilities,
    required this.initialSettings,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late AppSettings _settings;
  List<MeasurementRecord> _recent = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _settings = widget.initialSettings;
    _loadRecent();
  }

  Future<void> _loadRecent() async {
    final list = await LocalStorageService.instance.getMeasurements();
    if (!mounted) return;
    setState(() {
      _recent = list.take(3).toList();
      _loading = false;
    });
  }

  String _tierLabel(String tier) {
    return switch (tier) {
      'TIER_1_RAW_DEPTH' => 'ARCore + Raw Depth Ready',
      'TIER_1_SMOOTH_DEPTH' => 'ARCore + Depth Ready',
      'TIER_2_PLANE_ONLY' => 'ARCore Plane Only (No Depth)',
      _ => 'ARCore Not Supported',
    };
  }

  Future<void> _openScanner() async {
    if (!widget.capabilities.arSupported) {
      if (!mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => DeviceCompatibilityScreen(capabilities: widget.capabilities),
        ),
      );
      return;
    }

    final camStatus = await Permission.camera.request();
    if (!camStatus.isGranted) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Camera permission is required for height scanning.')),
      );
      return;
    }

    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => LiveScannerScreen(
          capabilities: widget.capabilities,
          settings: _settings,
        ),
      ),
    );
    _loadRecent();
  }

  @override
  Widget build(BuildContext context) {
    final isReady = widget.capabilities.arSupported;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Smart AI Height Scanner'),
        actions: [
          IconButton(
            tooltip: 'Device Compatibility',
            icon: const Icon(Icons.memory_rounded),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => DeviceCompatibilityScreen(capabilities: widget.capabilities),
                ),
              );
            },
          ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () async {
              final updated = await Navigator.of(context).push<AppSettings>(
                MaterialPageRoute(
                  builder: (_) => SettingsScreen(initialSettings: _settings),
                ),
              );
              if (updated != null && mounted) {
                setState(() => _settings = updated);
              }
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadRecent,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
          children: [
            // Dark Slate-Navy Hero Card
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: AppColors.heroNavy,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: (isReady ? AppColors.emerald : AppColors.red).withAlpha(35),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: (isReady ? AppColors.emerald : AppColors.red).withAlpha(140),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isReady ? Icons.verified_rounded : Icons.warning_amber_rounded,
                          size: 15,
                          color: isReady ? AppColors.emerald : AppColors.red,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _tierLabel(widget.capabilities.tier),
                          style: TextStyle(
                            color: isReady ? AppColors.emerald : AppColors.red,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Measure Height\nwith AI & AR Depth',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    '100% offline on-device scanning. Stand ~3.0 m away on a flat floor.',
                    style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.4),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _openScanner,
                      icon: const Icon(Icons.camera_alt_rounded),
                      label: Text(
                        isReady ? 'Start Live Height Scan' : 'View Device Compatibility',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.emerald,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        elevation: 0,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // Quick Actions Row
            Row(
              children: [
                Expanded(
                  child: _QuickActionCard(
                    icon: Icons.straighten_rounded,
                    title: 'Position Guide',
                    subtitle: 'Setup tips',
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => PositioningGuideScreen(
                            onStartScan: _openScanner,
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _QuickActionCard(
                    icon: Icons.history_rounded,
                    title: 'History',
                    subtitle: 'Saved scans',
                    onTap: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => HistoryScreen(preferMetric: _settings.preferMetric),
                        ),
                      );
                      _loadRecent();
                    },
                  ),
                ),
              ],
            ),

            const SizedBox(height: 24),

            // Recent Measurements Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Recent Measurements',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                TextButton(
                  onPressed: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => HistoryScreen(preferMetric: _settings.preferMetric),
                      ),
                    );
                    _loadRecent();
                  },
                  child: const Text('See All'),
                ),
              ],
            ),
            const SizedBox(height: 6),

            if (_loading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_recent.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    children: const [
                      Icon(Icons.accessibility_new_rounded, size: 36, color: AppColors.textSecondary),
                      SizedBox(height: 8),
                      Text(
                        'No saved measurements yet',
                        style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Tap "Start Live Height Scan" to take your first offline measurement.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
              )
            else
              ..._recent.map((m) => _RecentMeasurementTile(record: m)),
          ],
        ),
      ),
    );
  }
}

class _QuickActionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _QuickActionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.emerald.withAlpha(25),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: AppColors.emeraldDark, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                    ),
                    Text(
                      subtitle,
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecentMeasurementTile extends StatelessWidget {
  final MeasurementRecord record;

  const _RecentMeasurementTile({required this.record});

  @override
  Widget build(BuildContext context) {
    final dateStr =
        '${record.createdAt.year}-${record.createdAt.month.toString().padLeft(2, '0')}-${record.createdAt.day.toString().padLeft(2, '0')}';
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: AppColors.emerald.withAlpha(25),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(Icons.height_rounded, color: AppColors.emeraldDark),
        ),
        title: Text(
          '${record.heightCm.toStringAsFixed(1)} cm  •  ${record.feet}\' ${record.inches.toStringAsFixed(1)}"',
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        ),
        subtitle: Text(
          '${record.label} • $dateStr',
          style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
        ),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: AppColors.emerald.withAlpha(25),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            '${record.confidencePercent.toStringAsFixed(0)}%',
            style: const TextStyle(
              color: AppColors.emeraldDark,
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
          ),
        ),
      ),
    );
  }
}
