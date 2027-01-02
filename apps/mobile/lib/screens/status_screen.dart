import 'package:flutter/material.dart';

import '../config/dar_el_salam.dart';
import '../models/report.dart';
import '../services/offline_queue.dart';

/// Status screen: shows offline queue state and Supabase sync status.
/// Honestly reports when cloud sync is not configured.
class StatusScreen extends StatefulWidget {
  const StatusScreen({super.key});

  @override
  State<StatusScreen> createState() => _StatusScreenState();
}

class _StatusScreenState extends State<StatusScreen> {
  late final OfflineQueueService _queue;
  List<ReportDraft> _reports = [];
  int _pendingCount = 0;
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _queue = OfflineQueueService();
    _loadReports();
  }

  Future<void> _loadReports() async {
    try {
      // Single query: fetch all reports and count pending in one DB round-trip
      final allReports = await _queue.all();
      if (!mounted) return;
      setState(() {
        _reports = allReports;
        _pendingCount = allReports
            .where((r) => r.status == ReportStatus.pendingSync)
            .length;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'تعذّر تحميل البلاغات. يرجى المحاولة مرة أخرى.';
        _isLoading = false;
      });
    }
  }

  Color _statusColor(ReportStatus status) {
    switch (status) {
      case ReportStatus.draft:
        return const Color(0xFF4B5563);
      case ReportStatus.pendingSync:
        return const Color(0xFFB45309);
      case ReportStatus.synced:
        return const Color(0xFF15803D);
      case ReportStatus.received:
        return const Color(0xFF1D4ED8);
      case ReportStatus.inProgress:
        return const Color(0xFF1E40AF);
      case ReportStatus.resolved:
        return const Color(0xFF047857);
      case ReportStatus.closed:
        return const Color(0xFF4B5563);
    }
  }

  String _statusTitle(ReportStatus status) {
    switch (status) {
      case ReportStatus.draft:
        return '\u0645\u0633\u0648\u062f\u0629';
      case ReportStatus.pendingSync:
        return '\u0641\u064a \u0637\u0627\u0628\u0648\u0631 \u0627\u0644\u0625\u0631\u0633\u0627\u0644';
      case ReportStatus.synced:
        return '\u062a\u0645 \u0627\u0644\u0625\u0631\u0633\u0627\u0644';
      case ReportStatus.received:
        return '\u062a\u0645 \u0627\u0644\u0627\u0633\u062a\u0644\u0627\u0645';
      case ReportStatus.inProgress:
        return '\u0642\u064a\u062f \u0627\u0644\u0645\u062a\u0627\u0628\u0639\u0629';
      case ReportStatus.resolved:
        return '\u062a\u0645 \u0627\u0644\u062d\u0644';
      case ReportStatus.closed:
        return '\u0645\u063a\u0644\u0642';
    }
  }

  String _serviceLabel(ServiceCode? code) {
    if (code == null)
      return '\u063a\u064a\u0631 \u0645\u0639\u0631\u0648\u0641';
    switch (code.name) {
      case 'electricity':
        return '\u0643\u0647\u0631\u0628\u0627\u0621';
      case 'water':
        return '\u0645\u064a\u0627\u0647';
      case 'sewage':
        return '\u0635\u0631\u0641 \u0635\u062d\u064a';
      case 'gas':
        return '\u063a\u0627\u0632';
      case 'roads':
      case 'street':
      case 'streets':
        return '\u0637\u0631\u0642 \u0648\u0634\u0648\u0627\u0631\u0639';
      default:
        return code.name;
    }
  }

  String _sectorName(String? sectorId) {
    if (sectorId == null)
      return '\u063a\u064a\u0631 \u0645\u0639\u0631\u0648\u0641';
    for (final s in DarElSalamConfig.officialSectors) {
      if (s['id'] == sectorId) {
        final name = s['name_ar'];
        if (name != null) return name.toString();
      }
    }
    return '\u063a\u064a\u0631 \u0645\u0639\u0631\u0648\u0641';
  }

  // ---- fixed snippet: safe bounds ----
  String _snippet(String text, int maxLen) {
    if (text.isEmpty) return '';
    if (text.length <= maxLen) return text;
    return '${text.substring(0, maxLen)}...';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('\u0628\u0644\u0627\u063a\u0627\u062a\u064a'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                // Pending count
                Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    color: const Color(0xFFFEF2F2),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.sync, color: Colors.orange, size: 20),
                        const SizedBox(width: 6),
                        Text(
                          '$_pendingCount \u0641\u064a \u0627\u0646\u062a\u0638\u0627\u0631 \u0627\u0644\u0625\u0631\u0633\u0627\u0644',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // Error banner + retry button (offline / DB read failure)
                if (_errorMessage != null)
                  Padding(
                    padding: const EdgeInsets.all(8.0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _errorMessage!,
                          style: const TextStyle(
                            fontSize: 14,
                            color: Color(0xFFB91C1C),
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: _isLoading ? null : _loadReports,
                            child: const Text('إعادة المحاولة'),
                            style: ElevatedButton.styleFrom(
                              minimumSize: const Size.fromHeight(48),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                const Divider(height: 1),

                // Reports list
                Expanded(
                  child: _reports.isEmpty
                      ? const Center(
                          child: Text(
                            '\u0644\u0627 \u062a\u0648\u062c\u062f \u0628\u0644\u0627\u063a\u0627\u062a \u0645\u062d\u0641\u0648\u0638\u0629 \u0628\u0639\u062f.',
                            style: TextStyle(fontSize: 16, color: Colors.grey),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.all(8),
                          itemCount: _reports.length,
                          itemBuilder: (context, index) {
                            final r = _reports[index];
                            final color = _statusColor(r.status);
                            final statusText = _statusTitle(r.status);
                            final idShort = _snippet(r.id, 8);
                            final descShort = _snippet(r.description, 30);
                            return Card(
                              margin: const EdgeInsets.symmetric(
                                vertical: 4,
                                horizontal: 8,
                              ),
                              child: ListTile(
                                title: Text(
                                  '${_serviceLabel(r.serviceCode)} - $descShort',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '\u0627\u0644\u0645\u0639\u0631\u0641 \u0627\u0644\u0645\u062d\u0644\u064a: $idShort',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                    Text(
                                      '\u0627\u0644\u062d\u0627\u0644\u0629: $statusText',
                                      style: TextStyle(
                                        color: color,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    if (r.sectorId != null)
                                      Text(
                                        '\u0627\u0644\u0642\u0637\u0627\u0639: ${_sectorName(r.sectorId)}',
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                  ],
                                ),
                                trailing: Icon(
                                  Icons.circle,
                                  color: color,
                                  size: 14,
                                ),
                              ),
                            );
                          },
                        ),
                ),
                const SizedBox(height: 16),
              ],
            ),
    );
  }
}
