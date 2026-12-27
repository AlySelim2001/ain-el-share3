import 'package:flutter/material.dart';
import 'package:ain_el_share3_mobile/config/dar_el_salam.dart';
import 'package:ain_el_share3_mobile/main.dart';

/// Settings screen: access modes, boundary disclaimer, and privacy info.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  // Current access mode saved in localStorage via the PWA logic; here we just display options.
  String _currentMode = 'standard';
  bool _showBoundaryDisclaimer = true;

  @override
  Widget build(BuildContext context) {
    final modeLabels = {
      'standard': 'وضع قياسي',
      'simple': 'وضع مبسط',
      'high-contrast': 'تباين عالي',
      'large-text': 'خط كبير 200%',
    };

    return Scaffold(
      appBar: AppBar(
        title: const Text('الإعدادات'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          // Access mode section
          const Padding(
            padding: EdgeInsets.only(bottom: 12.0),
            child: Text(
              'وضع الوصول',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
          ),
          ..._buildAccessModeChips(context),

          // Boundary disclaimer
          const Padding(
            padding: EdgeInsets.only(top: 24.0, bottom: 12.0),
            child: Divider(height: 1),
          ),
          ListTile(
            title: const Text('تنبيه الحدود الاسترشادية'),
            subtitle: const Text(
              'المضلع تقيري (INTERIM_PUBLIC_ESTIMATE) ولم يتم التوقيع الرسمي من بلدية دار السلام حتى الآن. '
              'أي نقطة داخل شريط ±25 متراً تُوسَم needs_boundary_review ولا تُرفض.',
            ),
            trailing: const Icon(Icons.info_outline),
            onTap: () {
              // Could show a modal with more details
            },
          ),

          // Privacy info
          const Padding(
            padding: EdgeInsets.only(top: 24.0, bottom: 12.0),
            child: Divider(height: 1),
          ),
          ListTile(
            title: const Text('الخصوصية'),
            subtitle: const Text(
              'لا نطلب اسمًا أو رقمًا قوميًا. الموقع اختياري. الصور تُنظف من بيانات EXIF على الجهاز قبل الإرسال. '
              'الهاش lokal (pHash) يُستخدم للكشف عن الصور المتكررة فقط.',
            ),
            trailing: const Icon(Icons.privacy_tip),
          ),

          // Log out / app info button
          const Padding(
            padding: EdgeInsets.only(top: 24.0),
            child: Divider(height: 1),
          ),
          ListTile(
            title: const Text('حول التطبيق'),
            subtitle: const Text(
              'عين الشارع — دار السلام، القاهرة. الإصدار 2027.2',
            ),
            trailing: const Icon(Icons.info_outline),
            onTap: () {
              _showAboutDialog(context);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildAccessModeChips(BuildContext context) {
    final modes = [
      {'id': 'standard', 'label': modeLabels['standard']!},
      {'id': 'simple', 'label': modeLabels['simple']!},
      {'id': 'high-contrast', 'label': modeLabels['high-contrast']!},
      {'id': 'large-text', 'label': modeLabels['large-text']!},
    ];

    return Wrap(
      spacing: 8.0,
      runSpacing: 4.0,
      children: List.generate(modes.length, (index) {
        final mode = modes[index];
        final isSelected = _currentMode == mode['id'];
        return ChoiceChip(
          label: Text(mode['label']),
          selected: isSelected,
          onSelected: (selected) {
            setState(() => _currentMode = mode['id']);
            // In a full app, we'd save to localStorage here, similar to PWA's mode persistence.
            // For now, just update state.
            if (selected) {
              // Apply the mode - in PWA this is done via localStorage + setMode(state)
              // Mobile would need similar persistence mechanism.
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('تم التبديل إلى ${mode['label']}')),
              );
            }
          },
          selectedColor: const Color(0xFF0F766E),
          backgroundColor: _currentMode == mode['id']
              ? const Color(0xFF0F766E).withOpacity(0.15)
              : Colors.transparent,
        );
      }),
    );
  }

  void _showAboutDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حول عين الشارع'),
        content: const SingleChildScrollView(
          child: ListBody(
            children: [
              Text('اسم التطبيق: عين الشارع'),
              Text('النسخة: 2027.2'),
              Text('الجهة: حي دار السلام، المنطقة الجنوبية، القاهرة'),
              Text('المدى الجغرافي: القطاعات الأربعة المعتمدة'),
              const SizedBox(height: 10),
              Text('الميزات:'),
              const Text('• بلاغات أوفلاين/أونلاين'),
              const Text('• خريطة دار السلام التفاعلية'),
              const Text('• دليل الجهات والأرقام الرسمية'),
              const Text('• أوضاع وصول (كبار السن/غير المتعلمين)'),
              const Text('• خصوصية: لا بيانات شخصية مخزنة'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('حسنًا'),
          ),
        ],
      ),
    );
  }
}
