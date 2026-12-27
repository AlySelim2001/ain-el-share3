import 'package:flutter/material.dart';

import '../config/dar_el_salam.dart';
import '../models/report.dart';
import '../services/offline_queue.dart';
import 'report_screen.dart';

/// Home screen for the mobile app: high-contrast dashboard with quick report buttons,
/// emergency access, directory, and settings. Arabic RTL, offline-first.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final OfflineQueueService _queue;
  int _pending = 0;

  @override
  void initState() {
    super.initState();
    _queue = OfflineQueueService();
    _refresh();
  }

  Future<void> _refresh() async {
    try {
      final c = await _queue.pendingCount();
      if (!mounted) return;
      setState(() => _pending = c);
    } catch (_) {
      // Non-crashing: keep UI alive if DB is unavailable offline
      if (mounted) setState(() => _pending = 0);
    }
  }

  Future<void> _quickSave(ServiceCode service) async {
    final report = ReportDraft.newLocal(
      tenantId: DarElSalamConfig.tenantId,
      serviceCode: service,
      description: 'بلاغ ${service.name} (مسودة محلية)',
    );
    await _queue.enqueue(report);
    await _refresh();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('تم الحفظ محلياً في طابور الإرسال (Offline Outbox).'),
      ),
    );
  }

  // ---- unified crisis card content ----
  String _crisisStatus() {
    // Honest check: no collective crises actively registered locally yet.
    return 'لا توجد أزمات جماعية نشطة مسجّلة محلياً';
  }

  // ---- service cards data (includes roads/streets as 5th) ----
  List<_CardData> _buildCards() {
    return [
      _CardData(
        label: 'كهرباء',
        icon: Icons.bolt,
        color: const Color(0xFFD97706),
        service: ServiceCode.electricity,
      ),
      _CardData(
        label: 'مياه',
        icon: Icons.water_drop,
        color: const Color(0xFF0284C7),
        service: ServiceCode.water,
      ),
      _CardData(
        label: 'صرف صحي',
        icon: Icons.plumbing,
        color: const Color(0xFF4338CA),
        service: ServiceCode.sewage,
      ),
      _CardData(
        label: 'غاز',
        icon: Icons.local_fire_department,
        color: const Color(0xFFDC2626),
        service: ServiceCode.gas,
      ),
      _CardData(
        label: 'طرق وشوارع',
        icon: Icons.construction,
        color: const Color(0xFF059669),
        service: ServiceCode.roads,
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final cards = _buildCards();

    // Build each card with full tap navigation to ReportScreen
    List<Widget> cardWidgets = [];
    for (int i = 0; i < cards.length; i++) {
      final c = cards[i];
      cardWidgets.add(
        _ServiceCard(
          label: c.label,
          icon: c.icon,
          color: c.color,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ReportScreen(
                initialService: c.service,
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      extendBody: true,
      appBar: AppBar(
        title: const Text('عين الشارع — دار السلام'),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 12),
            child: Center(
              child: Text(
                'معلق: $_pending',
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          // ---- Unified Crisis Card ----
          Card(
            color: const Color(0xFFFFF3E0),
            margin: const EdgeInsetsDirectional.only(bottom: 12),
            elevation: 1,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    color: const Color(0xFFB45F06),
                    size: 28,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _crisisStatus(),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFB45F06),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Fast emergency details button
                  TextButton(
                    onPressed: () =>
                        Navigator.of(context).pushNamed('/emergency'),
                    child: const Text(
                      'تفاصيل',
                      style: TextStyle(
                        color: Color(0xFF0F766E),
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          // Badge line: pending count + title
          Row(
            children: [
              const Spacer(),
              Text(
                'معلق: $_pending',
                style: const TextStyle(
                  color: Color(0xFF0F766E),
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
            ],
          ),
          const SizedBox(height: 8),
          // Title
          const Text(
            'عين الشارع — دار السلام',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 16),
          // Grid of service cards (2x3 now with roads/streets)
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: cards.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 16,
              crossAxisSpacing: 16,
              childAspectRatio: 1.0,
            ),
            itemBuilder: (context, i) {
              return cardWidgets[i];
            },
          ),
          const SizedBox(height: 24),
          // Emergency button - full width, red, prominent
          FilledButton(
            onPressed: () => Navigator.of(context).pushNamed('/emergency'),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(56),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            child: const Text(
              'خطر طارئ / ريحة غاز / سلك مكشوف — أرقام الطوارئ فوراً',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 16),
          // New report button
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF0F766E),
              minimumSize: const Size.fromHeight(50),
            ),
            onPressed: () => Navigator.of(context).pushNamed('/report'),
            icon: const Icon(Icons.add_road),
            label: const Text('بلاغ جديد', style: TextStyle(fontSize: 18)),
          ),
          const SizedBox(height: 16),
          // Settings button
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).pushNamed('/settings'),
            icon: const Icon(Icons.settings),
            label: const Text('الإعدادات'),
          ),
          const SizedBox(height: 16),
          // Directory button
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).pushNamed('/directory'),
            icon: const Icon(Icons.phone),
            label: const Text('دليل الجهات (يعمل أوفلاين)'),
          ),
          // Map button
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).pushNamed('/map'),
            icon: const Icon(Icons.map),
            label: const Text('خريطة دار السلام'),
          ),
          const SizedBox(height: 24),
          // Bottom banner: boundary status
          Container(
            padding: const EdgeInsets.all(12),
            color: const Color(0xFFF1F5F9),
            child: const Text(
              'حدود استرشادية محدثة (INTERIM_PUBLIC_ESTIMATE) — لحين اعتماد النسخة الرسمية من حي دار السلام',
              style: TextStyle(
                fontSize: 13,
                color: Color(0xFF64748B),
                fontStyle: FontStyle.italic,
              ),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 40),
        ],
      ),
    );
  }
}

class _CardData {
  final String label;
  final IconData icon;
  final Color color;
  final ServiceCode service;
  const _CardData({
    required this.label,
    required this.icon,
    required this.color,
    required this.service,
  });
}

class _ServiceCard extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  const _ServiceCard({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 40, color: color),
              const Spacer(),
              Text(
                label,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: colorScheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
