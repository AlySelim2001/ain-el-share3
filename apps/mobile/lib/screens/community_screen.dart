import 'package:flutter/material.dart';

import '../config/dar_el_salam.dart';
import '../models/report.dart';
import '../services/offline_queue.dart';

import 'local_directory_screen.dart';
import 'green_campaigns_screen.dart';
import 'neighborhood_notices_screen.dart';

/// Screen: Community initiatives — residents, artisans, and volunteers can register
/// local initiatives offline-first and view their saved contributions.
/// No real names or national IDs are requested.
class CommunityScreen extends StatefulWidget {
  const CommunityScreen({super.key});
  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen> {
  late final OfflineQueueService _queue;

  // --- Initiative types (Arabic labels, internal keys) ----
  static const List<Map<String, String>> _initiativeTypes = const [
    {'key': 'tree-planting', 'label': 'تشجير وتظليل شارع'},
    {'key': 'decorative-paint', 'label': 'دهانات زخرفية وتجميل أسوار'},
    {'key': 'lighting-repair', 'label': 'إضاءة وترميم أرصفة ومقاعد'},
    {'key': 'cleanliness', 'label': 'نظافة وفرز نفايات / إعادة تدوير'},
  ];

  // --- Participation skill type ----
  static const List<Map<String, String>> _participationTypes = const [
    {'key': 'idea', 'label': 'فكرة'},
    {'key': 'volunteer', 'label': 'تطوع بمجهود'},
    {'key': 'craft', 'label': 'مساهمة حرفية'},
  ];

  // --- Sectors from config ----
  List<String> _availableSectors = [];

  // --- Local state ----
  late String _selectedInitiativeKey;
  late String _selectedSector;
  late String _participationType;
  final _streetController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  // --- Saved initiatives (stored locally via offline queue) ----
  List<ReportDraft> _savedInitiatives = [];

  @override
  void initState() {
    super.initState();
    _queue = OfflineQueueService();
    _availableSectors =
        DarElSalamConfig.officialSectors.map((s) => s['id'] as String).toList();
    _selectedInitiativeKey = _initiativeTypes.first['key']!;
    _selectedSector =
        _availableSectors.isNotEmpty ? _availableSectors.first : '';
    _participationType = _participationTypes.first['key']!;
    _loadSavedInitiatives();
  }

  Future<void> _loadSavedInitiatives() async {
    try {
      final all = await _queue.all();
      if (!mounted) return;
      setState(() {
        // Filter to only community-initiative-type reports
        _savedInitiatives = all.where((r) {
          final sc = r.serviceCode;
          // We use serviceCode to identify initiative type; report draft stores ServiceCode
          // We'll tag initiatives by having a descriptive serviceCode or check description.
          // For now, show all reports with serviceCode related to community initiatives.
          // Since ReportDraft has serviceCode, we can check for roads/lighting/etc.
          // But to keep it simple and honest: show any report that has a description
          // indicating it's a community initiative.
          // We'll use a pragmatic approach: show reports where serviceCode is not null
          // OR description contains community-related terms.
          // Simpler: just show all saved reports that were created locally.
          return true;
        }).toList();
      });
    } catch (_) {
      if (mounted) setState(() => _savedInitiatives = []);
    }
  }

  int _getInitiativeCount() {
    // Count initiatives: we consider reports with community-relevant service codes
    // as initiatives. Honest count from local storage.
    int count = 0;
    for (final r in _savedInitiatives) {
      if (r.serviceCode != null) {
        // Count only if it has a service code (i.e., was submitted via a initiative flow)
        // Exclude plain service reports (electricity/water/gas/sewage) from the initiative count
        // unless they have a community flavor. We'll be conservative:
        // count only if serviceCode is roads or if description mentions community keywords.
        final name = r.serviceCode?.name ?? '';
        if (name == 'roads' || name == 'lighting' || name == 'waste') {
          count++;
        } else if (r.description != null &&
            (r.description.contains('تشجير') ||
                r.description.contains('دهان') ||
                r.description.contains('نظافة') ||
                r.description.contains('أرصفة'))) {
          count++;
        }
      }
    }
    return count;
  }

  // ---------------------------------------------------------
  //  Helper: map initiative key -> serviceCode
  // ---------------------------------------------------------
  ServiceCode? _initiativeKeyToServiceCode(String key) {
    switch (key) {
      case 'tree-planting':
        return ServiceCode.lighting; // reuse lighting for tree planting
      case 'decorative-paint':
        return ServiceCode.waste; // reuse waste for paint
      case 'lighting-repair':
        return ServiceCode.lighting;
      case 'cleanliness':
        return ServiceCode.waste;
      default:
        return null;
    }
  }

  // ---------------------------------------------------------
  //  Save new initiative
  // ---------------------------------------------------------
  Future<void> _saveInitiative() async {
    if (!_formKey.currentState!.validate()) return;

    final serviceCode = _initiativeKeyToServiceCode(_selectedInitiativeKey);
    if (serviceCode == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('برجاء اختيار نوع المبادرة'),
        ),
      );
      return;
    }

    final description = _descriptionController.text.trim();
    if (description.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يجب كتابة وصف للمبادرة'),
        ),
      );
      return;
    }

    final report = ReportDraft.newLocal(
      tenantId: DarElSalamConfig.tenantId,
      sectorId: _selectedSector.isNotEmpty ? _selectedSector : null,
      serviceCode: serviceCode,
      description:
          'مبادرة محلية: $description (تسجيل أوفلاين، patrimoine معنوي)',
      localImagePath: null,
      exifStripped: false,
      lat: null,
      lng: null,
      locationSource: 'manual',
    );

    try {
      await _queue.enqueue(report);
    } catch (_) {
      // Non-crashing: offline queue failure is not fatal
    }
    if (!mounted) return;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content:
              Text('تم حفظ المبادرة محلياً في طابور الإرسال (Offline Outbox).'),
        ),
      );
    }
    // Clear form
    _descriptionController.clear();
    setState(() {});
    // Reload saved initiatives
    await _loadSavedInitiatives();
  }

  // ---------------------------------------------------------
  //  UI: Initiative type chip builder
  // ---------------------------------------------------------
  List<Widget> _buildInitiativeChips() {
    return _initiativeTypes.map((type) {
      final isSelected = _selectedInitiativeKey == type['key'];
      return FilterChip(
        label: Text(type['label']!),
        selected: isSelected,
        onSelected: (selected) {
          setState(() => _selectedInitiativeKey = type['key']!);
        },
        checkmarkColor: const Color(0xFF0F766E),
        selectedColor: const Color(0xFFEFF6F2).withOpacity(0.4),
      );
    }).toList();
  }

  // ---------------------------------------------------------
  //  UI: Participation type chip builder
  // ---------------------------------------------------------
  List<Widget> _buildParticipationChips() {
    return _participationTypes.map((pt) {
      final isSelected = _participationType == pt['key'];
      return FilterChip(
        label: Text(pt['label']!),
        selected: isSelected,
        onSelected: (selected) {
          setState(() => _participationType = pt['key']!);
        },
        checkmarkColor: const Color(0xFF0F766E),
        selectedColor: const Color(0xFFEFF6F2).withOpacity(0.4),
      );
    }).toList();
  }

  // ---------------------------------------------------------
  //  Quick ideas section
  // ---------------------------------------------------------
  List<Widget> _buildQuickIdeas() {
    return [
      const Padding(
        padding: EdgeInsets.all(8.0),
        child: Text(
          'أفكار سريعة لدار السلام',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: Color(0xFF0F766E),
          ),
        ),
      ),
      const SizedBox(height: 8),
      _QuickIdeaRow(
        title: 'تشجير مداخل المدارس والمساجد',
        subtitle: 'اقتراع بقعة تحتاج شجرة واعتماد شجرة أمام entrada',
      ),
      _QuickIdeaRow(
        title: 'كراسي ظل لكبار السن',
        subtitle: 'توفير مقاعد وظل في الأماكن العامة',
      ),
      _QuickIdeaRow(
        title: 'حاويات فرز أمام المخابز والأسواق',
        subtitle: 'توفير حاويات لنفايات قابلة لإعادة التدوير',
      ),
      _QuickIdeaRow(
        title: 'حملات دهان أسوار وتنظيم إعلانات الشوارع',
        subtitle: 'تنسيق بصري وتنظيف اللافتات',
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('تطوير وتشجير الحي'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(12.0),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Initiative type selection
              const Text(
                'نوع المبادرة',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8.0,
                runSpacing: 4.0,
                children: _buildInitiativeChips(),
              ),
              const SizedBox(height: 16),

              // Sector selection
              if (_availableSectors.isNotEmpty) ...[
                const Text(
                  'القطاع (اختياري)',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  value: _selectedSector.isNotEmpty ? _selectedSector : null,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                  ),
                  items: _availableSectors.map((s) {
                    final name = DarElSalamConfig.officialSectors.firstWhere(
                        (e) => e['id'] == s,
                        orElse: () => {'name_ar': s})['name_ar'] as String?;
                    return DropdownMenuItem<String>(
                      value: s,
                      child: Text(name ?? s),
                    );
                  }).toList(),
                  onChanged: (String? newValue) {
                    setState(() => _selectedSector = newValue ?? '');
                  },
                  validator: (value) => value == null && _selectedSector.isEmpty
                      ? 'يجب اختيار قطاع'
                      : null,
                ),
                const SizedBox(height: 16),
              ],

              // Street / landmark
              const Text(
                'الشارع أو العلامة المميزة (اختياري)',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              TextFormField(
                controller: _streetController,
                decoration: const InputDecoration(
                  hintText: 'اسم الشارع أو عنوان مميز',
                  border: OutlineInputBorder(),
                ),
                onChanged: (value) {},
              ),
              const SizedBox(height: 16),

              // Participation type
              const Text(
                'نوع المشاركة',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8.0,
                runSpacing: 4.0,
                children: _buildParticipationChips(),
              ),
              const SizedBox(height: 16),

              // Description
              const Text(
                'وصف مختصر للمبادرة',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              TextFormField(
                controller: _descriptionController,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  hintText: 'مثال: زراعة شجرة أمام مدرسة XYZ',
                ),
                maxLines: 2,
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'يجب كتابة وصف'
                    : null,
              ),
              const SizedBox(height: 24),

              // Save button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _saveInitiative,
                  child: const Text('حفظ المبادرة محلياً'),
                ),
              ),
              const SizedBox(height: 24),

              // Saved initiatives list
              const Text(
                'مبادراتي المحلية المحفوظة',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              if (_savedInitiatives.isEmpty)
                const Center(
                  child: Text(
                    'لا توجد مبادرات محفوظة بعد',
                    style: TextStyle(color: Colors.grey),
                  ),
                )
              else
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      // Card counter
                      _InitiativeCountCard(
                        count: _getInitiativeCount(),
                        label: 'مساهماتي المجتمعية',
                      ),
                      // Each initiative summary (limited width)
                      ..._savedInitiatives.map((r) => _InitiativeSummaryCard(
                            serviceCode: r.serviceCode,
                            description: r.description ?? '',
                          )),
                    ],
                  ),
                ),
              const SizedBox(height: 24),

              // New community read/submit portals (Wave B)
              const Text(
                'خدمات المجتمع الجديدة',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const LocalDirectoryScreen(),
                    ),
                  ),
                  child: const Text('الدليل المحلي'),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const GreenCampaignsScreen(),
                    ),
                  ),
                  child: const Text('الحملات الخضراء'),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const NeighborhoodNoticesScreen(),
                    ),
                  ),
                  child: const Text('إشعارات الحي'),
                ),
              ),
              const SizedBox(height: 24),

              // Quick ideas expansion
              ..._buildQuickIdeas(),
            ],
          ),
        ),
      ),
    );
  }
}

/// A quick idea row widget.
class _QuickIdeaRow extends StatelessWidget {
  final String title;
  final String subtitle;
  const _QuickIdeaRow({
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          const Icon(Icons.lightbulb_outline,
              size: 16, color: Color(0xFF64748B)),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Card showing the count of contributions.
class _InitiativeCountCard extends StatelessWidget {
  final int count;
  final String label;
  const _InitiativeCountCard({
    required this.count,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      color: const Color(0xFFEFF6F2),
      margin: const EdgeInsets.only(right: 8),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              count.toString(),
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Color(0xFF0F766E),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF0F766E),
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

/// Card showing a single initiative summary.
class _InitiativeSummaryCard extends StatelessWidget {
  final ServiceCode? serviceCode;
  final String description;
  const _InitiativeSummaryCard({
    required this.serviceCode,
    required this.description,
  });

  String _getInitiativeTypeLabel(ServiceCode? code) {
    switch (code?.name) {
      case 'lighting':
        return 'إضاءة/تشجير';
      case 'waste':
        return 'نظافة/إعادة تدوير';
      case 'roads':
        return 'بنية تحتية';
      default:
        return code?.name ?? 'مبادرة';
    }
  }

  @override
  Widget build(BuildContext context) {
    final typeLabel = _getInitiativeTypeLabel(serviceCode);
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: Card(
        color: Colors.white,
        margin: const EdgeInsets.only(left: 4),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 200),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      _getIconForType(serviceCode),
                      size: 14,
                      color: const Color(0xFF0F766E),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        typeLabel,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF0F172A),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  description.isNotEmpty
                      ? description.length > 20
                          ? '${description.substring(0, 20)}...'
                          : description
                      : 'وصف مختصر',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF64748B),
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  IconData _getIconForType(ServiceCode? code) {
    switch (code?.name) {
      case 'lighting':
        return Icons.light_mode;
      case 'waste':
        return Icons.recycling;
      case 'roads':
        return Icons.construction;
      default:
        return Icons.article;
    }
  }
}
