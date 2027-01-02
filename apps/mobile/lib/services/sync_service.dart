import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:http/http.dart' as http;
import 'package:ain_el_share3_mobile/models/report.dart';
import 'package:ain_el_share3_mobile/services/offline_queue.dart';
import 'package:ain_el_share3_mobile/services/reporter_identity.dart';

/// Service for syncing pending reports from the local offline queue to Supabase REST API.
/// Offline-first rule: reports are always saved locally first; sync never blocks submission.
class SyncService {
  final String? _supabaseUrl;
  final String? _anonKey;

  /// StreamSubscription for connectivity listener — managed for disposal.
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  bool _disposed = false;

  SyncService({
    String? supabaseUrl,
    String? anonKey,
  })  : _supabaseUrl = (supabaseUrl != null && supabaseUrl.trim().isNotEmpty)
            ? supabaseUrl.trim().replaceAll(RegExp(r'/+$'), '')
            : null,
        _anonKey = (anonKey != null && anonKey.trim().isNotEmpty)
            ? anonKey.trim()
            : null;

  /// Builds [SyncService] from compile-time --dart-define values.
  /// Only the public anon key may be passed here (NEVER SERVICE_ROLE_KEY).
  factory SyncService.fromEnv() {
    const url = String.fromEnvironment('SUPABASE_URL');
    const key = String.fromEnvironment('SUPABASE_ANON_KEY');
    return SyncService(
      supabaseUrl: url.isEmpty ? null : url,
      anonKey: key.isEmpty ? null : key,
    );
  }

  /// True when both Supabase URL and public anon key are configured.
  bool get isConfigured => _supabaseUrl != null && _anonKey != null;

  /// Disposes the connectivity subscription stream if active.
  /// Idempotent — safe to call multiple times. Lifecycle contract: whoever creates
  /// a [SyncService] (e.g. a State owning [startAutoSync]) must call [dispose] from its
  /// own `dispose()` so no connectivity listener outlives its owner.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _connectivitySubscription?.cancel();
    _connectivitySubscription = null;
  }

  /// Starts listening to connectivity changes and triggers sync when online.
  /// Safe to call multiple times — only one active subscription is kept.
  /// Throws [StateError] if called after [dispose].
  StreamSubscription<List<ConnectivityResult>> startAutoSync(
    OfflineQueueService queue,
  ) {
    if (_disposed) {
      throw StateError('Cannot startAutoSync on a disposed SyncService');
    }
    // Cancel existing subscription if present (no duplicates)
    _connectivitySubscription?.cancel();

    final subscription = Connectivity().onConnectivityChanged.listen((results) {
      final online = results.any((r) => r != ConnectivityResult.none);
      if (online && isConfigured) {
        unawaited(syncPendingQueue(queue));
      }
    });

    _connectivitySubscription = subscription;
    return subscription;
  }

  /// Base endpoint for reports table in Supabase.
  String get _endpoint => isConfigured ? '$_supabaseUrl/rest/v1/reports' : '';

  Map<String, String> _headers() => {
        'apikey': _anonKey!,
        'Authorization': 'Bearer $_anonKey',
        'Content-Type': 'application/json',
        'Prefer': 'return=minimal',
      };

  List<ReportDraft> getPendingReports(List<ReportDraft> localReports) {
    return localReports
        .where((ReportDraft r) => r.status == ReportStatus.pendingSync)
        .toList();
  }

  Future<String> syncReport(ReportDraft report) async {
    if (!isConfigured) {
      return 'offline_no_creds';
    }
    final reporterHash = await ReporterIdentity.getReporterHash();
    final body = json.encode(report.toSupabasePayload(reporterHash: reporterHash));

    try {
      final response = await http
          .post(
            Uri.parse(_endpoint),
            headers: _headers(),
            body: body,
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 409) {
        return 'synced_409';
      }
      if (response.statusCode == 200 || response.statusCode == 201) {
        return 'success';
      }
      return 'error_${response.statusCode}';
    } on http.ClientException catch (_) {
      return 'offline_no_network';
    } catch (_) {
      return 'error_unknown';
    }
  }

  Future<Map<String, int>> syncAll(List<ReportDraft> localReports) async {
    final pending = getPendingReports(localReports);
    if (pending.isEmpty) return {'success': 0, 'failed': 0, 'offline': 0};
    int success = 0;
    int failed = 0;
    int offline = 0;

    for (final report in pending) {
      final String status = await syncReport(report);
      switch (status) {
        case 'success':
        case 'synced_409':
          success += 1;
          break;
        case 'offline_no_network':
        case 'offline_no_creds':
          offline += 1;
          break;
        default:
          failed += 1;
          break;
      }
    }
    return {'success': success, 'failed': failed, 'offline': offline};
  }

  /// Syncs every pending row in [queue] and marks succeeded/409 rows as synced.
  Future<Map<String, int>> syncPendingQueue(OfflineQueueService queue) async {
    final pending = await queue.pending();
    if (pending.isEmpty) return {'success': 0, 'failed': 0, 'offline': 0};
    if (!isConfigured) {
      return {'success': 0, 'failed': 0, 'offline': pending.length};
    }

    int success = 0;
    int failed = 0;
    int offline = 0;

    for (final report in pending) {
      final String status = await syncReport(report);
      if (status == 'success' || status == 'synced_409') {
        await queue.markSynced(report.id);
        await _deleteUploadedTempCopy(report.localImagePath);
        success += 1;
      } else if (status == 'offline_no_network' ||
          status == 'offline_no_creds') {
        offline += 1;
      } else {
        failed += 1;
      }
    }
    return {'success': success, 'failed': failed, 'offline': offline};
  }

  /// Best-effort cleanup of the stripped upload temp copy after it is synced.
  /// Only deletes `.stripped.jpg` files; never touches the original gallery/camera photo.
  static Future<void> _deleteUploadedTempCopy(String? path) async {
    if (path == null || !path.endsWith('.stripped.jpg')) return;
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } catch (_) {/* best-effort — never block sync */}
  }
}
