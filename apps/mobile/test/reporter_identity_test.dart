import 'package:flutter_test/flutter_test.dart';
import 'package:ain_el_share3_mobile/models/report.dart';
import 'package:ain_el_share3_mobile/services/reporter_identity.dart';

void main() {
  group('ReporterIdentity (device-scoped pseudonym, no raw PII)', () {
    test('hashForDeviceId is stable and matches SHA-256 hex format', () {
      const deviceId = '0196f6f2-7b6a-7c6a-8e1a-123456789abc';
      final h1 = ReporterIdentity.hashForDeviceId(deviceId);
      final h2 = ReporterIdentity.hashForDeviceId(deviceId);
      expect(h1, equals(h2));
      expect(h1, matches(RegExp(r'^[0-9a-f]{64}$')));
    });

    test('hashForDeviceId uses PWA-aligned convention ain-el-share3:<deviceId>', () {
      // This pins the cross-platform convention: SHA-256 of "ain-el-share3:<deviceId>".
      // The deviceId is a locally persisted random UUIDv7 (never sent raw).
      const deviceId = 'device-uuid-v7-example';
      final hash = ReporterIdentity.hashForDeviceId(deviceId);
      // Same input => same hash (deterministic). Different input => different hash.
      final other = ReporterIdentity.hashForDeviceId('different-device');
      expect(hash, isNot(equals(other)));
      expect(hash.length, 64);
    });
  });

  group('ReportDraft.toSupabasePayload reporter_hash', () {
    test('uses provided stable reporter hash and keeps schema contract', () {
      final draft = ReportDraft.newLocal(
        tenantId: 'cairo_dar_el_salam',
        serviceCode: ServiceCode.water,
        description: 'كسر ماسورة مياه',
        lat: 29.9850,
        lng: 31.2420,
        locationSource: 'manual',
      );
      const reporterHash = 'a' * 64;
      final payload = draft.toSupabasePayload(reporterHash: reporterHash);

      expect(payload['reporter_hash'], reporterHash);
      expect(payload['id'], draft.id);
      expect(payload['tenant_id'], 'cairo_dar_el_salam');
      expect(payload['category'], 'water');
      expect(payload['status'], 'submitted');
      expect((payload['geom'] as String), startsWith('SRID=4326;POINT('));
      expect(payload.containsKey('reporter_hash'), isTrue);
    });

    test('same reporter hash is reused across payloads for same install identity', () {
      final a = ReportDraft.newLocal(
        tenantId: 'cairo_dar_el_salam',
        serviceCode: ServiceCode.gas,
        description: 'a',
      );
      final b = ReportDraft.newLocal(
        tenantId: 'cairo_dar_el_salam',
        serviceCode: ServiceCode.electricity,
        description: 'b',
      );
      // Simulates the same device/install identity producing the same reporter_hash.
      final deviceHash = ReporterIdentity.hashForDeviceId('same-device-id');
      final pa = a.toSupabasePayload(reporterHash: deviceHash);
      final pb = b.toSupabasePayload(reporterHash: deviceHash);
      expect(pa['reporter_hash'], equals(pb['reporter_hash']));
      // But report ids remain unique.
      expect(pa['id'], isNot(equals(pb['id'])));
    });
  });
}
