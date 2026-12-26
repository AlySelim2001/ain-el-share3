# وضع إدارة الأزمات الكبرى + محرك SLA/الأولوية الزمنية + مؤشر العبء المركب للشارع (دار السلام)
**المهمة:** task_24  
**المرجع:** `00_context/master_rules.md`، `outputs/04_db_review.md`، `outputs/05_dashboard_v1.md`، `outputs/06_dashboard_v2_2027.md`، `outputs/22_h3_multitenant_gis.md`  
**النطاق:** دار السلام (القطاعات الأربعة). المبدأ: بيانات مجمّعة، لا PII، k-anonymity ≥ 3.

---

## 1) وضع إدارة الأزمات الكبرى (Crisis Broadcast Mode)

### 1.1 الهدف
عند عطل واسع (صرف صحي/كهرباء/مياه/غاز) يمنع تضخم التذاكر المكررة، ويوحّد الرسالة: ماذا يحدث؟ أين؟ ماذا أفعل الآن؟ كيف أؤكد تضرري دون كشف هويتي؟

### 1.2 شروط التفعيل التلقائي (قابلة للضبط)
يُفعّل وضع الأزمة لمرجع مكاني `g` (خلية H3-9 أو قطاع) وخدمة `s` خلال نافذة زمنية منزلقة `W = 120 دقيقة` عندما تتحقق كل الشروط:

1. **حجم البلاغات المجمّع:**
   - `reports_2h(g,s) >= 15` على مستوى H3-9 **أو** `>= 30` على مستوى القطاع.
2. **تنوع مصادر مستقل (حماية من تضخيم حساب واحد):**
   - `distinct_reporters_2h(g,s) >= 10` (وتظل العتبة العامة k≥3 للعرض؛ التفعيل يحتاج 10 لتجنب إنذار كاذب).
3. **تأكيد جودة إشارة:**
   - `trusted_signal_ratio >= 0.6` (بلاغات غير مكررة/غير مرفوضة آليًا).
4. **استمرار أو تصاعد:**
   - معدل الوصول `last_30m >= previous_30m` أو `reports_2h` يتجاوز baseline اليومي × 3.

**تفعيل يدوي:** مشرف الحي/الجهة يمكنه التفعيل عند خطر مؤكد حتى لو لم تكتمل العتبات (مثال: كسر خط غاز).

**إلغاء/تهدئة تلقائية:**
- لا بلاغات جديدة مجمعة مؤهلة لمدة 90 دقيقة، أو
- الجهة حدّثت الحالة إلى `contained/resolved` + انخفضت التأكيدات الجديدة، أو
- قرار مشرف مع سبب مُسجّل في Audit Log.

### 1.3 ماذا يحدث في التطبيق عند التفعيل
يتحول مسار البلاغ داخل النطاق إلى **بطاقة أزمة موحدة** (بدل نموذج تذكرة جديدة):
- **عنوان:** "أزمة خدمة — [صرف صحي] في [جزيرة دار السلام / نطاق مجمّع]".
- **نطاق الانقطاع:** خريطة/خلية مجمعة (H3-8/9 بعد تعميم الخصوصية) + نص نطاق عام.
- **الحالة:** مؤكدة/قيد الاحتواء/جارٍ الإصلاح/تمت المعالجة.
- **عداد "أنا متضرر أيضًا":** عدد مجمّع فقط.
- **آخر تحديث من الجهة/الحي:** وقت + إجراء متوقع.
- **إرشادات السلامة:** حسب نوع الخدمة.
- **أقرب نقاط دعم:** نقاط مياه/مساجد/مراكز خدمة عامة (بيانات أماكن عامة فقط).
- **زر الإبلاغ الجديد:** يُستبدل بـ "أضف تأكيد تضرر" (لا ينشئ تذكرة مكررة).

### 1.4 عداد "أنا متضرر أيضًا" (CRDT Counter)
- نوع العداد: **PN-Counter** (أو G-Counter للتأكيد الإيجابي فقط) مع CRDT مزامنة عبر PowerSync/ElectricSQL/Outbox.
- كل جهاز يولد `device_pseudonym` محليًا (UUID عشوائي)؛ يُخزن Salted hash على الخادم.
- مفتاح الزيادة: `H(crisis_id + device_pseudonym + day_salt)` لمنع العد المكرر دون تخزين هوية.
- الخادم يعرض فقط `affected_count_agg` (مجمّع). لا قائمة أفراد.
- حد المعدل: تأكيد واحد لكل جهاز لكل أزمة/24 ساعة (قابل للتجديد عند تغيير الحالة).
- عند Offline: الزيادة تُحفظ محليًا وتُدمج عند الاتصال (idempotent).

### 1.5 إرشادات السلامة (حسب الخدمة)
| الخدمة | إرشادات بطاقة الأزمة |
|---|---|
| صرف صحي | تجنب ملامسة المياه، أبعد الأطفال، لا تفتح بالوعات، أبلغ عن ارتفاع مياه خطير |
| كهرباء | ابتعد عن أسلاك/أعمدة مبللة، لا تلمس لوحات معدنية، اتصل 121 عند خطر |
| غاز | لا تشعل نار/كهرباء، افتح تهوية، ابتعد واتصل 129 فورًا |
| مياه | استخدم نقاط المياه القريبة، خزّن مياه الشرب بأمان |

---

## 2) مخطط حالات Crisis Mode (State Machine)

```mermaid
stateDiagram-v2
  [*] --> Monitoring
  Monitoring --> Candidate: thresholds met (2h window)
  Candidate --> Active: verified (distinct reporters + quality) OR manual activate
  Candidate --> Monitoring: false alarm / decayed
  Active --> Contained: authority update = containment started
  Contained --> Resolved: service restored + no new reports 90m
  Active --> Resolved: fast fix + manual resolve
  Resolved --> Monitoring: cooldown 6h
  Active --> Escalated: safety_risk>=4 or critical infra impact
  Escalated --> Contained: containment started
  Escalated --> Resolved: restored + verified
  Resolved --> [*]

  note right of Active
    Unified crisis card
    Stop duplicate tickets
    Enable "I'm affected" CRDT
    Show safety guidance
  end note
```

### 2.1 سلوك النظام لكل حالة
| الحالة | إنشاء تذكرة جديدة | تأكيد تضرر | الإشعار |
|---|---|---|---|
| Monitoring | عادي | غير متاح | لا |
| Candidate | عادي + تنبيه للمشرف | اختياري | داخلي |
| Active/Escalated | موقوف (يُحوّل لتأكيد) | مفعّل | بطاقة أزمة |
| Contained | موقوف إلا لبلاغ مختلف الخطر | مفعّل | تحديث حالة |
| Resolved | يعود عادي | مغلق | ملخص ما تم |

---

## 3) محرك الأولوية الزمنية الديناميكية (Time-Decay & SLA Engine)

### 3.1 المدخلات
- `H`: عدد الأسر المتأثرة (تقديري).
- `S`: مستوى خطر السلامة (1–4).
- `T_open_hours`: ساعات منذ الاستلام دون حل.
- `SLA_hours`: حد SLA حسب الخدمة/الأولوية.
- `P`: معامل قرب من حساس مكاني (0–1).
- `R`: تكرار خلال 30 يوم (0–1).
- `V`: بلاغات مجمّعة مستقلة (معززة بـ distinct reporters).

### 3.2 المعادلة (قابلة للضبط)
نحسب درجة أساس ثم نضيف زمن/حساسية:

```text
Impact(H)      = clamp(log2(1+H) / log2(1+200), 0, 1)         # 0..1
Safety(S)      = {1:0.15, 2:0.40, 3:0.70, 4:1.00}[S]
SLA_Breach     = max(0, (T_open_hours - SLA_hours) / SLA_hours) # 0 عندما ضمن SLA
TimeDecay      = 1 - exp(-0.35 * SLA_Breach)                  # 0..~1
Proximity(P)   = clamp(P, 0, 1)
Repeat(R)      = clamp(R, 0, 1)
Volume(V)      = clamp(log2(1+V) / log2(1+50), 0, 1)

PriorityScore =
  100 * (
    0.28*Impact(H) +
    0.30*Safety(S) +
    0.18*TimeDecay +
    0.10*Proximity(P) +
    0.08*Repeat(R) +
    0.06*Volume(V)
  )

# Hard override
if S == 4 and (gas_leak OR electric_water_hazard): PriorityScore = max(PriorityScore, 95)
```

**تصنيف:**
- `Urgent` (عاجل): >= 70 أو Override خطر داهم.
- `Medium` (متوسط): 40–69.
- `Low` (منخفض): < 40.

### 3.3 معاملات القرب المكاني P (افتراضية)
| حساس | وزن |
|---|---:|
| مدرسة/حضانة | 0.25 |
| مستشفى/وحدة صحة | 0.30 |
| محطة مترو/مدخل كثيف | 0.15 |
| سوق (مثل سوق الملاءة) | 0.20 |
| دار عبادة/مسنّين | 0.10 |

`P = min(1, sum(weights within 250m))` باستخدام بيانات OSM/مرجعية عامة فقط.

### 3.4 مثال تطبيقي (دار السلام)
**السيناريو:** طفح صرف صحي في الملاءة جنوب شارع الفيوم قرب سوق الملاءة، 120 أسرة متأثرة، خطر سلامة 3، مفتوح منذ 30 ساعة، SLA = 24 ساعة، قرب سوق+مدرسة (P=0.45)، تكرار متوسط (R=0.6)، 18 بلاغًا مجمعًا مستقلًا.

```text
Impact = log2(121)/log2(201)=6.919/7.651 = 0.904
Safety = 0.70
SLA_Breach = (30-24)/24 = 0.25
TimeDecay = 1-exp(-0.35*0.25)=1-exp(-0.0875)=0.0838
Proximity = 0.45
Repeat = 0.6
Volume = log2(19)/log2(51)=4.248/5.672 = 0.749

PriorityScore = 100*(0.28*0.904 + 0.30*0.70 + 0.18*0.0838 + 0.10*0.45 + 0.08*0.6 + 0.06*0.749)
              = 100*(0.2531 + 0.2100 + 0.0151 + 0.0450 + 0.0480 + 0.0449)
              = 100*(0.6161) = 61.6  => متوسط/حد مرتفع

بعد 48 ساعة دون حل (SLA_Breach=1.0, TimeDecay=0.295):
PriorityScore = 100*(0.2531 + 0.2100 + 0.0531 + 0.0450 + 0.0480 + 0.0449) = 65.4

لو ارتفع الخطر إلى 4 (مياه صرف قرب كهرباء/مدرسة):
Safety=1.0 => 100*(0.2531 + 0.3000 + 0.0531 + 0.0450 + 0.0480 + 0.0449)=74.4 => عاجل (+ override إن خطر مركب).
```

**فائدة المحرك:** نفس المشكلة تتصاعد تلقائيًا مع الوقت وتجاوز SLA دون تدخل يدوي.

---

## 4) مؤشر العبء المركب للشارع (Composite Street Stress Index — CSSI 0..100)

### 4.1 الهدف
ترتيب الشوارع الأكثر احتياجًا للتدخل الوقائي بشكل عادل شهريًا، دون اتهام جهة.

### 4.2 مكونات المؤشر
كل مكون يُطبّع 0..1 داخل الحي:
- `U`: تكرار أعطال المرافق الأربعة (كهرباء/مياه/صرف/غاز) — وزن 40%.
- `M`: عوائق الحركة/الوصول (حفر، إغلاقات، تراكم مياه) — وزن 20%.
- `D`: كثافة سكانية/تعرض (تقدير سكان/أسر بالشارع) — وزن 15%.
- `O`: زمن بقاء مفتوح (SLA breach hours) — وزن 15%.
- `V`: حساسية مكانية (مدارس/مستشفيات/سوق/مترو) — وزن 10%.

```text
CSSI = 100 * (0.40*U + 0.20*M + 0.15*D + 0.15*O + 0.10*V)

U = clamp(0.35*sewage_norm + 0.25*water_norm + 0.25*electric_norm + 0.15*gas_norm,0,1)
```

**تصنيف:** 0–39 منخفض، 40–69 متوسط، 70–100 مرتفع (أولوية تدخل وقائي).

### 4.3 مثال دار السلام (شهري)
شارع في الملاءة الجنوبية قرب سوق الملاءة:
- `U=0.78` (تكرار صرف/مياه مرتفع)، `M=0.55`، `D=0.80`، `O=0.60`، `V=0.70`
- `CSSI = 100*(0.40*0.78 + 0.20*0.55 + 0.15*0.80 + 0.15*0.60 + 0.10*0.70)`
- `CSSI = 100*(0.312 + 0.110 + 0.120 + 0.090 + 0.070)=70.2` => مرتفع (وقائي).

### 4.4 تعريف SQL/View (PostgreSQL)

```sql
CREATE OR REPLACE VIEW v_street_stress_monthly AS
WITH base AS (
  SELECT
    r.tenant_id, r.district_id, r.street_id,
    date_trunc('month', r.created_at) AS month_bucket,
    COUNT(*) FILTER (WHERE r.service_type='sewage')::float AS sewage_cnt,
    COUNT(*) FILTER (WHERE r.service_type='water')::float AS water_cnt,
    COUNT(*) FILTER (WHERE r.service_type='electricity')::float AS electric_cnt,
    COUNT(*) FILTER (WHERE r.service_type='gas')::float AS gas_cnt,
    COUNT(*) FILTER (WHERE r.category='mobility')::float AS mobility_cnt,
    AVG(GREATEST(0, EXTRACT(EPOCH FROM (COALESCE(r.resolved_at, now()) - r.created_at))/3600 - r.sla_hours))::float AS avg_breach_hours,
    COUNT(DISTINCT r.reporter_pseudonym)::int AS reporters
  FROM reports r
  WHERE r.duplicate_of_report_id IS NULL
    AND r.needs_boundary_review = false
  GROUP BY 1,2,3,4
),
norm AS (
  SELECT *,
    MAX(sewage_cnt) OVER (PARTITION BY tenant_id,district_id,month_bucket) AS max_sewage,
    MAX(water_cnt) OVER (PARTITION BY tenant_id,district_id,month_bucket) AS max_water,
    MAX(electric_cnt) OVER (PARTITION BY tenant_id,district_id,month_bucket) AS max_electric,
    MAX(gas_cnt) OVER (PARTITION BY tenant_id,district_id,month_bucket) AS max_gas,
    MAX(mobility_cnt) OVER (PARTITION BY tenant_id,district_id,month_bucket) AS max_mobility,
    MAX(avg_breach_hours) OVER (PARTITION BY tenant_id,district_id,month_bucket) AS max_breach
  FROM base
),
scored AS (
  SELECT
    n.*,
    COALESCE(s.population_weight,0.5) AS D,
    COALESCE(s.sensitivity_weight,0.3) AS V,
    (0.35*COALESCE(sewage_cnt/NULLIF(max_sewage,0),0)
    +0.25*COALESCE(water_cnt/NULLIF(max_water,0),0)
    +0.25*COALESCE(electric_cnt/NULLIF(max_electric,0),0)
    +0.15*COALESCE(gas_cnt/NULLIF(max_gas,0),0)) AS U,
    COALESCE(mobility_cnt/NULLIF(max_mobility,0),0) AS M,
    COALESCE(avg_breach_hours/NULLIF(max_breach,0),0) AS O
  FROM norm n
  LEFT JOIN street_profiles s ON s.street_id = n.street_id
)
SELECT
  tenant_id, district_id, street_id, month_bucket,
  ROUND((100*(0.40*U + 0.20*M + 0.15*D + 0.15*O + 0.10*V))::numeric,2) AS cssi,
  CASE
    WHEN 100*(0.40*U + 0.20*M + 0.15*D + 0.15*O + 0.10*V) >= 70 THEN 'high'
    WHEN 100*(0.40*U + 0.20*M + 0.15*D + 0.15*O + 0.10*V) >= 40 THEN 'medium'
    ELSE 'low'
  END AS stress_level,
  reporters
FROM scored
WHERE reporters >= 3; -- k-anonymity guard
```

---

## 5) جسر الشريحة غير الذكية (Zero-Smartphone Bridge)

### 5.1 الفكرة
"سفير الحارة" (متطوع/كشك محلي موثوق) يستقبل بلاغات/تأكيدات تضرر من أصحاب الهواتف العادية عبر SMS/USSD/Telegram Bot خفيف، ثم يُسجلها دون كشف هوية الشخص.

### 5.2 قنوات
| قناة | الاستخدام | لماذا |
|---|---|---|
| **Telegram Bot خفيف** | لسفير الحارة/هواتف ذكية بسيطة | مجاني، سريع، أزرار |
| **SMS/WhatsApp message gateway** | تأكيد تضرر بكلمة مفتاحية | يعمل على هواتف بسيطة عبر وسيط |
| **USSD/رمز قصير (مستقبلي)** | عند توفر مشغل/جهة | بدون إنترنت |
| **مكالمة صوتية/ورقة** | fallback كامل | شامل |

### 5.3 التدفق المبسط
1. المواطن يتصل/يرسل رسالة لسفير الحارة: "صرف صحي - الملاءة جنوب - شارع كذا".
2. السفير يفتح بوت Telegram: `/crisis` → يختار القطاع → الخدمة → "تأكيد تضرر".
3. البوت يرد برمز تتبع مجهول `DS-CR-2041` وبنص إرشاد سلامة.
4. عند التحديث: السفير يستعلم `/status DS-CR-2041` ويبلغ المواطن شفهيًا.
5. لا يُحفظ رقم هاتف المواطن في سجل البلاغ العام؛ إن حُفظ مؤقتًا للرد، يكون مشفرًا ومُحذفًا بعد الإغلاق.

### 5.4 قالب رسائل
- SMS وارد: `DS SEWAGE MALAA_SOUTH` 
- رد آلي: "تم تسجيل تأكيد تضرر صرف صحي - الملاءة جنوب. رقم المتابعة DS-CR-2041. للسلامة: ابتعد عن مياه الصرف. للتحديث أرسل: DS STATUS 2041"

### 5.5 ضوابط
- حد معدل لمنع السبام.
- رمز السفير بصلاحية محدودة (RBAC).
- كل إدخال يمر بنفس مسار الخصوصية/التجميع.
- لا نشر أرقام المواطنين في التقارير.

---

## 6) تجربة المستخدم أثناء الأزمة (UX)
- **إشعار/شريط أحمر هادئ:** "يوجد تحديث مهم لخدمة الصرف الصحي في نطاقك المجمع".
- **بطاقة واحدة:** الحالة، النطاق، آخر تحديث، عدد المتضررين (مجمّع)، زر "أنا متضرر أيضًا"، زر "إرشادات السلامة"، زر "اتصال طوارئ".
- **إيقاف نموذج البلاغ المكرر:** يظهر نص: "وصلتنا بلاغات كافية عن نفس الأزمة. تأكيدك يساعدنا نعرف حجم الأثر."
- **إتاحة:** نص كبير، قراءة صوتية، تباين عالٍ، RTL، يعمل أوفلاين ويُزامن التأكيد لاحقًا.
- **شفافية:** "آخر تحديث 06:40 م — الجهة: جاري السحب والشفط. التقدير التالي: 09:00 م".
- **إغلاق الحلقة:** عند الحل تصل بطاقة "تمت المعالجة" + سؤال مجمع "هل عاد الوضع طبيعي؟" (نعم/لا) بدون كشف هوية.
