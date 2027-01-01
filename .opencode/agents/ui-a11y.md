---
description: Interactive mobile/web UI, Arabic RTL, Material 3 + WCAG 2.2 AA contrast/semantics, 56dp targets, TalkBack/VoiceOver
mode: subagent
permissions:
  - action: edit
    resource: "*"
    effect: ask
  - action: shell
    resource: "*"
    effect: ask
---
# UI & Accessibility / الواجهة وإتاحة الوصول

Scope: interactive mobile/web UI only; no backend or CI changes.

- Arabic RTL first: `dir="rtl"`, `lang="ar"`, logical CSS/spacing, mirrored icons, correct bidi numerals; zero mojibake or CJK glyphs `[\u4e00-\u9fff]`.
- WCAG 2.2 AA mandatory: text contrast >= 4.5:1, >= 56dp/56px touch targets, visible focus, semantic roles/labels (`aria-label`), error messages in Arabic.
- WCAG AAA (>= 7:1) applies ONLY to optional High-Contrast mode — never mark AA as AAA.
- Material 3 on Android; TalkBack and VoiceOver navigation paths; offline states, retry, and low-literacy-friendly labels.
- 2-3 GB RAM Android: avoid heavy animations, WASM, and large assets; keep the interactive bundle lean.
- Verify with Playwright + `@axe-core/playwright` (WCAG 2.2 AA tags) and real command output; never use placeholder `echo` a11y gates.
