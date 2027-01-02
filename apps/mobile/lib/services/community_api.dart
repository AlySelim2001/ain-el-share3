/// Community read/submit API over the Supabase REST (anon) layer.
///
/// Reads hit the public-safe views (approved rows only; no reporter_hash /
/// voucher_hash exposed). Submits are anon-key inserts that the database
/// forces to `pending_review` (no self-approval). Offline-first: when Supabase
/// is unconfigured or the network is down, reads return an empty list with an
/// honest `offline` flag and submits return an offline status instead of
/// throwing.
///
/// Never uses SERVICE_ROLE_KEY — only SUPABASE_URL + SUPABASE_ANON_KEY from
/// String.fromEnvironment. Reporter identity comes from
/// ReporterIdentity.getReporterHash() (SHA-256 pseudonym, never raw PII).
library;

import 'dart:convert';

import 'package:http/http.dart' as http;

import 'package:ain_el_share3_mobile/config/dar_el_salam.dart';
import 'package:ain_el_share3_mobile/services/reporter_identity.dart';

/// Canonical sector codes from [DarElSalamConfig.officialSectors].
List<String> get canonicalSectorCodes => DarElSalamConfig.officialSectors
    .map((s) => s['id'] as String)
    .toList(growable: false);

/// Timeout applied to every HTTP call.
const Duration _communityApiTimeout = Duration(seconds: 15);

/// Tenant id constant (Dar El Salam only).
const String _tenantId = 'cairo_dar_el_salam';

/// Safely decodes a JSON value to a list, returning an empty list when the
/// value is not a list (honest offline / malformed-response fallback).
List<dynamic> _decodeList(dynamic value) =>
    (value is List) ? value as List<dynamic> : const <dynamic>[];

/// Safely reads a String field from a JSON map, returning [fallback] when the
/// value is missing or not a string.
String _asString(dynamic value, String fallback) =>
    (value is String) ? value : fallback;

/// Outcome of a read call: data plus an honest offline flag.
class CommunityReadResult<T> {
  final List<T> data;
  final bool offline;
  final String? error;
  const CommunityReadResult({
    required this.data,
    required this.offline,
    this.error,
  });
}

/// Outcome of a submit call.
class CommunitySubmitResult {
  final String status; // 'success' | 'already_vouched' | 'already_pledged' |
  // 'offline_no_creds' | 'offline_no_network' | 'error_<code>'
  final bool offline;
  final String? error;
  const CommunitySubmitResult({
    required this.status,
    required this.offline,
    this.error,
  });

  bool get isSuccess => status == 'success';
  bool get isAlready =>
      status == 'already_vouched' || status == 'already_pledged';
  bool get isOffline => offline;
}

/// ---------- Read models (public-safe views) ----------

class DirectoryEntry {
  final String entryId;
  final String sectorCode;
  final String entryType;
  final String category;
  final String displayNameAr;
  final String? descriptionAr;
  final String? publicPhone;
  final String? contactChannel;
  final bool availableNow;
  final bool safetyConfirmed;
  final int vouchCount;
  final bool communityVerified;
  final DateTime? createdAt;

  const DirectoryEntry({
    required this.entryId,
    required this.sectorCode,
    required this.entryType,
    required this.category,
    required this.displayNameAr,
    this.descriptionAr,
    this.publicPhone,
    this.contactChannel,
    required this.availableNow,
    required this.safetyConfirmed,
    required this.vouchCount,
    required this.communityVerified,
    this.createdAt,
  });

  factory DirectoryEntry.fromJson(Map<String, dynamic> json) {
    return DirectoryEntry(
      entryId: _asString(json['entry_id'], ''),
      sectorCode: _asString(json['sector_code'], ''),
      entryType: _asString(json['entry_type'], ''),
      category: _asString(json['category'], ''),
      displayNameAr: _asString(json['display_name_ar'], ''),
      descriptionAr: json['description_ar'] as String?,
      publicPhone: json['public_phone'] as String?,
      contactChannel: json['contact_channel'] as String?,
      availableNow: (json['available_now'] as bool?) ?? false,
      safetyConfirmed: (json['safety_confirmed'] as bool?) ?? false,
      vouchCount: (json['vouch_count'] as num?)?.toInt() ?? 0,
      communityVerified: (json['community_verified'] as bool?) ?? false,
      createdAt: json['created_at'] == null
          ? null
          : DateTime.tryParse(json['created_at'] as String),
    );
  }
}

class Campaign {
  final String campaignId;
  final String sectorCode;
  final String campaignType;
  final String? spaceType;
  final String titleAr;
  final String? descriptionAr;
  final String? publicContactHint;
  final int pledgeCount;
  final DateTime? createdAt;

  const Campaign({
    required this.campaignId,
    required this.sectorCode,
    required this.campaignType,
    this.spaceType,
    required this.titleAr,
    this.descriptionAr,
    this.publicContactHint,
    required this.pledgeCount,
    this.createdAt,
  });

  factory Campaign.fromJson(Map<String, dynamic> json) {
    return Campaign(
      campaignId: _asString(json['campaign_id'], ''),
      sectorCode: _asString(json['sector_code'], ''),
      campaignType: _asString(json['campaign_type'], ''),
      spaceType: json['space_type'] as String?,
      titleAr: _asString(json['title_ar'], ''),
      descriptionAr: json['description_ar'] as String?,
      publicContactHint: json['public_contact_hint'] as String?,
      pledgeCount: (json['pledge_count'] as num?)?.toInt() ?? 0,
      createdAt: json['created_at'] == null
          ? null
          : DateTime.tryParse(json['created_at'] as String),
    );
  }
}

class Notice {
  final String noticeId;
  final String sectorCode;
  final String noticeType; // 'obituary' | 'occasion'
  final String? occasionSubtype;
  final String honoreeName;
  final String? messageAr;
  final String? venueHint;
  final DateTime? eventAt;
  final DateTime? createdAt;

  const Notice({
    required this.noticeId,
    required this.sectorCode,
    required this.noticeType,
    this.occasionSubtype,
    required this.honoreeName,
    this.messageAr,
    this.venueHint,
    this.eventAt,
    this.createdAt,
  });

  factory Notice.fromJson(Map<String, dynamic> json) {
    return Notice(
      noticeId: _asString(json['notice_id'], ''),
      sectorCode: _asString(json['sector_code'], ''),
      noticeType: _asString(json['notice_type'], ''),
      occasionSubtype: json['occasion_subtype'] as String?,
      honoreeName: _asString(json['honoree_name'], ''),
      messageAr: json['message_ar'] as String?,
      venueHint: json['venue_hint'] as String?,
      eventAt: json['event_at'] == null
          ? null
          : DateTime.tryParse(json['event_at'] as String),
      createdAt: json['created_at'] == null
          ? null
          : DateTime.tryParse(json['created_at'] as String),
    );
  }
}

/// ---------- API client ----------

class CommunityApi {
  final String? _supabaseUrl;
  final String? _anonKey;
  final http.Client _client;
  final Future<String> Function() _reporterHash;

  CommunityApi({
    String? supabaseUrl,
    String? anonKey,
    http.Client? client,
    Future<String> Function()? reporterHash,
  })  : _supabaseUrl = (supabaseUrl != null && supabaseUrl.trim().isNotEmpty)
            ? supabaseUrl.trim().replaceAll(RegExp(r'/+$'), '')
            : null,
        _anonKey = (anonKey != null && anonKey.trim().isNotEmpty)
            ? anonKey.trim()
            : null,
        _client = client ?? http.Client(),
        _reporterHash = reporterHash ?? ReporterIdentity.getReporterHash;

  /// Builds from compile-time --dart-define values. Only the public anon key
  /// may be passed here (NEVER SERVICE_ROLE_KEY).
  factory CommunityApi.fromEnv() {
    const url = String.fromEnvironment('SUPABASE_URL');
    const key = String.fromEnvironment('SUPABASE_ANON_KEY');
    return CommunityApi(
      supabaseUrl: url.isEmpty ? null : url,
      anonKey: key.isEmpty ? null : key,
    );
  }

  /// True when both Supabase URL and public anon key are configured.
  bool get isConfigured => _supabaseUrl != null && _anonKey != null;

  Map<String, String> _headers() => {
        'apikey': _anonKey!,
        'Authorization': 'Bearer $_anonKey',
        'Content-Type': 'application/json',
        'Prefer': 'return=representation',
      };

  Uri _endpoint(String path) => Uri.parse('$_supabaseUrl/rest/v1/$path');

  // ------------------------------------------------------------------
  // Reads (safe offline fallback: empty list + honest offline flag)
  // ------------------------------------------------------------------

  Future<CommunityReadResult<DirectoryEntry>> fetchDirectory({
    String? sectorCode,
    String? entryType,
    bool? availableNow,
  }) async {
    if (!isConfigured) {
      return const CommunityReadResult<DirectoryEntry>(
        data: [],
        offline: true,
        error: 'supabase_not_configured',
      );
    }
    final uri = _endpoint('v_public_directory').replace(
      queryParameters: {
        if (sectorCode != null && sectorCode.isNotEmpty)
          'sector_code': 'eq.$sectorCode',
        if (entryType != null && entryType.isNotEmpty)
          'entry_type': 'eq.$entryType',
        if (availableNow != null)
          'available_now': 'eq.${availableNow ? 'true' : 'false'}',
        'order': 'created_at.desc',
      }..removeWhere((_, v) => v == null),
    );
    try {
      final response = await _client
          .get(uri, headers: _headers())
          .timeout(_communityApiTimeout);
      if (response.statusCode == 200) {
        final List<dynamic> decoded = _decodeList(json.decode(response.body));
        return CommunityReadResult<DirectoryEntry>(
          data: decoded
              .map((e) => DirectoryEntry.fromJson(e as Map<String, dynamic>))
              .toList(),
          offline: false,
        );
      }
      return CommunityReadResult<DirectoryEntry>(
        data: [],
        offline: false,
        error: 'error_${response.statusCode}',
      );
    } on http.ClientException catch (e) {
      return CommunityReadResult<DirectoryEntry>(
        data: [],
        offline: true,
        error: 'offline_no_network: $e',
      );
    } catch (e) {
      return CommunityReadResult<DirectoryEntry>(
        data: [],
        offline: false,
        error: 'error_unknown: $e',
      );
    }
  }

  Future<CommunityReadResult<Campaign>> fetchCampaigns({
    String? campaignType,
  }) async {
    if (!isConfigured) {
      return const CommunityReadResult<Campaign>(
        data: [],
        offline: true,
        error: 'supabase_not_configured',
      );
    }
    final uri = _endpoint('v_public_campaigns').replace(
      queryParameters: {
        if (campaignType != null && campaignType.isNotEmpty)
          'campaign_type': 'eq.$campaignType',
        'order': 'created_at.desc',
      }..removeWhere((_, v) => v == null),
    );
    try {
      final response = await _client
          .get(uri, headers: _headers())
          .timeout(_communityApiTimeout);
      if (response.statusCode == 200) {
        final List<dynamic> decoded = _decodeList(json.decode(response.body));
        return CommunityReadResult<Campaign>(
          data: decoded
              .map((e) => Campaign.fromJson(e as Map<String, dynamic>))
              .toList(),
          offline: false,
        );
      }
      return CommunityReadResult<Campaign>(
        data: [],
        offline: false,
        error: 'error_${response.statusCode}',
      );
    } on http.ClientException catch (e) {
      return CommunityReadResult<Campaign>(
        data: [],
        offline: true,
        error: 'offline_no_network: $e',
      );
    } catch (e) {
      return CommunityReadResult<Campaign>(
        data: [],
        offline: false,
        error: 'error_unknown: $e',
      );
    }
  }

  Future<CommunityReadResult<Notice>> fetchNotices({
    String? noticeType,
  }) async {
    if (!isConfigured) {
      return const CommunityReadResult<Notice>(
        data: [],
        offline: true,
        error: 'supabase_not_configured',
      );
    }
    final uri = _endpoint('v_public_neighborhood_notices').replace(
      queryParameters: {
        if (noticeType != null && noticeType.isNotEmpty)
          'notice_type': 'eq.$noticeType',
        'order': 'event_at.desc,created_at.desc',
      }..removeWhere((_, v) => v == null),
    );
    try {
      final response = await _client
          .get(uri, headers: _headers())
          .timeout(_communityApiTimeout);
      if (response.statusCode == 200) {
        final List<dynamic> decoded = _decodeList(json.decode(response.body));
        return CommunityReadResult<Notice>(
          data: decoded
              .map((e) => Notice.fromJson(e as Map<String, dynamic>))
              .toList(),
          offline: false,
        );
      }
      return CommunityReadResult<Notice>(
        data: [],
        offline: false,
        error: 'error_${response.statusCode}',
      );
    } on http.ClientException catch (e) {
      return CommunityReadResult<Notice>(
        data: [],
        offline: true,
        error: 'offline_no_network: $e',
      );
    } catch (e) {
      return CommunityReadResult<Notice>(
        data: [],
        offline: false,
        error: 'error_unknown: $e',
      );
    }
  }

  // ------------------------------------------------------------------
  // Submits (HTTP POST with 15s timeout)
  // ------------------------------------------------------------------

  /// Submit a directory entry. Status is omitted (DB forces pending_review).
  /// Returns 'success' on 200/201/204, 'offline_no_creds' / 'offline_no_network'
  /// / 'error_<code>' otherwise.
  Future<CommunitySubmitResult> submitDirectoryEntry({
    required String sectorCode,
    required String entryType, // 'service' | 'food' | 'circle'
    required String category,
    required String displayNameAr,
    String? descriptionAr,
    String? publicPhone,
    String? contactChannel, // 'phone' | 'whatsapp' | 'none'
    bool availableNow = false,
    bool safetyConfirmed = false,
    String? clientGeneratedId,
  }) async {
    if (!isConfigured) {
      return const CommunitySubmitResult(
        status: 'offline_no_creds',
        offline: true,
        error: 'supabase_not_configured',
      );
    }
    final reporterHash = await _reporterHash();
    final body = <String, dynamic>{
      'tenant_id': _tenantId,
      'sector_code': sectorCode,
      'entry_type': entryType,
      'category': category,
      'display_name_ar': displayNameAr,
      if (descriptionAr != null && descriptionAr.isNotEmpty)
        'description_ar': descriptionAr,
      if (publicPhone != null && publicPhone.isNotEmpty)
        'public_phone': publicPhone,
      if (contactChannel != null && contactChannel.isNotEmpty)
        'contact_channel': contactChannel,
      'available_now': availableNow,
      'safety_confirmed': safetyConfirmed,
      'reporter_hash': reporterHash,
      if (clientGeneratedId != null && clientGeneratedId.isNotEmpty)
        'client_generated_id': clientGeneratedId,
      // status omitted: DB trigger forces pending_review on anon inserts.
    };
    return _postJson('directory_entries', body);
  }

  /// Vouch for a directory entry. 409 -> 'already_vouched'.
  Future<CommunitySubmitResult> submitVouch({
    required String entryId,
  }) async {
    if (!isConfigured) {
      return const CommunitySubmitResult(
        status: 'offline_no_creds',
        offline: true,
        error: 'supabase_not_configured',
      );
    }
    final voucherHash = await _reporterHash();
    final body = <String, dynamic>{
      'tenant_id': _tenantId,
      'entry_id': entryId,
      'voucher_hash': voucherHash,
    };
    return _postJson('community_vouches', body,
        alreadyOn409: 'already_vouched');
  }

  /// Submit a green campaign. Status omitted (DB forces pending_review).
  /// For grow_diy, space_type is required ('balcony' | 'room' | 'rooftop' | 'street').
  Future<CommunitySubmitResult> submitCampaign({
    required String sectorCode,
    required String
        campaignType, // 'trees' | 'facades' | 'rooftops' | 'grow_diy'
    required String titleAr,
    String? descriptionAr,
    String? spaceType,
    String? publicContactHint,
    String? clientGeneratedId,
  }) async {
    if (!isConfigured) {
      return const CommunitySubmitResult(
        status: 'offline_no_creds',
        offline: true,
        error: 'supabase_not_configured',
      );
    }
    final reporterHash = await _reporterHash();
    final body = <String, dynamic>{
      'tenant_id': _tenantId,
      'sector_code': sectorCode,
      'campaign_type': campaignType,
      'title_ar': titleAr,
      if (descriptionAr != null && descriptionAr.isNotEmpty)
        'description_ar': descriptionAr,
      if (spaceType != null && spaceType.isNotEmpty) 'space_type': spaceType,
      if (publicContactHint != null && publicContactHint.isNotEmpty)
        'public_contact_hint': publicContactHint,
      'reporter_hash': reporterHash,
      if (clientGeneratedId != null && clientGeneratedId.isNotEmpty)
        'client_generated_id': clientGeneratedId,
      // status omitted: DB trigger forces pending_review on anon inserts.
    };
    return _postJson('community_campaigns', body);
  }

  /// Pledge to a campaign. 409 -> 'already_pledged'.
  Future<CommunitySubmitResult> submitPledge({
    required String campaignId,
  }) async {
    if (!isConfigured) {
      return const CommunitySubmitResult(
        status: 'offline_no_creds',
        offline: true,
        error: 'supabase_not_configured',
      );
    }
    final pledgerHash = await _reporterHash();
    final body = <String, dynamic>{
      'tenant_id': _tenantId,
      'campaign_id': campaignId,
      'voucher_hash': pledgerHash,
    };
    return _postJson('campaign_pledges', body, alreadyOn409: 'already_pledged');
  }

  /// Submit a neighborhood notice.
  ///
  /// [noticeType] is 'obituary' or 'occasion'. For obituary, [occasionSubtype]
  /// MUST be null and is never sent (the DB rejects obituaries that include it).
  /// For occasion, [occasionSubtype] is required ('wedding' | 'newborn' |
  /// 'graduation' | 'achievement' | 'holiday' | 'other').
  Future<CommunitySubmitResult> submitNotice({
    required String sectorCode,
    required String noticeType, // 'obituary' | 'occasion'
    required String honoreeName,
    String? messageAr,
    String? venueHint,
    DateTime? eventAt,
    String? occasionSubtype,
    String? clientGeneratedId,
  }) async {
    if (!isConfigured) {
      return const CommunitySubmitResult(
        status: 'offline_no_creds',
        offline: true,
        error: 'supabase_not_configured',
      );
    }
    final reporterHash = await _reporterHash();
    // obituary MUST NOT send occasion_subtype (enforced client-side too).
    final bool isObituary = noticeType == 'obituary';
    final body = <String, dynamic>{
      'tenant_id': _tenantId,
      'sector_code': sectorCode,
      'notice_type': noticeType,
      'honoree_name': honoreeName,
      if (messageAr != null && messageAr.isNotEmpty) 'message_ar': messageAr,
      if (venueHint != null && venueHint.isNotEmpty) 'venue_hint': venueHint,
      if (eventAt != null) 'event_at': eventAt.toUtc().toIso8601String(),
      'reporter_hash': reporterHash,
      if (clientGeneratedId != null && clientGeneratedId.isNotEmpty)
        'client_generated_id': clientGeneratedId,
      if (!isObituary && occasionSubtype != null && occasionSubtype.isNotEmpty)
        'occasion_subtype': occasionSubtype,
      // status omitted: DB trigger forces pending_review on anon inserts.
    };
    return _postJson('neighborhood_notices', body);
  }

  Future<CommunitySubmitResult> _postJson(
    String path,
    Map<String, dynamic> body, {
    String? alreadyOn409,
  }) async {
    try {
      final response = await _client
          .post(
            _endpoint(path),
            headers: _headers(),
            body: json.encode(body),
          )
          .timeout(_communityApiTimeout);
      if (response.statusCode == 200 ||
          response.statusCode == 201 ||
          response.statusCode == 204) {
        return const CommunitySubmitResult(
          status: 'success',
          offline: false,
        );
      }
      if (response.statusCode == 409 && alreadyOn409 != null) {
        return CommunitySubmitResult(
          status: alreadyOn409,
          offline: false,
          error: 'duplicate_submission',
        );
      }
      return CommunitySubmitResult(
        status: 'error_${response.statusCode}',
        offline: false,
        error: 'http_${response.statusCode}',
      );
    } on http.ClientException catch (e) {
      return CommunitySubmitResult(
        status: 'offline_no_network',
        offline: true,
        error: 'offline_no_network: $e',
      );
    } catch (e) {
      return CommunitySubmitResult(
        status: 'error_unknown',
        offline: false,
        error: 'error_unknown: $e',
      );
    }
  }
}
