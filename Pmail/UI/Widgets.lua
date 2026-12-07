local _, MR = ...

-- Small frame builders. Every colour, font and texture the window uses is in MR.Theme, so the look can
-- be changed (or skinned later) in one place.

MR.Theme = {
  background = { 0.06, 0.08, 0.12, 0.97 },  -- deep navy
  edge = { 0.62, 0.5, 0.22, 1 },             -- old gold
  panel = { 0.1, 0.13, 0.19, 1 },
  header = { { 0.55, 0.42, 0.12, 0.55 }, { 0.55, 0.42, 0.12, 0 } }, -- title band, left to right
  rowAlt = { 1, 1, 1, 0.035 },
  rowHover = { 1, 0.82, 0, 0.12 },
  rowSelected = { 1, 0.82, 0, 0.2 },
  accent = { 1, 0.82, 0 },
  text = { 1, 1, 1 },
  muted = { 0.62, 0.66, 0.74 },
  good = { 0.35, 1, 0.45 },
  bad = { 1, 0.4, 0.35 },
  buttonDisabled = { 0.25, 0.27, 0.3, 1 },
  inputBack = { 0.04, 0.05, 0.08, 1 },
  inputEdge = { 0.3, 0.36, 0.48, 1 },

  -- coloured figures in the Collect summary
  money = { 1, 0.84, 0.2 },
  sales = { 0.4, 1, 0.5 },
  spent = { 1, 0.55, 0.4 },
  count = { 0.45, 0.8, 1 },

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
    tab = { top = { 0.2, 0.17, 0.1 }, bottom = { 0.11, 0.09, 0.05 }, edge = { 0.5, 0.4, 0.18 },
      text = { 0.9, 0.85, 0.7 } },
  },

  font = "GameFontHighlightSmall",
  fontLarge = "GameFontNormal",
  fontTitle = "GameFontNormalLarge",
  titleP = "|cffee4b3a",     -- the logo's red
  titleRest = "|cfff0deb0",  -- the logo's parchment
}

MR.UI = {}
local UI = MR.UI
local T = MR.Theme

-- A flat panel with a 1px edge.
function UI.Panel(parent, back, edge)
  local frame = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  frame:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8",
    edgeSize = 1 })
  frame:SetBackdropColor(unpack(back or T.panel))
  frame:SetBackdropBorderColor(unpack(edge or T.edge))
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

-- A button with a shaded back in one of MR.Theme.buttons' styles ("default" when none is given). Under the
-- mouse the edge and text turn gold and the back brightens; disabled it goes grey.
-- button:SetSelected(true) keeps it lit (used for the tabs). Add tooltips with HookScript, not SetScript,
-- so the hover look keeps working.
function UI.Button(parent, text, width, height, style)
  local look = T.buttons[style or "default"] or T.buttons.default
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
  shine:SetColorTexture(1, 0.82, 0, 0.12)
  shine:Hide()
  local label = button:CreateFontString(nil, "OVERLAY", T.font)
  label:SetPoint("CENTER")
  label:SetWordWrap(false)
  button.label = label
  function button:SetText(value) label:SetText(value) end
  function button:GetText() return label:GetText() end

  local hovered, selected = false, false
  local function Look()
    if not button:IsEnabled() then
      Gradient(back, { 0.14, 0.15, 0.17 }, { 0.09, 0.1, 0.11 })
      edge:SetColorTexture(unpack(T.buttonDisabled))
      label:SetTextColor(0.45, 0.47, 0.5)
      shine:Hide()
    else
      Gradient(back, look.top, look.bottom)
      if hovered or selected then
        edge:SetColorTexture(T.accent[1], T.accent[2], T.accent[3], 0.9)
        label:SetTextColor(unpack(T.accent))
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
  Look()
  return button
end

-- A one-line text box with a flat look.
function UI.EditBox(parent, width, height)
  local holder = UI.Panel(parent, T.inputBack, T.inputEdge)
  holder:SetSize(width, height or 22)
  local box = CreateFrame("EditBox", nil, holder)
  box:SetPoint("TOPLEFT", 6, 0)
  box:SetPoint("BOTTOMRIGHT", -6, 0)
  box:SetFontObject(ChatFontNormal)
  box:SetAutoFocus(false)
  box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  box:SetScript("OnEditFocusGained", function() holder:SetBackdropBorderColor(T.accent[1], T.accent[2], T.accent[3], 0.85) end)
  box:SetScript("OnEditFocusLost", function() holder:SetBackdropBorderColor(unpack(T.inputEdge)) end)
  box.holder = holder
  return box
end

function UI.CheckBox(parent, text, tooltip)
  local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  check:SetSize(22, 22)
  local label = UI.Text(check, T.font)
  label:SetPoint("LEFT", check, "RIGHT", 2, 0)
  label:SetText(text)
  check.label = label
  if tooltip then
    check:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(text, 1, 1, 1)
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
      hover:SetColorTexture(unpack(T.rowHover))
      hover:Hide()
      row.hover = hover
      row.stripe = row:CreateTexture(nil, "BACKGROUND", nil, -1)
      row.stripe:SetAllPoints()
      row.stripe:SetColorTexture(unpack(T.rowAlt))
      create(row) -- may SetScript OnEnter/OnLeave, so the hover is hooked after it
      row:HookScript("OnEnter", function() hover:Show() end)
      row:HookScript("OnLeave", function() hover:Hide() end)
    end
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
  return box
end
