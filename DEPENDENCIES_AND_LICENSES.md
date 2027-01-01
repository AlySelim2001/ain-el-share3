# مصفوفة الاعتماديات وتراخيص المصدر المفتوح — تطبيق «عين الشارع» (دار السلام، 2027)

تُنظِّم هذه الوثيقة كل مكتبة وأداة ومصدر بيانات يُستخدم داخل مستودع **«عين الشارع»** بحيث يبقى التطبيق **مجانيًا بالكامل 100%**، وخفيفًا على الهواتف الاقتصادية (`2–3GB RAM`)، وخاليًا من مخاطر التراخيص (`License Compliance`) أو الاحتجاز لدى مزوّد واحد (`Zero Vendor Lock-in`).

> **تنبيه قانوني/هندسي:** لا تُدمج أي مكتبة بترخيص `GPL / AGPL` مباشرة داخل الكود البرمجي للتطبيق (Frontend/Mobile) دون مراجعة قانونية؛ يُسمح بتشغيلها كخدمات منفصلة فقط عند التحقق من شروطها.

## 1. واجهة المستخدم والتطبيق (Client / Mobile / PWA)

| الأداة / المكتبة | الترخيص | الأثر على حجم الحزمة | سياسة التحميل | البديل الاحتياطي |
| --- | --- | --- | --- | --- |
| **Flutter SDK** | `BSD-3-Clause` | أساسي (~12–16MB بعد `split-per-abi`) | مضمّن | React Native (`MIT`) |
| **React + TypeScript** (PWA) | `MIT` / `Apache-2.0` | خفيف (~150KB مضغوط) | مضمّن | Preact (`MIT`) |
| **Drift + SQLite** | `MIT` / `Public Domain` | خفيف (~1–2MB) | مضمّن | IndexedDB (في PWA) |
| **SQLCipher** (تشفير محلي) | `MIT` | صغير (~1–2MB) | **REMOVED (unused / not wired)** — removed from `apps/mobile/pubspec.yaml` (0 code imports; caused Android plugin registration error). Mobile local storage remains plain SQLite (`sqflite`) + PWA Web Crypto API; re-add only when wired with a verified integration. |
| **Workbox** (مزامنة PWA أوفلاين) | `MIT` | ضئيل (<50KB) | مضمّن | Service Worker مخصص |
| **Material Symbols / Lucide Icons** | `Apache-2.0` / `ISC` | ضئيل (استيراد انتقائي `Tree-shaking`) | مضمّن | SVG مخصصة |

## 2. الخرائط اليومية، البيانات الجغرافية، والتجميع المكاني (GIS)

| الأداة / البيانات | الترخيص | الالتزام القانوني / التقني | أين تُخزَّن؟ |
| --- | --- | --- | --- |
| **OpenStreetMap Data (OSM)** | **`ODbL 1.0`** | **إلزامي:** عرض إشعار نسبة المصدر `© OpenStreetMap contributors` داخل الخريطة. أي قاعدة بيانات مشتقة منشورة يجب أن تحترم شروط `Share-Alike`. | Cloudflare R2 (`PMTiles`) — **خارج Git** |
| **MapLibre GL (JS / Native)** | `BSD-3-Clause` | آمن بالكامل دون أي رسوم مفتاح API | مكتبة عميل |
| **PMTiles** | `BSD-3-Clause` | آمن بالكامل؛ يُحدَّث يوميًا تفاضليًا (`Delta`) | Cloudflare R2 — **خارج Git** |
| **Uber H3** | `Apache-2.0` | آمن بالكامل؛ لتجميع البلاغات (`k-anonymity ≥ 3`) | داخل `PostGIS` / `DuckDB` |
| **DuckDB + Spatial Extension** | `MIT` | آمن وسريع جدًا لتوليد الخرائط اليومية | داخل `GitHub Actions` فقط |
| **Tippecanoe** | `BSD-2-Clause` | آمن بالكامل لتحويل `GeoJSON` إلى Vector Tiles | داخل `GitHub Actions` فقط |
| **Copernicus DEM / Open-Meteo** | مجاني / `CC BY 4.0` | إسناد المصدر في شاشة بيانات الطقس ومخاطر الأمطار | يُجلب دوريًا عبر API / R2 |

## 3. الخلفية، قاعدة البيانات، والتخزين السحابي (Backend & Storage)

| الخدمة / المشروع | الترخيص | حدود الخطة المجانية / ملاحظات | سياسة عدم الاحتجاز (Portability) |
| --- | --- | --- | --- |
| **PostgreSQL + PostGIS** | `PostgreSQL` / `GPL-2.0` (كخادم منفصل) | تشغيل قياسي دون تعديل المحرك؛ آمن للاستخدام الخدمي | تصدير دوري `pg_dump` + `Parquet` |
| **Supabase (Platform)** | `Apache-2.0` (مع بعض الأدوات) | خطة مجانية كافية للانطلاق؛ يُفعل سكريبت يمنع «السكون» + نسخ احتياطي يومي | قابل للاستضافة الذاتية بـ `Docker` |
| **PocketBase** (بديل خفيف) | `MIT` | ملف تنفيذي واحد خفيف جدًا | ملف `SQLite` واحد |
| **PowerSync / ElectricSQL** | `Apache-2.0` / `FSL` | **تحقق من الترخيص:** راجع شروط الاستضافة الذاتية لكل إصدار قبل الاعتماد النهائي | طبقة `Outbox` مستقلة قابلة للاستبدال |
| **Cloudflare R2** | خدمة سحابية مجانية (`10GB` + `Zero Egress`) | لا تُرفع صور خام أو ملفات كبيرة داخل Git | متوافق مع معيار `S3 API` |

## 4. الذكاء الاصطناعي الطرفي والوصول الشامل (Edge AI — On-Device)

| النموذج / المكتبة | الترخيص | الحجم التقريبي | سياسة التحميل (مهم للهواتف الاقتصادية) |
| --- | --- | --- | --- |
| **TensorFlow Lite** | `Apache-2.0` | صغير (~1–3MB للمحرك) | مضمّن عند تفعيل التصنيف البصري |
| **MediaPipe Vision** (تمويه الوجوه) | `Apache-2.0` | ~2–5MB للنموذج المصغر | **عند الطلب (`On-Demand`)** أو كوحدة اختيارية |
| **whisper.cpp (`tiny/base INT8`)** | `MIT` | ~39–75MB | **يُحمَّل فقط باختيار المستخدم (`Wi-Fi`)**؛ لا يُضمَّن داخل الـ `APK` |
| **pHash / Perceptual Hash** | `MIT` / `BSD` | ضئيل (<100KB) | مضمّن محليًا لمنع تكرار الصور |
| **Web Speech API / Android TTS** | أصلي بالنظام | `0 MB` | يعمل مباشرة دون أي حزم إضافية |

## 5. الجودة، الاختبارات، والمراقبة (CI/CD & DevSecOps)

| الأداة | الترخيص | الدور داخل المستودع |
| --- | --- | --- |
| **Playwright + axe-core** | `Apache-2.0` / `MPL-2.0` | اختبارات وصول شامل آلية (`WCAG 2.2 AA/AAA`) في `GitHub Actions` |
| **GlitchTip** (بديل `Sentry`) | `MIT` | تتبع أخطاء المزامنة أوفلاين بدون بيانات شخصية (`PII Scrubbing`) |
| **Dependabot / License Checker** | مدمج في GitHub / `MIT` | فحص الثغرات والتراخيص تلقائيًا مع كل `Pull Request` |

## 6. القواعد الإلزامية قبل أي `Pull Request`
1. **ممنوع رفع** أي ملف خرائط (`*.pmtiles`, `*.mbtiles`) أو نماذج ذكاء اصطناعي (`*.tflite`, `*.bin`, `*.onnx`) أو صور بلاغات إلى مستودع Git.
2. **التثبيت الصارم للإصدارات:** الاحتفاظ دائمًا بملفات `pubspec.lock` و`package-lock.json` / `pnpm-lock.yaml`.
3. **الفحص الآلي للتراخيص:** أي مكتبة جديدة بترخيص `GPL` أو `AGPL` أو ترخيص غير معروف تُرفَض تلقائيًا في CI لحين المراجعة اليدوية.
4. **حد حجم التطبيق:** لا يتجاوز التثبيت الأساسي للـ `APK` (معمارية واحدة `arm64-v8a`) حاجز **25MB**.
