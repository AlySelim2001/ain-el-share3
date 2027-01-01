import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:ain_el_share3_mobile/config/dar_el_salam.dart';

/// Directory screen: official Egyptian hotlines for Dar El Salam.
/// Each number opens the phone dialer directly with a SnackBar fallback.
class DirectoryScreen extends StatefulWidget {
  const DirectoryScreen({super.key});
  @override
  State<DirectoryScreen> createState() => _DirectoryScreenState();
}

class _DirectoryScreenState extends State<DirectoryScreen> {
  // Build contact entries from config with Arabic labels and non-emergency notes.
  // 16528 is the Unified Government Complaints System (escalation), NOT the direct Hayy.
  // Gas: 129 for emergencies; 19129 (Town Gas) or 02-25195273 (Egypt Gas Maadi) for billing/service.
  static const _labels = <String, String>{
    'electricity': 'طوارئ الكهرباء',
    'water': 'مياه الشرب',
    'sewage': 'الصرف الصحي',
    'gas_emergency': 'طوارئ الغاز (نفط/غاز)',
    'gas_billing_petrotrade': 'استعلام فاتورة الغاز (بتروتريد)',
    'gas_service_egyptgas': 'غاز مصر (خدمة)',
    'gas_service_egyptgas_maadi': 'غاز مصر (فرع مصر حلوان/المعادي)',
    'gas_service_towngas': 'تاون جاس (خدمة)',
    'unified_gov_complaints': 'منظومة الشكاوى الحكومية الموحدة (تصعيد)',
    'cairo_operations_room': 'غرفة عمليات محافظة القاهرة',
    'cairo_operations_room_alt': 'غرفة عمليات محافظة القاهرة (بديل)',
    'dar_el_salam_office': 'رئاسة حي دار السلام (مكتب مباشر)',
  };

  static const _notes = <String, String>{
    'gas_emergency': 'للطوارئ الفورية: غاز 129 فقط.',
    'gas_billing_petrotrade': 'غير طارئ: استعلام/فاتورة.',
    'gas_service_egyptgas':
        'غير طارئ: خدمة/استعلام — أو فرع المعادي 02-25195273.',
    'gas_service_egyptgas_maadi':
        'غير طارئ: فرع مصر حلوان/المعادي — اختر حسب فاتورة الجمهوري.',
    'gas_service_towngas': 'غير طارئ: خدمة/استعلام — اختر حسب فاتورة الجمهوري.',
    'unified_gov_complaints':
        'تصعيد بعد محاولة الجهة المختصة — وليس رقم الحي المباشر.',
    'dar_el_salam_office': 'مكتب مباشر: 26 طريق مصر حلوان الزراعي.',
    'electricity': 'الطوارئ: كهرباء 121 فقط.',
    'water': 'الطوارئ: مياه 125 فقط.',
    'sewage': 'الطوارئ: صرف 175 فقط.',
  };

  List<DirectoryContact> _buildEntries() {
    final entries = DarElSalamConfig.hotlines.entries.toList();
    return entries
        .map(
          (e) => DirectoryContact(
            key: e.key,
            label: _labels[e.key] ?? e.value,
            number: e.value,
            note: _notes[e.key],
          ),
        )
        .toList();
  }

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
    final entries = _buildEntries();
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('دليل الجهات')),
      body: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: entries.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, i) {
          final e = entries[i];
          return ListTile(
            title: Text(
              e.label,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text(
                e.note != null ? '${e.note} — ${e.number}' : 'رقم الطوارئ'),
            trailing: Text(
              e.number,
              textDirection: TextDirection.ltr,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: colorScheme.primary,
              ),
            ),
            onTap: () => _callNumber(e.number),
          );
        },
      ),
    );
  }
}

/// Model for a directory contact with click-to-call support.
class DirectoryContact {
  final String key;
  final String label;
  final String number;
  final String? note;
  const DirectoryContact({
    required this.key,
    required this.label,
    required this.number,
    this.note,
  });
}
