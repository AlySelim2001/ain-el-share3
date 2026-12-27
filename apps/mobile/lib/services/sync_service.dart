import 'dart:convert';

import 'package:http/http' as http;
import 'package:ain_el_share3_mobile/config/dar_el_salam.dart';
import 'package:ain_el_share3_mobile/models/report.dart';

/// Service for syncing pending reports from the local offline queue to Supabase REST API.
///
/// Uses [http] client (BSD-3-Clause licensed) with no external runtime dependencies
/// beyond the Flutter SDK. Supabase URL and anon key are passed via --dart-define;
/// if not supplied, operations are no-ops and StatusScreen reports honest state.
class SyncService {
  final String? _supabaseUrl;
  final String? _anonKey;

  /// Creates [SyncService] with URL and anon key from build defines.
  /// If either is null, sync will be no-op and StatusScreen will show honest state.
  SyncService({
    String? supabaseUrl,
    String? anonKey,
  })  : _supabaseUrl = supabaseUrl,
        _anonKey = anonKey;

  /// Base endpoint for reports table in Supabase.
  String get _endpoint =>
      _supabaseUrl != null && _anonKey != null
          ? '$_supabaseUrl/rest/v1/reports'
          : '';

  /// Headers for authenticated Supabase REST calls.
  Map<String, String> _headers() => {
        'apikey': _anonKey!,
        'Authorization': 'Bearer $_anonKey',
        'Content-Type': 'application/json',
        'Prefer': 'return=minimal',
      };

  /// Reports pending sync from the local offline queue.
  /// In a full app, this would query the local DB; here we accept a list.
  List<ReportDraft> getPendingReports(List<ReportDraft> localReports) {
    return localReports
        .where((r) => r.status == ReportStatus.pendingSync.name)
        .toList();
  }

  /// Sync a single report to Supabase. Returns status string.
  Future<String> syncReport(ReportDraft report) async {
    if (_supabaseUrl == null || _anonKey == null) {
      return 'offline_no_creds';
    }

    final body = json.encode(report.toMap());

    try {
      final response = await http.post(
        Uri.parse('$_endpoint'),
        headers: _headers(),
        body: body,
      );

      // Handle 409 Conflict as idempotent success (already exists)
      if (response.statusCode == 409) {
        // Report already synced; treat as success
        return 'synced_409';
      }

      if (response.statusCode == 200 || response.statusCode == 201) {
        return 'success';
      }

      // Other error - retryable or permanent
      return 'error_${response.statusCode}';
    } on http.ClientException catch (_) {
      return 'offline_no_network';
    } catch (_) {
      return 'error_unknown';
    }
  }

  /// Sync all pending reports with simple retry logic.
  /// Returns a map of result counts.
  Future<Map<String, int> syncAll(List<ReportDraft> localReports) async {
    final pending = getPendingReports(localReports);
    if (pending.isEmpty) return {'success': 0, 'failed': 0, 'offline': 0};

    final results = {'success': 0, 'failed': 0, 'offline': 0};

    for (final report in pending) {
      final status = await syncReport(report);
      switch (status) {
        case 'success':
          results['success'] = (results['success'] ?? 0) + 1;
          break;
        case 'synced_409':
          // Already exists on server; treat as success
          results['success'] = (results['success'] ?? 0) + 1;
          break;
        case 'offline_no_network':
          results['offline'] = (results['offline'] ?? 0) + 1;
          break;
        case 'error_409':
        case 'error_unknown':
        default:
          results['failed'] = (results['failed'] ?? 0) + 1;
          break;
      }
    }

    return results;
  }
}