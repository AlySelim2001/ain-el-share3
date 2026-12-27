import 'package:flutter/material.dart';
import 'package:ain_el_share3_mobile/config/dar_el_salam.dart';
import 'package:ain_el_share3_mobile/models/report.dart';
import 'package:ain_el_share3_mobile/services/offline_queue.dart';

/// Status screen: displays locally saved reports with their state
/// and a count of pending reports from the offline outbox.
class StatusScreen extends StatefulWidget {
  const StatusScreen({super.key});
  @override
  State<StatusScreen> createState() => _StatusScreenState();
}

class _StatusScreenState extends State<StatusScreen> {
  late OfflineQueueService _queue;
  List<ReportDraft> _reports = [];
  int _pendingCount = 0;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _queue = OfflineQueueService();
    _loadReports();
  }

  Future<void> _loadReports() async {
    final pending = await _queue.pendingCount();
    if (!mounted) return;
    setState(() {
      _pendingCount = pending;
      _isLoading = true;
    });
    final allReports = await _queue.all();
    if (!mounted) return;
    setState(() {
      _reports = allReports;
      _isLoading = false;
    });
  }

  Color _statusColor(ReportStatus status) {
    switch (status) {
      case ReportStatus.draft:
        return Colors.grey;
      case ReportStatus.pendingSync:
        return Colors.orange;
      case ReportStatus.synced:
        return Colors.green;
      case ReportStatus.received:
        return Colors.blue;
      case ReportStatus.inProgress:
        return Colors.blueAccent;
      case ReportStatus.resolved:
        return Colors.lightGreen;
      case ReportStatus.closed:
        return Colors.grey;
      default:
        return Colors.grey;
    }
  }

  String _statusTitle(ReportStatus status) {
    switch (status) {
      case ReportStatus.draft:
        return 'مسودة';
      case ReportStatus.pendingSync:
        return 'في طابور الإرسال';
      case ReportStatus.synced:
        return '已送达';
      case ReportStatus.received:
        return 'استلام';
      case ReportStatus.inProgress:
        return 'قيد المتابعة';
      case ReportStatus.resolved:
        return 'تم الحل';
      case ReportStatus.closed:
        return 'مغلق';
      default:
        return 'غير معروف';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('بلاغاتي'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                // Pending count banner
                Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    color: Colors.orange.shade100,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.remove_circle, color: Colors.orange, size: 20),
                        const SizedBox(width: 4),
                        Text(
                          ' $_pendingReportPending pending',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                ),
                const Divider(height: 1),
                // Reports list
                Expanded(
                  child: _reports.isEmpty
                      ? const Center(
                          child: Text(
                            'لا توجد بلاغات محفوظة بعد.',
                            style: TextStyle(fontSize: 16, color: Colors.grey),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.all(8),
                          itemCount: _reports.length,
                          itemBuilder: (context, index) {
                            final r = _reports[index];
                            final statusColor = _statusColor(r.status);
                            final statusTitle = _statusTitle(r.status);
                            return Card(
                              margin: const EdgeInsets.symmetric(
                                  vertical: 4, horizontal: 8),
                              child: ListTile(
                                title: Text(
                                  '${_serviceLabel(r.serviceCode)} — ${r.description?.substring(0, 30) ?? ''}',
                                  style: const TextStyle(fontWeight: FontWeight.w500),
                                ),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'المعرف المحلي: ${r.id?.substring(0, 8) ?? '—}',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                    Text(
                                      'الحالة: $statusTitle',
                                      style: TextStyle(
                                        color: statusColor,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    if (r.sectorId != null)
                                      Text(
                                        'القطاع: ${DarElSalamConfig.officialSectors'
                                            .firstWhere(
                                              (s) => s['id'] as String == r.sectorId,
                                              orElse: () => {'name_ar': 'غير معروف'},
                                            )[
                                            'name_ar'] as String},
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                  ],
                                ),
                                trailing: Icon(Icons.remove_circle,
                                    color: statusColor, size: 20),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
      ),
    );
  }

  String _serviceLabel(ReportStatus? status) {
    // This is a bit redundant but keeps the widget self-contained
    return '';
  }
}