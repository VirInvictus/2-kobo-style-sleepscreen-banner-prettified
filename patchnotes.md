# Patch Notes

## v2.4.0 (2027-01-01): Show active banner settings and add card alignment
*   **Active settings.** Message style and Card color show their current selections in Banner style. The reset entries show the configured defaults, and a selected font with a duplicate filename keeps its folder label.
*   **Card alignment.** Choose Left, Center, or Right for the card over the cover. Left is the default, and Full width always spans the screen. Sleep and preview use the same selection.

## v2.3.1 (2027-01-01): Fix banner colors, preview dismissal, and layout bounds
*   **Card color.** Light, Dark, and Follow KOReader night mode now display as selected. Default still uses KOReader's usual Night Mode inversion of the file-configured colors.
*   **Preview banner.** Tap or press a key to dismiss a preview even if real sleep uses an exit gesture. If a cover exclusion hides the message, the menu stays open and the preview explains where to check the setting.
*   **Card bounds.** Multiline blocks share their height budget. When space is tight, the card can omit the footer or highlight. If the card cannot fit, KOReader shows the stock banner.
*   **Highlight text and fonts.** Footer substitutions preserve token-like metadata and handle empty fields. Each book's first highlight draw can pick any eligible quote. Invalid font sizes use their defaults, and menu strings use KOReader's gettext.
*   **Tests and docs.** Shared the preview and sleep prerequisites and shadow calculations, covered the live reader and disabled options, and updated the setup instructions and roadmap.

## v2.3.0 (2026-12-22): Add live banner preview and dark-card night-mode polarity
*   **New: live Preview banner action.** Added **Preview banner** under **Gear → Screen → Sleep screen → Banner style** so you can inspect style, color, and font changes over your book cover on demand without suspending the device (tap or press any key to dismiss). If a Sleep screen prerequisite (Wallpaper type, Sleep screen message, or Banner container) is off, the menu stays open and shows an `InfoMessage` naming the missing setting(s).
*   **New: Card color and KOReader Night Mode support.** Added **Card color** under **Banner style** (`Default (from the config file)`, `Light`, `Dark`, and `Follow KOReader night mode`), saved in `screensaver_banner_theme` and applied immediately on the next sleep or preview without a restart. Dark cards flip fill, primary text, footer accent gray, border polarity (preserving contrasting borders in `outlined`), and drop shadow contrast (`COLOR_GRAY_9`).

## v2.2.0 (2026-12-22): Move Banner style into Sleep screen and polish font picker and margins
*   **Moved: Banner style now lives under Gear → Screen → Sleep screen.** In both Reader and File Manager, **Banner style** is now placed right after **Sleep screen message** (with a separator above Reader's "Do not show this book cover on sleep screen" toggle) instead of at the bottom of the top-level Settings tab. Menu injection now post-hooks `setUpdateItemTable` and looks up the live `"screensaver"` node via `MenuSorter:findById`, removing all menu-order table mutations and degrading cleanly if `"screensaver"` is disabled or absent.
*   **Improved: font picker disambiguation and defensive defaults.** Font discovery now calls `FontList:getFontList()` when available (falling back to `FontList.fontlist`), duplicate font basenames across directories now display `parent/filename` in the picker while unique fonts stay bare, and `nil` `B_SETT.max_height` / `B_SETT.shadow_gray_level` hand-edits now degrade cleanly to their built-in fallbacks instead of erroring.
*   **Improved: symmetric bottom margin and shadow-offset width budget.** The outer banner wrapper now adds a matching bottom margin span so bottom-aligned banners keep clearance above the lower bezel (`full_width` stays flush at 0 px), and horizontal width ceilings (`absolute_max` and `pill` cap padding) budget `shadow_offset` so cards with shadows never clip past the right edge even when `shadow_offset > margin`.
*   **Docs: synced menu paths and KOReader invariants.** Updated `README.md`, `spec.md`, `roadmap.md`, and `AGENTS.md` to document the **Gear → Screen → Sleep screen → Banner style** menu location and verified KOReader contracts (`DocSettings:flush()`, unfiltered `annotations`, live `Screen` dimensions, and `TextWidget` single-line / non-nil `face` rules).

## v2.1.6 (2026-12-22): Decompose show(), cut dead style flags, and prune stale records
*   **Internal refactor: `UIManager:show` decomposed into focused helpers.** Pass-through guards (`shouldInterceptScreensaver`), sidecar resolution (`resolveSidecar`), dimensions (`resolveDimensions`), font loading (`resolveFonts`), highlight selection (`selectHighlight`), highlight widget assembly (`buildHighlightWidget`), card wrapping (`wrapInStyledCard`), and palette calculation (`resolveCardColors`) now take explicit parameters. Module-level `Sidecar` and `ui_instance` upvalues have been removed so closed reader/file-manager instances are not pinned in memory after wake.
*   **Cleanup: dead v2.1.0 style flags and unused harness stubs removed.** Dropped the always-true `style.frame` flag, the unread `style.cap_padding` flag, and the redundant load-time `shadow_enabled` capture in `STYLE_DEFS` (`style.shadow` is now a static capability boolean combined once with `B_SETT.shadow_enabled`). Removed unused `inputcontainer`/`widgetcontainer` stubs in `test/harness.lua` and added delegation assertions on `readermenu_calls` and `fm_calls` (117 checks).
*   **Docs cleanup: pruned stale internal records.** Removed `project.done` and pre-implementation `RESEARCH_STYLES.md` from the repository root (preserved in git history), collapsed the completed 2026-09-14 audit log in `roadmap.md` to a concise summary pointing to `patchnotes.md` (dropping dead `audit-final/` and retired `CLAUDE.md` pointers), and kept the on-device visual pass as an open checklist item.

## v2.1.5 (2026-12-22): Fix sidecar writes, footer attribution, font fallbacks, and layout bugs
*   **Fixed: sleep screen no longer writes or purges sidecar metadata.** `UIManager:show` previously called `Sidecar:flush()` on every suspend, churning flash storage, rotating `.old` backups, and risking orphan `.sdr` directories for empty or unopened `lastfile` paths. Displaying the sleep banner is now strictly read-only, prefers the live `ui_instance.doc_settings` when the current book is open in Reader, and skips `BookList.getDocSettings` when `lastfile` is empty or unopened.
*   **Fixed: highlight footer attribution now matches the displayed quote.** `parseFooterText` previously indexed the unfiltered `annotations` list with the filtered `highlights_list` index, pulling date, time, page, and chapter from earlier bookmarks or excluded highlight styles. It now reads the selected highlight table directly, validates calendar dates without `os.time` / `LC_TIME` fragility, and falls back cleanly to `"N/A"` when a date is invalid or a month translation is empty.
*   **Fixed: Outlined style renders a visible 5 px border under default settings.** When `B_SETT.border_color` matches `B_SETT.background` (white on white by default, or black on black), `outlined` now automatically picks the contrasting border color while leaving `B_SETT` and the other four styles unchanged.
*   **Fixed: banner sizing follows live screen dimensions.** `Screen:getWidth()` and `Screen:getHeight()` are now queried on every intercepted sleep-screen draw instead of cached at patch load, so portrait/landscape rotation and window resizes keep `full_width`, `pill`, and width caps accurate.
*   **Fixed: short multiline titles and highlights preserve line breaks.** `buildTextField` now upgrades strings containing `\n` to `TextBoxWidget` instead of handing them to single-line `TextWidget`, and footer long-word width expansion measures the full attribution prefix including its trailing space.
*   **Fixed: missing NotoSerif fallbacks end at `cfont` instead of `nil`.** `getFontFace` now falls back to `"cfont"` when menu, config, and role fallback fonts all fail to load, and `resolveFontPath` recognizes all seven KOReader font extensions (`ttf`, `ttc`, `cff`, `otf`, `otc`, `woff`, `woff2`) case-insensitively.
*   For developers: `test/harness.lua` stubs now assert non-nil `TextWidget`/`TextBoxWidget` faces, enforce known aliases/paths in `ui/font`, track `sidecar:flush()` calls, mirror `util.splitToArray` empty-segment handling, and expand coverage to 111 checks across Lua 5.4 and LuaJIT. Publishing `v2.1.5` also restores GitHub `Latest` to the newest shipped release.

## v2.1.4
*   **Fixed: strikeout highlights could never be allowed.** The highlight style filter keyed `strikethrough`, but KOReader's drawer is `strikeout` (verified against the v2026.07.2 device sources), so the key never matched anything: strikeout highlights were always excluded and setting it true did nothing. The key now uses the real drawer name, still off by default, so nothing changes until you opt in.
*   **Fixed: sleeping with no book no longer crashes.** Sleeping from the file manager, or before any book was opened, has no `lastfile`, and KOReader's `DocSettings:open(nil)` is a hard error (verified against the device sources). The banner now draws with just the title and stats lines; the highlight section simply stays off.
*   **New: the Message style pick can be undone.** A "Default (from the config file)" entry now sits at the top of Message style, mirroring the font roles' reset; it clears the menu pick so the `style` set in `B_SETT` takes over again.
*   **New: font pickers list fonts alphabetically** instead of in filesystem order, so big font collections are actually browsable.
*   **Fixed: a removed menu font pick no longer skips the config default.** If a font picked in the menu later vanished from the device, resolution jumped straight to the stock alias (`cfont`); it now tries the still-valid `B_SETT` config name first.
*   **The random highlight pick is seeded.** Unseeded, LuaJIT repeats the same "random" sequence after every reboot; the patch now seeds the RNG once at load.
*   **Text polish**: the Pill style's picker help text reads with a colon instead of an em-dash.
*   For developers: CI now runs the harness under both Lua 5.4 and LuaJIT on every push. The wallpaper-enum guard was verified against the device sources and is correct as-is (`document_cover` is KOReader's "custom image or cover"; the old `image_file` value was migrated away upstream in 2024-04); only README wording was aligned. Internal: consistent `Sidecar` guarding in the footer parser, the UI instance kept in a patch local instead of on the UIManager singleton, corrected comments. Harness grown to 70 checks.

## v2.1.3
*   **Fixed: crash when a substituted value contains a `%`.** If the footer template pulls in the chapter, author or title tokens (`%C`, `%A`, `%T`) and that metadata holds a literal percent sign ("The 100% Solution"), the footer's text substitution errored out and took the sleep-screen draw down with it. Substitution values are now inserted literally instead of being read as gsub replacement strings.

## v2.1.2
*   **Pill**: the ends now get extra side padding (up to the cap radius, as far as the screen allows) so the text sits on the straight section of the lozenge and is always fully backed, never spilling onto the curves.
*   **Bracketed redesigned into "Flat box"**: the rules-on-the-cover look is gone. It's now a plain solid backing behind the text (no border, no rounded corners, no shadow) so author names and quotes stay readable (settings id unchanged).
*   **Outlined**: border thickened 3 px → 5 px.

## v2.1.1
*   **Fixed: missing "Banner style" menu entry.** KOReader's MenuSorter drops any top-level item that isn't listed in its order tables; the entry is now registered there before the menu is assembled, the same way the ui-font patch does it.
*   **Banner fonts are now menu-selectable** under Banner style → Fonts (title / stats / highlight / footer), picked from every font file KOReader can see, rendered in their own font in the picker, with a per-role "back to config default" entry. No more hard-coded font filenames.
*   **Font finder fixed**: resolution now matches by file name against everything KOReader discovered (any subdirectory of `koreader/fonts/`), so collection layouts like `relaxed-core-fonts/Libron_R-Bold.ttf` resolve properly; unresolvable fonts fall back to the KOReader UI font instead of erroring.
*   Default font filenames updated to the ebook-fonts collection's real names (`Libron_R-Bold.ttf`, `Libron_R-Italic.ttf`, `Libron_R-Regular.ttf`).


## v2.1.0
*   **Selectable banner styles**: new `style` default in `B_SETT` plus a "Banner style" radio picker injected into Settings → Screen → Sleep screen. Five looks: floating card (as before), pill, full-width, outlined, and bracketed. The menu choice is saved in KOReader's settings and applies from the next sleep, no restart.
*   **No highlight, no section**: when a book has no eligible highlights (or the parser comes up empty), the highlight block (accent line, quote and footer) is skipped entirely instead of rendering an empty accent line with a blank space next to it.

## v2.0.3
*   **Dynamic Banner Expansion**: Added a dynamic width calculator that checks the length of the longest word in the title, stats, highlight, and footer. If a single word (like "Conversations") exceeds the configured default card width, the card will stretch up to the screen's edge to accommodate it rather than wrapping and breaking the word mid-way.

## v2.0.2
*   Crash guard when `uiman:show()` is called without a widget.

## v2.0.1 and older
*   Initial KOReader kobo-style lockscreen banner implementations and subsequent fixes.
