local _, MR = ...

-- Small frame builders, and the themes. Every colour the window uses comes from MR.Theme, which holds the
-- current theme (MR.Themes.dark or MR.Themes.light). Anything that colours itself from the theme registers
-- a "skin" (UI.Skin) that's run again when the theme changes, so switching is instant.

local function Palette(t) return t end

MR.Themes = {}

MR.Themes.dark = Palette({
  background = { 0.06, 0.08, 0.12, 0.97 },  -- deep navy
  edge = { 0.62, 0.5, 0.22, 1 },             -- old gold
  panel = { 0.1, 0.13, 0.19, 1 },
  header = { { 0.55, 0.42, 0.12, 0.55 }, { 0.55, 0.42, 0.12, 0 } }, -- title band, left to right
  rowAlt = { 1, 1, 1, 0.035 },
  rowHover = { 1, 0.82, 0, 0.12 },
  rowSelected = { 1, 0.82, 0, 0.2 },
  accent = { 1, 0.82, 0 },
  accentSoft = { 1, 0.82, 0, 0.6 },
  text = { 1, 1, 1 },
  muted = { 0.62, 0.66, 0.74 },
  faint = { 0.4, 0.4, 0.4 },
  good = { 0.35, 1, 0.45 },
  bad = { 1, 0.4, 0.35 },
  status = { 1, 0.82, 0 },
  title = { 1, 0.82, 0 },
  inputBack = { 0.04, 0.05, 0.08, 1 },
  inputEdge = { 0.3, 0.36, 0.48, 1 },
  inputText = { 1, 1, 1 },

  -- coloured figures in the Collect summary
  money = { 1, 0.84, 0.2 },
  sales = { 0.4, 1, 0.5 },
  spent = { 1, 0.55, 0.4 },
  count = { 0.45, 0.8, 1 },

  -- where a suggested name comes from (Send tab)
  sourceAlt = { 0.4, 0.8, 1 },
  sourceGuild = { 0.25, 1, 0.25 },
  sourceFriend = { 1, 0.8, 0.4 },

  -- the g / s / c letters in the gold boxes
  coinGold = { 1, 0.84, 0 },
  coinSilver = { 0.78, 0.78, 0.81 },
  coinCopper = { 0.93, 0.65, 0.37 },

  -- a stripe down the left of each mail, by kind
  kinds = {
    sale = { 0.35, 0.9, 0.4 }, won = { 0.4, 0.7, 1 }, outbid = { 1, 0.6, 0.2 },
    expired = { 0.55, 0.55, 0.6 }, cancelled = { 0.55, 0.55, 0.6 },
    player = { 0.75, 0.5, 1 }, other = { 0.9, 0.8, 0.5 },
  },

  -- button styles: back colours (top, bottom), edge, text
  buttons = {
    default = { top = { 0.17, 0.21, 0.3 }, bottom = { 0.1, 0.12, 0.18 }, edge = { 0.36, 0.42, 0.55 },
      text = { 1, 1, 1 } },
    primary = { top = { 0.16, 0.45, 0.2 }, bottom = { 0.08, 0.26, 0.11 }, edge = { 0.35, 0.75, 0.4 },
      text = { 1, 1, 1 } },
    danger = { top = { 0.5, 0.15, 0.13 }, bottom = { 0.28, 0.07, 0.07 }, edge = { 0.85, 0.35, 0.3 },
      text = { 1, 1, 1 } },
    alt = { top = { 0.14, 0.3, 0.48 }, bottom = { 0.07, 0.16, 0.28 }, edge = { 0.4, 0.7, 1 },
      text = { 0.75, 0.9, 1 } },
    guild = { top = { 0.12, 0.38, 0.18 }, bottom = { 0.06, 0.2, 0.09 }, edge = { 0.3, 0.85, 0.35 },
      text = { 0.7, 1, 0.7 } },
    gold = { top = { 0.5, 0.37, 0.07 }, bottom = { 0.29, 0.2, 0.03 }, edge = { 0.95, 0.74, 0.25 },
      text = { 1, 0.88, 0.45 } },
    tab = { top = { 0.2, 0.17, 0.1 }, bottom = { 0.11, 0.09, 0.05 }, edge = { 0.5, 0.4, 0.18 },
      text = { 0.9, 0.85, 0.7 } },
    disabled = { top = { 0.14, 0.15, 0.17 }, bottom = { 0.09, 0.1, 0.11 }, edge = { 0.25, 0.27, 0.3 },
      text = { 0.45, 0.47, 0.5 } },
  },
  hoverText = true,                 -- button text turns the accent colour under the mouse
  shine = { 1, 0.82, 0, 0.12 },     -- the glow over a button under the mouse

  titleP = { 0.93, 0.29, 0.23 },    -- the logo's red
  titleRest = { 0.94, 0.87, 0.69 }, -- the logo's parchment
})

-- Parchment: cream panels, dark ink, the same gold edge, and deeper colours so they read on light.
MR.Themes.light = Palette({
  background = { 0.95, 0.92, 0.85, 0.98 },
  edge = { 0.62, 0.48, 0.2, 1 },
  panel = { 0.99, 0.97, 0.92, 1 },
  header = { { 0.85, 0.66, 0.25, 0.5 }, { 0.85, 0.66, 0.25, 0 } },
  rowAlt = { 0, 0, 0, 0.035 },
  rowHover = { 0.75, 0.55, 0.1, 0.15 },
  rowSelected = { 0.75, 0.55, 0.1, 0.22 },
  accent = { 0.66, 0.46, 0.04 },
  accentSoft = { 0.66, 0.46, 0.04, 0.7 },
  text = { 0.13, 0.11, 0.09 },
  muted = { 0.42, 0.38, 0.32 },
  faint = { 0.6, 0.56, 0.48 },
  good = { 0.1, 0.5, 0.15 },
  bad = { 0.75, 0.18, 0.12 },
  status = { 0.55, 0.38, 0.02 },
  title = { 0.45, 0.32, 0.05 },
  inputBack = { 1, 1, 0.98, 1 },
  inputEdge = { 0.66, 0.6, 0.5, 1 },
  inputText = { 0.13, 0.11, 0.09 },

  money = { 0.62, 0.42, 0.02 },
  sales = { 0.1, 0.5, 0.15 },
  spent = { 0.75, 0.3, 0.12 },
  count = { 0.12, 0.38, 0.7 },

  sourceAlt = { 0.12, 0.37, 0.75 },
  sourceGuild = { 0.12, 0.48, 0.16 },
  sourceFriend = { 0.66, 0.42, 0 },

  -- item rarity, Poor (0) to Legendary (5), darkened from the game's colours to read on parchment. The dark
  -- theme has none of its own: it uses the game's.
  quality = {
    [0] = { 0.42, 0.4, 0.38 }, [1] = { 0.13, 0.11, 0.09 }, [2] = { 0.06, 0.45, 0.06 },
    [3] = { 0, 0.32, 0.72 }, [4] = { 0.5, 0.13, 0.76 }, [5] = { 0.68, 0.32, 0 },
  },

  coinGold = { 0.72, 0.53, 0.04 },
  coinSilver = { 0.48, 0.48, 0.52 },
  coinCopper = { 0.69, 0.38, 0.16 },

  kinds = {
    sale = { 0.2, 0.65, 0.25 }, won = { 0.2, 0.45, 0.85 }, outbid = { 0.9, 0.5, 0.1 },
    expired = { 0.55, 0.55, 0.58 }, cancelled = { 0.55, 0.55, 0.58 },
    player = { 0.55, 0.3, 0.8 }, other = { 0.7, 0.6, 0.3 },
  },

  buttons = {
    default = { top = { 0.98, 0.96, 0.9 }, bottom = { 0.86, 0.83, 0.76 }, edge = { 0.65, 0.6, 0.5 },
      text = { 0.15, 0.12, 0.1 } },
    primary = { top = { 0.28, 0.6, 0.3 }, bottom = { 0.15, 0.43, 0.17 }, edge = { 0.15, 0.42, 0.17 },
      text = { 1, 1, 1 } },
    danger = { top = { 0.85, 0.35, 0.3 }, bottom = { 0.65, 0.18, 0.15 }, edge = { 0.5, 0.12, 0.1 },
      text = { 1, 1, 1 } },
    alt = { top = { 0.3, 0.52, 0.85 }, bottom = { 0.17, 0.36, 0.7 }, edge = { 0.2, 0.42, 0.75 },
      text = { 1, 1, 1 } },
    guild = { top = { 0.28, 0.58, 0.3 }, bottom = { 0.15, 0.42, 0.18 }, edge = { 0.18, 0.5, 0.2 },
      text = { 1, 1, 1 } },
    gold = { top = { 0.74, 0.54, 0.1 }, bottom = { 0.55, 0.38, 0.04 }, edge = { 0.42, 0.28, 0.02 },
      text = { 1, 1, 1 } },
    tab = { top = { 0.97, 0.92, 0.78 }, bottom = { 0.88, 0.79, 0.58 }, edge = { 0.62, 0.48, 0.2 },
      text = { 0.3, 0.22, 0.08 } },
    disabled = { top = { 0.9, 0.89, 0.86 }, bottom = { 0.82, 0.81, 0.78 }, edge = { 0.72, 0.7, 0.66 },
      text = { 0.58, 0.56, 0.52 } },
  },
  hoverText = false,                -- coloured buttons keep their own text; the edge and glow show hover
  shine = { 1, 1, 1, 0.22 },

  titleP = { 0.82, 0.2, 0.16 },
  titleRest = { 0.35, 0.25, 0.12 },
})

-- MR.Theme is always the same table, so code can keep a reference to it; its fields are the current theme's.
MR.Theme = {}
MR.UI = {}
local UI = MR.UI
local T = MR.Theme

local skins = {}

-- Colour something from the theme now and again whenever the theme changes.
function UI.Skin(fn)
  skins[#skins + 1] = fn
  fn()
  return fn
end

function UI.SetTheme(name)
  local theme = MR.Themes[name] or MR.Themes.dark
  wipe(T)
  for key, value in pairs(theme) do
    T[key] = value
  end
  T.name = MR.Themes[name] and name or "dark"
  T.font = "GameFontHighlightSmall"
  T.fontLarge = "GameFontNormal"
  T.fontTitle = "GameFontNormalLarge"
  for _, fn in ipairs(skins) do
    local ok, err = pcall(fn)
    if not ok then
      MR.Log("error", "skin: %s", tostring(err))
    end
  end
  MR.Fire("THEME_CHANGED", T.name)
end

UI.SetTheme("dark") -- until the saved setting is read

-- "|cffRRGGBB" for a theme colour, for colouring part of a line of text.
function UI.Hex(key)
  local c = T[key] or T.text
  return ("|cff%02x%02x%02x"):format(c[1] * 255, c[2] * 255, c[3] * 255)
end

-- The same for an item's rarity. Nil when it isn't known.
function UI.QualityHex(quality)
  local c = quality and T.quality and T.quality[quality]
  if c then
    return ("|cff%02x%02x%02x"):format(c[1] * 255, c[2] * 255, c[3] * 255)
  end
  c = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
  return c and ("|cff%02x%02x%02x"):format(c.r * 255, c.g * 255, c.b * 255) or nil
end

-- A mail's (or History entry's) subject, with an attached item's name in its rarity colour. The subject is plain
-- text from the sender's side, so it may name the item in another language, or not at all ("for you"). Then the
-- item's name goes in front of it.
function UI.Subject(mail)
  local subject = mail.subject
  local from, to, item = MR.Inbox.ItemInSubject(mail)
  local first = mail.items[1]
  local name = not from and first and MR.Inbox.ItemName(first)
  if name then
    name = (UI.QualityHex(first.quality) or UI.Hex("text")) .. name .. "|r"
    return subject ~= "" and (name .. "  " .. UI.Hex("muted") .. subject .. "|r") or name
  end
  local hex = from and UI.QualityHex(item.quality)
  if not hex then
    return subject
  end
  return subject:sub(1, from - 1) .. hex .. subject:sub(from, to) .. "|r" .. subject:sub(to + 1)
end

-- Red, green and blue for an item listed in a tooltip, which stays dark in both themes. White when its rarity
-- isn't known.
function UI.TooltipQuality(quality)
  local c = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
  if c then
    return c.r, c.g, c.b
  end
  return 1, 1, 1
end

-- Money in or out of a mail: gold received in green, what you paid as a red "-" amount.
function UI.MoneyIn(copper)
  return UI.Hex("good") .. MR.Money(copper) .. "|r"
end

function UI.MoneyOut(copper)
  return UI.Hex("bad") .. "-" .. MR.Money(copper) .. "|r"
end

-- Tooltip lines for what a won mail cost: "Paid" and, when it held more than one item, "Per item"
-- (the price over every item in it, rounded to the copper).
function UI.AddPaid(spent, items)
  GameTooltip:AddDoubleLine(MR.L["Paid"], MR.Money(spent), 1, 0.82, 0, 1, 1, 1)
  local total = 0
  for _, item in ipairs(items or {}) do
    total = total + (item.count or 1)
  end
  if total > 1 then
    GameTooltip:AddDoubleLine(MR.L["Per item"], MR.Money(math.floor(spent / total + 0.5)), 1, 0.82, 0, 1, 1, 1)
  end
end

-- Text that's always the theme's `key` colour.
function UI.Color(fontString, key)
  UI.Skin(function() fontString:SetTextColor(unpack(T[key])) end)
  return fontString
end

-- A flat panel with a 1px edge, in two theme colours (keys, e.g. "panel", "edge").
function UI.Panel(parent, backKey, edgeKey)
  local frame = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  frame:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8",
    edgeSize = 1 })
  UI.Skin(function()
    frame:SetBackdropColor(unpack(T[backKey or "panel"]))
    frame:SetBackdropBorderColor(unpack(T[edgeKey or "edge"]))
  end)
  return frame
end

function UI.Text(parent, font, justify)
  local text = parent:CreateFontString(nil, "OVERLAY", font or T.font)
  text:SetJustifyH(justify or "LEFT")
  return text
end

local function Gradient(texture, top, bottom, alpha)
  if texture.SetGradient and CreateColor then
    texture:SetColorTexture(1, 1, 1, 1)
    texture:SetGradient("VERTICAL", CreateColor(bottom[1], bottom[2], bottom[3], alpha or 1),
      CreateColor(top[1], top[2], top[3], alpha or 1))
  else
    texture:SetColorTexture(top[1], top[2], top[3], alpha or 1)
  end
end
UI.Gradient = Gradient

-- A button with a shaded back in one of the theme's button styles ("default" when none is given). Under
-- the mouse the edge turns the accent colour and the back glows; disabled it goes grey.
-- button:SetSelected(true) keeps it lit (used for the tabs). Add tooltips with HookScript, not SetScript,
-- so the hover look keeps working.
function UI.Button(parent, text, width, height, style)
  local button = CreateFrame("Button", nil, parent)
  button:SetSize(width, height or 22)
  local edge = button:CreateTexture(nil, "BACKGROUND")
  edge:SetAllPoints()
  local back = button:CreateTexture(nil, "BORDER")
  back:SetPoint("TOPLEFT", 1, -1)
  back:SetPoint("BOTTOMRIGHT", -1, 1)
  local shine = button:CreateTexture(nil, "ARTWORK")
  shine:SetPoint("TOPLEFT", back, "TOPLEFT")
  shine:SetPoint("BOTTOMRIGHT", back, "BOTTOMRIGHT")
  shine:Hide()
  local label = button:CreateFontString(nil, "OVERLAY", T.font)
  label:SetPoint("CENTER")
  label:SetWordWrap(false)
  button.label = label
  function button:SetText(value) label:SetText(value) end
  function button:GetText() return label:GetText() end

  local hovered, selected = false, false
  local function Look()
    local look = T.buttons[style or "default"] or T.buttons.default
    shine:SetColorTexture(unpack(T.shine))
    if not button:IsEnabled() then
      local off = T.buttons.disabled
      Gradient(back, off.top, off.bottom)
      edge:SetColorTexture(off.edge[1], off.edge[2], off.edge[3], 1)
      label:SetTextColor(unpack(off.text))
      shine:Hide()
    else
      Gradient(back, look.top, look.bottom)
      if hovered or selected then
        edge:SetColorTexture(T.accent[1], T.accent[2], T.accent[3], 0.9)
        label:SetTextColor(unpack(T.hoverText and T.accent or look.text))
        shine:Show()
      else
        edge:SetColorTexture(look.edge[1], look.edge[2], look.edge[3], 1)
        label:SetTextColor(unpack(look.text))
        shine:Hide()
      end
    end
  end
  function button:SetSelected(value) selected = value Look() end
  button:HookScript("OnEnter", function() hovered = true Look() end)
  button:HookScript("OnLeave", function() hovered = false Look() end)
  button:SetScript("OnHide", function() hovered = false end)
  button:SetScript("OnEnable", Look)
  button:SetScript("OnDisable", Look)
  button:SetScript("OnShow", Look)
  button:SetScript("OnMouseDown", function() if button:IsEnabled() then label:SetPoint("CENTER", 1, -1) end end)
  button:SetScript("OnMouseUp", function() label:SetPoint("CENTER") end)
  button:SetText(text)
  UI.Skin(Look)
  return button
end

-- A one-line text box with a flat look.
function UI.EditBox(parent, width, height)
  local holder = UI.Panel(parent, "inputBack", "inputEdge")
  holder:SetSize(width, height or 22)
  local box = CreateFrame("EditBox", nil, holder)
  box:SetPoint("TOPLEFT", 6, 0)
  box:SetPoint("BOTTOMRIGHT", -6, 0)
  box:SetFontObject(ChatFontNormal)
  box:SetAutoFocus(false)
  box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  UI.Skin(function()
    box:SetTextColor(unpack(T.inputText))
    holder:SetBackdropBorderColor(unpack(box:HasFocus() and T.accent or T.inputEdge))
  end)
  box:SetScript("OnEditFocusGained", function() holder:SetBackdropBorderColor(T.accent[1], T.accent[2], T.accent[3], 0.85) end)
  box:SetScript("OnEditFocusLost", function() holder:SetBackdropBorderColor(unpack(T.inputEdge)) end)
  box.holder = holder
  return box
end

function UI.CheckBox(parent, text, tooltip, title)
  local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  check:SetSize(22, 22)
  local label = UI.Color(UI.Text(check, T.font), "text")
  label:SetPoint("LEFT", check, "RIGHT", 2, 0)
  label:SetText(text)
  check.label = label
  if tooltip then
    check:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(title or text, 1, 1, 1)
      GameTooltip:AddLine(tooltip, nil, nil, nil, true)
      GameTooltip:Show()
    end)
    check:SetScript("OnLeave", GameTooltip_Hide)
  end
  return check
end

-- A scrolling list. `init(row, data)` fills a row; rows are made by `create(row)` once. `place(box)` anchors
-- the list: it has to have its size before the scroll box is set up, or the rows are never drawn.
-- Returns the scroll box; call list:SetItems(table).
function UI.List(parent, rowHeight, create, init, place)
  local box = CreateFrame("Frame", nil, parent, "WowScrollBoxList")
  place(box)
  local bar = CreateFrame("EventFrame", nil, parent, "MinimalScrollBar")
  bar:SetPoint("TOPLEFT", box, "TOPRIGHT", 4, 0)
  bar:SetPoint("BOTTOMLEFT", box, "BOTTOMRIGHT", 4, 0)
  local view = CreateScrollBoxListLinearView()
  view:SetElementExtent(rowHeight)
  view:SetElementInitializer("Button", function(row, data)
    if not row.made then
      row.made = true
      local hover = row:CreateTexture(nil, "BACKGROUND")
      hover:SetAllPoints()
      hover:Hide()
      row.hover = hover
      row.stripe = row:CreateTexture(nil, "BACKGROUND", nil, -1)
      row.stripe:SetAllPoints()
      create(row) -- may SetScript OnEnter/OnLeave, so the hover is hooked after it
      row:HookScript("OnEnter", function() hover:Show() end)
      row:HookScript("OnLeave", function() hover:Hide() end)
    end
    row.hover:SetColorTexture(unpack(T.rowHover))
    row.stripe:SetColorTexture(unpack(T.rowAlt))
    init(row, data)
    -- every other row slightly lighter
    local index = row.GetElementDataIndex and row:GetElementDataIndex()
    row.stripe:SetShown(index ~= nil and index % 2 == 0)
  end)
  ScrollUtil.InitScrollBoxListWithScrollBar(box, bar, view)
  function box:SetItems(items)
    self:SetDataProvider(CreateDataProvider(items), ScrollBoxConstants.RetainScrollPosition)
    if self.FullUpdate then
      self:FullUpdate(ScrollBoxConstants.UpdateImmediately)
    end
  end
  box.bar = bar
  -- rows are coloured as they're filled in, so a theme change redraws them
  MR.On("THEME_CHANGED", function()
    if box.FullUpdate and box:GetDataProvider() then
      box:FullUpdate(ScrollBoxConstants.UpdateImmediately)
    end
  end)
  return box
end
