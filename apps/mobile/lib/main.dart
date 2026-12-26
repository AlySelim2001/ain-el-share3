import 'package:flutter/material.dart';
import 'config/dar_el_salam.dart';
import 'models/report.dart';
import 'services/offline_queue.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AinElShare3App());
}

class AinElShare3App extends StatelessWidget {
  const AinElShare3App({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'عين الشارع',
      locale: const Locale('ar', 'EG'),
      supportedLocales: const [Locale('ar', 'EG'), Locale('ar')],
      builder: (context, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF0F766E),
        fontFamily: 'NotoNaskhArabic',
        visualDensity: VisualDensity.standard,
      ),
      home: const HomeScreen(),
    );
  }
}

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
        const SnackBar(content: Text('تم الحفظ محليًا في طابور الإرسال (Offline Outbox).')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cards = [
      _Cat('كهرباء', Icons.bolt, const Color(0xFFB45309), ServiceCode.electricity),
      _Cat('مياه/صرف', Icons.water_drop, const Color(0xFF0369A1), ServiceCode.water),
      _Cat('غاز', Icons.local_fire_department, const Color(0xFFC2410C), ServiceCode.gas),
      _Cat('شارع وبنية', Icons.add_road, const Color(0xFF166534), ServiceCode.roads),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('عين الشارع — دار السلام'),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 12),
            child: Center(child: Text('معلّق: $_pending')),
          )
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
              crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 1.1),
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
                          Text(c.label, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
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
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const EmergencyScreen())),
            icon: const Icon(Icons.warning_amber_rounded),
            label: const Text('خطر طارئ / أرقام الطوارئ', style: TextStyle(fontSize: 18)),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DirectoryScreen())),
            icon: const Icon(Icons.phone),
            label: const Text('دليل الجهات (يعمل أوفلاين)'),
          ),
          const SizedBox(height: 20),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(14),
              child: Text(
                'الخصوصية: لا نطلب اسمًا أو رقم قومي. الموقع اختياري. الصور تُنظف من بيانات EXIF على الجهاز قبل الإرسال.',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class EmergencyScreen extends StatelessWidget {
  const EmergencyScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final items = const [
      ('طوارئ الغاز', '129', 'اقفل المحبس وافتح الشباك ولا تشعل نار.'),
      ('طوارئ الكهرباء', '121', 'ابتعد عن السلك/المياه.'),
      ('مياه الشرب', '125', 'انقطاع/كسر ماسورة.'),
      ('الصرف الصحي', '175', 'طفح/انسداد/بالوعة.'),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('وضع الطوارئ')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Card(color: Color(0xFFFEF2F2), child: Padding(padding: EdgeInsets.all(14), child: Text('لو في خطر دلوقتي: اتصل الأول. لا تؤخر الاتصال.', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)))),
          const SizedBox(height: 10),
          for (final i in items)
            Card(
              child: ListTile(
                title: Text(i.$1, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(i.$3),
                trailing: Text(i.$2, textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                // url_launcher: launchUrl(Uri.parse('tel:${i.$2}'))
                onTap: () {},
              ),
            ),
        ],
      ),
    );
  }
}

class DirectoryScreen extends StatelessWidget {
  const DirectoryScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final entries = DarElSalamConfig.hotlines.entries.toList();
    final labels = {
      'electricity': 'كهرباء', 'water': 'مياه', 'sewage': 'صرف صحي', 'gas_emergency': 'غاز طوارئ',
      'gas_billing_petrotrade': 'غاز بتروتريد', 'gas_service_egyptgas': 'غاز مصر', 'gas_service_towngas': 'تاون جاس',
      'unified_gov_complaints': 'الشكاوى الحكومية', 'cairo_operations_room': 'غرفة عمليات القاهرة',
      'cairo_operations_room_alt': 'غرفة عمليات القاهرة (بديل)', 'dar_el_salam_office': 'رئاسة حي دار السلام',
    };
    return Scaffold(
      appBar: AppBar(title: const Text('دليل الجهات')),
      body: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: entries.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, i) {
          final e = entries[i];
          return ListTile(
            title: Text(labels[e.key] ?? e.key),
            trailing: Text(e.value, textDirection: TextDirection.ltr, style: const TextStyle(fontWeight: FontWeight.bold)),
          );
        },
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
