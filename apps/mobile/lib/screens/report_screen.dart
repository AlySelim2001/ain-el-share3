import 'package:flutter/material.dart';
import 'package:ain_el_share3_mobile/config/dar_el_salam.dart';
import 'package:ain_el_share3_mobile/models/report.dart';
import 'package:ain_el_share3_mobile/services/offline_queue.dart';

/// Lightweight report screen for offline first reporting.
/// Selects sector, category, enters description, optional landmark,
/// and saves to the offline outbox via OfflineQueueService.enqueue.
class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key});
  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  ServiceCode? _selectedService;
  String _description = '';
  String _landmark = '';
  // Currently selected sector (or null if "all" / not yet selected)
  String? _selectedSector;
  final _formKey = GlobalKey<FormState>();

  @override
  Widget build(BuildContext context) {
    final sectors = [
      'all',
      ...DarElSalamConfig.officialSectors.map((s) => s['id'] as String),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('تسجيل بلاغ جديد'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Service selection
                DropdownButtonFormField<ServiceCode>(
                  value: _selectedService,
                  decoration: const InputDecoration(
                    labelText: 'نوع المشكلة',
                    border: OutlineInputBorder(),
                  ),
                  items: ServiceCode.values.map((ServiceCode code) {
                    return DropdownMenuItem<ServiceCode>(
                      value: code,
                      child: Text(
                        _serviceLabel(code),
                        style: const TextStyle(fontSize: 16),
                      ),
                    );
                  }).toList(),
                  onChanged: (ServiceCode? newValue) {
                    setState(() => _selectedService = newValue);
                  },
                  validator: (value) =>
                      value == null ? 'يجب اختيار نوع المشكلة' : null,
                ),
                const SizedBox(height: 16),

                // Sector selection
                DropdownButtonFormField<String>(
                  value: _selectedSector == 'all' ? null : _selectedSector,
                  decoration: const InputDecoration(
                    labelText: 'القطاع (اختياري)',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: 'all',
                      child: Text('جميع القطاعات'),
                    ),
                    ...DarElSalamConfig.officialSectors.map((s) {
                      final id = s['id'] as String;
                      final nameAr = s['name_ar'] as String;
                      return DropdownMenuItem(value: id, child: Text(nameAr));
                    }),
                  ],
                  onChanged: (String? newValue) {
                    setState(() => _selectedSector = newValue);
                  },
                  validator: (value) =>
                      value == null && _selectedSector != 'all'
                      ? 'يجب اختيار القطاع'
                      : null,
                ),
                const SizedBox(height: 16),

                // Description
                TextFormField(
                  decoration: const InputDecoration(
                    labelText: 'وصف المشكلة',
                    border: OutlineInputBorder(),
                  ),
                  maxLines: 3,
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'يجب إدخال وصف'
                      : null,
                  onChanged: (value) => setState(() => _description = value),
                ),
                const SizedBox(height: 16),

                // Landmark (optional)
                TextFormField(
                  decoration: const InputDecoration(
                    labelText: 'علامة قريبة / اسم شارع (اختياري)',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (value) => setState(() => _landmark = value),
                ),
                const SizedBox(height: 24),

                // Save button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed:
                        _selectedService != null && _description.isNotEmpty
                        ? () => _saveReport(context)
                        : null,
                    child: const Text('حفظ البلاغ في الطابور'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _saveReport(BuildContext context) async {
    if (!_formKey.currentState!.validate()) return;

    final report = ReportDraft.newLocal(
      tenantId: DarElSalamConfig.tenantId,
      sectorId: _selectedSector,
      serviceCode: _selectedService,
      description: _description,
      // locationMode and lat/lng will be 'manual' / null since no GPS in this screen
    );

    await OfflineQueueService().enqueue(report);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم الحفظ محلياً في طابور الإرسال (Offline Outbox).'),
        ),
      );
    }
    // Return to home
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  String _serviceLabel(ServiceCode code) {
    switch (code) {
      case ServiceCode.electricity:
        return 'كهرباء';
      case ServiceCode.water:
        return 'مياه/صرف';
      case ServiceCode.gas:
        return 'غاز';
      case ServiceCode.roads:
        return 'شارع وبنية';
      default:
        return code.name;
    }
  }
}
