import 'package:flutter/material.dart';

/// Emergency screen: official Egyptian emergency numbers for Dar El Salam.
/// Only documented hotlines — no fake features.
class EmergencyScreen extends StatelessWidget {
  const EmergencyScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final items = const [
      ('طوارئ الكهرباء', '121', 'ابتعد عن السلك/المياه.'),
      ('مياه الشرب', '125', 'انقطاع/كسر ماسورة.'),
      ('الصرف الصحي', '175', 'طفح/انسداد/بالوعة.'),
      ('غاز طوارئ', '129', 'اقفل المحبس وافتح الشباك ولا تشعل نار.'),
      ('غرفة عمليات القاهرة', '16528', 'للبلاغات والشكاوى الحكومية.'),
      ('رئاسة حي دار السلام', '0225272350', 'للبلاغات المحلية في الحي.'),
    ];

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
          for (final i in items)
            Card(
              child: ListTile(
                title: Text(
                  i.$1,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(i.$3),
                trailing: Text(
                  i.$2,
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
