/// Green Campaigns screen: read approved campaigns and submit new campaign
/// proposals / pledges. Arabic RTL, offline-first.
///
/// Tabs: trees, facades, rooftops, grow_diy. Space filter: balcony/room/
/// rooftop/street. Pledge button per campaign. Propose form with pending_review
/// feedback.
import 'package:flutter/material.dart';
import 'package:ain_el_share3_mobile/services/community_api.dart';

class GreenCampaignsScreen extends StatefulWidget {
  const GreenCampaignsScreen({super.key});
  @override
  State<GreenCampaignsScreen> createState() => _GreenCampaignsScreenState();
}

class _GreenCampaignsScreenState extends State<GreenCampaignsScreen>
    with SingleTickerProviderStateMixin {
  final CommunityApi _api = CommunityApi.fromEnv();

  // --- Tabs (Arabic labels, internal keys) ---
  static const List<Map<String, String>> _tabs = const [
    {'key': 'trees', 'label': 'التشجير'},
    {'key': 'facades', 'label': 'الواجهات'},
    {'key': 'rooftops', 'label': 'الأسطح'},
    {'key': 'grow_diy', 'label': 'DIY / النمو الذاتي'},
  ];

  // --- Space types (Arabic labels, internal keys) ---
  static const List<Map<String, String>> _spaceTypes = const [
    {'key': 'balcony', 'label': 'شرفة'},
    {'key': 'room', 'label': 'غرفة'},
    {'key': 'rooftop', 'label': 'سطح'},
    {'key': 'street', 'label': 'شارع'},
  ];

  late TabController _tabController;

  // --- Filters ---
  String? _campaignTypeFilter; // set by tab
  String? _spaceFilter;

  // --- State ---
  bool _loading = false;
  bool _offline = false;
  List<Campaign> _campaigns = [];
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
        _campaignTypeFilter = key;
        _spaceFilter = null;
      });
      _load();
    }
  }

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
    final result = await _api.fetchCampaigns(campaignType: _campaignTypeFilter);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _campaigns = result.data;
      _offline = result.offline;
    });
  }

  Future<void> _pledge(String campaignId) async {
    if (!mounted) return;
    setState(() {
      _submitStatus = null;
      _submitMessage = null;
    });
    final result = await _api.submitPledge(campaignId: campaignId);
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
              ? 'تم التعهد بالمشاركة (سيظهر بعد المراجعة)'
              : (result.isAlready
                  ? 'لقد تعهّدت بهذه الحملة سابقًا'
                  : (result.isOffline
                      ? 'غير متصل أو غير مضبط — سيتم إعادة المحاولة عند الاتصال'
                      : 'فشل التعهد: ${_submitMessage ?? ''}')),
        ),
        backgroundColor: result.isSuccess || result.isAlready
            ? const Color(0xFF0F766E)
            : Colors.red,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _campaigns.where((c) {
      if (_spaceFilter != null &&
          _spaceFilter!.isNotEmpty &&
          c.spaceType != _spaceFilter) return false;
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('الحملات الخضراء'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabs: _tabs.map((t) => Tab(text: t['label'])).toList(),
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

            // Space filter
            const Text(
              'نوع المساحة',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilterChip(
                  label: const Text('الكل'),
                  selected: _spaceFilter == null,
                  onSelected: (selected) {
                    setState(() {
                      _spaceFilter = selected ? null : _spaceFilter;
                    });
                  },
                  checkmarkColor: const Color(0xFF0F766E),
                  selectedColor: const Color(0xFFEFF6F2).withOpacity(0.4),
                ),
                ..._spaceTypes.map((space) {
                  final selected = _spaceFilter == space['key'];
                  return FilterChip(
                    label: Text(space['label']!),
                    selected: selected,
                    onSelected: (selected) {
                      setState(() {
                        _spaceFilter = selected ? space['key'] : null;
                      });
                    },
                    checkmarkColor: const Color(0xFF0F766E),
                    selectedColor: const Color(0xFFEFF6F2).withOpacity(0.4),
                  );
                }),
              ],
            ),
            const SizedBox(height: 16),

            // Propose campaign button
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _loading ? null : () => _proposeCampaign(context),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('اقتراح حملة جديدة'),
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
                        _submitStatus == 'already_pledged')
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

            // Campaigns list
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: _tabs.map((t) {
                  final key = t['key']!;
                  final items =
                      filtered.where((c) => c.campaignType == key).toList();
                  return _CampaignList(
                    items: items,
                    onPledge: _pledge,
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

  Future<void> _proposeCampaign(BuildContext context) async {
    final sectorCtrl = TextEditingController();
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final contactCtrl = TextEditingController();
    String? spaceType;

    final submitted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              title: const Text('اقتراح حملة خضراء'),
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
                      controller: titleCtrl,
                      decoration: const InputDecoration(
                        labelText: 'العنوان',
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
                      controller: contactCtrl,
                      decoration: const InputDecoration(
                        labelText: 'طريقة تواصل عامة (اختياري)',
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'نوع المساحة (لحملة DIY مطلوب)',
                      style: TextStyle(fontSize: 12),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _spaceTypes.map((space) {
                        final selected = spaceType == space['key'];
                        return ChoiceChip(
                          label: Text(space['label']!),
                          selected: selected,
                          onSelected: (selected) {
                            setDialogState(() {
                              spaceType = selected ? space['key'] : null;
                            });
                          },
                        );
                      }).toList(),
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

    final result = await _api.submitCampaign(
      sectorCode: sectorCtrl.text.trim(),
      campaignType: _campaignTypeFilter ?? _tabs.first['key']!,
      titleAr: titleCtrl.text.trim(),
      descriptionAr: descCtrl.text.trim().isEmpty ? null : descCtrl.text.trim(),
      spaceType: spaceType,
      publicContactHint:
          contactCtrl.text.trim().isEmpty ? null : contactCtrl.text.trim(),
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

/// Campaign list shown inside each tab.
class _CampaignList extends StatelessWidget {
  final List<Campaign> items;
  final Future<void> Function(String campaignId) onPledge;
  final bool loading;
  const _CampaignList({
    required this.items,
    required this.onPledge,
    required this.loading,
  });

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    if (items.isEmpty) {
      return const Center(
        child: Text(
          'لا توجد حملات',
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
        final c = items[i];
        return _CampaignTile(campaign: c, onPledge: onPledge);
      },
    );
  }
}

/// Campaign tile with pledge count and pledge button.
class _CampaignTile extends StatelessWidget {
  final Campaign campaign;
  final Future<void> Function(String campaignId) onPledge;
  const _CampaignTile({
    required this.campaign,
    required this.onPledge,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      title: Text(
        campaign.titleAr,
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
                '${campaign.campaignType}'
                '${campaign.spaceType != null ? ' • ${campaign.spaceType}' : ''}',
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF64748B),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'التعهدات: ${campaign.pledgeCount}',
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF0F766E),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          if (campaign.descriptionAr != null &&
              campaign.descriptionAr!.isNotEmpty)
            Text(
              campaign.descriptionAr!,
              style: const TextStyle(fontSize: 13, color: Color(0xFF475569)),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
        ],
      ),
      trailing: SizedBox(
        width: 72,
        child: ElevatedButton(
          onPressed: () => onPledge(campaign.campaignId),
          style: ElevatedButton.styleFrom(
            minimumSize: const Size(72, 48),
          ),
          child: const Text(
            'تعهد',
            style: TextStyle(fontSize: 12),
          ),
        ),
      ),
    );
  }
}
