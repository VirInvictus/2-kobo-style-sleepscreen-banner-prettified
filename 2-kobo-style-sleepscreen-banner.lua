--[[ 2-kobo-style-sleepscreen-banner.lua ]]
--redesigns the inbuilt 'banner' type sleep screen message to
--make it look like the kobo lockscreen tag.

--[ v2.4.0 ]
--show active banner settings in the menu and add optional card alignment

--[ v2.3.1 ]
--fix displayed Night Mode colors, dismissible previews and layout bounds
--fix literal footer substitutions, font sizes, highlight selection and gettext

--[ v2.3.0 ]
--menu/theme: add Card color submenu (Default / Light / Dark / Follow
--KOReader night mode) persisted in screensaver_banner_theme, flipping
--card fill, text, footer, border, and dark-card shadow contrast without
--requiring a restart (#17)
--menu/preview: add Preview banner action under Banner style that renders
--a live non-suspending Screensaver preview on demand, or shows an
--actionable InfoMessage naming any missing Sleep screen prerequisite (#16)

--[ v2.2.0 ]
--menu: move Banner style into Gear -> Screen -> Sleep screen right after
--Sleep screen message via MenuSorter:findById post-hook on ReaderMenu
--and FileManagerMenu, removing menu-order mutations (#20)
--fonts/config: discover fonts via FontList:getFontList() when available,
--disambiguate duplicate font basenames in the picker with parent folder,
--and guard nil B_SETT.max_height / B_SETT.shadow_gray_level (#11)
--layout: add symmetric bottom margin span and include shadow_offset in
--pill cap-padding and absolute_max horizontal budgets (#12)
--docs: sync README, spec, and AGENTS with Sleep screen menu placement
--and verified KOReader invariants (#14)

--[ v2.1.6 ]
--refactor: decompose UIManager:show into focused file-local helpers with
--explicit parameters, centralize card color resolution, and remove
--module-level Sidecar and ui_instance upvalues (#19)
--cleanup: remove dead v2.1.0 style.frame and cap_padding flags, simplify
--style.shadow capability checks, and drop unused harness stubs (#18)
--docs: prune stale project.done and RESEARCH_STYLES.md and collapse the
--roadmap audit block (#15)

--[ v2.1.5 ]
--fix: remove Sidecar:flush() from UIManager:show (read-only on sleep),
--prefer live ui_instance.doc_settings when the active book is open,
--skip BookList.getDocSettings for empty lastfile or unopened books (#9)
--fix: parseFooterText reads the selected highlight item directly instead
--of indexing unfiltered annotations, and validates month/day safely
--without relying on os.time or truthy empty month translations (#10)
--fix: outlined style enforces a contrasting 5 px border color when
--B_SETT.border_color matches B_SETT.background (#8)
--fix: query Screen:getWidth()/getHeight() inside UIManager:show instead
--of caching at patch load so rotation/resize keeps accurate sizing (#7)
--fix: buildTextField upgrades short multiline strings to TextBoxWidget
--so line breaks are preserved, and footer width expansion measures the
--full "— " prefix including its trailing space (#6)
--fix: getFontFace falls back to "cfont" when NotoSerif-* is missing, and
--resolveFontPath recognizes all KOReader font extensions case-insensitively (#5)
--tests: hardened harness stubs and expanded show() coverage (#4)

--[ v2.1.4 ]
--fix: the highlight style filter keyed "strikethrough"; KOReader's
--drawer is "strikeout", so the key never matched (drawer names verified
--against the v2026.07.2 device sources; still off by default)
--fix: sleeping with no lastfile (from the file manager, or before any
--book was opened) crashed in DocSettings:open(nil); the banner now
--draws without the highlight section instead
--menu: "Default (from the config file)" resets the Message style pick;
--font pickers list their fonts alphabetically
--fix: a removed menu font pick now falls back to the config default
--before the stock alias instead of jumping straight to it
--the random highlight pick is seeded (unseeded, LuaJIT repeats the
--same sequence after every reboot)
--pill help text dash recast; guard/comment cleanups

--[ v2.1.3 ]
--fix: a '%' in a substituted footer value (chapter/author/title tokens)
--crashed the substitution; values are now inserted literally

--[ v2.1.2 ]
--pill: side padding grows to the cap radius so text is fully covered
--bracketed redesigned as "Flat box": solid backing, no border/corners
--outlined: border thickened to 5px
--[ v2.1.1 ]
--menu registration fixed: Banner style now lives at the bottom of the
--Settings tab (order-table aware, same approach as the ui-font patch)
--banner fonts are menu-selectable (title/stats/highlight/footer), no
--more hard-coded font filenames to get wrong
--[ v2.1.0 ]
--selectable banner styles: floating card (classic), pill, full width,
--outlined and bracketed. configure under Settings > Banner style
--(applies from the next sleep, no restart needed), or set defaults
--with the 'style' key in B_SETT below.
--a book with no highlights now skips the highlight section entirely

--CREDITS
--this version was written in collab with discord user @sandcastles.
--i've also borrowed some design cues from a similar patch written by reddit user u/juancoquet.

local B_SETT = {	--BANNER SETTINGS
					style = "floating_card",	--default banner style until
												--changed in the sleep screen
												--menu. one of: "floating_card",
												--"pill", "full_width",
												--"outlined", "bracketed"
					title_text = "%T", 	--configure title_text like you'd configure the inbuilt 
										--sleep screen message. for eg, "%T" shows book title,
										--"page %c of %t" shows 'page 1 of 400' etc.
					title_fontFace = "Libron_R-Bold.ttf",
					title_fontSize = 30,
					stats_fontFace = "cfont",
					stats_fontSize = 17,
					border_size = 1,
					border_color = 0,	-- 0 = white, 1 = black						
					background = 0,		-- 0 = white, 1 = black
					margin = 10,
					padding = 15,	
					max_height = 50,		-- percentage of screen height
					max_width_hl_off = 40,	-- width when highlight off, min: 20
					max_width_hl_on = 60,  	-- width when highlight on, min: 20
					corner_radius = 8,		-- px, rounded card corners. 0 = square.
					shadow_enabled = true,	-- floating drop shadow behind the card
					shadow_offset = 6,		-- px, how far the shadow peeks down-right
					shadow_gray_level = 5,	-- COLOR_GRAY level, 1 = dark ... 9 = light
}
local HL_SETT = {	--HIGHLIGHT SETTINGS
					showRandomHighlight = true, 
					highlight_fontFace = "Libron_R-Italic.ttf",
					highlight_fontSize = 16,
					justify = true,
					add_quotations = true,
					show_accent_line = true,					
					showHighlightFooter = true,
					hl_footer_fontFace = "Libron_R-Regular.ttf",
					hl_footer_fontSize = 15,
					hl_footer_text = "saved on %DT at %HM", 	
										-- %DT = date, 
										-- %HM = time,
										-- %PG = page, 
										-- %C = chapter,
										-- %A = author, 
										-- %T = title, 
										-- \n = line break
												
									allowed_hl_styles = { 	-- only 'true' styles will be shown
													lighten = true,
													underscore = true,
													strikeout = false,
													invert = false,
									}
}

local Bb = require("ffi/blitbuffer")
local BookInfo = require("apps/filemanager/filemanagerbookinfo")
local BookList = require("ui/widget/booklist")
local datetime = require("datetime")  
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local LeftContainer = require("ui/widget/container/leftcontainer")
local LineWidget = require("ui/widget/linewidget")
local OverlapGroup = require("ui/widget/overlapgroup")
local Widget = require("ui/widget/widget")
local Screen = Device.screen
local Size = require("ui/size")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local util = require("util")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")

local last_highlight_file
local cached_random_highlight_index
--seed the RNG once: unseeded, LuaJIT repeats the same "random"
--highlight sequence after every reboot
math.randomseed(os.time())

--==================================================================
-- BANNER STYLES (v2.1.0)
-- Each style is a set of chrome parameters used when the card is
-- assembled at the bottom of UIManager:show. The user's pick (made
-- in Sleep screen > Banner style) is stored in
-- G_reader_settings and wins over B_SETT.style.
--==================================================================
local ok_gettext, gettext = pcall(require, "gettext")
local _ = ok_gettext and gettext or _G._ or function(str) return str end

local STYLE_DEFS = {
	floating_card = {		-- the classic prettified look
			shadow = true,
			padding = B_SETT.padding or 15,
			margin = B_SETT.margin or 10,
			border_size = B_SETT.border_size or 1,
			radius = B_SETT.corner_radius or 0,
	},
	pill = {				-- fully rounded lozenge
			shadow = true,
			padding = B_SETT.padding or 15,
			margin = B_SETT.margin or 10,
			border_size = B_SETT.border_size or 1,
			radius_from_height = true,	-- radius = card height / 2
	},
	full_width = {			-- classic edge-to-edge banner
			span_screen = true,			-- stretch the card across screen_w
			shadow = false,
			padding = B_SETT.padding or 15,
			margin = 0,					-- flush against the screen edges
			border_size = B_SETT.border_size or 1,
			radius = 0,
	},
	outlined = {			-- ghost card, no shadow
			shadow = false,
			padding = B_SETT.padding or 15,
			margin = B_SETT.margin or 10,
			border_size = 5,			-- extra-thick border
			contrast_border = true,		-- never paint border same color as fill
			radius = B_SETT.corner_radius or 0,
	},
	bracketed = {			-- flat box: bare background, zero chrome
			shadow = false,
			padding = B_SETT.padding or 15,
			margin = B_SETT.margin or 10,
			border_size = 0,			-- no border at all
			radius = 0,					-- square corners
	},
}

local BANNER_STYLE_ITEMS = {
	{ id = "floating_card",	text = _("Floating card"),	help_text = _("Rounded card with a hard offset drop shadow (default).") },
	{ id = "pill",			text = _("Pill"),			help_text = _("Fully rounded lozenge: the ends get extra padding so the text stays well inside the caps.") },
	{ id = "full_width",	text = _("Full width"),		help_text = _("Classic banner spanning the whole screen, flush against the edges, no shadow.") },
	{ id = "outlined",		text = _("Outlined"),		help_text = _("Minimal ghost card: extra-thick 5 px border, no drop shadow.") },
	{ id = "bracketed",		text = _("Flat box"),		help_text = _("Solid backing behind the text: no border, corners or shadow.") },
}

local BANNER_THEME_ITEMS = {
	{ id = "light",			text = _("Light"),						help_text = _("White card with dark text regardless of B_SETT.background.") },
	{ id = "dark",			text = _("Dark"),						help_text = _("Black card with light text and a contrasting shadow.") },
	{ id = "night_mode",	text = _("Follow KOReader night mode"),	help_text = _("Use a dark card when KOReader Night Mode is active, and a light card otherwise.") },
}

local VALID_BANNER_THEMES = {}
for _, item in ipairs(BANNER_THEME_ITEMS) do
	VALID_BANNER_THEMES[item.id] = true
end

local BANNER_ALIGNMENT_ITEMS = {
	{ id = "left", text = _("Left"), position = 0 },
	{ id = "center", text = _("Center"), position = 0.5 },
	{ id = "right", text = _("Right"), position = 1 },
}
local BANNER_ALIGNMENT_POSITIONS = {}
for _, item in ipairs(BANNER_ALIGNMENT_ITEMS) do
	BANNER_ALIGNMENT_POSITIONS[item.id] = item.position
end

local function findOptionText(items, id)
	for _, item in ipairs(items) do
		if item.id == id then return item.text end
	end
end

local function getConfigStyle()
	return STYLE_DEFS[B_SETT.style] and B_SETT.style or "floating_card"
end

local function getSelectedStyle()
	local style = G_reader_settings:readSetting("screensaver_banner_style")
	if STYLE_DEFS[style] then return style end
end

local function getBannerStyle()
	return getSelectedStyle() or getConfigStyle()
end

local function getBannerTheme()
	local theme = G_reader_settings:readSetting("screensaver_banner_theme")
	if VALID_BANNER_THEMES[theme] then
		return theme
	end
	return nil
end

local function getSelectedAlignment()
	local alignment = G_reader_settings:readSetting("screensaver_banner_align")
	if BANNER_ALIGNMENT_POSITIONS[alignment] then return alignment end
end

--------------------------------------------------------------------
-- Fonts. KOReader's fontlist reports every font file it can see, as
-- full paths, so we resolve by basename and never guess directories
-- (collection layouts like fonts/relaxed-core-fonts/Libron_R-*.ttf
-- just work). The menu persists a full path per role; B_SETT holds
-- the defaults and 'cfont' is the last-resort fallback.
--------------------------------------------------------------------
local ok_fontlist, FontList = pcall(require, "fontlist")
if not ok_fontlist or type(FontList) ~= "table" then FontList = nil end

local function getDiscoveredFonts()
	if not FontList then return nil end
	local list = FontList.getFontList and FontList:getFontList() or FontList.fontlist
	return type(list) == "table" and list or nil
end

local FONT_PATHS = {}
local discovered_fonts = getDiscoveredFonts()
if discovered_fonts then
	for _, path in ipairs(discovered_fonts) do
		if type(path) == "string" then
			local base = path:match("([^/\\]+)$")
			if base and not FONT_PATHS[base] then FONT_PATHS[base] = path end
		end
	end
end

local FONT_EXTS = {
	ttf = true,
	ttc = true,
	cff = true,
	otf = true,
	otc = true,
	woff = true,
	woff2 = true,
}

local function resolveFontPath(name)
	if not name or name == "" then return nil end
	if name:find("/", 1, true) then return name end				--explicit path
	if FONT_PATHS[name] then return FONT_PATHS[name] end		--discovered basename
	local ext = name:lower():match("%.([^./\\]+)$")
	if not (ext and FONT_EXTS[ext]) then return name end		--KOReader alias (cfont, ...)
	return nil													--filename we can't find anywhere
end

local function getFontFace(setting_key, config_name, size, fallback_alias, fallback_size)
	if type(size) ~= "number" or size <= 0 then
		size = fallback_size
	end
	--candidates in turn: menu pick, then the B_SETT config name (a
	--removed menu pick must not demote the user past a still-valid
	--default), then the role fallback, and finally KOReader's UI font.
	--numeric loop: the first candidate is nil with no menu pick, and
	--ipairs would stop on that hole.
	local face
	local candidates = {
		resolveFontPath(G_reader_settings:readSetting(setting_key)),
		resolveFontPath(config_name),
		fallback_alias,
	}
	for i = 1, 3 do
		local name = candidates[i]
		if name then
			face = Font:getFace(name, size)
			if face then break end
		end
	end
	return face
		or Font:getFace(fallback_alias, fallback_size)
		or Font:getFace("cfont", size)
		or Font:getFace("cfont", fallback_size)
end
--------------------------------------------------------------------
-- Settings menu integration. KOReader builds Sleep screen inside
-- setUpdateItemTable and merges it into self.tab_item_table via
-- MenuSorter:mergeAndSort. Post-hook setUpdateItemTable on the core
-- ReaderMenu and FileManagerMenu modules and locate the live
-- "screensaver" node by stable internal id via MenuSorter:findById,
-- inserting Banner style right after Sleep screen message without
-- mutating menu order tables or matching translated text.
--------------------------------------------------------------------
local T = require("ffi/util").template
local unpack_fn = table.unpack or unpack
local BANNER_MENU_ID = "banner_style"

local BANNER_FONT_ROLES = {
	{ key = "screensaver_banner_title_font",	 label = _("Title font: %1"),	 default_name = B_SETT.title_fontFace },
	{ key = "screensaver_banner_stats_font",	 label = _("Stats font: %1"),	 default_name = B_SETT.stats_fontFace },
	{ key = "screensaver_banner_highlight_font", label = _("Highlight font: %1"), default_name = HL_SETT.highlight_fontFace },
	{ key = "screensaver_banner_footer_font",	 label = _("Footer font: %1"),	 default_name = HL_SETT.hl_footer_fontFace },
}

local function getFontBaseName(path)
	return path:match("([^/\\]+)$") or path
end

local function getFontLabel(path, count)
	local base = getFontBaseName(path)
	if count > 1 then
		local parent = path:match("([^/\\]+)[/\\][^/\\]+$")
		return parent and (parent .. "/" .. base) or path
	end
	return base
end

local function getFontRoleLabel(role)
	local chosen = G_reader_settings:readSetting(role.key)
	if type(chosen) ~= "string" or chosen == "" then return role.default_name end
	local base = getFontBaseName(chosen)
	local count = 0
	for _, path in ipairs(getDiscoveredFonts() or {}) do
		if type(path) == "string" and getFontBaseName(path) == base then
			count = count + 1
			if count > 1 then break end
		end
	end
	return getFontLabel(chosen, count)
end

local function buildStyleItems()
	local items = {
			{
					text = T(_("Default (from the config file): %1"), findOptionText(BANNER_STYLE_ITEMS, getConfigStyle())),
					help_text = _("Clear the menu pick and use the style set in B_SETT.style."),
					checked_func = function()
						return getSelectedStyle() == nil
					end,
					callback = function()
						G_reader_settings:delSetting("screensaver_banner_style")
					end,
					radio = true,
			},
	}
	for _, item in ipairs(BANNER_STYLE_ITEMS) do
		table.insert(items, {
				text = item.text,
				help_text = item.help_text,
				checked_func = function()
					return getSelectedStyle() == item.id
				end,
				callback = function()
					G_reader_settings:saveSetting("screensaver_banner_style", item.id)
				end,
				radio = true,
		})
	end
	return items
end

local function buildFontRoleItem(role)
	return {
			text_func = function()
				return T(role.label, getFontRoleLabel(role))
			end,
			sub_item_table_func = function()
				local items = {
						{
								text = _("Default (from the config file)"),
								checked_func = function()
									return G_reader_settings:readSetting(role.key) == nil
								end,
								callback = function()
									G_reader_settings:delSetting(role.key)
								end,
								radio = true,
						},
				}
				local font_list = getDiscoveredFonts()
				if font_list then
					--sorted by label so pickers are usable with big
					--font collections (fontlist order is filesystem-order);
					--duplicate basenames carry their parent folder name.
					local counts = {}
					local raw_fonts = {}
					for _, path in ipairs(font_list) do
						if type(path) == "string" then
							local base = getFontBaseName(path)
							counts[base] = (counts[base] or 0) + 1
							table.insert(raw_fonts, { base = base, path = path })
						end
					end
					local fonts = {}
					for _, font in ipairs(raw_fonts) do
						local label = getFontLabel(font.path, counts[font.base])
						table.insert(fonts, { label = label, path = font.path })
					end
					table.sort(fonts, function(a, b)
						local al, bl = a.label:lower(), b.label:lower()
						if al ~= bl then return al < bl end
						return a.path:lower() < b.path:lower()
					end)
					for _, font in ipairs(fonts) do
						table.insert(items, {
								text = font.label,
								checked_func = function()
									return G_reader_settings:readSetting(role.key) == font.path
								end,
								callback = function()
									G_reader_settings:saveSetting(role.key, font.path)
								end,
								font_func = function(size)
									return Font:getFace(font.path, size)
								end,
								radio = true,
						})
					end
				end
				return items
			end,
	}
end

local function buildThemeItems()
	local items = {
			{
					text = T(_("Default (from the config file): %1"),
						findOptionText(BANNER_THEME_ITEMS, B_SETT.background == 1 and "dark" or "light")),
					help_text = _("Clear the menu pick and use B_SETT.background and B_SETT.border_color."),
					checked_func = function()
						return getBannerTheme() == nil
					end,
					callback = function()
						G_reader_settings:delSetting("screensaver_banner_theme")
					end,
					radio = true,
			},
	}
	for _, item in ipairs(BANNER_THEME_ITEMS) do
		table.insert(items, {
				text = item.text,
				help_text = item.help_text,
				checked_func = function()
					return getBannerTheme() == item.id
				end,
				callback = function()
					G_reader_settings:saveSetting("screensaver_banner_theme", item.id)
				end,
				radio = true,
		})
	end
	return items
end

local function buildAlignmentItems()
	local items = {
		{
			text = T(_("Default (%1)"), findOptionText(BANNER_ALIGNMENT_ITEMS, "left")),
			checked_func = function() return getSelectedAlignment() == nil end,
			callback = function() G_reader_settings:delSetting("screensaver_banner_align") end,
			radio = true,
		},
	}
	for _, item in ipairs(BANNER_ALIGNMENT_ITEMS) do
		table.insert(items, {
			text = item.text,
			checked_func = function() return getSelectedAlignment() == item.id end,
			callback = function() G_reader_settings:saveSetting("screensaver_banner_align", item.id) end,
			radio = true,
		})
	end
	return items
end

local VALID_SCREENSAVER_TYPES = { cover = true, document_cover = true, random_image = true }

local function getBannerPrerequisites()
	return VALID_SCREENSAVER_TYPES[G_reader_settings:readSetting("screensaver_type")],
		G_reader_settings:isTrue("screensaver_show_message"),
		G_reader_settings:readSetting("screensaver_message_container") == "banner"
end

local function showPreviewMessage(text)
	local ok_info, InfoMessage = pcall(require, "ui/widget/infomessage")
	if ok_info and InfoMessage then
		UIManager:show(InfoMessage:new{ text = text })
	end
end

local function showDismissiblePreview(screensaver)
	local settings = G_reader_settings
	if settings:readSetting("screensaver_delay") ~= "gesture" then
		screensaver:show()
		return
	end
	-- The preview has no wake event. Suppress the gesture overlay at its
	-- source, including when KOReader would queue it after extra flashes.
	local read_setting = settings.readSetting
	local original_field = rawget(settings, "readSetting")
	settings.readSetting = function(self, key, ...)
		if key == "screensaver_delay" then return nil end
		return read_setting(self, key, ...)
	end
	local ok, err = pcall(screensaver.show, screensaver)
	settings.readSetting = original_field
	if not ok then error(err, 0) end
end

local function previewBanner(touchmenu_instance)
	local wallpaper_ok, message_enabled, banner_enabled = getBannerPrerequisites()
	if not (wallpaper_ok and message_enabled and banner_enabled) then
		local missing = {}
		if not wallpaper_ok then
			table.insert(missing, _("Set Wallpaper to book cover, custom image or cover, or random image"))
		end
		if not message_enabled then
			table.insert(missing, _("Enable Sleep screen message"))
		end
		if not banner_enabled then
			table.insert(missing, _("Under Sleep screen message, set Container and position to Banner"))
		end
		showPreviewMessage(_("Banner preview needs these Sleep screen settings:\n- ")
			.. table.concat(missing, "\n- "))
		return
	end
	local ok_ss, Screensaver = pcall(require, "ui/screensaver")
	if not (ok_ss and Screensaver and Screensaver.setup and Screensaver.show) then
		return
	end
	Screensaver:setup()
	if Screensaver.show_message == false then
		Screensaver:cleanup()
		showPreviewMessage(_("A cover exclusion hides the message here. Check Sleep screen → Wallpaper → Ignore book cover, or select a different wallpaper."))
		return
	end
	if touchmenu_instance and touchmenu_instance.closeMenu then
		touchmenu_instance:closeMenu()
	end
	showDismissiblePreview(Screensaver)
end

local function buildBannerMenu()
	return {
			id = BANNER_MENU_ID,
			text = _("Banner style"),
			help_text = _("Style, color, alignment, fonts, and live preview of the sleep screen banner."),
			sub_item_table = {
					{
							text_func = function()
								return T(_("Message style: %1"), findOptionText(BANNER_STYLE_ITEMS, getBannerStyle()))
							end,
							sub_item_table = buildStyleItems(),
					},
					{
							text_func = function()
								local label = findOptionText(BANNER_THEME_ITEMS, getBannerTheme()) or _("Default")
								return T(_("Card color: %1"), label)
							end,
							sub_item_table = buildThemeItems(),
					},
					{
							text_func = function()
								local alignment = getSelectedAlignment() or "left"
								return T(_("Card alignment: %1"), findOptionText(BANNER_ALIGNMENT_ITEMS, alignment))
							end,
							help_text = _("Position the card over the cover. Full width always spans the screen."),
							sub_item_table = buildAlignmentItems(),
					},
					{
							text = _("Fonts"),
							separator = true,
							sub_item_table = {
									buildFontRoleItem(BANNER_FONT_ROLES[1]),
									buildFontRoleItem(BANNER_FONT_ROLES[2]),
									buildFontRoleItem(BANNER_FONT_ROLES[3]),
									buildFontRoleItem(BANNER_FONT_ROLES[4]),
							},
					},
					{
							text = _("Preview banner"),
							help_text = _("Show the current sleep screen banner over the cover without suspending. Tap or press any key to dismiss."),
							keep_menu_open = true,
							callback = previewBanner,
					},
			},
	}
end

local function subTableHasBannerEntry(sub_table)
	for _, item in ipairs(sub_table) do
		if type(item) == "table" and item.id == BANNER_MENU_ID then
			return true
		end
	end
	return false
end

local function hookBannerMenu(module_path)
	pcall(function()
		local menu_module = require(module_path)
		if not menu_module or not menu_module.setUpdateItemTable then
			return
		end
		local og_setUpdateItemTable = menu_module.setUpdateItemTable
		menu_module.setUpdateItemTable = function(self, ...)
			local rets = { og_setUpdateItemTable(self, ...) }
			pcall(function()
				local ok_ms, MenuSorter = pcall(require, "ui/menusorter")
				if not ok_ms or type(MenuSorter) ~= "table" or not MenuSorter.findById then
					return
				end
				if type(self) ~= "table" or type(self.tab_item_table) ~= "table" then
					return
				end
				local ss = MenuSorter:findById(self.tab_item_table, "screensaver")
				if ss and type(ss.sub_item_table) == "table"
				   and not subTableHasBannerEntry(ss.sub_item_table) then
					-- insert right after Sleep screen message (index 3); add
					-- a separator when Reader's "Do not show cover" follows.
					local pos = math.min(#ss.sub_item_table + 1, 3)
					local entry = buildBannerMenu()
					if pos <= #ss.sub_item_table then
						entry.separator = true
					end
					table.insert(ss.sub_item_table, pos, entry)
				end
			end)
			return unpack_fn(rets)
		end
	end)
end

hookBannerMenu("apps/reader/modules/readermenu")
hookBannerMenu("apps/filemanager/filemanagermenu")

local function resolveCardColors(style)
	local theme = getBannerTheme()
	local config_dark = B_SETT.background == 1
	local night_mode = Screen.night_mode
	if night_mode == nil then night_mode = G_reader_settings:isTrue("night_mode") end
	local is_dark
	if theme == "dark" then
		is_dark = true
	elseif theme == "light" then
		is_dark = false
	elseif theme == "night_mode" then
		is_dark = night_mode
	else
		is_dark = config_dark
	end

	local bg = is_dark and Bb.COLOR_BLACK or Bb.COLOR_WHITE
	local fg = is_dark and Bb.COLOR_WHITE or Bb.COLOR_BLACK
	local footer = is_dark and Bb.COLOR_GRAY_9 or Bb.COLOR_GRAY_4
	local border_dark = B_SETT.border_color == 1
	if theme ~= nil and is_dark ~= config_dark then
		border_dark = not border_dark
	end
	local border = border_dark and Bb.COLOR_BLACK or Bb.COLOR_WHITE
	if style and style.contrast_border and border == bg then
		border = is_dark and Bb.COLOR_WHITE or Bb.COLOR_BLACK
	end
	local shadow
	if theme ~= nil and is_dark then
		shadow = Bb.COLOR_GRAY_9
	else
		shadow = (B_SETT.shadow_gray_level
			and Bb["COLOR_GRAY_" .. tostring(B_SETT.shadow_gray_level)])
			or (is_dark and Bb.COLOR_GRAY_9 or Bb.COLOR_GRAY_4)
	end
	if theme and night_mode then
		bg, fg, footer, border, shadow =
			bg:invert(), fg:invert(), footer:invert(), border:invert(), shadow:invert()
	end
	return {
		bg = bg,
		fg = fg,
		footer = footer,
		border = border,
		shadow = shadow,
	}
end

local function buildTextField(
								text,
								font_face,
								max_height,
								max_wid,
								ignoreLineBreaks,
								isHighlight,
								colors,
								text_color
							)
	local wgt_grp = VerticalGroup:new{align = "left"}
	if max_height < 1 or max_wid < 1 then return wgt_grp end
	local fg = text_color or colors.fg
	local bg = colors.bg
	text = text:gsub("\\n", "\n")
	local segments = ignoreLineBreaks and {text} or util.splitToArray(text, "\n")
	for _, item in ipairs(segments) do
		if max_height < 1 then break end
		local wgt
		if not item:find("\n", 1, true) then
			wgt = TextWidget:new{
				padding = 0,
				text = item,
				face = font_face,
				alignment = "left",
				fgcolor = fg,
				bgcolor = bg,
			}
			if wgt:getSize().w > max_wid then
				wgt:free()
				wgt = nil
			end
		end
		if not wgt then
			wgt = TextBoxWidget:new{
						text = item,
						face = font_face,
						width = max_wid,
						alignment = "left",
						height = max_height,
						height_adjust = true,
						height_overflow_show_ellipsis = true,
						justified = isHighlight and HL_SETT.justify,
						fgcolor = fg,
						bgcolor = bg,
			}
		end
		-- TextBoxWidget may raise a positive height to its one-line minimum.
		local height = wgt:getSize().h
		if height > max_height then
			wgt:free()
			break
		end
		max_height = max_height - height
		table.insert(wgt_grp, wgt)
	end
	return wgt_grp
end

local function addQuotesIfReq(text)
	if not text or text == "" then
		return text
	end
	local chars = util.splitToChars(text)  
	local first_char = chars[1]   
	local last_char = chars[#chars]
	local control = { {"'", "'"}, {"\"", "\""}, {"“", "”"}, 
						{"‘", "’"}, {"«", "»"}, {"„", "“"} }
	local quotesFound = false
	for _, quotes in ipairs(control) do 
		if first_char == quotes[1] and last_char == quotes[2] then 
			quotesFound = true
			break
		end
	end
	if not quotesFound then 
		return "“" .. text .. "”"
	end
	return text
end

local MONTH_ABBRS = {
	"Jan", "Feb", "Mar", "Apr", "May", "Jun",
	"Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
}

local MONTH_MAX_DAYS = { 31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }

local function isValidCalendarDate(yr_num, mth_num, dy_num)
	if not yr_num or not mth_num or not dy_num then return false end
	if mth_num < 1 or mth_num > 12 or dy_num < 1 then return false end
	local max_day = MONTH_MAX_DAYS[mth_num]
	if mth_num == 2 then
		local leap = (yr_num % 4 == 0 and yr_num % 100 ~= 0) or (yr_num % 400 == 0)
		max_day = leap and 29 or 28
	end
	return dy_num <= max_day
end

local function nonEmpty(value)
	if value ~= "" then return value end
end

local function parseFooterText(text, hl_item, sidecar)
	if not text or not hl_item or text == "" then
		return text
	end

	local hl_array = type(hl_item) == "table" and hl_item or {}
	local hl_chapter = nonEmpty(hl_array.chapter) or "N/A"
	local hl_pageno = sidecar and sidecar:isTrue("pagemap_use_page_labels") and nonEmpty(hl_array.pageref) or
				nonEmpty(hl_array.pageno) or "N/A"

	local doc_props = sidecar and sidecar:readSetting("doc_props") or {}
	local bk_author = nonEmpty(doc_props.authors) or "N/A"
	local bk_title = nonEmpty(doc_props.title) or "N/A"

	--date and time
	local date_and_time = hl_array.datetime and
							util.splitToArray(hl_array.datetime, "%s+", false) or {}

	local hl_date = date_and_time and date_and_time[1] or ""
	local yr, mth, dy = hl_date:match("^(%d+)-(%d+)-(%d+)$")
	local yr_num, mth_num, dy_num = tonumber(yr), tonumber(mth), tonumber(dy)
	local month_abbr = isValidCalendarDate(yr_num, mth_num, dy_num) and MONTH_ABBRS[mth_num] or nil
	local short_month = month_abbr and datetime.shortMonthTranslation[month_abbr] or nil
	hl_date = (month_abbr and short_month and short_month ~= "") and
				string.format("%s %s '%02d", dy, short_month, yr_num % 100) or "N/A"

	local timesplit = date_and_time and date_and_time[2] and
					  util.splitToArray(date_and_time[2], ":") or {}
	local hl_time = timesplit and timesplit[1] and timesplit[2] and
			  timesplit[1]..":"..timesplit[2] or "N/A"

	local sub_table = {
		HM = hl_time,
		DT = hl_date,
		PG = hl_pageno,
		C = hl_chapter,
		A = bk_author,
		T = bk_title,
	}
	text = text:gsub("%%([A-Z])([A-Z]?)", function(first, second)
		local pair = sub_table[first .. second]
		if pair ~= nil then return pair end
		local single = sub_table[first]
		if single ~= nil then return tostring(single) .. second end
		-- A nil replacement leaves the original match intact.
	end)
	return text
end

local function measureTextWidth(text, font_face)
	if not text or text == "" then return 0 end
	local wgt = TextWidget:new{
		padding = 0,
		text = text,
		face = font_face,
	}
	local w = wgt:getSize().w
	wgt:free()
	return w
end

local function getMaxWordWidth(text, font_face)
	local max_w = 0
	if not text or text == "" then return max_w end
	text = text:gsub("\\n", "\n")
	for word in text:gmatch("%S+") do
		local wgt = TextWidget:new{
			padding = 0,
			text = word,
			face = font_face,
		}
		local w = wgt:getSize().w
		if w > max_w then max_w = w end
		wgt:free()
	end
	return max_w
end

local function shouldInterceptScreensaver(widget)
	-- only intercept the ScreenSaver widget when banner-over-cover
	-- (cover / document_cover / random_image) is active and the stock
	-- TextBoxWidget layout is present.
	if not widget or widget.name ~= "ScreenSaver" then
		return false
	end
	local wallpaper_ok, message_enabled, banner_enabled = getBannerPrerequisites()
	if not (wallpaper_ok and message_enabled and banner_enabled) then
		return false
	end
	local txtBoxWgtFound = widget[1]
		and widget[1][1]
		and widget[1][1][2]
		and widget[1][1][2].widget
		and widget[1][1][2].widget.text
	return txtBoxWgtFound ~= nil
end

local function resolveSidecar(last_file, ui_instance)
	-- sleeping from the file manager, or before any book was opened, has
	-- no valid lastfile (nil or ""), and DocSettings:open(nil) crashes on
	-- device. prefer live ui_instance.doc_settings when the active book is
	-- open, and never flush sidecars from a read-only screensaver hook.
	if type(last_file) ~= "string" or last_file == "" then
		return nil
	end
	if ui_instance and ui_instance.document
	   and ui_instance.document.file == last_file
	   and ui_instance.doc_settings then
		return ui_instance.doc_settings
	end
	if not BookList.hasBookBeenOpened or BookList.hasBookBeenOpened(last_file) then
		return BookList.getDocSettings(last_file)
	end
	return nil
end

local function resolveDimensions(style)
	local shadow_offset = 0
	if style.shadow and B_SETT.shadow_enabled then
		shadow_offset = Screen:scaleBySize(B_SETT.shadow_offset or 6)
	end
	return {
		padding = Screen:scaleBySize(style.padding),
		margin = Screen:scaleBySize(style.margin),
		border_size = Screen:scaleBySize(style.border_size),
		line_width = Screen:scaleBySize(1),
		line_clearance = Size.padding.large,
		hl_wgt_clearance = Screen:scaleBySize(15),
		footer_clearance = Screen:scaleBySize(5),
		corner_radius = style.radius and Screen:scaleBySize(style.radius) or 0,
		shadow_offset = shadow_offset,
	}
end

local function resolveFonts()
	return {
		title_font = getFontFace("screensaver_banner_title_font",
						B_SETT.title_fontFace, B_SETT.title_fontSize, "cfont", 30),
		stats_font = getFontFace("screensaver_banner_stats_font",
						B_SETT.stats_fontFace, B_SETT.stats_fontSize, "cfont", 17),
		footer_font = getFontFace("screensaver_banner_footer_font",
						HL_SETT.hl_footer_fontFace, HL_SETT.hl_footer_fontSize, "NotoSerif-Regular.ttf", 15),
		highlight_font = getFontFace("screensaver_banner_highlight_font",
						HL_SETT.highlight_fontFace, HL_SETT.highlight_fontSize, "NotoSerif-Italic.ttf", 16),
	}
end

local function selectHighlight(sidecar, last_file)
	if last_file ~= last_highlight_file then
		last_highlight_file = last_file
		cached_random_highlight_index = nil
	end
	if not HL_SETT.showRandomHighlight then
		return nil, nil
	end
	local all_annotations = sidecar and sidecar:readSetting("annotations") or {}
	local highlights_list = {}
	local allowed = HL_SETT.allowed_hl_styles
	for _, item in ipairs(all_annotations) do
		if item.text and item.drawer and allowed[item.drawer] then
			local trimmed = util.trim(item.text)
			if trimmed ~= "" then
				table.insert(highlights_list, item)
			end
		end
	end
	local highlight_count = #highlights_list
	if highlight_count == 0 then
		return nil, nil
	end

	local chosen_index = 1
	if highlight_count > 1 then
		local previous = cached_random_highlight_index
		if previous and previous <= highlight_count then
			chosen_index = math.random(highlight_count - 1)
			if chosen_index >= previous then chosen_index = chosen_index + 1 end
		else
			chosen_index = math.random(highlight_count)
		end
	end
	cached_random_highlight_index = chosen_index
	local chosen_item = highlights_list[chosen_index]
	local quote_text = util.trim(chosen_item and chosen_item.text or "")
	if quote_text == "" then
		return nil, nil
	end
	if HL_SETT.add_quotations then
		quote_text = addQuotesIfReq(quote_text)
	end

	local footer_text
	local footer_enabled = HL_SETT.showHighlightFooter
		and HL_SETT.hl_footer_text
		and util.trim(HL_SETT.hl_footer_text) ~= ""
	if footer_enabled then
		footer_text = parseFooterText(HL_SETT.hl_footer_text, chosen_item, sidecar)
	end
	return quote_text, footer_text
end

local function buildHighlightWidget(quote_text, footer_text, fonts, dimen, max_wid, avail_h, colors)
	local hl_footer_widget
	if footer_text then
		local footer_height = avail_h - dimen.footer_clearance
		local footer_width = max_wid - measureTextWidth("— ", fonts.footer_font)
		if footer_width >= 1 and footer_height >= 1 then
			local footer = buildTextField(
				footer_text, fonts.footer_font, footer_height, footer_width, false, false, colors, colors.footer
			)
			if #footer > 0 then
				local prefix = buildTextField(
					"— ", fonts.footer_font, footer_height, max_wid, true, false, colors, colors.footer
				)
				hl_footer_widget = VerticalGroup:new{
					VerticalSpan:new{width = dimen.footer_clearance},
					HorizontalGroup:new{align = "top", prefix, footer},
				}
			end
		end
	end

	local hl_wgt_max_h = hl_footer_widget and (avail_h - hl_footer_widget:getSize().h) or avail_h
	local highlight_widget = buildTextField(
								quote_text,
								fonts.highlight_font,
								hl_wgt_max_h,
								max_wid,
								true,
								true,
								colors
	)
	if #highlight_widget == 0 and hl_footer_widget then
		hl_footer_widget:free()
		hl_footer_widget = nil
		highlight_widget = buildTextField(
			quote_text, fonts.highlight_font, avail_h, max_wid, true, true, colors
		)
	end
	if #highlight_widget == 0 then return nil end
	local accent_height = highlight_widget:getSize().h

	if HL_SETT.show_accent_line then
		local highlight_accent = LineWidget:new{
								background = colors.footer,
								dimen = Geom:new{
									w = dimen.line_width,
									h = accent_height,
								},
		}
		highlight_widget = HorizontalGroup:new{
			align = "top",
			highlight_accent,
			HorizontalSpan:new{width = dimen.line_clearance},
			highlight_widget,
		}
	end

	if hl_footer_widget then
		highlight_widget = VerticalGroup:new{
				align = "left",
				highlight_widget,
				hl_footer_widget,
		}
	end
	return highlight_widget
end

local function wrapInStyledCard(content_widget, style, dimen, screen_w, colors)
	local card_inner = content_widget
	if style.span_screen then
		-- stretch the content group to the full screen width so the
		-- FrameContainer ends up spanning screen_w, edge to edge.
		local content_size = content_widget:getSize()
		card_inner = LeftContainer:new{
				dimen = Geom:new{
					w = screen_w - 2 * (dimen.padding + dimen.border_size),
					h = content_size.h,
				},
				content_widget,
		}
	end
	local card = FrameContainer:new{
		background = colors.bg,
		color = colors.border,
		radius = dimen.corner_radius,
		margin = 0,
		bordersize = dimen.border_size,
		padding = dimen.padding,
		card_inner,	--positional child: FrameContainer reads self[1]
	}
	local shadow_off = dimen.shadow_offset
	if style.radius_from_height then
		-- pill: round the card into a lozenge once its height is known,
		-- then widen the side padding up to the cap radius (as far as the
		-- screen allows, accounting for drop shadow) so the text sits on
		-- the straight section of the pill instead of spilling onto the curves.
		local half_h = math.floor(card:getSize().h / 2)
		local content_w = card[1]:getSize().w
		local max_pad_x = math.floor(
			(screen_w - 2 * dimen.margin - content_w - 2 * dimen.border_size - shadow_off) / 2)
		local pad_x = math.max(dimen.padding, math.min(half_h, max_pad_x))
		card.padding_left = pad_x
		card.padding_right = pad_x
		card.radius = half_h
	end
	-- composite a hard offset drop shadow behind the card so it reads
	-- as a card floating above the cover.
	local card_layer = card
	if shadow_off > 0 then
		local csize = card:getSize()
		local off = shadow_off
		local shadow_box = FrameContainer:new{
			background = colors.shadow,
			radius = card.radius,
			bordersize = 0,
			margin = 0,
			padding = 0,
			Widget:new{ dimen = Geom:new{ w = csize.w, h = csize.h } },
		}
		-- push the shadow down-right, then stack the card on top of it.
		local shadow_layer = VerticalGroup:new{
			align = "left",
			VerticalSpan:new{ width = off },
			HorizontalGroup:new{
				HorizontalSpan:new{ width = off },
				shadow_box,
			},
		}
		card_layer = OverlapGroup:new{
			dimen = Geom:new{ w = csize.w + off, h = csize.h + off },
			shadow_layer,	-- painted first (behind)
			card,			-- painted on top, at the top-left
		}
	end

	-- Reserve clearance on each edge so the card and its shadow can be
	-- positioned together by KOReader's CustomPositionContainer.
	return HorizontalGroup:new{
		HorizontalSpan:new{ width = dimen.margin },
		VerticalGroup:new{
			align = "left",
			VerticalSpan:new{ width = dimen.margin },
			card_layer,
			VerticalSpan:new{ width = dimen.margin },
		},
		HorizontalSpan:new{ width = dimen.margin },
	}
end

local og_uiMan_show = UIManager.show

function UIManager:show(widget, ...)
	if not shouldInterceptScreensaver(widget) then
		return og_uiMan_show(self, widget, ...)
	end

	local screen_w, screen_h = Screen:getWidth(), Screen:getHeight()
	local last_file = G_reader_settings:readSetting("lastfile")
	local ui_instance = require("apps/reader/readerui").instance or
				require("apps/filemanager/filemanager").instance
	local sidecar = resolveSidecar(last_file, ui_instance)

	local style = STYLE_DEFS[getBannerStyle()]
	local colors = resolveCardColors(style)
	local dimen_ = resolveDimensions(style)
	local font_ = resolveFonts()

	--card chrome (padding + margin + border, on each side), used to
	--keep the card within the configured max width and height
	local chrome = dimen_.padding + dimen_.margin + dimen_.border_size
	local overflow_h = chrome * 2 + dimen_.shadow_offset
	local overflow_w = chrome * 2
	local overflow_w_hl = HL_SETT.show_accent_line and
							(overflow_w + dimen_.line_clearance + dimen_.line_width) or
							overflow_w

	--intercept the custom position container and child.
	local cus_pos_container = widget[1][1][2]
	local orig_sleep_widget = cus_pos_container.widget
	local orig_sleep_text = orig_sleep_widget.text

	local title_text
	if ui_instance and ui_instance.document and ui_instance.toc and ui_instance.bookinfo then
		title_text = ui_instance.bookinfo:expandString(B_SETT.title_text, last_file) or "N/A"
	else
		title_text = BookInfo:expandString(B_SETT.title_text, last_file) or "N/A"
	end

	local random_highlight, footer_text_parsed = selectHighlight(sidecar, last_file)
	local highlightEnabled = random_highlight ~= nil and screen_w - overflow_w_hl - dimen_.shadow_offset >= 1
	local available_width = screen_w - (highlightEnabled and overflow_w_hl or overflow_w)
	local absolute_max = available_width - dimen_.shadow_offset
	if absolute_max < 1 then return og_uiMan_show(self, widget, ...) end

	local max_wid
	if style.span_screen then
		--full-width style: the card stretches across the screen anyway,
		--so let the text use all the room the chrome leaves over
		max_wid = available_width
	elseif not highlightEnabled then
		max_wid = B_SETT.max_width_hl_off and
					B_SETT.max_width_hl_off >= 20 and
					B_SETT.max_width_hl_off <= 100 and
					(B_SETT.max_width_hl_off / 100 * screen_w) or
					screen_w * 0.4
		max_wid = max_wid - overflow_w
	else
		max_wid = B_SETT.max_width_hl_on and
					B_SETT.max_width_hl_on >= 20 and
					B_SETT.max_width_hl_on <= 100 and
					(B_SETT.max_width_hl_on / 100 * screen_w) or
					screen_w * 0.6
		max_wid = max_wid - overflow_w_hl
	end

	-- Expand max_wid if any word is longer than the configured width
	max_wid = math.max(max_wid, getMaxWordWidth(title_text, font_.title_font))
	max_wid = math.max(max_wid, getMaxWordWidth(orig_sleep_text, font_.stats_font))
	if highlightEnabled then
		max_wid = math.max(max_wid, getMaxWordWidth(random_highlight, font_.highlight_font))
		if footer_text_parsed then
			max_wid = math.max(max_wid, getMaxWordWidth(footer_text_parsed, font_.footer_font) + measureTextWidth("— ", font_.footer_font))
		end
	end

	-- Ensure max_wid doesn't exceed screen width (minus overflow padding
	-- and drop-shadow peek)
	max_wid = math.max(1, math.min(max_wid, absolute_max))

	local max_height = B_SETT.max_height and
						B_SETT.max_height >= 20 and
						B_SETT.max_height <= 100 and
						(B_SETT.max_height / 100 * screen_h) or
						screen_h * 0.5
	max_height = max_height - overflow_h
	if max_height < 1 then return og_uiMan_show(self, widget, ...) end

	local title_widget = buildTextField(title_text, font_.title_font, max_height, max_wid, true, false, colors)
	local title_dimen = title_widget:getSize()

	local stats_widget = buildTextField(orig_sleep_text, font_.stats_font, max_height - title_dimen.h, max_wid, false, false, colors)
	local stats_dimen = stats_widget:getSize()

	local content_widget = VerticalGroup:new{
		align = "left",
		title_widget,
		stats_widget,
	}

	local avail_h = max_height - title_dimen.h - stats_dimen.h - dimen_.hl_wgt_clearance
	if highlightEnabled and avail_h >= 1 then
		local highlight_widget = buildHighlightWidget(
			random_highlight, footer_text_parsed, font_, dimen_, max_wid, avail_h, colors
		)
		if highlight_widget then
			table.insert(content_widget, VerticalSpan:new{width = dimen_.hl_wgt_clearance})
			table.insert(content_widget, highlight_widget)
		end
	end
	if content_widget:getSize().h == 0 then return og_uiMan_show(self, widget, ...) end

	-- Full-width cards occupy the entire horizontal placement area.
	orig_sleep_widget:free()
	cus_pos_container.horizontal_position = style.span_screen and 0
		or BANNER_ALIGNMENT_POSITIONS[getSelectedAlignment()] or 0
	cus_pos_container.widget = wrapInStyledCard(content_widget, style, dimen_, screen_w, colors)

	return og_uiMan_show(self, widget, ...)
end
