import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:ain_el_share3_mobile/config/dar_el_salam.dart';
import 'package:ain_el_share3_mobile/services/community_api.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('CommunityApi canonical sectors', () {
    test('returns exactly the 4 Dar El Salam sector codes', () {
      expect(canonicalSectorCodes, hasLength(4));
      expect(canonicalSectorCodes, contains('malaa_north'));
      expect(canonicalSectorCodes, contains('malaa_south'));
      expect(canonicalSectorCodes, contains('geziret_dar_el_salam'));
      expect(canonicalSectorCodes, contains('hadayek_el_maadi_dar_el_salam'));
    });

    test('canonical sectors match DarElSalamConfig officialSectors ids', () {
      final expected = DarElSalamConfig.officialSectors
          .map((s) => s['id'] as String)
          .toList()
        ..sort();
      final actual = List<String>.from(canonicalSectorCodes)..sort();
      expect(actual, expected);
    });
  });

  group('CommunityApi submit payloads', () {
    test('obituary notice omits occasion_subtype even when provided', () async {
      http.Request? captured;
      final client = MockClient((http.Request req) async {
        captured = req;
        return http.Response('{}', 200);
      });
      final api = CommunityApi(
        supabaseUrl: 'https://example.supabase.co',
        anonKey: 'test-anon-key',
        client: client,
        reporterHash: () async => 'a' * 64,
      );
      await api.submitNotice(
        sectorCode: 'malaa_north',
        noticeType: 'obituary',
        honoreeName: 'أحمد',
        occasionSubtype: 'wedding', // must be ignored for obituary
      );
      expect(captured, isNotNull);
      final body = json.decode(captured!.body) as Map<String, dynamic>;
      expect(body['notice_type'], 'obituary');
      expect(body.containsKey('occasion_subtype'), isFalse);
      expect(body['honoree_name'], 'أحمد');
    });

    test('occasion notice includes occasion_subtype', () async {
      http.Request? captured;
      final client = MockClient((http.Request req) async {
        captured = req;
        return http.Response('{}', 200);
      });
      final api = CommunityApi(
        supabaseUrl: 'https://example.supabase.co',
        anonKey: 'test-anon-key',
        client: client,
        reporterHash: () async => 'a' * 64,
      );
      await api.submitNotice(
        sectorCode: 'malaa_south',
        noticeType: 'occasion',
        honoreeName: 'سارة',
        occasionSubtype: 'wedding',
      );
      expect(captured, isNotNull);
      final body = json.decode(captured!.body) as Map<String, dynamic>;
      expect(body['notice_type'], 'occasion');
      expect(body['occasion_subtype'], 'wedding');
    });

    test('directory entry omits status (DB forces pending_review)', () async {
      http.Request? captured;
      final client = MockClient((http.Request req) async {
        captured = req;
        return http.Response('{}', 200);
      });
      final api = CommunityApi(
        supabaseUrl: 'https://example.supabase.co',
        anonKey: 'test-anon-key',
        client: client,
        reporterHash: () async => 'a' * 64,
      );
      await api.submitDirectoryEntry(
        sectorCode: 'geziret_dar_el_salam',
        entryType: 'service',
        category: 'صيدلية',
        displayNameAr: 'صيدلية النزهة',
      );
      expect(captured, isNotNull);
      final body = json.decode(captured!.body) as Map<String, dynamic>;
      expect(body['entry_type'], 'service');
      expect(body.containsKey('status'), isFalse);
      expect(body['reporter_hash'], isNotNull);
      expect((body['reporter_hash'] as String).length, 64);
    });

    test('vouch and pledge return already on 409', () async {
      http.Request? captured;
      final client = MockClient((http.Request req) async {
        captured = req;
        return http.Response('{"detail":"duplicate"}', 409);
      });
      final api = CommunityApi(
        supabaseUrl: 'https://example.supabase.co',
        anonKey: 'test-anon-key',
        client: client,
        reporterHash: () async => 'a' * 64,
      );
      final vouch = await api.submitVouch(entryId: 'entry-1');
      final pledge = await api.submitPledge(campaignId: 'campaign-1');
      expect(vouch.status, 'already_vouched');
      expect(pledge.status, 'already_pledged');
      expect(vouch.offline, isFalse);
      expect(pledge.offline, isFalse);
    });
  });

  group('CommunityApi offline / unconfigured safety', () {
    test('fromEnv with no credentials is not configured', () {
      final api = CommunityApi.fromEnv();
      expect(api.isConfigured, isFalse);
    });

    test('unconfigured reads return empty list with offline flag', () async {
      final api = CommunityApi.fromEnv();
      expect(api.isConfigured, isFalse);
      final dir = await api.fetchDirectory();
      final camp = await api.fetchCampaigns();
      final notice = await api.fetchNotices();
      expect(dir.data, isEmpty);
      expect(camp.data, isEmpty);
      expect(notice.data, isEmpty);
      expect(dir.offline, isTrue);
      expect(camp.offline, isTrue);
      expect(notice.offline, isTrue);
    });

    test('unconfigured submits return offline_no_creds without network',
        () async {
      final api = CommunityApi.fromEnv();
      expect(api.isConfigured, isFalse);
      final dir = await api.submitDirectoryEntry(
        sectorCode: 'malaa_north',
        entryType: 'service',
        category: 'صيدلية',
        displayNameAr: 'ص',
      );
      final vouch = await api.submitVouch(entryId: 'entry-1');
      final camp = await api.submitCampaign(
        sectorCode: 'malaa_north',
        campaignType: 'trees',
        titleAr: 'زراعة أشجار',
      );
      final pledge = await api.submitPledge(campaignId: 'campaign-1');
      final notice = await api.submitNotice(
        sectorCode: 'malaa_north',
        noticeType: 'obituary',
        honoreeName: 'أحمد',
      );
      for (final r in [dir, vouch, camp, pledge, notice]) {
        expect(r.isOffline, isTrue);
        expect(r.status, 'offline_no_creds');
      }
    });
  });
}
