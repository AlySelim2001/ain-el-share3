import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Emergency screen: official Egyptian emergency numbers for Dar El Salam.
/// Only documented hotlines — no fake features.
/// Each number opens the phone dialer directly with a SnackBar fallback.
class EmergencyScreen extends StatefulWidget {
  const EmergencyScreen({super.key});
  @override
  State<EmergencyScreen> createState() => _EmergencyScreenState();
}

class _EmergencyScreenState extends State<EmergencyScreen> {
  // Emergency numbers with labels and notes
  final List<EmergencyContact> _items = const [
    EmergencyContact(
      label: 'طوارئ الكهرباء',
      number: '121',
      note: 'ابتعد عن السلك/المياه.',
    ),
    EmergencyContact(
      label: 'مياه الشرب',
      number: '125',
      note: 'انقطاع/كسر ماسورة.',
    ),
    EmergencyContact(
      label: 'الصرف الصحي',
      number: '175',
      note: 'طفح/انسداد/بالوعة.',
    ),
    EmergencyContact(
      label: 'غاز طوارئ',
      number: '129',
      note: 'للطوارئ الفورية فقط. اقفل المحبس وافتح الشباك ولا تشعل نار.',
    ),
    EmergencyContact(
      label: 'منظومة الشكاوى الحكومية الموحدة (تصعيد)',
      number: '16528',
      note:
          'قناة تصعيد حكومية موحدة — وليست الرئاسة المباشرة للحي (0225272350).',
    ),
    EmergencyContact(
      label: 'رئاسة حي دار السلام (مكتب مباشر)',
      number: '0225272350',
      note: 'للبلاغات المحلية في الحي: 26 طريق مصر حلوان الزراعي.',
    ),
  ];

  Future<void> _callNumber(String number) async {
    final url = Uri(scheme: 'tel', path: number);
    try {
      if (await canLaunchUrl(url)) {
        await launchUrl(url);
      } else {
        _showFailedSnackBar(context, 'لا يمكن فتح رقم: $number');
      }
    } catch (e) {
      _showFailedSnackBar(context, 'فشل الاتصال بـ $number: $e');
    }
  }

  void _showFailedSnackBar(BuildContext context, String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'فشل: $message',
          style: const TextStyle(color: Colors.white),
        ),
        backgroundColor: Colors.red,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('وضع الطوارئ')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Card(
            color: Color(0xFFFEF2F2),
            child: Padding(
              padding: EdgeInsets.all(14),
              child: Text(
                'لو في خطر دلوقتي: اتصل الأول. لا تؤخر الاتصال.',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          const SizedBox(height: 10),
          for (final item in _items)
            Card(
              color: const Color(0xFFFEF2F2),
              child: ListTile(
                title: Text(
                  item.label,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(item.note),
                trailing: Text(
                  item.number,
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFB91C1C),
                  ),
                ),
                onTap: () => _callNumber(item.number),
              ),
            ),
          const SizedBox(height: 12),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(14),
              child: Text(
                'أرقام الغاز للاستعلام والفواتير (غير طارئ فقط): تاون جاس 19129 أو غاز مصر فرع المعادي 02-25195273 — اختر حسب فاتورة الجمهوري. رقم 129 لطوارئ الغاز فقط.',
                style: TextStyle(fontSize: 14, height: 1.5),
              ),
            ),
          ),
          Card(
            child: ListTile(
              title: const Text(
                'تاون جاس (خدمة/استعلام غير طارئ)',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: const Text('للفواتير والخدمة — وليس لطوارئ التسريب.'),
              trailing: Text(
                '19129',
                textDirection: TextDirection.ltr,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              onTap: () => _callNumber('19129'),
            ),
          ),
          Card(
            child: ListTile(
              title: const Text(
                'غاز مصر — فرع مصر حلوان/المعادي (غير طارئ)',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle:
                  const Text('للخدمة والاستعلام — اختر حسب فاتورة الجمهوري.'),
              trailing: Text(
                '02-25195273',
                textDirection: TextDirection.ltr,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              onTap: () => _callNumber('02-25195273'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Model for an emergency contact with label, number, and note.
class EmergencyContact {
  final String label;
  final String number;
  final String note;
  const EmergencyContact({
    required this.label,
    required this.number,
    required this.note,
  });
}
