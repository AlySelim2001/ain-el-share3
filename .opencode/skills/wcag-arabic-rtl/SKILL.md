---
name: wcag-arabic-rtl
description: Audit and enforce WCAG 2.2 AA/AAA Arabic RTL accessibility for older adults, low-literacy residents, blind users, and low-end Android phones (2-3GB RAM).
---
# Arabic RTL & Inclusive Accessibility Gate
- Require `dir="rtl"`, clear Arabic typography, strong color contrast (`>= 4.5:1`), and touch targets `>= 48x48px`.
- Every icon-only control must include a clear Arabic `aria-label` (or visible label paired with the icon).
- Maintain adaptive modes persisted in `localStorage`: standard, simplified (max 3 taps), high-contrast, and 200% font scale.
- Wire `Web Speech API` (`speechSynthesis` / `SpeechRecognition`) with honest Arabic fallbacks when unsupported.
- Never leave dead buttons or silent mocks ??? mark unimplemented features clearly as ????????????????.
- Validate bundle budgets (`apps/pwa/dist` lightweight for 2-3GB RAM) and add Playwright + `@axe-core/playwright` checks in CI (not placeholder `echo`).
