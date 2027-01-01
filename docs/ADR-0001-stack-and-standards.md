# ADR-0001: Repo Stack, Standards, and Verified Dar El-Salam Corrections

Date: 2027-01-01
Status: Accepted (supersedes conflicting drafts in Vol. 2 / automated plans)

## 1. Runtime Stack Decision
The active repository keeps its working stack instead of rewriting to Kotlin/SvelteKit/FastAPI/Valkey:
- Mobile: Flutter (Dart), offline-first SQLite queue (`OfflineQueueService.instance`), split-per-abi APK (< 25 MB target).
- Web PWA & Dashboard: React + TypeScript + Vite + MapLibre GL (lazy-loaded) + PMTiles.
- Backend / GIS: Supabase (PostgreSQL + PostGIS + RLS) + daily PMTiles builder (Python / Tippecanoe).
- Storage: Cloudflare R2 / Supabase Storage (no binaries, .pmtiles, or models in Git).

## 2. Standards Alignment
- Accessibility: **WCAG 2.2 AA** (>= 4.5:1 text contrast, >= 56dp touch targets, RTL Arabic, TalkBack/ARIA) is mandatory across all screens. WCAG AAA (>= 7:1) applies only to the optional High-Contrast mode. WCAG 3.0 is still a working draft and is NOT the compliance gate.
- Privacy & k-anonymity:
  - Target for public aggregated maps/exports: `k >= 5` (per Vol. 2 spec ??11.5).
  - Current MVP SQL/PMTiles baseline uses `k >= 3`; keep threshold centralized as a named constant so migration from 3 -> 5 is atomic.
  - No National ID collection, EXIF stripped on-device, raw media never uploaded unblurred.
- Legal Launch Gate: Egypt Personal Data Protection Law 151/2020 and Executive Regulation 816/2025 (deadline passed Nov 1, 2026). Do not collect real citizens' personal/voice data in public launch without legal sign-off; Guide + Emergency numbers mode can operate without personal data collection.

## 3. Verified Administrative & Utility Corrections (Vol. 2 ??0.3)
- Dar El-Salam District (Hayy) direct phone: **02-25272350** (126 Misr-Helwan Agricultural Rd).
  - `16528` is strictly the Unified Government Complaints System (escalation channel, WhatsApp 01555516528 / 01555525444), NOT the direct Hayy number.
- Natural Gas (dual companies in Maadi/Dar El-Salam):
  - Emergency (gas smell/leak): **129** immediately (no form, no photo).
  - Non-emergency: **Town Gas (19129)** or **Egypt Gas Maadi branch (02-25195273)** based on citizen's bill; show both cards if unknown.
- Canonical 4 sector codes (strict):
  `malaa_north`, `malaa_south`, `geziret_dar_el_salam`, `hadayek_el_maadi_dar_el_salam`.
- Ezbet Khairallah split: only **Athar El-Nabi** sheyakha belongs to Dar El-Salam; Kom Ghorab (Old Cairo) and Basatin (Basatin) are out-of-scope.
- Dar El-Salam Youth Center: conflicting sources (Cairo Gov vs Wikipedia); verify on-site before printing on campaign materials.

## 4. Migration Status Truth
- Migrations 0001-0009: previously applied on Supabase.
- Migration 0010 (`0010_seed_boundaries_and_indexes.sql`): merged in `main` (PR #18) and statically verified only; MUST be executed on Supabase staging before marking PROD.
