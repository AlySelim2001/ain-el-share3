import 'package:flutter/material.dart';

import '../config/dar_el_salam.dart';
import '../models/report.dart';
import '../services/offline_queue.dart';

/// Screen: Quick guide (3 steps) + emergency numbers pocket + weekly newsletter.
class GuideScreen extends StatefulWidget {
  const GuideScreen({super.key});
  @override
  State<GuideScreen> createState() => _GuideScreenState();
}

class _GuideScreenState extends State<GuideScreen> {
  late final OfflineQueueService _queue;
  int _myReports = 0;
  int _myInitiatives = 0;

  @override
  void initState() {
    super.initState();
    _queue = OfflineQueueService();
    _loadMyCounts();
  }

  Future<void> _loadMyCounts() async {
    try {
      final all = await _queue.all();
      if (!mounted) return;
      setState(() {
        _myReports = all.length;
        _myInitiatives = all.where((r) {
          final sc = r.serviceCode;
          if (sc == null) return false;
          final name = sc.name;
          if (name == 'electricity' ||
              name == 'water' ||
              name == 'sewage' ||
              name == 'gas') {
            return false;
          }
          return true;
        }).length;
      });
    } catch (_) {
      if (mounted) setState(() => _myReports = 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('الدليل السريع والنشرة الأسبوعية'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(12.0),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // --- Step 1: How to use the app (3 steps) ----
              const Text(
                'كيفية استخدام التطبيق في 3 خطوات',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              ..._buildUsageSteps(),
              const SizedBox(height: 24),

              // --- Step 2: Pocket emergency summary ----
              const Text(
                'ملخص كارت الجيب للطوارئ',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFFDC2626),
                ),
              ),
              const SizedBox(height: 8),
              ..._buildEmergencyPocket(),
              const SizedBox(height: 24),

              // --- Step 3: Weekly newsletter ----
              const Text(
                'نشرة دار السلام الأسبوعية',
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F766E)),
              ),
              const SizedBox(height: 8),
              ..._buildWeeklyNewsletter(),
            ],
          ),
        ),
      ),
    );
  }

  // --- Builders ---

  List<Widget> _buildUsageSteps() {
    return [
      _UsageStepCard(
        step: '1',
        title: 'اختر نوع البلاغ',
        body:
            'اضغط على الكارت المناسب (كهرباء / مياه / صرف صحي / غاز / طرق وشوارع)، وحدد نوع المشكلة من القائمة، وأضف وصفاً موجزاً.',
        icon: Icons.remove_circle_outline,
      ),
      _UsageStepCard(
        step: '2',
        title: 'أضف موقعاً وصورة (اختياري)',
        body:
            'يمكنك اختيار موقعك على الخريطة المرفقة، أو إضافة صورة من الكاميرا أو المعرض. الصور تُعاد ترميزها على الجهاز لحذف بيانات EXIF.',
        icon: Icons.map_outlined,
      ),
      _UsageStepCard(
        step: '3',
        title: 'احفظ البلاغ في الطابور',
        body:
            'اضغط على "حفظ البلاغ في الطابور" لحفظ البلاغ محلياً في (outbox) وإرساله عند توفر اتصال. التطبيق أوفلاين أولاً دائماً.',
        icon: Icons.save_outlined,
      ),
    ];
  }

  List<Widget> _buildEmergencyPocket() {
    final List<Map<String, String>> numbers = const [
      {'label': 'طوارئ الكهرباء', 'number': '121'},
      {'label': 'مياه الشرب', 'number': '125'},
      {'label': 'الصرف الصحي', 'number': '175'},
      {'label': 'غاز طوارئ', 'number': '129'},
      {'label': 'منظومة الشكاوى الحكومية (تصعيد)', 'number': '16528'},
      {'label': 'رئاسة حي دار السلام (مكتب)', 'number': '0225272350'},
    ];

    return [
      const Padding(
        padding: EdgeInsets.all(8.0),
        child: Text(
          'ملخص كارت الجيب للطوارئ',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: Color(0xFFDC2626),
          ),
        ),
      ),
      const SizedBox(height: 8),
      ...numbers.map((n) => _EmergencyNumberRow(
            label: n['label']!,
            number: n['number']!,
          )),
      const SizedBox(height: 8),
      const Padding(
        padding: EdgeInsets.all(8),
        child: Text(
          'ملاحظة: 129 لطوارئ الغاز فقط. للخدمة والاستعلام غير الطارئ: تاون جاس 19129 أو غاز مصر فرع المعادي 02-25195273 حسب فاتورة الجمهوري. الرقم 16528 لمنظومة الشكاوى الحكومية (تصعيد)، ومكتب الحي المباشر 0225272350.',
          style: TextStyle(
              fontSize: 13,
              fontStyle: FontStyle.italic,
              color: Color(0xFF475569)),
        ),
      ),
      const SizedBox(height: 16),
    ];
  }

  List<Widget> _buildWeeklyNewsletter() {
    return [
      const Padding(
        padding: EdgeInsets.all(8.0),
        child: Text(
          'نشرة دار السلام الأسبوعية',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: Color(0xFF0F766E),
          ),
        ),
      ),
      const SizedBox(height: 8),
      Card(
        color: const Color(0xFFF8F9FA),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.calendar_today,
                    color: Color(0xFF64748B),
                    size: 20,
                  ),
                  const SizedBox(width: 6),
                  const Text(
                    'الأسبوع الحالي',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                ],
              ),
              const Divider(height: 24),
              // Your reports count
              _NewsletterItem(
                icon: Icons.remove_circle_outline,
                label: 'بلاغاتك هذا الأسبوع',
                value: _myReports.toString(),
              ),
              const SizedBox(height: 8),
              // Your initiatives count
              _NewsletterItem(
                icon: Icons.grass,
                label: 'مبادراتك هذا الأسبوع',
                value: _myInitiatives.toString(),
              ),
              const SizedBox(height: 8),
              // Boundary estimate banner
              Container(
                padding: const EdgeInsets.all(8),
                color: const Color(0xFFF1F5F9),
                child: const Text(
                  'حدود استرشادية: INTERIM_PUBLIC_ESTIMATE — لحين اعتماد النسخة الرسمية من الحي',
                  style: TextStyle(
                    fontSize: 12,
                    color: Color(0xFF64748B),
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ];
  }
}

/// A single usage step card.
class _UsageStepCard extends StatelessWidget {
  final String step;
  final String title;
  final String body;
  final IconData icon;
  const _UsageStepCard({
    required this.step,
    required this.title,
    required this.body,
    required this.icon,
  });
  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final bgColor = isLight ? Colors.white : Colors.grey.shade900;
    final textColor = isLight ? Colors.black87 : Colors.grey.shade100;
    return Card(
      color: bgColor,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: const Color(0xFF0F766E),
              child: Text(
                step,
                style: const TextStyle(color: Colors.white, fontSize: 18),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: textColor,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    body,
                    style: TextStyle(
                      fontSize: 12,
                      color: Color(0xFF64748B),
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A single emergency number row.
class _EmergencyNumberRow extends StatelessWidget {
  final String label;
  final String number;
  const _EmergencyNumberRow({
    required this.label,
    required this.number,
  });
  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final bgColor = isLight ? Colors.white : Colors.grey.shade900;
    final textColor = isLight ? Colors.black87 : Colors.grey.shade100;
    return Card(
      color: bgColor,
      margin: const EdgeInsets.only(bottom: 6),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          children: [
            const Icon(
              Icons.phone,
              color: Color(0xFF0F766E),
              size: 20,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: textColor,
                ),
              ),
            ),
            Text(
              number,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Color(0xFFB91C1C),
              ),
              textDirection: TextDirection.ltr,
            ),
          ],
        ),
      ),
    );
  }
}

/// A newsletter item row.
class _NewsletterItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _NewsletterItem({
    required this.icon,
    required this.label,
    required this.value,
  });
  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final textColor = isLight ? Colors.black87 : Colors.grey.shade100;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, color: Color(0xFF64748B), size: 16),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontSize: 12, color: textColor),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Color(0xFF0F766E),
            ),
          ),
        ],
      ),
    );
  }
}
