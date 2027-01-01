---
name: RTL WCAG 2.2 & Low-End Android Perf
description: Review or implement mobile UI components for Arabic RTL layout, WCAG 2.2 accessibility, offline-first resilience, and 2-3 GB RAM Android performance.
metadata:
  opencode/autoinvoke: "true"
  version: "1.0.0"
---

## Target Device Baseline
Assume users run mid/low-end Android devices (2-3 GB RAM), unstable 3G connectivity, noisy outdoor sunlight, and Arabic-first RTL layout.

## Review & Implementation Rules
1. **Arabic RTL & Typography:**
   - Use logical directional styles (`start`/`end`, `marginStart`/`paddingEnd`) instead of hardcoded `left`/`right`.
   - Ensure icons representing direction (arrows, back buttons) mirror properly in RTL.
   - Keep body text legible (no cramped micro-fonts) and preserve proper Arabic line-height.
2. **WCAG 2.2 Essentials:**
   - Minimum touch target size: `56dp` (>= 56dp) for all interactive controls; prefer larger for primary actions.
   - Color contrast >= `4.5:1` for normal text and >= `3:1` for large text/UI icons.
   - Every icon-only button, map pin, and input must have an Arabic accessibility label.
   - Never rely on color alone to signal report status (pair with icon or text badge).
3. **Offline-First & Resilience:**
   - Every network action must handle 3 states clearly: loading, empty/offline queued, and recoverable error.
   - Form submissions must persist locally (draft/queue) before network confirmation so users never lose a street report.
   - Handle GPS timeout or denied permission gracefully with manual map pin fallback.
4. **Low-RAM Performance:**
   - Avoid unnecessary re-renders, heavy unvirtualized lists, or blocking work on the main/JS thread.
   - Keep map layers lightweight (prefer MapLibre vector tiles/PMTiles; defer heavy 3D/AI features behind opt-in flags).
   - Downscale/compress media previews before memory-heavy rendering.

## Verification
Before finishing UI work, run `biome check` on touched files and list any unverified accessibility or offline edge cases.
