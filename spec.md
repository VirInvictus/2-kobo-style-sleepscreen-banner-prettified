# Spec: Kobo-style Sleepscreen Banner (Prettified)

Status: implemented through **v2.4.0**. Reference device: jailbroken Kindle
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
The stock banner also stays in place when the styled card cannot fit
its padding, border, margins, shadow, and at least one line of content.

## 2. Settings

`B_SETT` / `HL_SETT` (file) are defaults; `G_reader_settings` are runtime
overrides set from the menu and win.

| G_reader_settings key                | values                                      | fallback                     |
|--------------------------------------|---------------------------------------------|------------------------------|
| `screensaver_banner_style`           | `floating_card` `pill` `full_width` `outlined` `bracketed` | `B_SETT.style`, then `floating_card` |
| `screensaver_banner_theme`           | `light` `dark` `night_mode`                 | `B_SETT.background` / `B_SETT.border_color` |
| `screensaver_banner_align`           | `left` `center` `right`                      | `left`                            |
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
Missing or nonpositive configured sizes use the defaults for their roles.

## 3. Styles

| id            | border  | corners       | shadow           | side margins | notes |
|---------------|---------|---------------|------------------|--------------|-------|
| `floating_card` | `B_SETT` | `B_SETT.corner_radius` | offset, same radius | yes | classic look, default |
| `pill`          | `B_SETT` | height/2       | offset, same radius | yes | side padding grows to the cap radius (screen-limited) so text never sits on a curve |
| `full_width`    | `B_SETT` | 0             | off               | none         | card spans `screen_w` via LeftContainer; `max_width_*` ignored |
| `outlined`      | 5 px    | `B_SETT.corner_radius` | off             | yes          | ghost card; enforces a contrasting border color when `B_SETT.border_color == B_SETT.background` |
| `bracketed`     | 0       | 0             | off               | yes          | menu label **"Flat box"**: bare solid backing; id kept from v2.1.0 for settings compatibility |

The text shares one height budget after subtracting card chrome and shadow.
Only complete lines fit in that budget. The highlight is optional, and its
footer can be omitted when it would crowd out the quote or its prefix would
use the remaining width.

## 4. Settings menu

- **Gear → Screen → Sleep screen → Banner style** (reader + file browser),
  registered by post-hooking `setUpdateItemTable` on `ReaderMenu` /
  `FileManagerMenu` and locating the live `screensaver` node via
  `MenuSorter:findById(self.tab_item_table, "screensaver")` (locale-independent,
  zero order-table mutation, safe no-op if `screensaver` is disabled or absent).
- Inserted right after **Sleep screen message** (index 3), with a trailing
  separator when Reader's `Do not show this book cover on sleep screen` toggle
  follows.
- **Message style** and **Card color** show the active choices inline.
  Their reset rows show the configured style or color and clear any saved
  override. Each picker checks one row at a time.
- **Card alignment** maps Left, Center, and Right to KOReader's horizontal
  positions `0`, `0.5`, and `1`. The default is Left. Full width spans
  the screen regardless of the selection.
- **Fonts** has four role pickers with entries sorted by label. The picker
  and role label both disambiguate duplicate filenames with `parent/filename`.
- **Preview banner** opens a non-suspending live preview via
  `Screensaver:setup()` + `Screensaver:show()`, or an actionable
  `InfoMessage` naming any missing Sleep screen prerequisite or cover
  exclusion. Preview permits tap or key dismissal with a sleep exit gesture
  configured and does not write settings.
- Each font picker lists "Default (from the config file)" plus every path
  from `FontList:getFontList()`, rendered in its own font.
- Picks persist to `G_reader_settings` and apply from the next sleep or
  live preview.
- **Light** and **Dark** keep their displayed colors in Night Mode.
  **Follow KOReader night mode** follows the live screen state. With
  **Default**, KOReader applies its usual inversion to the file-configured colors.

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
- Every eligible highlight can be chosen on the first draw for a book.
  Subsequent draws for the same book skip the previous index when at least
  two choices are available. Footer attribution reads the selected highlight.
  Tokens expand once, so token-like text inside metadata is preserved.
  An empty page label falls back to the page number and missing metadata
  fields display `N/A`.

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
  `dimen.margin` spans, and the outer `HorizontalGroup` carries matching
  left and right spans. Both use 0 for `full_width`. Horizontal width limits
  budget the shadow and both margins so KOReader can position the whole card
  inside the screen.
- Preview relies on core `ui/screensaver` (`setup()`/`show()`, dismissed on
  tap or keypress via `ScreenSaverWidget:onCloseWidget` ->
  `Screensaver:cleanup()`, without hardware suspend) and
  `ui/widget/infomessage` for prerequisite guidance.

## 7. Testing contract

- `test/harness.lua` green on Lua 5.4 **and** LuaJIT before any deploy.
- Stub widgets must mirror device semantics (positional child, per-side
  padding, size aggregation); when in doubt, read the device's sources
  under `/mnt/us/koreader/frontend/` rather than assuming.
