import 'package:flutter_test/flutter_test.dart';
import 'package:ain_el_share3_mobile/models/report.dart';
import 'package:ain_el_share3_mobile/services/offline_queue.dart';
import 'package:ain_el_share3_mobile/services/sync_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SyncService lifecycle', () {
    test('dispose is idempotent and safe before startAutoSync', () {
      final service = SyncService.fromEnv();
      service.dispose();
      service.dispose();
      // No exception thrown.
    });

    test('startAutoSync after dispose throws StateError', () {
      final service = SyncService.fromEnv();
      service.dispose();
      final queue = OfflineQueueService(); // constructor only; never opens DB
      expect(() => service.startAutoSync(queue), throwsA(isA<StateError>()));
    });
  });

  group('SyncService offline behavior', () {
    test('unconfigured service reports offline_no_creds without network',
        () async {
      final service = SyncService(supabaseUrl: '', anonKey: '');
      expect(service.isConfigured, isFalse);
      final draft = ReportDraft.newLocal(
        tenantId: 'cairo_dar_el_salam',
        serviceCode: ServiceCode.electricity,
        description: 'test',
        locationSource: 'manual',
      );
      expect(await service.syncReport(draft), 'offline_no_creds');
      service.dispose();
    });
  });
}
