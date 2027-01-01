# AGENTS.md: agent notes for this repo

Single-file KOReader user patch (`2-kobo-style-sleepscreen-banner.lua`) that
restyles the stock "banner" sleep-screen message. Targets LuaJIT (Lua 5.1
semantics), tab-indented, and deliberately one drop-in file.

## Non-negotiables (learned the hard way on a real Kindle)

- **FrameContainer's child is positional** (`self[1]`), never a named field.
  Passing `content_widget = x` silently yields a nil child and crashes
  `FrameContainer:getSize()` on device. Per-side padding (`padding_left`,
  `padding_right`, ...) IS honored by getSize/paintTo (v2026.07.1).
- **Menu injection uses `MenuSorter:findById` post-hook.** KOReader builds
  `Sleep screen` (`id = "screensaver"`) inside `setUpdateItemTable` and
  merges `menu_items` into `self.tab_item_table` via `MenuSorter:mergeAndSort`.
  Post-hook `setUpdateItemTable` on `ReaderMenu` and `FileManagerMenu`, call
  the original first, then locate the live `"screensaver"` node with
  `MenuSorter:findById(self.tab_item_table, "screensaver")` and insert
  `Banner style` into its `sub_item_table` (locale-independent, zero
  order-table mutation, safe no-op when disabled).
- **Never monkey-patch plugin modules**: KOReader `dofile`s plugin files,
  so a require'd copy isn't the live instance. Core `require`d modules
  (uimanager, readermenu, filemanagermenu, ui/menusorter, ui/font, fontlist)
  are safe.
- **Never call `DocSettings:flush()` from a read-only screensaver hook.**
  `DocSettings:flush()` creates `.sdr` directories, rotates `.old` backups,
  writes and `fsync`s `metadata.*.lua`, and purges alternate candidates.
  Prefer live `ui_instance.doc_settings` when the active book matches
  `lastfile`, and gate `BookList.getDocSettings(last_file)` on
  `BookList.hasBookBeenOpened` (and non-empty `last_file`).
- **Never index unfiltered `annotations` with a filtered index.** KOReader
  stores page bookmarks (`drawer = nil`) alongside every highlight drawer
  style in `annotations`; pass the selected highlight item table directly
  into `parseFooterText`.
- **Read `Screen:getWidth()`/`Screen:getHeight()` inside `show()`, never
  cache at module load.** `Screensaver:show()` rotates landscape orientations
  to portrait before invoking `UIManager:show`, and windows/tablets can resize
  between sleeps.
- **`TextWidget` is strictly single-line and crashes on `nil` `face`.**
  Strings containing `\n` must use `TextBoxWidget` (not `TextWidget`), and
  both `TextWidget` and `TextBoxWidget` immediately crash on `self.face.ftsize`
  if `face` is `nil`.
- **`TextBoxWidget` needs positive dimensions.** A nonpositive width can
  stall the non-xtext line splitter. A supplied height below one line grows
  to one line, so compare the measured size against the remaining budget.
- `Font:getFace(path, size)` accepts full paths; `FontList:getFontList()`
  (falling back to `FontList.fontlist`) returns discovered full paths.
  Resolve user picks by full path, config names by basename lookup against
  that list, and always end the fallback chain at `cfont`.
  Pass a positive size for full font paths. They have no built-in alias size.
- **Night Mode inverts the framebuffer.** Compensate for that inversion
  when painting an explicit card color and keep the file-configured
  default subject to KOReader's normal inversion.
- **Preview and real sleep have different dismissal paths.** The gesture
  overlay can consume input and rely on a wake event. Keep it out of
  preview without writing to settings. `Screensaver:setup()` can suppress
  `show_message` for book cover exclusions, so inspect it before showing
  the preview and clean up if the message is hidden.
- **Load gettext with `require("gettext")`.** KOReader modules load it
  locally and do not require a global `_`.
- KOReader's highlight drawer name is `strikeout`, never `strikethrough`
  (the v2.1.4 fix; `allowed_hl_styles` must key the real drawer names).
- Device-verified against the v2026.07.2 frontend sources (2026-09-14):
  `BookList.getDocSettings(nil)` is a hard error (`DocSettings:open`
  crashes in `getSidecarFilename`), so the patch skips the sidecar when
  `lastfile` is unset; the legal `screensaver_type` values for the banner
  are `cover` / `document_cover` (KOReader's "custom image or cover";
  the old `image_file` was migrated to it upstream in 2024-04) /
  `random_image`; the Strikethrough highlight menu item stores the drawer
  string `strikeout` (`readerhighlight.lua`).

## Device workflow (jailbroken Kindle PaperWhite 6, KOReader v2026.07.2)

- KOReader's built-in SSH server: port **2222**, user `root`, "no password"
  mode: an empty password is rejected but ANY non-empty string works
  (`sshpass -p mario` is the local convention). Host keys rotate per start:
  always pass `-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null`.
- The server has **no SFTP subsystem** → sshfs/rsync/scp will not work.
  Deploy over the exec channel, then compare md5 on both sides:
  `sshpass -p mario ssh -p 2222 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null root@IP 'cat > /mnt/us/koreader/patches/2-kobo-style-sleepscreen-banner.lua && chmod 777 /mnt/us/koreader/patches/2-kobo-style-sleepscreen-banner.lua' < 2-kobo-style-sleepscreen-banner.lua`
- KOReader must be fully restarted to (re)load patches; restarting kills the
  SSH server, so restarts happen on the device, not remotely.
- After any crash: `tail -120 /mnt/us/koreader/crash.log` and read
  `/mnt/us/koreader/git-rev` before guessing (the old `VERSION` file no
  longer exists; the version lives in `git-rev` on v2026.07+). Device
  frontend sources are readable under `/mnt/us/koreader/frontend/`; check
  them instead of trusting master.
- The user's `~/.zshrc` has mount-kindle/unmount-kindle aliases (KINDLE_IP
  may be stale); use them as a reference, never edit them.

## Testing

- `lua test/harness.lua`, then also `luajit test/harness.lua`: must be all
  green before any deploy. It stubs KOReader modules and asserts menu
  registration (`MenuSorter:findById`), style persistence, show() guards,
  per-style assembly, and font resolution.
- Harness stubs MUST mirror real widget semantics (positional self[1]
  child, per-side padding, size aggregation). A stub that silently
  "fixes" wrong patch behavior will hide device crashes.
- Syntax gate: `luac -p 2-kobo-style-sleepscreen-banner.lua`.
- CI (`.github/workflows/harness.yml`) runs the suite under both
  interpreters on every push.

## Conventions

- Tabs; `snake_case` settings; user-facing strings wrapped in `_()`.
- Version bumps touch: the patch header comment (the single source for
  the version), `patchnotes.md`, the spec status line, and README where
  it mentions behavior.
- Docs travel with code: README.md (users), spec.md (behavior spec),
  patchnotes.md (history), AGENTS.md (this file).

## Release flow

Commit and push verified work (the standing push grant in the global file
covers the old standing push line); harness CI runs on every push. Tag
when a change warrants a release: annotated `vX.Y.Z` at the release
commit, message = the `patchnotes.md` entry verbatim (`--cleanup=verbatim`;
the full tag procedure lives in `~/.zcode/AGENTS.md`). Version carrier:
the patch header comment.
