# apps/mobile — عين الشارع (Flutter)

هيكل Flutter أساسي جاهز للبناء (بدون تنزيل Flutter SDK الثقيل داخل هذا البيئة).

## المبادئ
- Offline-first: طابور محلي SQLite (`offline_queue.dart`) ثم مزامنة عند توفر الشبكة.
- Privacy-by-design: لا اسم/رقم قومي/هاتف إلزامي، إزالة EXIF على الجهاز، تجميع k-anonymity للخريطة.
- RTL عربي افتراضي (دار السلام).
- تراخيص حزم BSD/MIT/Apache-2.0 فقط (مراجعة قبل أي إضافة).

## الهيكل
- `pubspec.yaml` — تبعيات MIT/BSD/Apache فقط.
- `lib/main.dart` — نقطة الدخول + شاشات أساسية (الرئيسية/طوارئ/دليل).
- `lib/config/dar_el_salam.dart` — النطاق والقطاعات والأرقام الرسمية.
- `lib/models/report.dart` — نموذج البلاغ المحلي (UUIDv7).
- `lib/services/offline_queue.dart` — Outbox SQLite.
- `assets/config/` — ملفات إعداد (أضف geojson/pmtiles عند البناء).

## البناء محليًا (جهاز مطور أو CI)
```bash
flutter --version   # Flutter stable 3.x
cd apps/mobile
flutter pub get
flutter analyze
flutter test
flutter build apk --release --target-platform android-arm64 --split-per-abi
# الناتج: build/app/outputs/flutter-apk/app-arm64-v8a-release.apk (استهدف < 25MB)
```

## بناء عبر GitHub Actions (مقترح)
- استخدم `subosito/flutter-action` (MIT) مع cache.
- شغّل: `pub get` → `analyze` → `test` → `build apk --split-per-abi`.
- ارفع APK كـ Artifact (لا ترفعه داخل Git).

## ملاحظات أمان
- لا تضع مفاتيح Supabase service-role في التطبيق.
- فعّل SQLCipher/RLS على المزامنة.
- افحص التراخيص قبل إضافة أي حزمة: `flutter pub deps`.
