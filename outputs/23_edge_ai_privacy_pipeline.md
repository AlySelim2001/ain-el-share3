# خط معالجة الذكاء الاصطناعي المحلي والخصوصية على الجهاز (On-Device Edge AI) — عين الشارع
**المهمة:** task_23  
**المرجع:** `00_context/master_rules.md`، `outputs/01_app_specification.md`، `outputs/02_incentives_system.md`، `outputs/07_mobile_ui_design.md`  
**القيود:** Offline-first، 2–3GB RAM، ميزانية صفرية، معالجة حساسة محليًا قبل أي رفع.

---

## 1) المبدأ الحاكم (Privacy-by-Design)
- **لا يخرج خام حساس:** الصورة/الصوت الخام لا يُرفع. يخرج فقط ملف مُعالج (مموه + مضغوط + بلا EXIF) + نص مُصنف + بيانات بلاغ حد أدنى.
- **محلي أولًا:** pHash، تمويه الوجه/اللوحة، تصنيف الخطر، تفريغ الصوت (اختياري) تتم على الجهاز.
- **سقوط سلس:** إذا فشل نموذج/نفدت الذاكرة، يعود التطبيق لمسار أبسط دون تعطيل البلاغ.
- **موافقة وشفافية:** تحميل النماذج الكبيرة على Wi-Fi فقط وبموافقة المستخدم.

---

## 2) مخطط تدفق البيانات المحلي (Local Pipeline)

```mermaid
flowchart TD
  A[التقاط صورة/صوت/نص] --> B{نوع المدخل}
  B -->|صورة| C[فحص حجم/صيغة]
  C --> D[pHash محلي]
  D --> E{تكرار/إعادة تدوير؟}
  E -->|مشتبه عالي| F[تنبيه المستخدم: صورة مكررة/قديمة<br/>لا منع تلقائي نهائي؛ خفض وزن + وسم]
  E -->|مقبول| G[MediaPipe Face/Plate blur]
  F --> G
  G --> H[إزالة EXIF/Metadata]
  H --> I[ضغط WebP/AVIF <=150KB]
  I --> J[Multi-Hazard Triage]
  B -->|صوت| K[Whisper.cpp INT8 اختياري]
  K --> L[نص مصنف: خدمة/شارع/عاقبة]
  B -->|نص| L
  L --> J
  J --> M{خطر مركب عالي؟}
  M -->|نعم| N[Zero-Data Safety Mode<br/>زر اتصال طوارئ + حفظ أدنى بيانات + تنبيه صوتي]
  M -->|لا| O[إنشاء حزمة Outbox]
  N --> O
  O --> P[(SQLite/Drift Outbox)]
  P --> Q{شبكة متاحة؟}
  Q -->|لا| R[بقاء محلي + إعادة محاولة]
  Q -->|نعم| S[رفع الحزمة المعالجة فقط]
  S --> T[حذف الخام/المؤقتات الآمنة]
```

### 2.1 خطوات إلزامية قبل Outbox (صورة)
1. قراءة البايتات محليًا.
2. حساب pHash + مقارنة مع بصمات آخر N بلاغات محلية/مزامنة.
3. كشف الوجه/لوحة السيارة وتمويه.
4. إزالة EXIF/GPS/timestamps/camera model.
5. إعادة ترميز WebP/AVIF بحد أقصى 150KB (أو 1280px).
6. إنشاء سجل Outbox بمعرف UUIDv7.

---

## 3) مكونات الخط

### 3.1 حارس التكرار (Perceptual Hashing / pHash)
**الهدف:** كشف الصور المعاد تدويرها/المصوّرة من شاشة/مكررة لنفس البلاغ.

**الخوارزمية (خفيفة):**
- تحويل إلى تدرج رمادي + تصغير 32x32.
- DCT pHash (64-bit) أو average hash كخيار أقل تكلفة.
- مسافة Hamming:
  - `<= 5`: شبه متطابقة (مشتبه عالي).
  - `6-10`: محتمل تكرار (مراجعة/سؤال مستخدم).
  - `>10`: مختلف.

**منع إرهاق المعالج:**
- تشغيل في isolate/background thread.
- حساب مرة واحدة لكل صورة.
- مقارنة فقط مع آخر 200 بصمة محلية + بصمات خادم مجمعة اختيارية (hashes only).
- لا OCR/face recognition؛ hash بصري فقط.

**إجراء عند الاشتباه:**
- لا حظر صامت. رسالة: "الصورة دي شبه صورة اتبعتت قبل كده. لو المشكلة لسه موجودة اختر 'تأكيد تكرار'."
- يُخفض `trust_score` (task_02) ويُربط كـ `possible_duplicate`.

### 3.2 التمويه التلقائي (MediaPipe Vision + WASM/Native)
**الأهداف:** وجوه المارة، لوحات السيارات، لافتات حساسة إن أمكن.

**تنفيذ:**
- Flutter: MediaPipe Tasks / TFLite face detector + plate detector (خفيف) أو blur pass عام عند عدم الثقة.
- PWA: MediaPipe WebAssembly/WebGPU fallback.
- نمط التمويه: Gaussian blur قوي أو pixelation (irreversible in export).

**سياسة:**
- تمويه قبل الحفظ النهائي.
- إذا فشل الكاشف: تطبيق blur احتياطي على المناطق السفلية/المحتملة أو طلب إعادة تصوير مع إرشاد.
- إزالة EXIF بعد التمويه وقبل الضغط.

### 3.3 كاشف الخطر المركّب (Multi-Hazard Triage)
**نموذج هجين (Rules + Tiny Classifier):**
- قواعد فورية (بدون ML):
  - كلمات: "سلك مكشوف + ميّة/مياه" / "غاز + ريحة" / "شرارة + مياه".
  - فئة المستخدم = كهرباء والملاحظات تحتوي ماء/صرف.
  - فئة = غاز => وضع طوارئ تلقائي.
- مصنف خفيف اختياري (TFLite): multi-label image/text tags (`water`, `electric_wire`, `gas_smell_report`, `open_manhole`).

**مخرج الخطر:**
- `hazard_level = urgent` + `zero_data_safety_mode=true` عند خطر مركب.

**Zero-Data Safety Mode:**
- يعرض فورًا أزرار اتصال: كهرباء 121، غاز 129، صرف 175.
- يحفظ أقل بيانات: نوع، وقت، تقريب موقع (خلية/قطاع)، بلا صورة خام.
- يرسل تنبيه صوتي محلي: "خطر محتمل. اتصل بالطوارئ الآن."
- يسمح بالإرسال لاحقًا بعد استقرار المستخدم.

### 3.4 التفريغ الصوتي بالعامية المصرية (whisper.cpp INT8)
**الاستخدام:** تحويل الصوت لنص مختصر لتقليل حجم الرفع وتسريع تصنيف البلاغ.

**النماذج المقترحة:**
- `whisper-tiny` (INT8) — افتراضي للأجهزة الضعيفة.
- `whisper-base` (INT8) — عند توفر RAM/تخزين.
- اللغة: Arabic + prompt bias للعامية المصرية (كلمات: ماسورة، بلاعة، عمود، كابل، ريحة غاز).

**الاستخراج بعد التفريغ (محلي، rule-based):**
- service_type: كهربا/كهرباء/نور → electricity، ميّة/ماسورة → water، بلاعة/صرف → sewage، ريحة غاز → gas.
- street hint: كيان شارع/محور إن ذُكر.
- consequence: "بيغرق"، "فيه شرارة"، "ريحة قوية".

**سقوط سلس:** إذا تعذر النموذج، يُحتفظ بالصوت المضغوط Opus أو نص يدوي.

---

## 4) جدول النماذج المفتوحة (مقترح)

| المكون | النموذج/المكتبة | الترخيص | حجم تقريبي | RAM تقريبي | وقت/CPU (هاتف متوسط) | التحميل |
|---|---|---|---:|---:|---:|---|
| pHash | كود داخلي (DCT/avg hash) | مشروع MIT | <50 KB | <10 MB | <100ms | مدمج |
| Face blur | MediaPipe Face Detector (TFLite) | Apache-2.0 | ~2–6 MB | 40–80 MB | 200–700ms/صورة | مدمج/خفيف |
| Plate blur | YOLOv8n/MediaPipe object (optional) | AGPL-3.0/Apache حسب النموذج* | 3–10 MB | 60–120 MB | 300–900ms | عند الطلب |
| Hazard classifier | MobileNetV3-small / rule-first | Apache-2.0 | 2–5 MB | 40–90 MB | 150–500ms | اختياري |
| ASR عربي/عامية | whisper.cpp tiny INT8 | MIT | ~75 MB | 150–300 MB | 3–12s/10s صوت | عند الطلب Wi-Fi |
| ASR أفضل | whisper.cpp base INT8 | MIT | ~140 MB | 250–450 MB | 6–20s/10s صوت | عند الطلب Wi-Fi |
| Audio codec | Opus/ogg | BSD | مدمج | منخفض | فوري | مدمج |

\* **ملاحظة ترخيص:** لا يُدمج نموذج AGPL داخل التطبيق دون امتثال؛ الأفضل اختيار نموذج Apache/MIT أو تشغيل خدمة منفصلة.

---

## 5) قيود الأداء والذاكرة

### 5.1 حدود تشغيل
| مورد | حد |
|---|---|
| RAM إضافي للـ AI | < 300MB للهاتف 2–3GB (نموذج واحد نشط) |
| حجم تنزيل اختياري | whisper tiny 75MB (Wi-Fi only افتراضي) |
| البطارية | لا معالجة خلفية طويلة؛ on-demand فقط عند إنشاء البلاغ |
| زمن صورة | هدف < 2 ثانية للطمس+ضغط على أجهزة متوسطة |
| زمن صوت 10ث | < 12 ثانية tiny INT8، وإلا fallback |

### 5.2 آلية التراجع السلس (Graceful Fallback)
1. **ذاكرة منخفضة:** تخطَّ مصنف الخطر ML → قواعد فقط.
2. **فشل تمويه الوجه:** طبّق blur عام على الأشخاص/حواف ثم وجّه المستخدم لإعادة التقاط.
3. **نموذج الصوت غير متاح:** احتفظ بصوت Opus + حقل نوع خدمة يدوي.
4. **فشل pHash:** استمر بدون حظر، وسم `phash_skipped=true`.
5. **حرارة/بطارية منخفضة:** أوقف ASR واقترح نص/اختيارات.

---

## 6) كود نموذجي (Pseudocode / TypeScript)

```ts
type Hazard = "low" | "medium" | "urgent";

interface OutboxItem {
  id: string;               // UUIDv7
  tenantId: string;
  districtId: string;
  serviceType: "electricity"|"water"|"sewage"|"gas"|"other";
  text?: string;
  voiceOpusPath?: string;
  imageWebpPath?: string;
  phash?: string;
  hazard: Hazard;
  zeroDataSafety: boolean;
  needsBoundaryReview: boolean;
  createdAt: string;
}

async function processImage(localPath: string, ctx: Ctx): Promise<ProcessedImage> {
  const bytes = await fs.read(localPath);
  const phash = await computePHash(bytes);                 // local, fast
  const dup = await findNearDuplicate(phash, ctx.localHashes, 10);

  let pixels = await decodeImage(bytes);
  try {
    const detections = await mediaPipeDetect(pixels);     // faces/plates
    pixels = applyBlur(pixels, detections);
  } catch (e) {
    pixels = applyFallbackPrivacyBlur(pixels);             // graceful fallback
    ctx.flags.blurFallback = true;
  }

  const clean = stripExifAndResize(pixels, { maxPx: 1280 });
  const webp = await encodeWebp(clean, { targetBytes: 150_000 });
  await fs.writeTemp(webp.path);

  return { webpPath: webp.path, phash, duplicateScore: dup?.distance ?? null };
}

function triageHazard(input: {serviceType:string; text?:string; tags?:string[]}): {hazard:Hazard; zeroDataSafety:boolean} {
  const t = (input.text || "").toLowerCase();
  const hasWater = /ميه|مياه|مستنقع|غرق/.test(t) || input.tags?.includes("water");
  const hasWire  = /سلك|كهرب|شرارة|كابل/.test(t) || input.tags?.includes("electric_wire");
  const gas = input.serviceType === "gas" || /ريحة غاز|غاز/.test(t);

  if (gas || (hasWater && hasWire)) return { hazard: "urgent", zeroDataSafety: true };
  if (hasWire || hasWater) return { hazard: "medium", zeroDataSafety: false };
  return { hazard: "low", zeroDataSafety: false };
}

async function createOutboxReport(form: FormInput, ctx: Ctx): Promise<OutboxItem> {
  let image: ProcessedImage | undefined;
  if (form.imagePath) image = await processImage(form.imagePath, ctx);

  let text = form.text;
  if (!text && form.voicePath && ctx.models.whisperAvailable) {
    text = await whisperTranscribe(form.voicePath, { model: "tiny-int8", lang: "ar" });
  } else if (form.voicePath) {
    form.voiceOpusPath = await compressOpus(form.voicePath, 16000); // fallback
  }

  const hazard = triageHazard({ serviceType: form.serviceType, text, tags: image?.tags });
  const item: OutboxItem = {
    id: uuidv7(),
    tenantId: ctx.tenantId,
    districtId: ctx.districtId,
    serviceType: form.serviceType,
    text,
    voiceOpusPath: form.voiceOpusPath,
    imageWebpPath: image?.webpPath,
    phash: image?.phash,
    hazard: hazard.hazard,
    zeroDataSafety: hazard.zeroDataSafety,
    needsBoundaryReview: ctx.location?.boundaryConfidence === "low",
    createdAt: new Date().toISOString(),
  };

  await db.outbox.insert(item);                 // local SQLite/Drift
  if (hazard.zeroDataSafety) await ui.showEmergencyActions(item.serviceType);
  await scheduler.requestSync({ onlyOnWifiForMedia: true });
  await secureDeleteRawInputs(form);            // delete raw photo/audio
  return item;
}
```

---

## 7) سياسات الخصوصية والأمان
- حذف الخام بعد نجاح المعالجة.
- مفاتيح/إعدادات محلية مشفرة (SQLCipher / platform keystore).
- عدم تسجيل النص الكامل في telemetry؛ فقط مقاييس مجهولة.
- مراجعة نموذج/ترخيص قبل أي نموذج جديد (لا AGPL داخل العميل).
- اختبار تحيز/دقة ASR على عينات عامية مصرية قبل التفعيل الافتراضي.

## 8) اختبارات قبول
- صورة تحتوي وجه/لوحة: لا تمر للخارج قبل blur.
- صورة مع EXIF GPS: الناتج بدون EXIF.
- صورة مكررة: تنبيه + وسم duplicate محتمل.
- سيناريو "مياه + سلك": يظهر وضع طوارئ فورًا.
- هاتف 2GB RAM: لا crash؛ fallback يعمل.
- وضع طيران: البلاغ يُحفظ في Outbox.
