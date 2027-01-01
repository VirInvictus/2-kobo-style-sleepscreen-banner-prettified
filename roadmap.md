# Roadmap

The single-file patch is in maintenance. See [spec.md](spec.md) for current behavior and [patchnotes.md](patchnotes.md) for release details.

## Shipped

- **Phases 1–2 (v2.1.0, 2026-08-27).** Added the five selectable banner styles and omitted the highlight block when no eligible quote is available.
- **Phase 3 (v2.3.0, 2026-12-22).** Added Card color and a live preview.
- **Maintenance (v2.3.1, 2027-01-01).** Corrected Night Mode colors and preview dismissal, and bounded card text to the available space.
- **Menu refinements (v2.4.0, 2027-01-01).** Showed active settings inline and added optional horizontal card alignment.

## Testing

`test/harness.lua` exercises the menu, preview, and sleep rendering through stubs that mirror KOReader widget behavior. Run `lua test/harness.lua` and `luajit test/harness.lua`. CI runs the same harness under Lua 5.4 and LuaJIT on every push.

## Open Verification

- [ ] **On-device visual pass.** Inspect all five banner styles on a real Kindle running KOReader, across sleep, wake, and preview.

## History

- **2026-09-14 audit (shipped in v2.1.4):** all ranked findings (`strikeout` drawer key fix, no-`lastfile` guard, style reset entry, alphabetical font pickers, stale-font fallback chain, RNG seeding, prose dash cleanup, and dual-Lua CI) were resolved and recorded in [patchnotes.md](patchnotes.md).
