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
  // Build contact entries from config, preserving order and adding click-to-call
  List<DirectoryContact> _buildEntries() {
    final entries = DarElSalamConfig.hotlines.entries.toList();
    return entries
        .map(
          (e) => DirectoryContact(key: e.key, label: e.value, number: e.value),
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
            subtitle: const Text('رقم الطوارئ'),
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
  const DirectoryContact({
    required this.key,
    required this.label,
    required this.number,
  });
}
