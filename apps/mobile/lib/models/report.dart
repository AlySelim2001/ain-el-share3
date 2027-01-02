import 'dart:convert';
import 'package:uuid/uuid.dart';

enum ServiceCode {
  electricity,
  water,
  sewage,
  gas,
  roads,
  lighting,
  waste,
  other
}

enum ReportStatus {
  draft,
  pendingSync,
  synced,
  received,
  inProgress,
  resolved,
  closed
}

class ReportDraft {
  final String id;
  final String tenantId;
  final String? sectorId;
  final ServiceCode? serviceCode;
  final String description;
  final String? localImagePath;
  final bool exifStripped;
  final double? lat;
  final double? lng;
  final String locationSource; // gps/manual/landmark
  final String? landmark;
  final DateTime createdAt;
  final ReportStatus status;

  const ReportDraft({
    required this.id,
    required this.tenantId,
    required this.sectorId,
    required this.serviceCode,
    required this.description,
    required this.createdAt,
    required this.status,
    this.localImagePath,
    this.exifStripped = false,
    this.lat,
    this.lng,
    this.locationSource = 'manual',
    this.landmark,
  });

  factory ReportDraft.newLocal({
    required String tenantId,
    String? sectorId,
    ServiceCode? serviceCode,
    String description = '',
    String? localImagePath,
    bool exifStripped = false,
    double? lat,
    double? lng,
    String? locationSource,
  }) {
    return ReportDraft(
      id: const Uuid().v7(),
      tenantId: tenantId,
      sectorId: sectorId,
      serviceCode: serviceCode,
      description: description,
      localImagePath: localImagePath,
      exifStripped: exifStripped,
      lat: lat,
      lng: lng,
      locationSource: locationSource ?? 'manual',
      createdAt: DateTime.now().toUtc(),
      status: ReportStatus.pendingSync,
    );
  }

  ReportDraft copyWith({
    String? sectorId,
    ServiceCode? serviceCode,
    String? description,
    String? localImagePath,
    bool? exifStripped,
    double? lat,
    double? lng,
    String? locationSource,
    String? landmark,
    ReportStatus? status,
  }) {
    return ReportDraft(
      id: id,
      tenantId: tenantId,
      sectorId: sectorId ?? this.sectorId,
      serviceCode: serviceCode ?? this.serviceCode,
      description: description ?? this.description,
      localImagePath: localImagePath ?? this.localImagePath,
      exifStripped: exifStripped ?? this.exifStripped,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
      locationSource: locationSource ?? this.locationSource,
      landmark: landmark ?? this.landmark,
      createdAt: createdAt,
      status: status ?? this.status,
    );
  }

  /// Maps this draft to the exact public.reports Supabase schema (0001-0009).
  /// Local-only fields (image path, EXIF flag, landmark) are intentionally omitted.
  /// [reporterHash] must be a stable, non-identifying SHA-256 pseudonym
  /// (see ReporterIdentity) — never a raw device identifier or PII.
  Map<String, Object?> toSupabasePayload({required String reporterHash}) {
    final String dbCategory;
    switch (serviceCode) {
      case ServiceCode.electricity:
        dbCategory = 'electricity';
        break;
      case ServiceCode.water:
        dbCategory = 'water';
        break;
      case ServiceCode.gas:
        dbCategory = 'gas';
        break;
      case ServiceCode.sewage:
        dbCategory = 'sewage';
        break;
      default:
        dbCategory = 'infra';
        break;
    }
    final cleaned = description.trim();
    final desc = cleaned.length > 500 ? cleaned.substring(0, 500) : cleaned;
    final lon = lng ?? 31.2420;
    final la = lat ?? 29.9850;
    return {
      'id': id,
      'tenant_id': tenantId,
      'reporter_hash': reporterHash,
      'category': dbCategory,
      'description_clean': desc,
      'status': 'submitted',
      'geom': 'SRID=4326;POINT($lon $la)',
      'created_at_device': createdAt.toUtc().toIso8601String(),
    };
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'tenant_id': tenantId,
        'sector_id': sectorId,
        'service_code': serviceCode?.name,
        'description': description,
        'local_image_path': localImagePath,
        'exif_stripped': exifStripped ? 1 : 0,
        'lat': lat,
        'lng': lng,
        'location_source': locationSource,
        'landmark': landmark,
        'created_at': createdAt.toIso8601String(),
        'status': status.name,
      };

  static ReportDraft fromMap(Map<String, Object?> m) => ReportDraft(
        id: m['id'] as String,
        tenantId: m['tenant_id'] as String,
        sectorId: m['sector_id'] as String?,
        serviceCode: m['service_code'] == null
            ? null
            : ServiceCode.values.byName(m['service_code'] as String),
        description: (m['description'] as String?) ?? '',
        localImagePath: m['local_image_path'] as String?,
        exifStripped: (m['exif_stripped'] as int? ?? 0) == 1,
        lat: (m['lat'] as num?)?.toDouble(),
        lng: (m['lng'] as num?)?.toDouble(),
        locationSource: (m['location_source'] as String?) ?? 'manual',
        landmark: m['landmark'] as String?,
        createdAt: DateTime.parse(m['created_at'] as String),
        status: ReportStatus.values
            .byName((m['status'] as String?) ?? 'pendingSync'),
      );
}
