import 'package:flutter/material.dart';
import 'package:ain_el_share3_mobile/config/dar_el_salam.dart';

/// Directory screen: official Egyptian hotlines for Dar El Salam.
class DirectoryScreen extends StatelessWidget {
  const DirectoryScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final entries = DarElSalamConfig.hotlines.entries.toList();
    final labels = {
      'electricity': 'كهرباء', 'water': 'مياه', 'sewage': 'صرف صحي', 'gas_emergency': 'غاز طوارئ',
      'gas_billing_petrotrade': 'غاز بتروتريد', 'gas_service_egyptgas': 'غاز مصر', 'gas_service_towngas': 'تاون جاس',
      'unified_gov_complaints': 'الشكاوى الحكومية', 'cairo_operations_room': 'غرفة عمليات القاهرة',
      'cairo_operations_room_alt': 'غرفةOperations القاهرة (بديل)', 'dar_el_salam_office': 'رئاسة حي دار السلام',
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
