# Roadmap

This roadmap tracks the development phases for turning the static user patch into a fully customizable KOReader plugin (or an advanced patch with interactive settings).

## Phase 1: Dynamic Settings & Styles ✅ (shipped in v2.1.0)
*Context: Based on architectural research, the patch currently hardcodes a single "Floating Card" layout. We can expand this into multiple selectable styles by hooking into KOReader's menu system.*

- [x] **Menu Integration:** Hook into the settings menu (v2.1.1: top-level Settings tab; v2.2.0: moved into **Gear → Screen → Sleep screen → Banner style** right after **Sleep screen message**).
  - *Implemented:* the patch post-hooks `setUpdateItemTable` on `ReaderMenu` and `FileManagerMenu` and locates the live `screensaver` node via `MenuSorter:findById(self.tab_item_table, "screensaver")`, inserting **Banner style** without mutating menu order tables or matching translated labels. (KOReader loads plugin files with `dofile`, so monkey-patching the plugin module itself is unreliable; the menu modules are `require`-loaded core modules, so patching them sticks.)
- [x] **Style Switcher UI:** **Gear → Screen → Sleep screen → Banner style → Message style**, radio-style picker for the five looks, persisted in `G_reader_settings` (`screensaver_banner_style`). Applies from the next sleep, no restart. Falls back to `B_SETT.style` when no menu choice has been made. (Bonus, v2.1.1: per-role **font pickers** under Banner style → Fonts.)
- [x] **Implement 'Floating Card' Style:** Default. Behaviour unchanged from v2.0.3.
- [x] **Implement 'Pill / Badge' Style:** Radius computed from the assembled card's height (`radius = height / 2`); the drop shadow follows the same radius.
- [x] **Implement 'Full-Width' Style:** Card stretched to `screen_w` via a `LeftContainer`, zero margins, square corners, no shadow; text uses all the width the chrome leaves over (`max_width_hl_*` percentages don't apply in this style).
- [x] **Implement 'Outlined' Style:** User background and corner radius kept, thick 5 px border, drop shadow removed. *(Corrected 2026-09-13: the box said 3 px; v2.1.0 thickened the border to 5 px and the code ships 5.)*
- [x] **Implement 'Bracketed' Style:** shipped in v2.1.0 as typographic rules above/below the text; redesigned in v2.1.2 as **"Flat box"** (menu label): a plain solid backing behind the text, no border, corners or shadow, which reads far better over real covers. Settings id unchanged.

## Phase 2: Robust Highlight Handling ✅ (shipped in v2.1.0)
*Context: Refining the aesthetic behavior when edge cases in book metadata or reading history occur.*

- [x] **Hide if N/A:** The highlight build is now guarded with `if highlightEnabled and random_highlight and random_highlight ~= ""`. Books with no eligible highlights (or any highlight that trims to an empty string) skip the whole section (accent line, quote, footer) instead of rendering an empty accent line with a blank space next to it.

## Phase 3: Card Color & Live Preview ✅ (shipped in v2.3.0)

- [x] **Card Color & Night Mode:** **Gear → Screen → Sleep screen → Banner style → Card color** (`Default`, `Light`, `Dark`, `Follow KOReader night mode`), persisted in `screensaver_banner_theme`, flipping card fill, text, footer, border, and dark-card drop shadow contrast at draw time without restarting KOReader.
- [x] **Live Preview Banner:** **Gear → Screen → Sleep screen → Banner style → Preview banner** renders the active banner over the cover via `Screensaver:setup()` + `Screensaver:show()` without suspending the device (tap or press any key to dismiss), or displays an actionable `InfoMessage` naming any missing Sleep screen prerequisite.

## Testing

`test/harness.lua` stubs KOReader's widget modules and exercises the patch headlessly: `MenuSorter:findById` menu injection, style and theme persistence/fallback, live preview guards, `UIManager:show` pass-through guards, per-style card assembly with layout assertions, and draw-time font resolution (155 checks). Run it under **both** Lua 5.4 and LuaJIT: `lua test/harness.lua` (CI does the same on every push).

## Open Verification

- [ ] **On-device visual pass:** deploy the current release to a real Kindle running KOReader, restart, and visually inspect all five banner styles across sleep/wake cycles.

## History

- **2026-09-14 audit (shipped in v2.1.4):** all ranked findings (`strikeout` drawer key fix, no-`lastfile` guard, style reset entry, alphabetical font pickers, stale-font fallback chain, RNG seeding, prose dash cleanup, and dual-Lua CI) were resolved and recorded in [patchnotes.md](patchnotes.md).
