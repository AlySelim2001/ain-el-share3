/// Local Directory screen: read public directory entries (approved only) and
/// submit new entries / vouch for existing ones. Arabic RTL, offline-first.
///
/// Filters: sector, entry type, available now. A "community verified" badge
/// appears when vouch_count >= 3. Each entry offers direct phone launch with a
/// SnackBar fallback when the dialer cannot be opened.
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:ain_el_share3_mobile/config/dar_el_salam.dart';
import 'package:ain_el_share3_mobile/services/community_api.dart';

class LocalDirectoryScreen extends StatefulWidget {
  const LocalDirectoryScreen({super.key});
  @override
  State<LocalDirectoryScreen> createState() => _LocalDirectoryScreenState();
}

class _LocalDirectoryScreenState extends State<LocalDirectoryScreen> {
  final CommunityApi _api = CommunityApi.fromEnv();

  // --- Filters ---
  String? _sectorFilter;
  String? _typeFilter;
  bool? _availableNowFilter;

  // --- Entry types (Arabic labels, internal keys) ---
  static const List<Map<String, String>> _entryTypes = const [
    {'key': 'service', 'label': 'خدمة'},
    {'key': 'food', 'label': 'طعام'},
    {'key': 'circle', 'label': 'دائرة مجتمعية'},
  ];

  // --- State ---
  bool _loading = false;
  bool _offline = false;
  List<DirectoryEntry> _entries = [];
  String? _submitStatus;
  String? _submitMessage;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _offline = false;
    });
    final result = await _api.fetchDirectory(
      sectorCode: _sectorFilter,
      entryType: _typeFilter,
      availableNow: _availableNowFilter,
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      _entries = result.data;
      _offline = result.offline;
    });
  }

  Future<void> _vouch(String entryId) async {
    if (!mounted) return;
    setState(() {
      _submitStatus = null;
      _submitMessage = null;
    });
    final result = await _api.submitVouch(entryId: entryId);
    if (!mounted) return;
    setState(() {
      _submitStatus = result.status;
      _submitMessage = result.error;
    });
    if (result.isSuccess || result.isAlready) {
      await _load();
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.isSuccess
              ? 'تم التوثيق (سيظهر بعد المراجعة)'
              : (result.isAlready
                  ? 'لقد وثقت هذا الدخول سابقًا'
                  : (result.isOffline
                      ? 'غير متصل أو غير مضبط — سيتم إعادة المحاولة عند الاتصال'
                      : 'فشل التوثيق: ${_submitMessage ?? ''}')),
        ),
        backgroundColor: result.isSuccess || result.isAlready
            ? const Color(0xFF0F766E)
            : Colors.red,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _launchPhone(String? phone) async {
    if (phone == null || phone.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('لا يوجد رقم هاتف عامًا لهذا الدخول'),
        ),
      );
      return;
    }
    final url = Uri(scheme: 'tel', path: phone);
    try {
      if (await canLaunchUrl(url)) {
        await launchUrl(url);
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'لا يمكن فتح رقم الهاتف — انسخ الرقم يدويًا',
            ),
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('فشل فتح رقم الهاتف'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _entries.where((e) {
      if (_sectorFilter != null &&
          _sectorFilter!.isNotEmpty &&
          e.sectorCode != _sectorFilter) return false;
      if (_typeFilter != null &&
          _typeFilter!.isNotEmpty &&
          e.entryType != _typeFilter) return false;
      if (_availableNowFilter != null && e.availableNow != _availableNowFilter)
        return false;
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('الدليل المحلي'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Honest offline status banner
            if (_offline)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                color: const Color(0xFFFEF3C7),
                child: const Text(
                  'غير متصل أو غير مضبط — عرض فارغ حتى تعود الاتصال',
                  style: TextStyle(
                    fontSize: 13,
                    color: Color(0xFF92400E),
                  ),
                ),
              ),
            if (_offline) const SizedBox(height: 8),

            // Filters header
            const Text(
              'تصفية',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                // Sector filter chips
                ...canonicalSectorCodes.map((sector) {
                  final name = DarElSalamConfig.officialSectors.firstWhere(
                      (s) => s['id'] == sector,
                      orElse: () => {'name_ar': sector})['name_ar'] as String?;
                  final selected = _sectorFilter == sector;
                  return FilterChip(
                    label: Text(name ?? sector),
                    selected: selected,
                    onSelected: (selected) {
                      setState(() {
                        _sectorFilter = selected ? sector : null;
                      });
                    },
                    checkmarkColor: const Color(0xFF0F766E),
                    selectedColor: const Color(0xFFEFF6F2).withOpacity(0.4),
                  );
                }),
                const SizedBox(width: 8),
                // Type filter chips
                ..._entryTypes.map((type) {
                  final selected = _typeFilter == type['key'];
                  return FilterChip(
                    label: Text(type['label']!),
                    selected: selected,
                    onSelected: (selected) {
                      setState(() {
                        _typeFilter = selected ? type['key'] : null;
                      });
                    },
                    checkmarkColor: const Color(0xFF0F766E),
                    selectedColor: const Color(0xFFEFF6F2).withOpacity(0.4),
                  );
                }),
                // Available now toggle chip
                FilterChip(
                  label: const Text('متاح الآن'),
                  selected: _availableNowFilter == true,
                  onSelected: (selected) {
                    setState(() {
                      _availableNowFilter = selected ? true : null;
                    });
                  },
                  checkmarkColor: const Color(0xFF0F766E),
                  selectedColor: const Color(0xFFEFF6F2).withOpacity(0.4),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Submit new entry button
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _loading ? null : () => _submitNewEntry(context),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('إضافة دخول جديد'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Submit feedback
            if (_submitStatus != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                color: (_submitStatus == 'success' ||
                        _submitStatus == 'already_vouched')
                    ? const Color(0xFFDCFCE7)
                    : const Color(0xFFFEE2E2),
                child: Text(
                  _submitMessage != null
                      ? '$_submitStatus — $_submitMessage'
                      : _submitStatus!,
                  style: const TextStyle(fontSize: 13),
                ),
              ),

            const SizedBox(height: 8),

            // Entries list
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : filtered.isEmpty
                      ? const Center(
                          child: Text(
                            'لا توجد مطابقة',
                            style: TextStyle(
                              fontSize: 14,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        )
                      : ListView.separated(
                          itemCount: filtered.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (context, i) {
                            final e = filtered[i];
                            return _EntryTile(
                                entry: e,
                                onVouch: _vouch,
                                onCall: _launchPhone);
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submitNewEntry(BuildContext context) async {
    final sectorCtrl = TextEditingController();
    final typeCtrl = TextEditingController();
    final categoryCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    bool availableNow = false;
    bool safetyConfirmed = false;

    final submitted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              title: const Text('إضافة دخول دليل'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: sectorCtrl,
                      decoration: const InputDecoration(
                        labelText: 'القطاع',
                        hintText: 'مثال: malaa_north',
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: typeCtrl,
                      decoration: const InputDecoration(
                        labelText: 'النوع',
                        hintText: 'service / food / circle',
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: categoryCtrl,
                      decoration: const InputDecoration(
                        labelText: 'التصنيف',
                        hintText: 'مثال: صيدلية، مخبز',
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'الاسم',
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: descCtrl,
                      decoration: const InputDecoration(labelText: 'الوصف'),
                      maxLines: 2,
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: phoneCtrl,
                      decoration: const InputDecoration(
                        labelText: 'الهاتف العام (اختياري)',
                      ),
                    ),
                    const SizedBox(height: 8),
                    CheckboxListTile(
                      title: const Text('متاح الآن'),
                      value: availableNow,
                      onChanged: (v) =>
                          setDialogState(() => availableNow = v ?? false),
                      controlAffinity: ListTileControlAffinity.leading,
                    ),
                    if (typeCtrl.text == 'food')
                      CheckboxListTile(
                        title: const Text('مؤكد أمان الغذاء'),
                        value: safetyConfirmed,
                        onChanged: (v) =>
                            setDialogState(() => safetyConfirmed = v ?? false),
                        controlAffinity: ListTileControlAffinity.leading,
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('إلغاء'),
                ),
                ElevatedButton(
                  onPressed: () async {
                    if (!mounted) return;
                    Navigator.of(dialogContext).pop(true);
                  },
                  child: const Text('إرسال'),
                ),
              ],
            );
          },
        );
      },
    );

    if (submitted != true) return;
    if (!mounted) return;
    setState(() {
      _submitStatus = null;
      _submitMessage = null;
    });

    final result = await _api.submitDirectoryEntry(
      sectorCode: sectorCtrl.text.trim(),
      entryType: typeCtrl.text.trim(),
      category: categoryCtrl.text.trim(),
      displayNameAr: nameCtrl.text.trim(),
      descriptionAr: descCtrl.text.trim().isEmpty ? null : descCtrl.text.trim(),
      publicPhone: phoneCtrl.text.trim().isEmpty ? null : phoneCtrl.text.trim(),
      contactChannel: 'phone',
      availableNow: availableNow,
      safetyConfirmed: safetyConfirmed,
    );
    if (!mounted) return;
    setState(() {
      _submitStatus = result.status;
      _submitMessage = result.error;
    });
    if (result.isSuccess) {
      await _load();
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.isSuccess
              ? 'تم الإرسال (سيظهر بعد المراجعة)'
              : (result.isOffline
                  ? 'غير متصل أو غير مضبط — لم يتم الإرسال'
                  : 'فشل الإرسال: ${_submitMessage ?? ''}'),
        ),
        backgroundColor:
            result.isSuccess ? const Color(0xFF0F766E) : Colors.red,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

/// Entry tile with vouch badge and call action.
class _EntryTile extends StatelessWidget {
  final DirectoryEntry entry;
  final Future<void> Function(String entryId) onVouch;
  final Future<void> Function(String? phone) onCall;
  const _EntryTile({
    required this.entry,
    required this.onVouch,
    required this.onCall,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      title: Text(
        entry.displayNameAr,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 2),
          Row(
            children: [
              Text(
                '${entry.category} • ${entry.entryType}',
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF64748B),
                ),
              ),
              const SizedBox(width: 8),
              if (entry.availableNow)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFFDCFCE7),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text(
                    'متاح الآن',
                    style: TextStyle(
                      fontSize: 12,
                      color: Color(0xFF166534),
                    ),
                  ),
                ),
              if (entry.vouchCount >= 3 || entry.communityVerified)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6F2),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text(
                    'موثق مجتمعيًا',
                    style: TextStyle(
                      fontSize: 12,
                      color: Color(0xFF0F766E),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          if (entry.descriptionAr != null && entry.descriptionAr!.isNotEmpty)
            Text(
              entry.descriptionAr!,
              style: const TextStyle(fontSize: 13, color: Color(0xFF475569)),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          const SizedBox(height: 4),
          if (entry.publicPhone != null && entry.publicPhone!.isNotEmpty)
            Row(
              children: [
                const Icon(
                  Icons.phone,
                  size: 16,
                  color: Color(0xFF0F766E),
                ),
                const SizedBox(width: 4),
                Text(
                  entry.publicPhone!,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF0F766E),
                  ),
                  textDirection: TextDirection.ltr,
                ),
              ],
            ),
        ],
      ),
      trailing: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (entry.publicPhone != null && entry.publicPhone!.isNotEmpty)
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => onCall(entry.publicPhone),
              child: const Padding(
                padding: EdgeInsets.all(8),
                child: Icon(Icons.phone, size: 28, color: Color(0xFF0F766E)),
              ),
            ),
          const SizedBox(height: 4),
          SizedBox(
            width: 72,
            child: ElevatedButton(
              onPressed: () => onVouch(entry.entryId),
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(72, 48),
              ),
              child: const Text(
                'توثيق',
                style: TextStyle(fontSize: 12),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
