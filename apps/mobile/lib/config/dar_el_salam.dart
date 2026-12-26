/// Dar El Salam (Cairo) — official scope configuration.
/// Source of truth: backend/geo_config/dar_el_salam.yaml + 00_context/master_rules.md
/// No secrets. No personal data.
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
  static const blurFacesAndPlatesOnDevice = true;

  static const List<Map<String, Object>> officialSectors = [
    {
      'id': 'malaa_north',
      'name_ar': 'الملاءة شمال شارع الفيوم',
      'isBorderBuffer': false,
    },
    {
      'id': 'malaa_south',
      'name_ar': 'الملاءة جنوب شارع الفيوم',
      'isBorderBuffer': false,
    },
    {
      'id': 'geziret_dar_el_salam',
      'name_ar': 'جزيرة دار السلام (من مصر حلوان الزراعي حتى شارع الفتح)',
      'isBorderBuffer': false,
    },
    {
      'id': 'hadayek_el_maadi_dar_el_salam',
      'name_ar': 'قطاع حدائق المعادي التابع لدار السلام فقط',
      'isBorderBuffer': true,
      'notes_ar':
          'يُفصل عن قطاع المعادي جنوب خط شارع 164 / سور مترو حلوان / حسنين الدسوقي / أحمد زكي، وعن البساتين شرق المترو.',
    },
  ];

  static const List<Map<String, String>> neighborDisambiguation = [
    {
      'area': 'جنوب خط شارع 164 / سور مترو حلوان / حسنين الدسوقي / أحمد زكي',
      'goes_to': 'حي/قسم المعادي (خارج نطاق دار السلام)'
    },
    {
      'area': 'شرق المترو (أحمد زكي، 77، فايدة كامل، البساتين، منشية السادات، عزبة جبريل، العيسوية)',
      'goes_to': 'حي/قسم البساتين (خارج النطاق)'
    },
    {
      'area': 'شياخة أثر النبي',
      'goes_to': 'حي مصر القديمة (خارج النطاق)'
    },
  ];

  static const hotlines = <String, String>{
    'electricity': '121',
    'water': '125',
    'sewage': '175',
    'gas_emergency': '129',
    'gas_billing_petrotrade': '17169',
    'gas_service_egyptgas': '19220',
    'gas_service_towngas': '19129',
    'unified_gov_complaints': '16528',
    'cairo_operations_room': '23912136',
    'cairo_operations_room_alt': '23907141',
    'dar_el_salam_office': '0225272350',
  };
}
