import 'package:flutter/material.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String _currentMode = 'standard';

  static const Map<String, String> _modeLabels = {
    'standard': '\u0648\u0636\u0639 \u0642\u064a\u0627\u0633\u064a',
    'simple': '\u0648\u0636\u0639 \u0645\u0628\u0633\u0637',
    'high-contrast': '\u062a\u0628\u0627\u064a\u0646 \u0639\u0627\u0644\u064d',
    'large-text': '\u062e\u0637 \u0643\u0628\u064a\u0631 200%',
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('\u0627\u0644\u0625\u0639\u062f\u0627\u062f\u0627\u062a'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          const Padding(
            padding: EdgeInsets.only(bottom: 12.0),
            child: Text(
              '\u0648\u0636\u0639 \u0627\u0644\u0648\u0635\u0648\u0644',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
          ),
          _buildAccessModeChips(context),
          const Padding(
            padding: EdgeInsets.only(top: 24.0, bottom: 12.0),
            child: Divider(height: 1),
          ),
          const ListTile(
            title: Text('\u0627\u0644\u062d\u062f\u0648\u062f \u0627\u0644\u062c\u063a\u0631\u0627\u0641\u064a\u0629'),
            subtitle: Text(
              '\u062d\u062f\u0648\u062f \u0627\u0633\u062a\u0631\u0634\u0627\u062f\u064a\u0629 \u0645\u062d\u062f\u062b\u0629 (INTERIM_PUBLIC_ESTIMATE) \u0644\u062d\u064a\u0646 \u0627\u0639\u062a\u0645\u0627\u062f \u0627\u0644\u0646\u0633\u062e\u0629 \u0627\u0644\u0631\u0633\u0645\u064a\u0629 \u0627\u0644\u0645\u0648\u0642\u0639\u0629 \u0645\u0646 \u0631\u0626\u0627\u0633\u0629 \u062d\u064a \u062f\u0627\u0631 \u0627\u0644\u0633\u0644\u0627\u0645.',
            ),
            trailing: Icon(Icons.map_outlined),
          ),
          const Padding(
            padding: EdgeInsets.only(top: 12.0, bottom: 12.0),
            child: Divider(height: 1),
          ),
          const ListTile(
            title: Text('\u0627\u0644\u062e\u0635\u0648\u0635\u064a\u0629'),
            subtitle: Text(
              '\u0644\u0627 \u0646\u0637\u0644\u0628 \u0627\u0633\u0645\u064b\u0627 \u0623\u0648 \u0631\u0642\u0645\u064b\u0627 \u0642\u0648\u0645\u064a\u064b\u0627. \u0627\u0644\u0645\u0648\u0642\u0639 \u0627\u062e\u062a\u064a\u0627\u0631\u064a. \u0627\u0644\u0635\u0648\u0631 \u062a\u064f\u0646\u0638\u0651\u0641 \u0645\u0646 \u0628\u064a\u0627\u0646\u0627\u062a EXIF \u0645\u062d\u0644\u064a\u064b\u0627 \u0642\u0628\u0644 \u0627\u0644\u0625\u0631\u0633\u0627\u0644\u060c \u0648\u064a\u064f\u0633\u062a\u062e\u062f\u0645 pHash \u0645\u062d\u0644\u064a\u064b\u0627 \u0644\u0644\u0643\u0634\u0641 \u0639\u0646 \u0627\u0644\u0635\u0648\u0631 \u0627\u0644\u0645\u0643\u0631\u0631\u0629 \u0641\u0642\u0637.',
            ),
            trailing: Icon(Icons.privacy_tip_outlined),
          ),
          const Padding(
            padding: EdgeInsets.only(top: 12.0),
            child: Divider(height: 1),
          ),
          ListTile(
            title: const Text('\u062d\u0648\u0644 \u0627\u0644\u062a\u0637\u0628\u064a\u0642'),
            subtitle: const Text(
              '\u0639\u064a\u0646 \u0627\u0644\u0634\u0627\u0631\u0639 \u2014 \u062f\u0627\u0631 \u0627\u0644\u0633\u0644\u0627\u0645\u060c \u0627\u0644\u0642\u0627\u0647\u0631\u0629. \u0627\u0644\u0625\u0635\u062f\u0627\u0631 3.0',
            ),
            trailing: const Icon(Icons.info_outline),
            onTap: () => _showAboutDialog(context),
          ),
        ],
      ),
    );
  }

  Widget _buildAccessModeChips(BuildContext context) {
    final entries = _modeLabels.entries.toList();
    return Wrap(
      spacing: 8.0,
      runSpacing: 4.0,
      children: entries.map((entry) {
        final isSelected = _currentMode == entry.key;
        return ChoiceChip(
          label: Text(entry.value),
          selected: isSelected,
          onSelected: (selected) {
            if (!selected) return;
            setState(() => _currentMode = entry.key);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('\u062a\u0645 \u0627\u0644\u062a\u0628\u062f\u064a\u0644 \u0625\u0644\u0649 ${entry.value}')),
            );
          },
          selectedColor: const Color(0xFF0F766E).withValues(alpha: 0.2),
        );
      }).toList(),
    );
  }

  void _showAboutDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('\u062d\u0648\u0644 \u0627\u0644\u062a\u0637\u0628\u064a\u0642'),
        content: const Text(
          '\u0639\u064a\u0646 \u0627\u0644\u0634\u0627\u0631\u0639 \u2014 \u062f\u0627\u0631 \u0627\u0644\u0633\u0644\u0627\u0645\u060c \u0627\u0644\u0642\u0627\u0647\u0631\u0629. \u0627\u0644\u0625\u0635\u062f\u0627\u0631 3.0',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('\u062d\u0633\u0646\u064b\u0627'),
          ),
        ],
      ),
    );
  }
}
