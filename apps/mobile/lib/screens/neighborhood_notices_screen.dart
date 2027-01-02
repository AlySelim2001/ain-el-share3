/// Neighborhood Notices screen: read approved obituaries and occasions, and
/// submit new notices. Arabic RTL, offline-first, privacy-preserving.
///
/// Two tabs: وفيات (calm tone) and مناسبات (joyful tone). A privacy reminder
/// is shown before submission. Submit feedback shows pending_review status.
import 'package:flutter/material.dart';
import 'package:ain_el_share3_mobile/services/community_api.dart';

class NeighborhoodNoticesScreen extends StatefulWidget {
  const NeighborhoodNoticesScreen({super.key});
  @override
  State<NeighborhoodNoticesScreen> createState() =>
      _NeighborhoodNoticesScreenState();
}

class _NeighborhoodNoticesScreenState extends State<NeighborhoodNoticesScreen>
    with SingleTickerProviderStateMixin {
  final CommunityApi _api = CommunityApi.fromEnv();

  // --- Tabs (Arabic labels, internal keys) ---
  static const List<Map<String, String>> _tabs = const [
    {'key': 'obituary', 'label': 'وفيات', 'tone': 'calm'},
    {'key': 'occasion', 'label': 'مناسبات', 'tone': 'joyful'},
  ];

  // --- Occasion subtypes (Arabic labels, internal keys) ---
  static const List<Map<String, String>> _occasionSubtypes = const [
    {'key': 'wedding', 'label': 'زفاف'},
    {'key': 'newborn', 'label': 'مولود جديد'},
    {'key': 'graduation', 'label': 'تخرج'},
    {'key': 'achievement', 'label': 'إنجاز'},
    {'key': 'holiday', 'label': 'عطلة'},
    {'key': 'other', 'label': 'أخرى'},
  ];

  late TabController _tabController;

  // --- State ---
  bool _loading = false;
  bool _offline = false;
  List<Notice> _notices = [];
  String? _submitStatus;
  String? _submitMessage;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);
    _tabController.addListener(_onTabChanged);
    _load();
  }

  void _onTabChanged() {
    if (!_tabController.indexIsChanging) {
      final key = _tabs[_tabController.index]['key']!;
      setState(() {
        _noticeTypeFilter = key;
      });
      _load();
    }
  }

  String? _noticeTypeFilter = 'obituary';

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _offline = false;
    });
    final result = await _api.fetchNotices(noticeType: _noticeTypeFilter);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _notices = result.data;
      _offline = result.offline;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('إشعارات الحي'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
        bottom: TabBar(
          controller: _tabController,
          tabs: _tabs
              .map(
                (t) => Tab(
                  text: t['label'],
                  icon: Icon(
                    t['key'] == 'obituary'
                        ? Icons.event_busy
                        : Icons.celebration,
                    size: 20,
                  ),
                ),
              )
              .toList(),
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

            // Privacy reminder
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              color: const Color(0xFFF1F5F9),
              child: const Text(
                'تذكير خصوصية: لا يُطلب رقم وطني ولا عنوان بيت دقيق. اسم المُكرَّم والرسالة يظهران للعامة بعد المراجعة فقط.',
                style: TextStyle(
                  fontSize: 13,
                  color: Color(0xFF334155),
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Submit notice button
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _loading ? null : () => _submitNotice(context),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('إضافة إشعار جديد'),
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
                color: (_submitStatus == 'success')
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

            // Notices list
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: _tabs.map((t) {
                  final key = t['key']!;
                  final items =
                      _notices.where((n) => n.noticeType == key).toList();
                  return _NoticeList(
                    items: items,
                    tone: t['tone']!,
                    loading: _loading,
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submitNotice(BuildContext context) async {
    final sectorCtrl = TextEditingController();
    final honoreeCtrl = TextEditingController();
    final messageCtrl = TextEditingController();
    final venueCtrl = TextEditingController();
    String? occasionSubtype;
    DateTime? eventDate;

    final submitted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            final isObituary = _noticeTypeFilter == 'obituary';
            return AlertDialog(
              title: Text(
                isObituary ? 'إضافة إشعار وفاة' : 'إضافة إشعار مناسبة',
              ),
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
                      controller: honoreeCtrl,
                      decoration: const InputDecoration(
                        labelText: 'اسم المُكرَّم / المتوفى',
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (!isObituary) ...[
                      const Text(
                        'نوع المناسبة',
                        style: TextStyle(fontSize: 12),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: _occasionSubtypes.map((sub) {
                          final selected = occasionSubtype == sub['key'];
                          return ChoiceChip(
                            label: Text(sub['label']!),
                            selected: selected,
                            onSelected: (selected) {
                              setDialogState(() {
                                occasionSubtype = selected ? sub['key'] : null;
                              });
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 8),
                    ],
                    TextField(
                      controller: messageCtrl,
                      decoration: const InputDecoration(labelText: 'الرسالة'),
                      maxLines: 2,
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: venueCtrl,
                      decoration: const InputDecoration(
                        labelText: 'م Hint للمكان (مسجد / venue، لا شقة)',
                      ),
                    ),
                    const SizedBox(height: 8),
                    ListTile(
                      title: const Text('تاريخ / وقت الحدث (اختياري)'),
                      trailing: Text(
                        eventDate == null
                            ? 'غير محدد'
                            : '${eventDate!.year}-${eventDate!.month.toString().padLeft(2, '0')}-${eventDate!.day.toString().padLeft(2, '0')}',
                        style: const TextStyle(fontSize: 12),
                      ),
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: dialogContext,
                          initialDate: DateTime.now(),
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2100),
                        );
                        if (!mounted) return;
                        if (picked != null) {
                          setDialogState(() => eventDate = picked);
                        }
                      },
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
                  onPressed: () => Navigator.of(dialogContext).pop(true),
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

    final isObituary = _noticeTypeFilter == 'obituary';
    // obituary MUST NOT send occasion_subtype (enforced client-side too).
    final subtypeToSend = isObituary ? null : occasionSubtype;

    final result = await _api.submitNotice(
      sectorCode: sectorCtrl.text.trim(),
      noticeType: _noticeTypeFilter ?? 'obituary',
      honoreeName: honoreeCtrl.text.trim(),
      messageAr:
          messageCtrl.text.trim().isEmpty ? null : messageCtrl.text.trim(),
      venueHint: venueCtrl.text.trim().isEmpty ? null : venueCtrl.text.trim(),
      eventAt: eventDate,
      occasionSubtype: subtypeToSend,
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

/// Notice list shown inside each tab.
class _NoticeList extends StatelessWidget {
  final List<Notice> items;
  final String tone; // 'calm' | 'joyful'
  final bool loading;
  const _NoticeList({
    required this.items,
    required this.tone,
    required this.loading,
  });

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    if (items.isEmpty) {
      return const Center(
        child: Text(
          'لا توجد إشعارات',
          style: TextStyle(
            fontSize: 14,
            color: Color(0xFF64748B),
          ),
        ),
      );
    }
    return ListView.separated(
      itemCount: items.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final n = items[i];
        return _NoticeTile(notice: n, tone: tone);
      },
    );
  }
}

/// Notice tile with tone-aware styling.
class _NoticeTile extends StatelessWidget {
  final Notice notice;
  final String tone;
  const _NoticeTile({
    required this.notice,
    required this.tone,
  });

  @override
  Widget build(BuildContext context) {
    final toneColor =
        tone == 'joyful' ? const Color(0xFF0F766E) : const Color(0xFF475569);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      title: Text(
        notice.honoreeName,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          color: toneColor,
        ),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 2),
          Row(
            children: [
              Text(
                '${notice.noticeType}'
                '${notice.occasionSubtype != null ? ' • ${notice.occasionSubtype}' : ''}',
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF64748B),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          if (notice.messageAr != null && notice.messageAr!.isNotEmpty)
            Text(
              notice.messageAr!,
              style: const TextStyle(fontSize: 13, color: Color(0xFF475569)),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          const SizedBox(height: 4),
          if (notice.venueHint != null && notice.venueHint!.isNotEmpty)
            Row(
              children: [
                const Icon(
                  Icons.location_on,
                  size: 16,
                  color: Color(0xFF64748B),
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    notice.venueHint!,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
