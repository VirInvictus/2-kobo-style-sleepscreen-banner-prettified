-- Harness: runtime-test the sleepscreen banner patch outside KOReader.
-- Stubs every required module; widget classes implement real size
-- aggregation so the patch's assembly math can be asserted on.
--
-- usage: lua test/harness.lua   (from the repo root, or any cwd)

local PASS, FAIL = 0, 0
local function ok(cond, msg)
  if cond then PASS = PASS + 1 else FAIL = FAIL + 1; print("  FAIL: " .. msg) end
end

--------------------------------------------------------------------
-- fake widget classes
--------------------------------------------------------------------
local function mkclass(kind, getsize, on_new)
  local C = { _kind = kind }
  C.__index = C
  C.new = function(klass, props)
    local t = setmetatable({}, C)
    if props then for k, v in pairs(props) do rawset(t, k, v) end end
    t._kind = kind
    if on_new then on_new(t) end
    return t
  end
  C.getSize = getsize or function(self) return self.dimen or { w = 60, h = 20 } end
  C.free = function() end
  C.paintTo = function() end
  return C
end

local function sumChildren(self, horiz)
  local w, h = 0, 0
  for _, c in ipairs(self) do
    local cs = c.getSize and c:getSize() or { w = 0, h = 0 }
    if horiz then
      w = w + cs.w; h = math.max(h, cs.h)
    else
      h = h + cs.h; w = math.max(w, cs.w)
    end
  end
  return { w = w, h = h }
end

local function assertFace(self)
  assert(self.face ~= nil, tostring(self._kind) .. " requires a non-nil face (crashes in KOReader)")
end

local TextWidget      = mkclass("textwidget", function(self)
  assertFace(self)
  return { w = 8 * #(self.text or ""), h = 20 }
end, function(self)
  assertFace(self)
  assert(not self.text:find("\n", 1, true), "TextWidget is single-line")
end)
local TextBoxWidget   = mkclass("textboxwidget", function(self)
  local width = self.width or 400
  local lines = 0
  for line in ((self.text or "") .. "\n"):gmatch("(.-)\n") do
    lines = lines + math.max(1, math.ceil(#line / math.max(1, math.floor(width / 8))))
  end
  local height = lines * 20
  if self.height then
    local page_height = math.max(1, math.floor(self.height / 20)) * 20
    height = self.height_adjust and math.min(height, page_height) or self.height
  end
  return { w = width, h = height }
end, function(self)
  assertFace(self)
  assert(self.width == nil or self.width >= 1, "TextBoxWidget requires usable width")
  assert(self.height == nil or self.height >= 1, "TextBoxWidget requires usable height")
end)
local VerticalGroup   = mkclass("verticalgroup", function(self) return sumChildren(self, false) end)
local HorizontalGroup = mkclass("horizontalgroup", function(self) return sumChildren(self, true) end)
local VerticalSpan    = mkclass("verticalspan", function(self) return { w = 0, h = self.width or 0 } end)
local HorizontalSpan  = mkclass("horizontalspan", function(self) return { w = self.width or 0, h = 0 } end)
local FrameContainer  = mkclass("framecontainer", function(self)
  -- match the real widget: positional self[1] child, per-side padding
  local cs = self[1] and self[1]:getSize() or { w = 0, h = 0 }
  local pl = self.padding_left or self.padding or 0
  local pr = self.padding_right or self.padding or 0
  local pt = self.padding_top or self.padding or 0
  local pb = self.padding_bottom or self.padding or 0
  local b = self.bordersize or 0
  return { w = cs.w + pl + pr + 2 * b, h = cs.h + pt + pb + 2 * b }
end)
local LeftContainer   = mkclass("leftcontainer", function(self) return { w = self.dimen.w, h = self.dimen.h } end)
local LineWidget      = mkclass("linewidget", function(self) return { w = self.dimen.w, h = self.dimen.h } end)
local OverlapGroup    = mkclass("overlapgroup", function(self)
  if self.dimen then return { w = self.dimen.w, h = self.dimen.h } end
  return sumChildren(self, false)
end)
local PlainWidget     = mkclass("widget", function(self) return self.dimen or { w = 0, h = 0 } end)
--------------------------------------------------------------------
-- fake sidecar / settings / ui manager
--------------------------------------------------------------------
local sidecar
sidecar = {
  _flush_calls = 0,
  _use_page_labels = false,
  flush = function(self)
    self._flush_calls = self._flush_calls + 1
  end,
  isTrue = function(self, k)
    if k == "pagemap_use_page_labels" then return self._use_page_labels == true end
    return false
  end,
  readSetting = function(_, k)
    if k == "annotations" then return sidecar._annotations end
    if k == "doc_props" then return sidecar._props end
    return nil
  end,
  _annotations = {},
  _props = { title = "Test Book", authors = "An Author" },
}

local store = {
  screensaver_type = "cover",
  screensaver_show_message = true,
  screensaver_message_container = "banner",
  lastfile = "/books/test.epub",
}
local settings_writes = 0
local G_reader_settings = {
  readSetting = function(_, k) return store[k] end,
  saveSetting = function(_, k, v) settings_writes = settings_writes + 1; store[k] = v end,
  delSetting = function(_, k) settings_writes = settings_writes + 1; store[k] = nil end,
  isTrue = function(_, k) return store[k] == true end,
}

local UIManager = { passthrough = 0, last_widget = nil }
UIManager.show = function(self, widget)
  UIManager.passthrough = UIManager.passthrough + 1
  UIManager.last_widget = widget
end

local readermenu_calls, fm_calls = 0, 0
local function buildScreensaverTab(with_doc_toggle)
  local ss_items = {
    { text = "Wallpaper", sub_item_table = {} },
    { text = "Sleep screen message", sub_item_table = {} },
  }
  if with_doc_toggle then
    ss_items[3] = { text = "Do not show this book cover on sleep screen" }
  end
  return {
    {
      id = "setting",
      {
        id = "screen",
        sub_item_table = {
          { id = "screensaver", text = "Sleep screen", sub_item_table = ss_items },
        },
      },
    },
  }
end

local ReaderMenuStub = {
  setUpdateItemTable = function(self)
    readermenu_calls = readermenu_calls + 1
    if not self._preserve_tab then
      self.tab_item_table = buildScreensaverTab(true)
    end
  end,
}
local FileManagerMenuStub = {
  setUpdateItemTable = function(self)
    fm_calls = fm_calls + 1
    if not self._preserve_tab then
      self.tab_item_table = buildScreensaverTab(false)
    end
  end,
}

-- mirror real KOReader MenuSorter:findById traversal (ui/menusorter.lua:206-231)
local MenuSorterStub = {}
function MenuSorterStub:findById(tbl, needle_id)
  local items = {}
  for _, item in pairs(tbl) do
    if item ~= "KOMenu:menu_buttons" then
      table.insert(items, item)
    end
  end
  local k, v = next(items, nil)
  while k do
    local id_match = type(v) == "table" and v.id == needle_id
    local sub_table = type(v) == "table" and (v.sub_item_table or v)
    if id_match then
      return v
    elseif type(sub_table) == "table" then
      for _, item in pairs(sub_table) do
        if type(item) == "table" and item.id then
          table.insert(items, item)
        end
      end
    end
    k, v = next(items, k)
  end
end

local stub_screen_w, stub_screen_h = 1000, 1400
local ScreenStub = {
  night_mode = false,
  getWidth = function() return stub_screen_w end,
  getHeight = function() return stub_screen_h end,
  scaleBySize = function(_, n) return n end,
}

_G._ = function(s) return s end
_G.G_reader_settings = G_reader_settings

local face_calls = {}
local booklist_open_calls = 0
local stub_unopened = {}
local stub_title_text = "Test Title"
local stub_has_notoserif = true
local stub_blocked_fonts = {}
local stub_known_aliases = {
  cfont = true,
  tfont = true,
  infofont = true,
  ffont = true,
  smallinfofont = true,
  x_smallinfofont = true,
  xx_smallinfofont = true,
}
local default_month_trans = setmetatable({}, { __index = function(_, k) return k:lower() end })
local datetime_stub = { shortMonthTranslation = default_month_trans }

-- hoisted above the stubs table so the getFace closure can see it (a
-- local is not in scope inside its own table constructor); deliberately
-- NOT alphabetical, so the picker's sort is actually exercised
local stub_fontlist = {
  "/mnt/us/koreader/fonts/noto/NotoSans-Regular.ttf",
  "/mnt/us/koreader/fonts/relaxed-core-fonts/Libron_R-Regular.ttf",
  "/mnt/us/koreader/fonts/relaxed-core-fonts/Libron_R-Bold.ttf",
  "/mnt/us/koreader/fonts/relaxed-core-fonts/Libron_R-Italic.ttf",
}

local colors = {}
for value = 0, 255 do
  colors[value] = { value = value, invert = function(self) return colors[255 - self.value] end }
end
local bb = { COLOR_WHITE = colors[255], COLOR_BLACK = colors[0] }
for level = 1, 9 do bb["COLOR_GRAY_" .. level] = colors[17 * level] end

local InfoMessageStub = mkclass("infomessage")
local screensaver_setup_calls, screensaver_show_calls, screensaver_cleanup_calls = 0, 0, 0
local suppress_screensaver_message = false
local settings_error_during_preview = false
local ScreensaverStub = {
  setup = function(self)
    screensaver_setup_calls = screensaver_setup_calls + 1
    self.show_message = not suppress_screensaver_message
  end,
  show = function(self)
    screensaver_show_calls = screensaver_show_calls + 1
    if settings_error_during_preview then error("preview test error") end
    local with_gesture_lock = G_reader_settings:readSetting("screensaver_delay") == "gesture"
    local textbox = { text = "page 1 of 400", free = function() end }
    local cuspos = { widget = textbox }
    local overlap = { { cover = true }, cuspos }
    local widget = { { overlap }, name = "ScreenSaver" }
    widget.onTap = function() self:cleanup() end
    widget.onAnyKeyPressed = widget.onTap
    self.screensaver_widget = widget
    UIManager:show(widget)
    if with_gesture_lock then
      self.screensaver_lock_widget = { name = "ScreenSaverLock" }
      UIManager:show(self.screensaver_lock_widget)
    end
  end,
  cleanup = function(self)
    screensaver_cleanup_calls = screensaver_cleanup_calls + 1
    self.show_message = nil
    self.screensaver_widget = nil
    self.screensaver_lock_widget = nil
  end,
}

local stubs = {
  ["ui/screensaver"] = ScreensaverStub,
  ["ui/widget/infomessage"] = InfoMessageStub,
  ["ffi/blitbuffer"] = bb,
  ["apps/filemanager/filemanagerbookinfo"] = { expandString = function() return stub_title_text end },
  ["ui/widget/booklist"] = {
    hasBookBeenOpened = function(file)
      return file ~= nil and file ~= "" and not stub_unopened[file]
    end,
    getDocSettings = function(file)
      -- mirror the real DocSettings:open: a nil path is a hard error on
      -- device (it crashes in getSidecarFilename). dot-called: (file).
      assert(file ~= nil, "DocSettings:open(nil) crashes on device")
      booklist_open_calls = booklist_open_calls + 1
      return sidecar
    end,
  },
  ["datetime"] = datetime_stub,
  ["device"] = { screen = ScreenStub },
  ["ui/font"] = { getFace = function(self, font, size)
    assert(type(size) == "number" and size > 0, "Font:getFace expects a usable explicit size")
    face_calls[#face_calls + 1] = { font = font, size = size }
    if type(font) ~= "string" or stub_blocked_fonts[font] then return nil end
    if stub_known_aliases[font] then
      return { stubface = true, name = font, size = size }
    end
    if stub_has_notoserif and (font == "NotoSerif-Regular.ttf" or font == "NotoSerif-Italic.ttf") then
      return { stubface = true, name = font, size = size }
    end
    -- mirror the real face loader: discovered paths load, unknown paths
    -- or arbitrary unknown names return nil
    if font:find("/", 1, true) then
      for _, p in ipairs(stub_fontlist) do
        if p == font then return { stubface = true, name = font, size = size } end
      end
    end
    return nil
  end },
  ["fontlist"] = {
    fontlist = stub_fontlist,
    getFontList = function(self) return self.fontlist end,
  },
  ["ui/menusorter"] = MenuSorterStub,
  ["ffi/util"] = { template = function(fmt, ...) local t = { ... } return (tostring(fmt):gsub("%%1", tostring(t[1] or ""))) end },
  ["ui/elements/reader_menu_order"] = { setting = { "screen", "status_bar" } },
  ["ui/elements/filemanager_menu_order"] = { setting = { "screen", "status_bar" } },
  ["ui/size"] = { padding = { large = 10 } },
  ["ui/geometry"] = { new = function(_, t) return t end },
  ["ui/uimanager"] = UIManager,
  ["util"] = {
    trim = function(s) if not s then return s end return ((s:gsub("^%s+", "")):gsub("%s+$", "")) end,
    splitToArray = function(str, sep, capture_empty_entity)
      local out = {}
      if not str then return out end
      local i = 1
      while true do
        local s, e = str:find(sep, i)
        if not s then
          if i <= #str or capture_empty_entity then
            out[#out + 1] = str:sub(i)
          end
          break
        end
        if i < s or capture_empty_entity ~= false then
          out[#out + 1] = str:sub(i, s - 1)
        end
        i = e + 1
      end
      return out
    end,
    splitToChars = function(s)
      local t = {}
      for ch in s:gmatch("[\1-\127\192-\255][\128-\191]*") do t[#t + 1] = ch end
      return t
    end,
  },
  ["ui/widget/textwidget"] = TextWidget,
  ["ui/widget/textboxwidget"] = TextBoxWidget,
  ["ui/widget/verticalgroup"] = VerticalGroup,
  ["ui/widget/horizontalgroup"] = HorizontalGroup,
  ["ui/widget/verticalspan"] = VerticalSpan,
  ["ui/widget/horizontalspan"] = HorizontalSpan,
  ["ui/widget/container/framecontainer"] = FrameContainer,
  ["ui/widget/container/leftcontainer"] = LeftContainer,
  ["ui/widget/linewidget"] = LineWidget,
  ["ui/widget/overlapgroup"] = OverlapGroup,
  ["ui/widget/widget"] = PlainWidget,
  ["apps/reader/readerui"] = { instance = nil },
  ["apps/filemanager/filemanager"] = { instance = nil },
  ["apps/reader/modules/readermenu"] = ReaderMenuStub,
  ["apps/filemanager/filemanagermenu"] = FileManagerMenuStub,
}
for name, mod in pairs(stubs) do package.loaded[name] = mod end

local og_readermenu_set = ReaderMenuStub.setUpdateItemTable
local og_fm_set = FileManagerMenuStub.setUpdateItemTable
-- resolve the patch relative to this script (test/ -> repo root)
local here = arg[0]:match("^(.*)[/\\]") or "."
dofile(here .. "/../2-kobo-style-sleepscreen-banner.lua")
print("== T1: menu hooks installed ==")
ok(ReaderMenuStub.setUpdateItemTable ~= og_readermenu_set, "readermenu.setUpdateItemTable wrapped")
ok(FileManagerMenuStub.setUpdateItemTable ~= og_fm_set, "filemanagermenu.setUpdateItemTable wrapped")

print("== T2: banner menu injected into Gear -> Screen -> Sleep screen (#20) ==")
local reader_order = stubs["ui/elements/reader_menu_order"]
local fm_order = stubs["ui/elements/filemanager_menu_order"]
local mi = { menu_items = {} }
ReaderMenuStub.setUpdateItemTable(mi)
local r_ss = MenuSorterStub:findById(mi.tab_item_table, "screensaver")
ok(r_ss ~= nil and #r_ss.sub_item_table == 4, "Reader Sleep screen has 4 entries after injection")
ok(r_ss.sub_item_table[3] and r_ss.sub_item_table[3].id == "banner_style",
  "Reader places Banner style at index 3 right after Sleep screen message")
ok(r_ss.sub_item_table[3].separator == true,
  "Reader sets separator on Banner style above Do not show cover toggle")
ok(r_ss.sub_item_table[4] and r_ss.sub_item_table[4].text == "Do not show this book cover on sleep screen",
  "Reader preserves Do not show cover toggle at index 4")
ok(#reader_order.setting == 2, "reader_menu_order.setting is not mutated")
ok(mi.menu_items.banner_style == nil, "top-level menu_items is not polluted")

-- idempotency when setUpdateItemTable runs again on the same tab_item_table
mi._preserve_tab = true
ReaderMenuStub.setUpdateItemTable(mi)
local count = 0
for _, item in ipairs(r_ss.sub_item_table) do
  if type(item) == "table" and item.id == "banner_style" then count = count + 1 end
end
ok(count == 1, "no duplicate banner_style entry on rebuild")

local mi2 = { menu_items = {} }
FileManagerMenuStub.setUpdateItemTable(mi2)
local fm_ss = MenuSorterStub:findById(mi2.tab_item_table, "screensaver")
ok(fm_ss ~= nil and #fm_ss.sub_item_table == 3, "File Manager Sleep screen has 3 entries after injection")
ok(fm_ss.sub_item_table[3] and fm_ss.sub_item_table[3].id == "banner_style",
  "FM places Banner style at index 3 right after Sleep screen message")
ok(not fm_ss.sub_item_table[3].separator, "FM omits trailing separator when no toggle follows")
ok(#fm_order.setting == 2, "filemanager_menu_order.setting is not mutated")
ok(readermenu_calls == 2, "readermenu wrapper delegates to original setUpdateItemTable")
ok(fm_calls == 1, "filemanagermenu wrapper delegates to original setUpdateItemTable")

-- safe no-op when screensaver is absent/disabled
local mi_disabled = { menu_items = {}, _preserve_tab = true, tab_item_table = { { id = "setting", { id = "screen", sub_item_table = {} } } } }
local ran_dis, err_dis = pcall(ReaderMenuStub.setUpdateItemTable, mi_disabled)
ok(ran_dis, "missing/disabled screensaver node degrades cleanly (" .. tostring(err_dis) .. ")")

local bs = r_ss.sub_item_table[3]
ok(bs.text == "Banner style", "entry text")
local sub = bs.sub_item_table
ok(sub[1] and sub[1].text_func() == "Message style: Floating card" and #sub[1].sub_item_table == 6,
  "Message style shows the active default and lists five looks")
ok(sub[2] and sub[2].text_func() == "Card color: Default" and #sub[2].sub_item_table == 4,
  "Card color shows Default and lists three explicit colors")
ok(sub[3] and sub[3].text_func() == "Card alignment: Left" and #sub[3].sub_item_table == 4,
  "Card alignment starts on the left and lists three explicit positions")
ok(sub[4] and sub[4].text == "Fonts" and #sub[4].sub_item_table == 4, "Fonts: 4 roles")
ok(sub[4].separator == true, "separator before Preview banner action")
ok(sub[5] and sub[5].text == "Preview banner" and type(sub[5].callback) == "function", "Preview banner action entry present")

local radios = {}
for _, it in ipairs(sub[1].sub_item_table) do radios[it.text] = it end
local default_style = radios["Default (from the config file): Floating card"]
ok(default_style.checked_func(), "the only checked style row is the labeled default")
ok(not radios["Floating card"].checked_func(), "explicit Floating card is unchecked before any pick")
radios["Pill"].callback()
ok(store.screensaver_banner_style == "pill", "style callback persists")
ok(radios["Pill"].checked_func() == true, "checked_func follows persisted choice")
ok(not default_style.checked_func(), "reset unchecked while a pick is stored")
ok(sub[1].text_func() == "Message style: Pill", "style row updates after a pick")
default_style.callback()
ok(store.screensaver_banner_style == nil, "reset entry clears the pick")
ok(sub[1].text_func() == "Message style: Floating card", "style row rereads the config default after reset")

local role = sub[4].sub_item_table[1] -- Title font
local list = role.sub_item_table_func()
ok(#list == 5, "font list = Default + 4 discovered fonts")
ok(list[1].checked_func() == true, "Default checked when nothing persisted")
local libron_path = "/mnt/us/koreader/fonts/relaxed-core-fonts/Libron_R-Bold.ttf"
ok(list[2].text == "Libron_R-Bold.ttf" and list[2].checked_func() == false, "unpicked font unchecked")
ok(list[2].text == "Libron_R-Bold.ttf" and list[3].text == "Libron_R-Italic.ttf"
  and list[4].text == "Libron_R-Regular.ttf" and list[5].text == "NotoSans-Regular.ttf",
  "font picker sorted alphabetically (stub fontlist is deliberately shuffled)")
list[2].callback()
ok(store.screensaver_banner_title_font == libron_path, "font pick persists full path")
ok(list[2].checked_func() == true and not list[1].checked_func(), "checked state follows pick")
ok(tostring(role.text_func()):find("Libron_R%-Bold") ~= nil, "role label shows picked font")
list[1].callback()
ok(store.screensaver_banner_title_font == nil, "Default entry clears the pick")

print("== T3: show() guards pass through untouched widgets ==")
UIManager.passthrough = 0
UIManager:show(nil)
ok(UIManager.passthrough == 1, "nil widget passes through")
UIManager:show({ name = "NotAScreensaver" })
ok(UIManager.passthrough == 2, "non-screensaver widget passes through")
local w_wrong = { { { { {} }, { widget = { text = "x", free = function() end } } } }, name = "ScreenSaver" }
store.screensaver_message_container = "box"
UIManager:show(w_wrong)
ok(UIManager.passthrough == 3, "non-banner container passes through")
store.screensaver_message_container = "banner"
store.screensaver_show_message = false
UIManager:show(w_wrong)
ok(UIManager.passthrough == 4, "screensaver_show_message = false passes through")
store.screensaver_show_message = true
store.screensaver_type = "image_file"
UIManager:show(w_wrong)
ok(UIManager.passthrough == 5, "wrong screensaver_type passes through")
store.screensaver_type = "cover"
print("== T4: assembly per style ==")

local function makeWidget(text)
  local textbox = { text = text or "page 1 of 400", free = function() end }
  local cuspos = { widget = textbox }
  local overlap = { { cover = true }, cuspos }
  local widget = { { overlap }, name = "ScreenSaver" }
  return widget, cuspos
end

-- walk: cuspos.widget -> HorizontalGroup(margin span, VerticalGroup(margin span, card_layer))
local function getCardLayer(cuspos)
  local outer = cuspos.widget
  local vg = outer[2]
  return vg[2], vg
end

local function getCardContent(cuspos)
  local layer = getCardLayer(cuspos)
  local card = layer._kind == "overlapgroup" and layer[2] or layer
  return card[1]._kind == "leftcontainer" and card[1][1] or card[1]
end

local function runStyle(style, with_hl)
  store.screensaver_banner_style = style
  sidecar._annotations = with_hl and {
    { text = "A memorable quote", drawer = "underscore", datetime = "2025-08-01 12:30", pageno = 42, chapter = "Chapter 1" },
  } or {}
  local widget, cuspos = makeWidget()
  UIManager.passthrough = 0
  UIManager:show(widget)
  assert(UIManager.passthrough == 1, "patch swallowed the show call for " .. style)
  return cuspos
end

-- floating_card
do
  print("  -- floating_card")
  local cuspos = runStyle("floating_card", true)
  ok(cuspos.horizontal_position == 0, "custom position pinned left")
  local layer = getCardLayer(cuspos)
  ok(layer._kind == "overlapgroup", "drop shadow overlap group present")
  local card = layer[2]
  ok(card._kind == "framecontainer", "framed card")
  ok(layer.dimen.w == card:getSize().w + 6 and layer.dimen.h == card:getSize().h + 6, "shadow offset 6px peek")
  ok(card.radius == 8, "floating card radius from B_SETT (8)")
  ok(card[1]._kind == "verticalgroup", "content is a vertical group")
  ok(#card[1] == 4, "title+stats+span+highlight (4 children)")
  ok(card:getSize().w <= 1000, "card fits the screen")
end

-- pill
do
  print("  -- pill")
  local cuspos = runStyle("pill", true)
  local layer = getCardLayer(cuspos)
  ok(layer._kind == "overlapgroup", "pill keeps its shadow")
  local card = layer[2]
  local half_h = math.floor(card:getSize().h / 2)
  ok(card.radius == half_h and half_h > 0, "pill radius = height/2 (" .. tostring(card.radius) .. ")")
  ok(card.padding_left == half_h and card.padding_right == half_h, "caps get padding up to the cap radius")
  ok(card:getSize().w >= card[1]:getSize().w + 2 * half_h, "card fully covers the text including the caps")
  ok(layer[1][2][2]._kind == "framecontainer", "shadow box is framed")
  ok(layer[1][2][2].radius == half_h, "shadow follows the pill radius")
end

-- full_width
do
  print("  -- full_width")
  local cuspos = runStyle("full_width", true)
  local layer = getCardLayer(cuspos)
  ok(layer._kind == "framecontainer", "no shadow layer for full width")
  ok(layer:getSize().w == 1000, "card spans exactly screen_w (got " .. tostring(layer:getSize().w) .. ")")
  ok(layer.radius == 0, "square corners")
  local inner = layer[1]
  ok(inner._kind == "leftcontainer", "content stretched via LeftContainer")
  ok(inner.dimen.w == 1000 - 2 * (15 + 1), "inner width = screen_w minus chrome")
end

-- outlined
do
  print("  -- outlined")
  local cuspos = runStyle("outlined", true)
  local layer = getCardLayer(cuspos)
  ok(layer._kind == "framecontainer", "no shadow layer for outlined")
  ok(layer.bordersize == 5, "extra-thick 5px border")
  ok(layer.radius == 8, "keeps rounded corners")
  ok(layer.color ~= layer.background, "outlined border contrasts with card background under default B_SETT")
end

-- bracketed
do
  print("  -- bracketed")
  local cuspos = runStyle("bracketed", true)
  local layer = getCardLayer(cuspos)
  ok(layer._kind == "framecontainer", "flat box is a framed card")
  ok(layer.bordersize == 0 and layer.radius == 0, "no border, square corners")
  ok(layer:getSize().w >= layer[1]:getSize().w, "background covers the full text")
end

print("== T5: highlight handling (phase 2) ==")
do
  store.screensaver_banner_style = "floating_card"
  sidecar._annotations = {}
  local w, cp = makeWidget()
  UIManager:show(w)
  ok(#getCardContent(cp) == 2, "no highlight section when book has none")
  sidecar._annotations = { { text = "   ", drawer = "underscore" } }
  w, cp = makeWidget()
  UIManager:show(w)
  ok(#getCardContent(cp) == 2, "empty-text highlight skipped")
end

local function used(font)
  for i = #face_calls, 1, -1 do
    if face_calls[i].font == font then return true end
  end
  return false
end

print("== T6: font resolution at draw time ==")
do
  store.screensaver_banner_style = "floating_card"
  sidecar._annotations = {}
  local w = makeWidget()
  UIManager:show(w)
  ok(used("/mnt/us/koreader/fonts/relaxed-core-fonts/Libron_R-Bold.ttf"), "title resolved to discovered Libron_R-Bold.ttf path")
  ok(used("cfont"), "stats falls back to cfont alias")
  ok(used("/mnt/us/koreader/fonts/relaxed-core-fonts/Libron_R-Regular.ttf"), "footer resolved to discovered Libron_R-Regular.ttf path")
  ok(used("/mnt/us/koreader/fonts/relaxed-core-fonts/Libron_R-Italic.ttf"), "highlight resolved to discovered Libron_R-Italic.ttf path")
  store.screensaver_banner_title_font = "/mnt/us/koreader/fonts/noto/NotoSans-Regular.ttf"
  face_calls = {}
  w = makeWidget()
  UIManager:show(w)
  ok(used("/mnt/us/koreader/fonts/noto/NotoSans-Regular.ttf"), "persisted font pick wins over B_SETT default")
  store.screensaver_banner_title_font = nil
end

print("== T7: '%' sneaking into a substituted value must not crash the footer ==")
do
  store.screensaver_banner_style = "floating_card"
  sidecar._annotations = {
    { text = "certain to 100% precision", drawer = "underscore", datetime = "2025-08-01 12:30%x", pageno = 42, chapter = "Ch. 4: 50% off" },
  }
  sidecar._props = { title = "The 100% Solution", authors = "A. Writer" }
  local w, cp = makeWidget()
  local ran, err = pcall(UIManager.show, UIManager, w)
  ok(ran, "show() survives % in substituted values (" .. tostring(err) .. ")")
  if ran then
    ok(#getCardContent(cp) == 4, "highlight + footer still assembled")
  end
  sidecar._props = { title = "Test Book", authors = "An Author" }
end

print("== T8: stale persisted font path falls back to the config default ==")
do
  store.screensaver_banner_style = "floating_card"
  sidecar._annotations = {}
  -- pick a font, then pretend the file vanished from the device
  store.screensaver_banner_title_font = "/mnt/us/koreader/fonts/gone/GoneFont.ttf"
  face_calls = {}
  local w = makeWidget()
  UIManager:show(w)
  ok(used("/mnt/us/koreader/fonts/relaxed-core-fonts/Libron_R-Bold.ttf"),
    "stale pick falls back to the B_SETT config name, not straight to cfont")
  store.screensaver_banner_title_font = nil
end

print("== T9: highlight style filter uses KOReader's real drawer names ==")
do
  store.screensaver_banner_style = "floating_card"
  -- strikeout is a real KOReader drawer but is off in allowed_hl_styles
  sidecar._annotations = {
    { text = "struck through note", drawer = "strikeout", datetime = "2025-08-01 12:30", pageno = 7, chapter = "Ch." },
  }
  local w, cp = makeWidget()
  UIManager:show(w)
  ok(#getCardContent(cp) == 2, "strikeout-drawer highlight excluded while the style is off")
  local f = io.open(here .. "/../2-kobo-style-sleepscreen-banner.lua")
  local src = f and f:read("*a") or ""
  if f then f:close() end
  ok(src:find("strikethrough%s*=%s*false") == nil, "no 'strikethrough' key in allowed_hl_styles (KOReader's drawer is 'strikeout')")
  ok(src:find("strikeout%s*=%s*false") ~= nil, "strikeout key present in allowed_hl_styles (off by default)")
end

print("== T10: sleeping with no lastfile must not crash ==")
do
  store.screensaver_banner_style = "floating_card"
  -- a highlight exists, but there is no book (file manager sleep, or no
  -- book opened yet): getDocSettings(nil) is a hard error on device, so
  -- the patch must skip the sidecar entirely
  sidecar._annotations = {
    { text = "quote without a book", drawer = "underscore", datetime = "2025-08-01 12:30", pageno = 3, chapter = "C" },
  }
  store.lastfile = nil
  local w, cp = makeWidget()
  local ran, err = pcall(UIManager.show, UIManager, w)
  ok(ran, "no lastfile: show() survives (" .. tostring(err) .. ")")
  if ran then
    ok(#getCardContent(cp) == 2, "no lastfile: banner renders without the highlight section")
  end
  store.lastfile = "/books/test.epub"
end

-- helper: collect all TextWidget / TextBoxWidget leaves in a widget tree
local function collectTextWidgets(node, out)
  out = out or {}
  if type(node) ~= "table" then return out end
  if node._kind == "textwidget" or node._kind == "textboxwidget" then
    out[#out + 1] = node
  end
  for i = 1, #node do
    collectTextWidgets(node[i], out)
  end
  if node.widget then collectTextWidgets(node.widget, out) end
  return out
end

-- helper: load an isolated copy of the patch with source overrides (Lua 5.4 + LuaJIT)
local load_chunk = loadstring or load
local function runWithPatchedSource(edits, fn)
  local f = assert(io.open(here .. "/../2-kobo-style-sleepscreen-banner.lua", "r"))
  local src = f:read("*a")
  f:close()
  for _, e in ipairs(edits) do
    local replaced, count = src:gsub(e[1], e[2], 1)
    assert(count == 1, "expected 1 replacement for pattern: " .. e[1])
    src = replaced
  end
  local saved_show = UIManager.show
  local saved_rm = ReaderMenuStub.setUpdateItemTable
  local saved_fm = FileManagerMenuStub.setUpdateItemTable
  ReaderMenuStub.setUpdateItemTable = og_readermenu_set
  FileManagerMenuStub.setUpdateItemTable = og_fm_set
  UIManager.show = function(self, widget)
    UIManager.passthrough = UIManager.passthrough + 1
  end
  local chunk = assert(load_chunk(src, "patched_banner.lua"))
  chunk()
  local ran, err = pcall(fn)
  UIManager.show = saved_show
  ReaderMenuStub.setUpdateItemTable = saved_rm
  FileManagerMenuStub.setUpdateItemTable = saved_fm
  assert(ran, err)
end

print("== T11: read-only sidecar, live doc_settings, empty/unopened lastfile (#9) ==")
do
  store.screensaver_banner_style = "floating_card"
  sidecar._flush_calls = 0
  booklist_open_calls = 0
  sidecar._annotations = {
    { text = "Disk quote", drawer = "underscore", datetime = "2026-08-15 14:30:00", pageno = 10, chapter = "Ch 1" },
  }
  local w = makeWidget()
  UIManager:show(w)
  ok(sidecar._flush_calls == 0, "show() never calls Sidecar:flush()")
  ok(booklist_open_calls == 1, "disk BookList.getDocSettings used when book is not open in ReaderUI")

  -- empty lastfile treated like nil (no getDocSettings, no highlights)
  booklist_open_calls = 0
  store.lastfile = ""
  local w_empty, cp_empty = makeWidget()
  UIManager:show(w_empty)
  ok(booklist_open_calls == 0, "empty lastfile skips BookList.getDocSettings")
  ok(#getCardContent(cp_empty) == 2, "empty lastfile renders without highlights")

  -- unopened book skipped via BookList.hasBookBeenOpened
  store.lastfile = "/books/unopened.epub"
  stub_unopened["/books/unopened.epub"] = true
  local w_unopened, cp_unopened = makeWidget()
  UIManager:show(w_unopened)
  ok(booklist_open_calls == 0, "unopened lastfile skips BookList.getDocSettings")
  ok(#getCardContent(cp_unopened) == 2, "unopened lastfile renders without highlights")
  stub_unopened["/books/unopened.epub"] = nil

  -- live ReaderUI.instance.doc_settings preferred without disk reopen or flush
  store.lastfile = "/books/live.epub"
  local live_flush = 0
  local live_sidecar = {
    flush = function() live_flush = live_flush + 1 end,
    isTrue = function() return false end,
    readSetting = function(_, k)
      if k == "annotations" then
        return { { text = "Live in-memory highlight", drawer = "lighten", datetime = "2026-12-20 09:15:00", pageno = 99, chapter = "Live Ch" } }
      end
      if k == "doc_props" then return { title = "Live Title", authors = "Live Author" } end
      return nil
    end,
  }
  stubs["apps/reader/readerui"].instance = {
    document = { file = "/books/live.epub" },
    doc_settings = live_sidecar,
    toc = {},
    bookinfo = { expandString = function(self, template, file)
      ok(self == stubs["apps/reader/readerui"].instance.bookinfo
        and template == "%T" and file == "/books/live.epub", "live BookInfo receives the title template and book path")
      return "Live expanded title"
    end },
  }
  local w_live, cp_live = makeWidget()
  UIManager:show(w_live)
  ok(booklist_open_calls == 0, "live ui_instance.doc_settings avoids BookList.getDocSettings")
  ok(live_flush == 0, "live ui_instance.doc_settings is never flushed")
  local texts = collectTextWidgets(cp_live.widget)
  ok(texts[1].text == "Live expanded title", "ReaderUI expands the title with live BookInfo (#26)")
  local saw_live = false
  for _, tw in ipairs(texts) do
    if tw.text and tw.text:find("Live in%-memory highlight") then saw_live = true end
  end
  ok(saw_live, "live in-memory highlight rendered from ui_instance.doc_settings")
  stubs["apps/reader/readerui"].instance = nil
  store.lastfile = "/books/test.epub"
end

print("== T12: parseFooterText filtered item, date edge cases, all tokens & page labels (#10/#4) ==")
do
  store.screensaver_banner_style = "floating_card"
  sidecar._annotations = {
    { text = "Bookmark text", drawer = nil, datetime = "2020-01-01 01:02:03", pageno = 1, pageref = "i", chapter = "Bookmark Ch" },
    { text = "Struck highlight", drawer = "strikeout", datetime = "2021-02-02 03:04:05", pageno = 2, pageref = "ii", chapter = "Struck Ch" },
    { text = "Actual quote", drawer = "underscore", datetime = "2026-08-15 14:30:00", pageno = 42, pageref = "xlii", chapter = "Real Ch" },
  }
  local w, cp = makeWidget()
  UIManager:show(w)
  local joined = ""
  for _, tw in ipairs(collectTextWidgets(cp.widget)) do
    joined = joined .. "\n" .. tostring(tw.text)
  end
  ok(joined:find("Actual quote", 1, true) ~= nil, "selected allowed highlight rendered")
  ok(joined:find("saved on 15 aug '26 at 14:30", 1, true) ~= nil, "footer uses selected highlight's date/time, not unfiltered annotations[1]")

  -- missing month translation -> N/A, not double-spaced string
  datetime_stub.shortMonthTranslation = {}
  local w_m, cp_m = makeWidget()
  UIManager:show(w_m)
  local joined_m = ""
  for _, tw in ipairs(collectTextWidgets(cp_m.widget)) do
    joined_m = joined_m .. "\n" .. tostring(tw.text)
  end
  ok(joined_m:find("saved on N/A at 14:30", 1, true) ~= nil, "missing shortMonthTranslation falls back to N/A")
  datetime_stub.shortMonthTranslation = default_month_trans

  -- invalid calendar date (Feb 30) -> N/A
  sidecar._annotations = {
    { text = "Bad date quote", drawer = "underscore", datetime = "2026-02-30 08:05:00", pageno = 5, chapter = "Bad Ch" },
  }
  local w_d, cp_d = makeWidget()
  UIManager:show(w_d)
  local joined_d = ""
  for _, tw in ipairs(collectTextWidgets(cp_d.widget)) do
    joined_d = joined_d .. "\n" .. tostring(tw.text)
  end
  ok(joined_d:find("saved on N/A at 08:05", 1, true) ~= nil, "invalid calendar date falls back to N/A")

  -- all footer tokens + pagemap_use_page_labels (pageref vs pageno)
  sidecar._annotations = {
    { text = "Bookmark", drawer = nil, datetime = "2020-01-01 00:00:00", pageno = 1, pageref = "i", chapter = "Wrong" },
    { text = "Token quote", drawer = "underscore", datetime = "2026-08-15 14:30:00", pageno = 42, pageref = "xlii", chapter = "Real Ch" },
  }
  sidecar._props = { title = "Book T", authors = "Auth A" }
  runWithPatchedSource({
    { 'hl_footer_text = "saved on %%DT at %%HM"', 'hl_footer_text = "%%DT|%%HM|%%PG|%%C|%%A|%%T"' },
  }, function()
    sidecar._use_page_labels = false
    local wt1, cpt1 = makeWidget()
    UIManager:show(wt1)
    local j1 = ""
    for _, tw in ipairs(collectTextWidgets(cpt1.widget)) do j1 = j1 .. "\n" .. tostring(tw.text) end
    ok(j1:find("15 aug '26|14:30|42|Real Ch|Auth A|Book T", 1, true) ~= nil,
      "all footer tokens expand with pageno when pagemap_use_page_labels is false")

    sidecar._use_page_labels = true
    local wt2, cpt2 = makeWidget()
    UIManager:show(wt2)
    local j2 = ""
    for _, tw in ipairs(collectTextWidgets(cpt2.widget)) do j2 = j2 .. "\n" .. tostring(tw.text) end
    ok(j2:find("15 aug '26|14:30|xlii|Real Ch|Auth A|Book T", 1, true) ~= nil,
      "footer uses pageref when pagemap_use_page_labels is true")
    sidecar._use_page_labels = false
  end)
  sidecar._props = { title = "Test Book", authors = "An Author" }
end

print("== T13: live screen dimensions after rotation / resize (#7) ==")
do
  stub_screen_w, stub_screen_h = 800, 1200
  local cp_fw = runStyle("full_width", false)
  ok(getCardLayer(cp_fw):getSize().w == 800, "full_width reflects updated live screen width (800)")
  local cp_pill = runStyle("pill", true)
  ok(getCardLayer(cp_pill):getSize().w <= 800, "pill fits updated live screen width (800)")
  local cp_fc = runStyle("floating_card", false)
  ok(getCardLayer(cp_fc):getSize().w <= 800, "floating_card fits updated live screen width (800)")
  stub_screen_w, stub_screen_h = 1000, 1400
end

print("== T14: multiline TextWidget upgrade and black-on-black outlined contrast (#6/#8) ==")
do
  store.screensaver_banner_style = "floating_card"
  sidecar._annotations = {
    { text = "Line one\nLine two", drawer = "underscore", datetime = "2026-08-15 14:30:00", pageno = 1, chapter = "C" },
  }
  stub_title_text = "Short Title\nSubtitle"
  local w, cp = makeWidget()
  UIManager:show(w)
  local saw_nl_in_textwidget = false
  local saw_multiline_textbox = 0
  for _, tw in ipairs(collectTextWidgets(cp.widget)) do
    if tw._kind == "textwidget" and tw.text and tw.text:find("\n", 1, true) then
      saw_nl_in_textwidget = true
    end
    if tw._kind == "textboxwidget" and tw.text and tw.text:find("\n", 1, true) then
      saw_multiline_textbox = saw_multiline_textbox + 1
    end
  end
  ok(not saw_nl_in_textwidget, "no TextWidget receives a string containing newline")
  ok(saw_multiline_textbox == 2, "short multiline title and highlight both upgrade to TextBoxWidget")

  -- single-line short title and highlight stay compact TextWidget
  stub_title_text = "Brief"
  sidecar._annotations = {
    { text = "Short quote", drawer = "underscore", datetime = "2026-08-15 14:30:00", pageno = 1, chapter = "C" },
  }
  local ws, cps = makeWidget()
  UIManager:show(ws)
  local title_leaf = getCardContent(cps)[1][1]
  ok(title_leaf._kind == "textwidget", "single-line short title stays in compact TextWidget")
  stub_title_text = "Test Title"

  -- footer long-word expansion accounts for the trailing space in "— "
  runWithPatchedSource({
    { 'hl_footer_text = "saved on %%DT at %%HM"', 'hl_footer_text = "%%T"' },
  }, function()
    sidecar._annotations = {
      { text = "Short", drawer = "underscore", datetime = "2026-08-15 14:30:00", pageno = 1, chapter = "C" },
    }
    local long_word = string.rep("Z", 75) -- 600px > default hl_on text width
    sidecar._props = { title = long_word, authors = "A" }
    local wf, cpf = makeWidget("p1")
    UIManager:show(wf)
    local footer_leaf
    for _, tw in ipairs(collectTextWidgets(cpf.widget)) do
      if tw.text == long_word then footer_leaf = tw end
    end
    ok(footer_leaf ~= nil and footer_leaf._kind == "textwidget",
      "long footer word expands max_wid including trailing space of em-dash prefix without wrapping")
    sidecar._props = { title = "Test Book", authors = "An Author" }
  end)

  -- black-on-black outlined style also enforces contrasting white border
  runWithPatchedSource({
    { "border_color = 0,", "border_color = 1," },
    { "background = 0,", "background = 1," },
  }, function()
    local cp_dark = runStyle("outlined", false)
    local layer = getCardLayer(cp_dark)
    ok(layer.background == bb.COLOR_BLACK and layer.color == bb.COLOR_WHITE,
      "outlined style enforces contrasting white border on dark background")
  end)
end

print("== T15: missing NotoSerif falls back to cfont; font extensions recognized (#5) ==")
do
  store.screensaver_banner_style = "floating_card"
  sidecar._annotations = {
    { text = "Fallback quote", drawer = "underscore", datetime = "2026-08-15 14:30:00", pageno = 1, chapter = "C" },
  }
  stub_has_notoserif = false
  for _, p in ipairs(stub_fontlist) do stub_blocked_fonts[p] = true end
  face_calls = {}
  local w = makeWidget()
  local ran, err = pcall(UIManager.show, UIManager, w)
  ok(ran, "show() succeeds via cfont when NotoSerif-* and configured fonts are unavailable (" .. tostring(err) .. ")")
  ok(used("cfont"), "cfont used as final fallback")

  -- case-insensitive KOReader font extensions are treated as missing filenames, not aliases
  face_calls = {}
  for _, bad in ipairs({ "Missing.otf", "Missing.OTF", "Missing.TTF", "Missing.woff2" }) do
    store.screensaver_banner_title_font = bad
    local wb = makeWidget()
    UIManager:show(wb)
    ok(not used(bad), "missing font filename " .. bad .. " is not passed to Font:getFace as alias")
  end
  store.screensaver_banner_title_font = "tfont"
  face_calls = {}
  UIManager:show(makeWidget())
  ok(used("tfont"), "valid KOReader alias tfont passes through resolveFontPath")
  store.screensaver_banner_title_font = nil
  stub_blocked_fonts = {}
  stub_has_notoserif = true
end

print("== T16: positive types, multi-highlight non-repeat, quotes, dynamic width (#4) ==")
do
  -- positive document_cover and random_image interception
  store.screensaver_banner_style = "floating_card"
  sidecar._annotations = {}
  for _, stype in ipairs({ "document_cover", "random_image" }) do
    store.screensaver_type = stype
    local w, cp = makeWidget()
    UIManager:show(w)
    ok(cp.horizontal_position == 0 and getCardLayer(cp)._kind == "overlapgroup",
      "screensaver_type=" .. stype .. " triggers banner restyling")
  end
  store.screensaver_type = "cover"

  -- highlightCount >= 2 never repeats back-to-back
  sidecar._annotations = {
    { text = "Quote Alpha", drawer = "underscore", datetime = "2026-08-15 14:30:00", pageno = 1, chapter = "C1" },
    { text = "Quote Beta", drawer = "lighten", datetime = "2026-08-15 14:31:00", pageno = 2, chapter = "C2" },
  }
  local prev_q = nil
  local repeated = false
  for _ = 1, 12 do
    local w, cp = makeWidget()
    UIManager:show(w)
    local found_q
    for _, tw in ipairs(collectTextWidgets(cp.widget)) do
      if tw.text and (tw.text:find("Quote Alpha", 1, true) or tw.text:find("Quote Beta", 1, true)) then
        found_q = tw.text
      end
    end
    if prev_q and found_q == prev_q then repeated = true end
    prev_q = found_q
  end
  ok(not repeated, "multi-highlight selection never repeats back-to-back")

  -- addQuotesIfReq: adds curly quotes when absent, preserves existing ASCII/curly/guillemet quotes
  local quote_cases = {
    { raw = "Plain text", expect = "“Plain text”" },
    { raw = '"ASCII quoted"', expect = '"ASCII quoted"' },
    { raw = "“Curly quoted”", expect = "“Curly quoted”" },
    { raw = "«French quoted»", expect = "«French quoted»" },
  }
  for _, qc in ipairs(quote_cases) do
    sidecar._annotations = {
      { text = qc.raw, drawer = "underscore", datetime = "2026-08-15 14:30:00", pageno = 1, chapter = "C" },
    }
    local w, cp = makeWidget()
    UIManager:show(w)
    local matched = false
    for _, tw in ipairs(collectTextWidgets(cp.widget)) do
      if tw.text == qc.expect then matched = true end
    end
    ok(matched, "quote handling for: " .. qc.raw)
  end

  -- dynamic width expansion past max_width_hl_off (400px) and clamping at absolute_max
  sidecar._annotations = {}
  stub_title_text = string.rep("W", 70) -- 560px > 400px default, < 948px absolute_max
  local w_exp, cp_exp = makeWidget("p1")
  UIManager:show(w_exp)
  local card_exp_w = getCardLayer(cp_exp)[2]:getSize().w
  ok(card_exp_w > 400 and card_exp_w <= 1000, "long single word expands card past 40% max_width_hl_off")

  stub_title_text = string.rep("X", 200) -- 1600px > 1000px screen_w -> clamped
  local w_clmp, cp_clmp = makeWidget("p1")
  UIManager:show(w_clmp)
  local card_clmp_w = getCardLayer(cp_clmp)[2]:getSize().w
  ok(card_clmp_w <= 1000, "huge single word clamps card width within screen_w (" .. tostring(card_clmp_w) .. ")")
  stub_title_text = "Test Title"
end

print("== T17: structural cleanup invariants (#18/#19) ==")
do
  local f = assert(io.open(here .. "/../2-kobo-style-sleepscreen-banner.lua", "r"))
  local src = f:read("*a")
  f:close()
  local code_body = src:sub(src:find("local B_SETT", 1, true) or 1)
  ok(code_body:find("\nlocal Sidecar\n", 1, true) == nil, "no module-level Sidecar upvalue")
  ok(code_body:find("\nlocal ui_instance", 1, true) == nil, "no module-level ui_instance upvalue")
  ok(code_body:find("cap_padding", 1, true) == nil, "dead cap_padding flag removed")
  ok(code_body:find("style%.frame") == nil and code_body:find("frame = true", 1, true) == nil, "dead style.frame flag removed")
end

print("== T18: duplicate font basenames, getFontList(), and B_SETT nil guards (#11) ==")
do
  -- duplicate basename in FontList shows parent_dir/basename; unique basenames stay bare
  local orig_list = stubs["fontlist"].fontlist
  local dup_list = {
    "/usr/share/fonts/system/NotoSans-Regular.ttf",
    "/mnt/us/koreader/fonts/noto/NotoSans-Regular.ttf",
    "/mnt/us/koreader/fonts/relaxed-core-fonts/Libron_R-Bold.ttf",
  }
  local get_font_list_calls = 0
  stubs["fontlist"].fontlist = nil -- prove getFontList() is used rather than raw .fontlist
  stubs["fontlist"].getFontList = function()
    get_font_list_calls = get_font_list_calls + 1
    return dup_list
  end
  local title_role = sub[4].sub_item_table[1]
  local picker_items = title_role.sub_item_table_func()
  ok(get_font_list_calls >= 1, "font picker discovers fonts through FontList:getFontList()")
  local labels = {}
  for i = 2, #picker_items do labels[picker_items[i].text] = picker_items[i] end
  ok(labels["Libron_R-Bold.ttf"] ~= nil, "unique font basename stays bare")
  ok(labels["noto/NotoSans-Regular.ttf"] and labels["system/NotoSans-Regular.ttf"],
    "duplicate font basenames disambiguated with parent folder")
  ok(title_role.text_func() == "Title font: Libron_R-Bold.ttf", "role shows the configured font before a pick")
  labels["noto/NotoSans-Regular.ttf"].callback()
  ok(title_role.text_func() == "Title font: noto/NotoSans-Regular.ttf", "role uses the first pick's disambiguated font label")
  labels["system/NotoSans-Regular.ttf"].callback()
  ok(title_role.text_func() == "Title font: system/NotoSans-Regular.ttf", "role distinguishes the other font with the same basename")
  picker_items[1].callback()
  ok(title_role.text_func() == "Title font: Libron_R-Bold.ttf", "font reset restores the configured label")
  stubs["fontlist"].fontlist = orig_list
  stubs["fontlist"].getFontList = function(self) return self.fontlist end

  -- B_SETT.max_height = nil and B_SETT.shadow_gray_level = nil degrade cleanly
  runWithPatchedSource({
    { "max_height = 50,", "max_height = nil," },
    { "shadow_gray_level = 5,", "shadow_gray_level = nil," },
  }, function()
    local ran_nil, err_nil = pcall(runStyle, "floating_card", true)
    ok(ran_nil, "nil B_SETT.max_height and shadow_gray_level degrade to defaults (" .. tostring(err_nil) .. ")")
  end)
end

print("== T19: symmetric bottom margin and shadow-offset width budget (#12) ==")
do
  local cp_fc = runStyle("floating_card", false)
  local _, vg_fc = getCardLayer(cp_fc)
  ok(#vg_fc == 3 and vg_fc[1]._kind == "verticalspan" and vg_fc[3]._kind == "verticalspan",
    "floating_card outer VerticalGroup has leading and trailing margin spans")
  ok(vg_fc[1].width == vg_fc[3].width and vg_fc[3].width == 10,
    "bottom margin span matches top margin (10px)")

  local cp_fw = runStyle("full_width", false)
  local _, vg_fw = getCardLayer(cp_fw)
  ok(vg_fw[3].width == 0, "full_width bottom margin stays 0px flush")

  -- shadow_offset > margin: wide card + shadow stays within screen_w
  runWithPatchedSource({
    { "margin = 10,", "margin = 2," },
    { "shadow_offset = 6,", "shadow_offset = 12," },
  }, function()
    stub_title_text = string.rep("W", 200)
    local cp_wide_fc = runStyle("floating_card", false)
    ok(cp_wide_fc.widget:getSize().w <= 1000,
      "wide floating_card with shadow_offset > margin stays within screen_w (" .. tostring(cp_wide_fc.widget:getSize().w) .. ")")
    local cp_wide_pill = runStyle("pill", true)
    ok(cp_wide_pill.widget:getSize().w <= 1000,
      "wide pill with shadow_offset > margin stays within screen_w (" .. tostring(cp_wide_pill.widget:getSize().w) .. ")")
    stub_title_text = "Test Title"
  end)
end

print("== T20: displayed card colors in Night Mode (#21) ==")
do
  local radios = {}
  for _, item in ipairs(sub[2].sub_item_table) do radios[item.text] = item end
  local default_label = "Default (from the config file): Light"
  local default = radios[default_label]
  ok(default.checked_func(), "Card color defaults to the config file")

  for _, night_mode in ipairs({ false, true }) do
    ScreenStub.night_mode = night_mode
    store.night_mode = not night_mode -- live screen state takes precedence
    local function displayed(color)
      return night_mode and color:invert() or color
    end
    for _, choice in ipairs({
      { default_label, nil, night_mode },
      { "Light", "light", false },
      { "Dark", "dark", true },
      { "Follow KOReader night mode", "night_mode", night_mode },
    }) do
      local label, id, dark = choice[1], choice[2], choice[3]
      local message = label .. ", Night Mode " .. tostring(night_mode)
      radios[label].callback()
      ok(store.screensaver_banner_theme == id and radios[label].checked_func(), message .. " persists")
      ok(sub[2].text_func() == "Card color: " .. (id and label or "Default"), message .. " appears in the card color row")
      local cp = runStyle("floating_card", true)
      local layer = getCardLayer(cp)
      local card = layer[2]
      local texts = collectTextWidgets(getCardContent(cp))
      local bg = dark and bb.COLOR_BLACK or bb.COLOR_WHITE
      local fg = dark and bb.COLOR_WHITE or bb.COLOR_BLACK
      local footer = dark and bb.COLOR_GRAY_9 or bb.COLOR_GRAY_4
      local shadow = dark and bb.COLOR_GRAY_9 or bb.COLOR_GRAY_5
      if not id then
        footer, shadow = displayed(bb.COLOR_GRAY_4), displayed(bb.COLOR_GRAY_5)
      end
      ok(displayed(card.background) == bg and displayed(texts[1].fgcolor) == fg, message .. " displays expected fill and text")
      ok(displayed(texts[#texts].fgcolor) == footer, message .. " displays expected attribution color")
      ok(displayed(layer[1][2][2].background) == shadow, message .. " displays expected shadow")
      local outlined = getCardLayer(runStyle("outlined", false))
      ok(displayed(outlined.background) == bg and displayed(outlined.color) == fg, message .. " displays contrasting outlined border")
    end
  end
  default.callback()
  ok(store.screensaver_banner_theme == nil, "Default resets the stored card color")
  ScreenStub.night_mode = false
  store.night_mode = nil
end

print("== T21: Live Preview banner action and prerequisite guard messaging (#16) ==")
do
  local preview_item = sub[5]
  ok(preview_item.keep_menu_open == true, "Preview banner keeps menu open unless prerequisites pass")

  -- Prerequisites met: closes menu and invokes Screensaver:setup() + show()
  store.screensaver_type = "cover"
  store.screensaver_show_message = true
  store.screensaver_message_container = "banner"
  store.screensaver_banner_style = "floating_card"
  screensaver_setup_calls, screensaver_show_calls = 0, 0
  local menu_closed = 0
  local fake_menu = { closeMenu = function() menu_closed = menu_closed + 1 end }
  UIManager.last_widget = nil
  preview_item.callback(fake_menu)
  ok(menu_closed == 1, "Preview banner closes TouchMenu when prerequisites are met")
  ok(screensaver_setup_calls == 1 and screensaver_show_calls == 1,
    "Preview banner runs Screensaver:setup() and Screensaver:show()")
  ok(UIManager.last_widget and UIManager.last_widget.name == "ScreenSaver"
    and getCardLayer(UIManager.last_widget[1][1][2])._kind == "overlapgroup",
    "Preview banner renders the restyled banner card through UIManager:show")

  -- Missing message container = banner -> InfoMessage, menu stays open, no Screensaver:show
  screensaver_setup_calls, screensaver_show_calls, menu_closed = 0, 0, 0
  store.screensaver_message_container = "box"
  UIManager.last_widget = nil
  preview_item.callback(fake_menu)
  ok(menu_closed == 0 and screensaver_show_calls == 0,
    "Preview guard blocks Screensaver:show when container is not banner")
  ok(UIManager.last_widget and UIManager.last_widget._kind == "infomessage"
    and UIManager.last_widget.text:find("Banner", 1, true) ~= nil,
    "Preview guard shows InfoMessage naming Banner container setting")
  store.screensaver_message_container = "banner"

  -- Missing show_message and wrong wallpaper type -> InfoMessage names both
  store.screensaver_show_message = false
  store.screensaver_type = "disable"
  UIManager.last_widget = nil
  preview_item.callback(fake_menu)
  ok(UIManager.last_widget and UIManager.last_widget._kind == "infomessage"
    and UIManager.last_widget.text:find("Sleep screen message", 1, true) ~= nil
    and UIManager.last_widget.text:find("Wallpaper", 1, true) ~= nil,
    "Preview guard InfoMessage lists all missing Sleep screen settings")
  store.screensaver_show_message = true
  store.screensaver_type = "cover"

  local read_setting, writes = G_reader_settings.readSetting, settings_writes
  store.screensaver_delay = "gesture"
  for _, dismiss in ipairs({ "onTap", "onAnyKeyPressed" }) do
    preview_item.callback(fake_menu)
    local preview = ScreensaverStub.screensaver_widget
    ok(UIManager.last_widget == preview and ScreensaverStub.screensaver_lock_widget == nil,
      "gesture delay leaves preview open without the gesture overlay")
    if preview then preview[dismiss]() end
    ok(ScreensaverStub.screensaver_widget == nil, dismiss .. " dismisses preview via Screensaver cleanup")
  end
  ok(settings_writes == writes and store.screensaver_delay == "gesture"
    and G_reader_settings.readSetting == read_setting, "preview leaves the gesture preference and settings reader intact")
  ScreensaverStub:setup()
  ScreensaverStub:show()
  ok(ScreensaverStub.screensaver_lock_widget ~= nil, "regular sleep still uses the gesture overlay after preview")
  ScreensaverStub:cleanup()

  settings_error_during_preview = true
  local success = pcall(preview_item.callback, fake_menu)
  settings_error_during_preview = false
  ok(not success and G_reader_settings.readSetting == read_setting and settings_writes == writes,
    "a preview error restores the settings reader without writing settings")
  ScreensaverStub:cleanup()
  store.screensaver_delay = nil

  suppress_screensaver_message = true
  local cleanups_before = screensaver_cleanup_calls
  screensaver_setup_calls, screensaver_show_calls, menu_closed = 0, 0, 0
  preview_item.callback(fake_menu)
  ok(screensaver_setup_calls == 1 and screensaver_show_calls == 0 and menu_closed == 0,
    "cover exclusion keeps the menu open and skips Screensaver:show")
  ok(screensaver_cleanup_calls == cleanups_before + 1 and ScreensaverStub.show_message == nil,
    "cover exclusion cleans up temporary Screensaver state")
  ok(UIManager.last_widget._kind == "infomessage" and UIManager.last_widget.text:find("Ignore book cover", 1, true),
    "cover exclusion explains where to check the exclusion settings")
  suppress_screensaver_message = false
end

print("== T22: footer tokens and blank metadata (#23) ==")
do
  store.screensaver_banner_style = "floating_card"
  sidecar._use_page_labels = true
  local saved_props = sidecar._props
  local highlight = { text = "Footer test quote", drawer = "underscore", pageno = 42, pageref = "" }
  sidecar._annotations = { highlight }
  local function footerText()
    local widget, cp = makeWidget()
    UIManager:show(widget)
    local texts = collectTextWidgets(cp.widget)
    return texts[#texts].text
  end
  runWithPatchedSource({
    { 'hl_footer_text = "saved on %%DT at %%HM"', 'hl_footer_text = "%%T | %%CBook | %%ATitle | %%PG | %%X"' },
  }, function()
    sidecar._props = { title = "Caf%C3%A9", authors = "AUTH" }
    highlight.chapter = "Ch %T %A"
    ok(footerText() == "Caf%C3%A9 | Ch %T %ABook | AUTHTitle | 42 | %X",
      "token-looking metadata stays literal, adjacent letters survive, and empty pageref falls back")
    sidecar._props = { title = "", authors = "" }
    highlight.chapter = ""
    ok(footerText() == "N/A | N/ABook | N/ATitle | 42 | %X", "blank author, title and chapter use N/A")
  end)
  sidecar._use_page_labels = false
  sidecar._props = saved_props
end

print("== T23: card size budgets (#24) ==")
do
  store.screensaver_banner_style = "floating_card"
  stub_screen_w, stub_screen_h = 80, 2000
  local cp = runStyle("floating_card", true)
  local narrow_texts = collectTextWidgets(cp.widget)
  ok(cp.widget:getSize().w <= 80, "narrow card and shadow fit within the screen")
  ok(narrow_texts[#narrow_texts].text:find("A memorable quote", 1, true),
    "a narrow quote renders without a footer whose prefix would consume the width")

  stub_screen_w, stub_screen_h = 1000, 260
  local widget, short_cp = makeWidget("First\nSecond\nThird\nFourth")
  UIManager:show(widget)
  local content = getCardContent(short_cp)
  ok(#content[2] == 2 and content[2][2].text == "Second", "stats lines spend one shared height budget")
  ok(#content == 2 and short_cp.widget:getSize().h <= 130, "no highlight or overflow when the height budget is exhausted")

  stub_screen_w, stub_screen_h = 28, 260
  local tiny, tiny_cp = makeWidget()
  local stock = tiny_cp.widget
  local freed = false
  stock.free = function() freed = true end
  UIManager:show(tiny)
  ok(tiny_cp.widget == stock and not freed, "impossible chrome leaves the stock banner intact")
  stub_screen_w, stub_screen_h = 1000, 1400
end

print("== T24: font sizes, unbiased highlight selection and gettext (#25) ==")
do
  for _, size in ipairs({ "nil", "0", "-1" }) do
    runWithPatchedSource({ { "title_fontSize = 30", "title_fontSize = " .. size } }, function()
      local cp = runStyle("floating_card", false)
      ok(collectTextWidgets(cp.widget)[1].face.size == 30, "invalid title font size " .. size .. " falls back to 30")
    end)
  end

  runWithPatchedSource({}, function()
    local random = math.random
    local calls = 0
    math.random = function(limit)
      calls = calls + 1
      return calls % 2 == 1 and 1 or limit
    end
    sidecar._annotations = {
      { text = "Quote one", drawer = "lighten" },
      { text = "Quote two", drawer = "lighten" },
    }
    local function showQuote(quote, message)
      local widget, cp = makeWidget()
      UIManager:show(widget)
      local texts = collectTextWidgets(cp.widget)
      ok(texts[3].text == quote, message)
    end
    showQuote("“Quote one”", "the first sleep can draw highlight 1")
    showQuote("“Quote two”", "the next sleep skips the previous index for the same book")
    showQuote("“Quote one”", "the same book can return to the first highlight")
    store.lastfile = "/books/second.epub"
    calls = 0
    showQuote("“Quote one”", "another book can start at the same index")
    store.lastfile = "/books/test.epub"
    math.random = random
  end)

  local original_gettext = package.loaded.gettext
  package.loaded.gettext = function(text)
    return text == "Banner style" and "Translated Banner style" or text
  end
  runWithPatchedSource({}, function()
    local menu = { menu_items = {} }
    ReaderMenuStub.setUpdateItemTable(menu)
    local ss = MenuSorterStub:findById(menu.tab_item_table, "screensaver")
    local banner = ss.sub_item_table[3]
    ok(banner and banner.text == "Translated Banner style", "menu text uses KOReader's gettext module")
  end)
  package.loaded.gettext = original_gettext
end

print("== T25: disabled options (#26) ==")
do
  for _, option in ipairs({ "showRandomHighlight", "showHighlightFooter", "show_accent_line", "add_quotations", "shadow_enabled" }) do
    runWithPatchedSource({
      { option .. " = true", option .. " = false" },
    }, function()
      local cp = runStyle("floating_card", true)
      local content = getCardContent(cp)
      local texts = collectTextWidgets(content)
      if option == "showRandomHighlight" then
        ok(#content == 2, "disabling highlights omits the entire quote block")
      elseif option == "showHighlightFooter" then
        ok(#texts == 3 and texts[3].text == "“A memorable quote”", "disabling the footer preserves the quote")
      elseif option == "show_accent_line" then
        ok(content[4][1]._kind == "verticalgroup", "disabling the accent removes the line and its clearance")
      elseif option == "add_quotations" then
        ok(texts[3].text == "A memorable quote", "disabling quotations leaves the quote text unchanged")
      else
        ok(getCardLayer(cp)._kind == "framecontainer", "disabling shadows leaves the foreground card")
      end
    end)
  end
end

print("== T26: horizontal alignment and margins (#30) ==")
do
  local alignment_menu = sub[3]
  local radio_items = {}
  for _, item in ipairs(alignment_menu.sub_item_table) do radio_items[item.text] = item end
  local reset = radio_items["Default (Left)"]
  ok(reset.checked_func() and not radio_items.Left.checked_func(), "default is the only initially checked alignment")

  for _, choice in ipairs({ { "Left", "left", 0 }, { "Center", "center", 0.5 }, { "Right", "right", 1 } }) do
    local text, id, position = choice[1], choice[2], choice[3]
    radio_items[text].callback()
    ok(store.screensaver_banner_align == id and radio_items[text].checked_func() and not reset.checked_func(),
      text .. " persists and shows a single selected radio")
    ok(alignment_menu.text_func() == "Card alignment: " .. text, "alignment row updates to " .. text)
    for _, style in ipairs({ "floating_card", "pill", "full_width", "outlined", "bracketed" }) do
      local cp = runStyle(style, true)
      local width = cp.widget:getSize().w
      local expected_position = style == "full_width" and 0 or position
      local margin = style == "full_width" and 0 or 10
      ok(cp.horizontal_position == expected_position, style .. " uses the expected position for " .. text)
      ok(cp.widget[1].width == margin and cp.widget[3].width == margin and width <= 1000,
        style .. " fits with symmetric horizontal clearance")
      if text == "Right" then
        local widget_x = math.floor((1000 - width) * cp.horizontal_position)
        local layer = getCardLayer(cp)
        ok(1000 - (widget_x + margin + layer:getSize().w) == margin,
          style .. " right-aligns with the expected gap at the bezel")
      end
    end
  end

  local preview_item = sub[5]
  preview_item.callback()
  local preview = ScreensaverStub.screensaver_widget
  ok(preview[1][1][2].horizontal_position == 1, "live preview uses the saved right alignment")
  preview:onTap()
  reset.callback()
  ok(store.screensaver_banner_align == nil and reset.checked_func()
    and runStyle("floating_card", false).horizontal_position == 0, "reset restores left alignment")
  store.screensaver_banner_align = "invalid"
  ok(reset.checked_func() and runStyle("pill", false).horizontal_position == 0, "unknown alignment falls back to left")
  reset.callback()
end

print(string.format("\n%d passed, %d failed", PASS, FAIL))
os.exit(FAIL == 0 and 0 or 1)
