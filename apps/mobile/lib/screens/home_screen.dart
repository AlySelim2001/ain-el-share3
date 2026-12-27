import 'package:flutter/material.dart';

import '../config/dar_el_salam.dart';
import '../models/report.dart';
import '../services/offline_queue.dart';

/// Home screen for the mobile app: light dashboard with quick report buttons,
/// emergency access, directory, and settings.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _queue = OfflineQueueService();
  int _pending = 0;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final c = await _queue.pendingCount();
    if (mounted) setState(() => _pending = c);
  }

  Future<void> _quickSave(ServiceCode service) async {
    final report = ReportDraft.newLocal(
      tenantId: DarElSalamConfig.tenantId,
      serviceCode: service,
      description: 'بلاغ ${service.name} (مسودة محلية)',
    );
    await _queue.enqueue(report);
    await _refresh();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم الحفظ محلياً في طابور الإرسال (Offline Outbox).'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cards = [
      _Cat(
        'كهرباء',
        Icons.bolt,
        const Color(0xFFB45309),
        ServiceCode.electricity,
      ),
      _Cat(
        'مياه/صرف',
        Icons.water_drop,
        const Color(0xFF0369A1),
        ServiceCode.water,
      ),
      _Cat(
        'غاز',
        Icons.local_fire_department,
        const Color(0xFFC2410C),
        ServiceCode.gas,
      ),
      _Cat(
        'شارع وبنية',
        Icons.add_road,
        const Color(0xFF166534),
        ServiceCode.roads,
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('عين الشارع — دار السلام'),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 12),
            child: Center(child: Text('معلق: $_pending')),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'بلّغ عن مشكلة في 3 خطوات. يعمل بدون إنترنت ويحافظ على خصوصيتك.',
            style: TextStyle(fontSize: 18),
          ),
          const SizedBox(height: 16),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: cards.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.1,
            ),
            itemBuilder: (context, i) {
              final c = cards[i];
              return Semantics(
                button: true,
                label: 'الإبلاغ عن ${c.label}',
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => _quickSave(c.code),
                  child: Ink(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: c.color, width: 2),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(c.icon, size: 40, color: c.color),
                          const Spacer(),
                          Text(
                            c.label,
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFB91C1C),
              minimumSize: const Size.fromHeight(56),
            ),
            onPressed: () => Navigator.of(context).pushNamed('/report'),
            icon: const Icon(Icons.add_road),
            label: const Text('بلاغ جديد', style: TextStyle(fontSize: 18)),
          ),
          const SizedBox(height: 12),
          FilledButton.tonalIcon(
            onPressed: () => Navigator.of(context).pushNamed('/settings'),
            icon: const Icon(Icons.settings),
            label: const Text('الإعدادات'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).pushNamed('/directory'),
            icon: const Icon(Icons.phone),
            label: const Text('دليل الجهات (يعمل أوفلاين)'),
          ),
          const SizedBox(height: 20),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(14),
              child: Text(
                'الخصوصية: لا نطلب اسمًا أو رقمًا قوميًا. الموقع اختياري. الصور تُنظف من بيانات EXIF على الجهاز قبل الإرسال.',
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => Navigator.of(context).pushNamed('/report'),
        tooltip: 'بلاغ جديد',
        child: const Icon(Icons.message),
      ),
      bottomNavigationBar: BottomNavigationBar(
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home), label: 'الرئيسية'),
          BottomNavigationBarItem(icon: Icon(Icons.list), label: 'بلاغاتي'),
          BottomNavigationBarItem(icon: Icon(Icons.phone), label: 'الدليل'),
        ],
        currentIndex: 0,
        onTap: (index) {},
      ),
    );
  }
}

class _Cat {
  final String label;
  final IconData icon;
  final Color color;
  final ServiceCode code;
  const _Cat(this.label, this.icon, this.color, this.code);
}
