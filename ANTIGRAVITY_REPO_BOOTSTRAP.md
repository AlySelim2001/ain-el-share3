# دليل إنشاء وتنفيذ مستودع «عين الشارع» عبر Antigravity (إصدار 2027)

استخدم هذا الدليل لتهيئة مستودع GitHub نظيف وخفيف من أول `commit` وتنفيذ حزمة المهام الـ **25** داخله باستخدام **Antigravity**.

## 1. هيكل المستودع الاحترافي الخفيف (`Monorepo`)

```text
ain-el-share3/
├── .github/
│   ├── workflows/
│   │   ├── ci-accessibility.yml     # اختبارات Playwright + axe-core (WCAG 2.2)
│   │   ├── ci-license-check.yml     # فحص التراخيص والثغرات تلقائيًا
│   │   └── daily-pmtiles.yml        # توليد خريطة دار السلام اليومية (3 صباحًا -> R2)
│   └── dependabot.yml
├── .gitignore                       # يُنسخ من ملف gitignore.txt بعد إعادة التسمية
├── DEPENDENCIES_AND_LICENSES.md     # مصفوفة الاعتماديات والتراخيص
├── README.md
├── .env.example                     # متغيرات البيئة الفارغة (بدون أي مفاتيح حقيقية)
├── 00_context/
│   └── master_rules.md              # القواعد المرجعية المشتركة لكل وكلاء Antigravity
├── tasks/                           # المهام الـ 25 المستوردة من حزمة Antigravity
│   ├── pipeline.json
│   ├── 01_core_architecture_and_data/
│   ├── 02_ui_maps_and_visual_assets/
│   ├── 03_outreach_and_artisan_content/
│   ├── 04_participatory_and_creative_track/
│   └── 05_2027_enterprise_upgrades/
├── apps/
│   ├── mobile/                      # تطبيق Flutter (Android/iOS)
│   ├── pwa/                         # تطبيق الويب التقدمي الخفيف (React + TypeScript)
│   └── dashboard/                   # لوحة المتابعة والتقارير الأسبوعية
├── backend/
│   ├── supabase/migrations/         # مخطط PostgreSQL + PostGIS + RLS + Audit Log
│   └── geo_config/
│       └── dar_el_salam.yaml        # حدود دار السلام، القطاعات الـ 4، والمحاور الـ 5
└── pipelines/
    └── map_builder/                 # DuckDB Spatial + Tippecanoe -> Cloudflare R2
```

## 2. أوامر التأسيس الأولى (First Clean Commit)

```bash
mkdir ain-el-share3 && cd ain-el-share3
git init -b main

# نسخ ملف .gitignore و DEPENDENCIES_AND_LICENSES.md
# ثم التأكد من عدم وجود أي ملفات ثقيلة أو مفاتيح سرية:
git status
git add .gitignore DEPENDENCIES_AND_LICENSES.md README.md .env.example 00_context/ tasks/
git commit -m "chore: bootstrap ain-el-share3 2027 clean monorepo & Antigravity pipeline"
```

## 3. برومبت التشغيل المباشر لوكيل Antigravity (Bootstrap Prompt)

انسخ هذا النص وأعطه لـ **Antigravity** في أول جلسة داخل المستودع:

```text
أنت كبير مهندسي المشروع داخل مستودع ain-el-share3.
اقرأ أولًا 00_context/master_rules.md و DEPENDENCIES_AND_LICENSES.md و tasks/pipeline.json.
التزم تمامًا بالقواعد التالية:
1. لا تضف أي مكتبة بترخيص GPL/AGPL داخلapps/ ولا ترفع أي ملفات خرائط (.pmtiles) أو نماذج ذكاء اصطناعي (.tflite/.bin) أو أسرار داخل Git.
2. أنشئ هيكل المجلدات المذكور في ANTIGRAVITY_REPO_BOOTSTRAP.md وملف .env.example وملفات GitHub Actions الثلاثة.
3. ابدأ بتنفيذ tasks/pipeline.json بالترتيب الاعتمادي (الموجة 1 أولًا: task_01, task_03, task_10, task_17) مع كتابة كل مخرج في المسار المحدد في output_artifact.
4. احتفظ بـ task_13 بدون حذف مع وسمها كنسخة مطابقة لـ task_12.
5. عند إنهاء كل موجة، شغّل فحص التراخيص وفحص حجم الحزم وقدّم ملخصًا موجزًا قبل الانتقال للموجة التالية.
```

## 4. فصل التخزين (لإبقاء GitHub سريعًا وخفيفًا دائمًا)
- **GitHub Repo:** الشيفرة، ملفات `SQL migrations`، إعدادات `YAML/JSON`، والوثائق النصية.
- **Cloudflare R2 (`10GB Free / Zero Egress`):** ملفات `PMTiles` اليومية، نماذج `whisper.cpp` / `MediaPipe`، وصور/صوت البلاغات المضغوطة.
- **GitHub Actions Cache / Releases:** أدوات البناء المؤقتة ونسخ `APK` (`arm64-v8a` بحجم < 25MB).
