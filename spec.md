# Spec: Kobo-style Sleepscreen Banner (Prettified)

Status: implemented through **v2.3.0**. Reference device: jailbroken Kindle
PaperWhite 6, KOReader v2026.07.2 (device-source verifications dated
2026-09-14 are against this tree).

## 1. Trigger conditions

`UIManager:show` is intercepted; the banner is restyled only when ALL hold:

- widget name == `"ScreenSaver"`
- `screensaver_show_message` true, `screensaver_message_container` == `"banner"`
- `screensaver_type` ∈ {`cover`, `document_cover`, `random_image`}
  (verified against the v2026.07.2 sources: `document_cover` is the
  "custom image or cover" menu item; the legacy `image_file` value has
  been migrated to `document_cover` upstream since 2024-04)
- the banner container exposes the stock TextBoxWidget layout

Everything else passes through untouched.

## 2. Settings

`B_SETT` / `HL_SETT` (file) are defaults; `G_reader_settings` are runtime
overrides set from the menu and win.

| G_reader_settings key                | values                                      | fallback                     |
|--------------------------------------|---------------------------------------------|------------------------------|
| `screensaver_banner_style`           | `floating_card` `pill` `full_width` `outlined` `bracketed` | `B_SETT.style`, then `floating_card` |
| `screensaver_banner_theme`           | `light` `dark` `night_mode`                 | `B_SETT.background` / `B_SETT.border_color` |
| `screensaver_banner_title_font`      | full font path                              | `B_SETT.title_fontFace`      |
| `screensaver_banner_stats_font`      | full font path                              | `B_SETT.stats_fontFace`      |
| `screensaver_banner_highlight_font`  | full font path                              | `HL_SETT.highlight_fontFace` |
| `screensaver_banner_footer_font`     | full font path                              | `HL_SETT.hl_footer_fontFace` |

Font resolution per role, candidates tried in turn: persisted menu path,
config name resolved by basename against `FontList:getFontList()`
(falling back to `FontList.fontlist`), then the role's stock fallback
(title/stats: the `cfont` alias; footer/highlight:
`NotoSerif-Regular.ttf` / `NotoSerif-Italic.ttf`). A candidate that fails
to load falls through to the next; a face that fails everywhere ends at
the KOReader UI font face (`cfont`). Missing font filenames across all
seven KOReader extensions (`ttf`, `ttc`, `cff`, `otf`, `otc`, `woff`,
`woff2`, case-insensitive) resolve to `nil` instead of being passed
through as aliases.

## 3. Styles

| id            | border  | corners       | shadow           | side margins | notes |
|---------------|---------|---------------|------------------|--------------|-------|
| `floating_card` | `B_SETT` | `B_SETT.radius` | offset, same radius | yes | classic look, default |
| `pill`          | `B_SETT` | height/2       | offset, same radius | yes | side padding grows to the cap radius (screen-limited) so text never sits on a curve |
| `full_width`    | `B_SETT` | 0             | off               | none         | card spans `screen_w` via LeftContainer; `max_width_*` ignored |
| `outlined`      | 5 px    | `B_SETT.radius` | off             | yes          | ghost card; enforces a contrasting border color when `B_SETT.border_color == B_SETT.background` |
| `bracketed`     | 0       | 0             | off               | yes          | menu label **"Flat box"**: bare solid backing; id kept from v2.1.0 for settings compatibility |

## 4. Settings menu

- **Gear → Screen → Sleep screen → Banner style** (reader + file browser),
  registered by post-hooking `setUpdateItemTable` on `ReaderMenu` /
  `FileManagerMenu` and locating the live `screensaver` node via
  `MenuSorter:findById(self.tab_item_table, "screensaver")` (locale-independent,
  zero order-table mutation, safe no-op if `screensaver` is disabled or absent).
- Inserted right after **Sleep screen message** (index 3), with a trailing
  separator when Reader's `Do not show this book cover on sleep screen` toggle
  follows.
- Submenu: **Message style** (a "Default (from the config file)" reset
  item + the 5 radio items) + **Card color** (`Default`, `Light`, `Dark`,
  `Follow KOReader night mode`) + **Fonts** (4 role pickers, listed
  alphabetically by label; duplicate basenames disambiguated as
  `parent/filename`) + **Preview banner** (non-suspending live preview via
  `Screensaver:setup()` + `Screensaver:show()`, or an actionable
  `InfoMessage` naming any missing Sleep screen prerequisite).
- Each font picker lists "Default (from the config file)" plus every path
  from `FontList:getFontList()`, rendered in its own font.
- Picks persist to `G_reader_settings` and apply from the next sleep or
  live preview.

## 5. Highlight behavior

- Eligible annotations: drawer in `HL_SETT.allowed_hl_styles` AND
  non-empty trimmed text. Drawer names are KOReader's real ones
  (`lighten`, `underscore`, `strikeout`, `invert`; verified against the
  v2026.07.2 sources).
- With no valid `lastfile` (`nil`, `""`, or unopened per `BookList.hasBookBeenOpened`),
  the sidecar is skipped entirely and the highlight section stays off;
  `DocSettings:open(nil)` is a hard error on device.
- Sidecar access during sleep-screen rendering is strictly read-only
  (never calls `:flush()`), preferring live `ui_instance.doc_settings`
  when the active `ReaderUI` document matches `lastfile`.
- If none survive, the entire highlight section (accent rule, quote,
  footer) is skipped.
- The shown highlight is randomized but never repeats back-to-back, and
  footer attribution reads metadata directly from the selected highlight.

## 6. Compatibility

- Needs `MenuSorter:findById` (KOReader ≈2024.07+); older installs or
  configs where `"screensaver"` is disabled degrade cleanly to
  file-configured defaults with no menu entry.
- Widget contracts relied upon: `FrameContainer` positional child (`self[1]`),
  per-side padding honored by `getSize`/`paintTo`, `LineWidget` dimen-driven
  rules, `CustomPositionContainer.horizontal_position` ∈ [0,1],
  `TextWidget`/`TextBoxWidget` non-nil `face` requirement (`self.face.ftsize`
  crashes on `nil`), and `TextWidget` being strictly single-line (multiline
  strings containing `\n` require `TextBoxWidget`).
- Layout margins: outer `VerticalGroup` carries symmetric top and bottom
  `dimen.margin` spans (0 for `full_width`), and horizontal width limits
  (`absolute_max`, `pill` `max_pad_x`) budget `shadow_offset` when a shadow
  is enabled so cards never clip past `screen_w`.
- Preview relies on core `ui/screensaver` (`setup()`/`show()`, dismissed on
  tap or keypress via `ScreenSaverWidget:onCloseWidget` ->
  `Screensaver:cleanup()`, without hardware suspend) and
  `ui/widget/infomessage` for prerequisite guidance.

## 7. Testing contract

- `test/harness.lua` green on Lua 5.4 **and** LuaJIT before any deploy.
- Stub widgets must mirror device semantics (positional child, per-side
  padding, size aggregation); when in doubt, read the device's sources
  under `/mnt/us/koreader/frontend/` rather than assuming.
