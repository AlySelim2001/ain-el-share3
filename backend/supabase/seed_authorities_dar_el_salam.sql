-- Seed: Dar El Salam (Cairo) authorities and official emergency/service hotlines
-- Source: backend/geo_config/dar_el_salam.yaml + outputs/01_app_specification.md
-- Safe to re-run (idempotent upserts).

BEGIN;

INSERT INTO tenants (tenant_id, slug, name_ar)
VALUES ('11111111-1111-4111-8111-111111111111', 'cairo_dar_el_salam', 'دار السلام — القاهرة')
ON CONFLICT (slug) DO UPDATE SET name_ar = EXCLUDED.name_ar;

INSERT INTO districts (district_id, tenant_id, slug, name_ar, governorate, timezone, k_anonymity, h3_public_res)
VALUES (
  '22222222-2222-4222-8222-222222222222',
  '11111111-1111-4111-8111-111111111111',
  'dar_el_salam',
  'حي دار السلام',
  'القاهرة',
  'Africa/Cairo',
  3,
  9
)
ON CONFLICT (tenant_id, slug) DO UPDATE
SET name_ar = EXCLUDED.name_ar, k_anonymity = EXCLUDED.k_anonymity, h3_public_res = EXCLUDED.h3_public_res;

INSERT INTO sectors (sector_id, district_id, code, name_ar) VALUES
  ('33333333-3333-4333-8333-333333333301', '22222222-2222-4222-8222-222222222222', 'malaa_north', 'الملاءة شمال شارع الفيوم'),
  ('33333333-3333-4333-8333-333333333302', '22222222-2222-4222-8222-222222222222', 'malaa_south', 'الملاءة جنوب شارع الفيوم'),
  ('33333333-3333-4333-8333-333333333303', '22222222-2222-4222-8222-222222222222', 'geziret_dar_el_salam', 'جزيرة دار السلام (من مصر حلوان الزراعي حتى شارع الفتح)'),
  ('33333333-3333-4333-8333-333333333304', '22222222-2222-4222-8222-222222222222', 'hadayek_el_maadi_dar_el_salam', 'قطاع حدائق المعادي التابع لدار السلام فقط')
ON CONFLICT (district_id, code) DO UPDATE SET name_ar = EXCLUDED.name_ar;

-- Authorities / hotlines (official reference numbers)
CREATE TABLE IF NOT EXISTS authority_directory (
  authority_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL REFERENCES tenants(tenant_id),
  service_code TEXT,
  name_ar TEXT NOT NULL,
  phone_primary TEXT,
  phones_extra TEXT[] NOT NULL DEFAULT '{}',
  coverage_note_ar TEXT,
  is_emergency BOOLEAN NOT NULL DEFAULT false,
  source_ref TEXT
);

CREATE UNIQUE INDEX IF NOT EXISTS uq_authority_directory_name_phone ON authority_directory (tenant_id, name_ar, COALESCE(phone_primary,''));

INSERT INTO authority_directory (tenant_id, service_code, name_ar, phone_primary, phones_extra, coverage_note_ar, is_emergency, source_ref) VALUES
  ('11111111-1111-4111-8111-111111111111', 'electricity', 'شركة توزيع الكهرباء (طوارئ/أعطال)', '121', '{}', 'بلاغات كهرباء/إنارة تغذية/أعمدة داخل نطاق دار السلام. خطر داهم: اتصل فورًا.', true, 'dar_el_salam.yaml'),
  ('11111111-1111-4111-8111-111111111111', 'water', 'شركة مياه الشرب بالقاهرة', '125', '{}', 'انقطاع/ضعف مياه/كسر ماسورة داخل النطاق.', true, 'dar_el_salam.yaml'),
  ('11111111-1111-4111-8111-111111111111', 'sewage', 'صرف صحي / شركة مياه القاهرة', '175', '{}', 'طفح/انسداد/بالوعة داخل النطاق.', true, 'dar_el_salam.yaml'),
  ('11111111-1111-4111-8111-111111111111', 'gas', 'طوارئ الغاز الطبيعي', '129', '{}', 'تسريب/رائحة غاز: لا تستخدم النار أو الكهرباء، غادر المكان واتصل فورًا.', true, 'dar_el_salam.yaml'),
  ('11111111-1111-4111-8111-111111111111', 'gas', 'استعلامات الغاز (بتروتريد)', '17169', '{}', 'استعلام/فاتورة/خدمة غير طارئة.', false, 'dar_el_salam.yaml'),
  ('11111111-1111-4111-8111-111111111111', 'gas', 'غاز مصر (خدمة)', '19220', '{}', 'خدمة/استعلام.', false, 'dar_el_salam.yaml'),
  ('11111111-1111-4111-8111-111111111111', 'gas', 'تاون جاس (خدمة)', '19129', '{}', 'خدمة/استعلام.', false, 'dar_el_salam.yaml'),
  ('11111111-1111-4111-8111-111111111111', 'other', 'منظومة الشكاوى الحكومية الموحدة', '16528', '{}', 'تصعيد خدمة حكومية بعد محاولة الجهة المختصة.', false, 'dar_el_salam.yaml'),
  ('11111111-1111-4111-8111-111111111111', 'other', 'غرفة عمليات محافظة القاهرة', '23912136', ARRAY['23907141'], 'متابعة عمليات محلية/تصعيد.', false, 'dar_el_salam.yaml'),
  ('11111111-1111-4111-8111-111111111111', 'other', 'رئاسة حي دار السلام (مكتب)', '0225272350', '{}', '26 طريق مصر حلوان الزراعي — شؤون محلية/نظافة/إشغالات/رصف داخل القطاعات الأربعة.', false, 'dar_el_salam.yaml')
ON CONFLICT DO NOTHING;

COMMIT;
