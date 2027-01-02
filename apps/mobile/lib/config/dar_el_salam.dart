/// Dar El Salam (Cairo) — official scope configuration.
/// Source of truth: backend/geo_config/dar_el_salam.yaml + 00_context/master_rules.md
/// No secrets. No personal data.
/// Boundary status: INTERIM_PUBLIC_ESTIMATE — pending official signature from Dar El Salam Municipality.
class DarElSalamConfig {
  static const tenantId = 'cairo_dar_el_salam';
  static const displayNameAr = 'حي دار السلام — المنطقة الجنوبية، القاهرة';
  static const policePrecinctAr = 'قسم شرطة دار السلام';
  static const districtOfficeAddressAr = '26 طريق مصر حلوان الزراعي';
  static const districtOfficePhone = '0225272350';
  static const timezone = 'Africa/Cairo';
  static const defaultLocale = 'ar-EG';
  static const rtl = true;

  // Privacy defaults
  static const h3Resolution = 9;
  static const kAnonymityMinReports = 3;
  static const borderBufferMeters = 25;
  static const stripExifOnDevice = true;
  // MediaPipe on-device face/plate blurring is not implemented yet; keep false until wired.
  static const blurFacesAndPlatesOnDevice = false;

  // Boundary status (INTERIM_PUBLIC_ESTIMATE until official municipal GeoJSON is received)
  static const boundaryStatus = "INTERIM_PUBLIC_ESTIMATE";
  static const boundarySource = "OFFICIAL_BOUNDARY_HANDOFF.md (2026-12-26)";
  static const boundaryUpdatedAt = "2026-12-27T05:00:00Z";

  static const List<Map<String, Object>> officialSectors = [
    {
      'id': 'malaa_north',
      'name_ar': 'الملاءة شمال شارع الفيوم',
      'isBorderBuffer': false,
      'boundary_status': "INTERIM_PUBLIC_ESTIMATE",
      'source': "OFFICIAL_BOUNDARY_HANDOFF.md",
      'updated_at': "2026-12-27T05:00:00Z",
    },
    {
      'id': 'malaa_south',
      'name_ar': 'الملاءة جنوب شارع الفيوم',
      'isBorderBuffer': false,
      'boundary_status': "INTERIM_PUBLIC_ESTIMATE",
      'source': "OFFICIAL_BOUNDARY_HANDOFF.md",
      'updated_at': "2026-12-27T05:00:00Z",
    },
    {
      'id': 'geziret_dar_el_salam',
      'name_ar': 'جزيرة دار السلام (من مصر حلوان الزراعي حتى شارع الفتح)',
      'isBorderBuffer': false,
      'boundary_status': "INTERIM_PUBLIC_ESTIMATE",
      'source': "OFFICIAL_BOUNDARY_HANDOFF.md",
      'updated_at': "2026-12-27T05:00:00Z",
    },
    {
      'id': 'hadayek_el_maadi_dar_el_salam',
      'name_ar': 'قطاع حدائق المعادي التابع لدار السلام فقط',
      'isBorderBuffer': true,
      'notes_ar':
          'يُفصل عن قطاع المعادي جنوب خط شارع 164 / سور مترو حلوان / حسنين الدسوقي / أحمد زكي، وعن البساتين شرق المترو.',
      'boundary_status': "INTERIM_PUBLIC_ESTIMATE",
      'source': "OFFICIAL_BOUNDARY_HANDOFF.md",
      'updated_at': "2026-12-27T05:00:00Z",
    },
  ];

  static const List<Map<String, String>> neighborDisambiguation = [
    {
      'area': 'جنوب خط شارع 164 / سور مترو حلوان / حسنين الدسوقي / أحمد زكي',
      'goes_to': 'حي/قسم المعادي (خارج نطاق دار السلام)',
    },
    {
      'area':
          'شرق المترو (أحمد زكي، 77، فايدة كامل، البساتين، منشية السادات، عزبة جبريل، العيسوية)',
      'goes_to': 'حي/قسم البساتين (خارج النطاق)',
    },
    {'area': 'شياخة أثر النبي', 'goes_to': 'حي مصر القديمة (خارج النطاق)'},
  ];

  // Gas non-emergency: 129 is for EMERGENCY only. For billing/service use
// Town Gas 19129 or Egypt Gas Maadi branch 02-25195273 depending on bill.
// 16528 is the Unified Government Complaints System (escalation), NOT the direct Hayy.
  static const hotlines = <String, String>{
    'electricity': '121',
    'water': '125',
    'sewage': '175',
    'gas_emergency': '129',
    'gas_billing_petrotrade': '17169',
    'gas_service_egyptgas': '19220',
    'gas_service_egyptgas_maadi': '02-25195273',
    'gas_service_towngas': '19129',
    'unified_gov_complaints': '16528',
    'cairo_operations_room': '23912136',
    'cairo_operations_room_alt': '23907141',
    'dar_el_salam_office': '0225272350',
  };
}
