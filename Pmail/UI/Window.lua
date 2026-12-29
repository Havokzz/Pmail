local _, MR = ...
local L = MR.L

-- The Pmail window. It opens in place of the game's mailbox: the game's MailFrame stays open (closing
-- it closes the mailbox) but is made invisible, and our window sits on top of it, covering it so its
-- hidden buttons can't be clicked. The only write to MailFrame is its alpha.
--
-- Drag the title bar to move the window; the spot is saved (PmailDB.point). Once moved, it no longer
-- covers MailFrame, so MailFrame is also shrunk to nothing (SetScale) while ours is up: invisible but still
-- clickable, its buttons would otherwise be left lying where the window used to be. Right-click the title
-- bar (or /pmail reset) to put the window back over the mailbox.
--
-- "Blizzard" in the corner (or /pmail blizzard) shows the game's own mailbox for the rest of the visit, for
-- anything Pmail doesn't do (C.O.D. mail, reading a letter, returning mail).

MR.Window = {}
local Window = MR.Window
local UI, T = MR.UI, MR.Theme

local WIDTH, HEIGHT = 420, 560

local frame
local TINY = 0.001
local nativeScale -- MailFrame's scale before we shrank it
local tabs, pages = {}, {}
local useBlizzard = false

local function SelectTab(id)
  for i, tab in ipairs(tabs) do
    tab:SetSelected(i == id)
    pages[i]:SetShown(i == id)
  end
  -- With the send page showing, right-clicking an item in your bags attaches it (the game handles that
  -- once it's told the send page is up).
  if SetSendMailShowing then
    SetSendMailShowing(id == 2)
  end
  Window.tab = id
end

function Window.Select(id)
  if frame then
    SelectTab(id)
  end
end

local function Create()
  frame = UI.Panel(UIParent, "background", "edge")
  frame:SetSize(WIDTH, HEIGHT)
  frame:SetFrameStrata("DIALOG")
  frame:SetFrameLevel(50) -- above other add-ons' HIGH frames (guide windows) that would show through
  frame:SetToplevel(true)
  frame:EnableMouse(true)
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:Hide()

  -- the title bar is the drag handle
  local handle = CreateFrame("Frame", nil, frame)
  handle:SetPoint("TOPLEFT", 1, -1)
  handle:SetPoint("TOPRIGHT", -190, -1) -- stops short of the cooldowns, theme, Blizzard and close buttons
  handle:SetHeight(30)
  handle:EnableMouse(true)
  handle:RegisterForDrag("LeftButton")
  handle:SetScript("OnDragStart", function() frame:StartMoving() end)
  handle:SetScript("OnDragStop", function()
    frame:StopMovingOrSizing()
    local point, _, relativePoint, x, y = frame:GetPoint(1)
    PmailDB.point = { point, relativePoint, x, y }
    MR.Log("window", "moved to %s %s %.0f %.0f", point, relativePoint, x, y)
    Window.Place()
  end)
  handle:SetScript("OnMouseUp", function(_, button)
    if button == "RightButton" then
      Window.ResetPosition()
    end
  end)
  handle:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Pmail", 1, 1, 1)
    GameTooltip:AddLine(L["Drag to move. Right-click to put it back over the mailbox."], nil, nil, nil, true)
    GameTooltip:Show()
  end)
  handle:SetScript("OnLeave", GameTooltip_Hide)

  -- a gold band behind the title, fading out to the right
  local band = frame:CreateTexture(nil, "BORDER")
  band:SetPoint("TOPLEFT", 1, -1)
  band:SetPoint("TOPRIGHT", -1, -1)
  band:SetHeight(30)
  UI.Skin(function()
    local left, right = T.header[1], T.header[2]
    if band.SetGradient and CreateColor then
      band:SetColorTexture(1, 1, 1, 1)
      band:SetGradient("HORIZONTAL", CreateColor(unpack(left)), CreateColor(unpack(right)))
    else
      band:SetColorTexture(unpack(left))
    end
  end)
  local icon = frame:CreateTexture(nil, "ARTWORK")
  icon:SetSize(26, 26)
  icon:SetPoint("TOPLEFT", 6, -3)
  icon:SetTexture("Interface/AddOns/Pmail/Media/logo") -- tools/make_logo.py, concept C
  icon:SetTexCoord(4 / 128, 124 / 128, 4 / 128, 124 / 128) -- the art without the texture's margin
  local title = UI.Text(frame, T.fontTitle)
  title:SetPoint("LEFT", icon, "RIGHT", 6, 0)
  -- "P" in the envelope's red, "mail" in parchment (dark ink on the light theme), like the logo
  UI.Skin(function() title:SetText(UI.Hex("titleP") .. "P|r" .. UI.Hex("titleRest") .. "mail|r") end)

  local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", 2, 2)
  close:SetScript("OnClick", function()
    -- closes the mailbox, which hides us. In combat the game won't let an add-on hide its panels, but it
    -- still lets one close the mailbox (and hides the panel itself).
    if InCombatLockdown() and CloseMail then
      CloseMail()
    else
      HideUIPanel(MailFrame)
    end
  end)

  local blizzard = UI.Button(frame, L["Blizzard"], 64, 18)
  blizzard:SetPoint("RIGHT", close, "LEFT", -2, 0)
  blizzard:SetScript("OnClick", function() Window.ShowBlizzard() end)
  blizzard:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText(L["Use the game's mailbox"], 1, 1, 1)
    GameTooltip:AddLine(L["Until you next open a mailbox. For C.O.D. mail, letters and returning mail."], nil,
      nil, nil, true)
    GameTooltip:Show()
  end)
  blizzard:HookScript("OnLeave", GameTooltip_Hide)

  -- Light / Dark: names the theme it switches to
  local theme = UI.Button(frame, "", 52, 18)
  theme:SetPoint("RIGHT", blizzard, "LEFT", -4, 0)
  UI.Skin(function() theme:SetText(T.name == "light" and L["Dark"] or L["Light"]) end)
  theme:SetScript("OnClick", function() Window.ToggleTheme() end)
  theme:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText(T.name == "light" and L["Dark theme"] or L["Light theme"], 1, 1, 1)
    GameTooltip:AddLine(L["Switch Pmail's look. Also /pmail theme."], nil, nil, nil, true)
    GameTooltip:Show()
  end)
  theme:HookScript("OnLeave", GameTooltip_Hide)

  -- a clock: shows or hides the crafting cooldowns panel on the right; lit while it's shown
  local clock = UI.Button(frame, "", 24, 18)
  clock:SetPoint("RIGHT", theme, "LEFT", -4, 0)
  local clockIcon = clock:CreateTexture(nil, "OVERLAY")
  clockIcon:SetSize(14, 14)
  clockIcon:SetPoint("CENTER")
  clockIcon:SetTexture("Interface/Icons/INV_Misc_PocketWatch_01")
  clockIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  clock:SetScript("OnClick", function()
    MR.CooldownPanel.SetShown(not MR.CooldownPanel.IsShown())
  end)
  clock:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText(L["Crafting cooldowns"], 1, 1, 1)
    GameTooltip:AddLine(L["Mooncloth, transmutes and the Salt Shaker on all your characters. Click to show or hide."],
      nil, nil, nil, true)
    GameTooltip:Show()
  end)
  clock:HookScript("OnLeave", GameTooltip_Hide)
  clock:SetSelected(MR.CooldownPanel.IsShown())
  MR.On("COOLDOWN_PANEL", function(show) clock:SetSelected(show) end)

  for i, name in ipairs({ L["Collect"], L["Send"], L["History"] }) do
    local tab = UI.Button(frame, name, 100, 24, "tab")
    tab:SetPoint("TOPLEFT", 12 + (i - 1) * 104, -36)
    tab:SetScript("OnClick", function() SelectTab(i) end)
    tabs[i] = tab
    local page = CreateFrame("Frame", nil, frame)
    page:SetPoint("TOPLEFT", 10, -68)
    page:SetPoint("BOTTOMRIGHT", -10, 10)
    page:Hide()
    pages[i] = page
  end

  MR.CollectTab.Build(pages[1])
  MR.SendTab.Build(pages[2])
  MR.HistoryTab.Build(pages[3])
  MR.CooldownPanel.Build(frame)
  -- Escape needs nothing here: the invisible MailFrame is still the open panel, so Escape closes it and
  -- MAIL_CLOSED hides this window.
end

local function ShrinkMailFrame(shrink)
  if not MailFrame then
    return
  end
  if shrink then
    if not nativeScale then
      nativeScale = MailFrame:GetScale()
      MailFrame:SetScale(TINY)
    end
  elseif nativeScale then
    MailFrame:SetScale(nativeScale)
    nativeScale = nil
  end
end

-- Over the mailbox (no saved spot), or where it was dragged to.
function Window.Place()
  if not frame or not MR.mailOpen then
    return
  end
  local point = PmailDB.point
  if point then
    ShrinkMailFrame(true)
    frame:ClearAllPoints()
    frame:SetPoint(point[1], UIParent, point[2], point[3], point[4])
    frame:SetSize(WIDTH, HEIGHT)
  else
    ShrinkMailFrame(false)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", MailFrame, "TOPLEFT", 0, 0)
    -- big enough to cover the hidden MailFrame
    frame:SetSize(math.max(WIDTH, MailFrame:GetWidth() or 0), math.max(HEIGHT, MailFrame:GetHeight() or 0))
  end
end

function Window.ResetPosition()
  PmailDB.point = nil
  MR.Log("window", "position reset")
  Window.Place()
end

function Window.ToggleTheme()
  local name = T.name == "light" and "dark" or "light"
  MR.SetSetting("theme", name)
  UI.SetTheme(name)
  MR.Log("window", "theme: %s", name)
end

function Window.ShowBlizzard()
  MR.Log("window", "switched to the game's mailbox")
  useBlizzard = true
  if frame then
    frame:Hide()
  end
  ShrinkMailFrame(false)
  if MailFrame then
    MailFrame:SetAlpha(1)
  end
  if SetSendMailShowing and MailFrame and MailFrame.selectedTab then
    SetSendMailShowing(MailFrame.selectedTab == 2)
  end
end

local function Open()
  if useBlizzard or not MailFrame or not MailFrame:IsShown() then
    MR.Log("window", "not opened: blizzard %s, MailFrame shown %s", tostring(useBlizzard),
      tostring(MailFrame and MailFrame:IsShown()))
    return
  end
  if not frame then
    Create()
  end
  MailFrame:SetAlpha(0)
  Window.Place()
  frame:Show()
  Window.frame = frame
  MR.Log("window", "opened over MailFrame (%dx%d), window %dx%d %s %d", MailFrame:GetWidth(),
    MailFrame:GetHeight(), frame:GetWidth(), frame:GetHeight(), frame:GetFrameStrata(), frame:GetFrameLevel())
  SelectTab(1)
end

MR.On("MAIL_OPENED", function()
  useBlizzard = false
  -- the game shows MailFrame on the same event; let it finish first
  C_Timer.After(0, Open)
end)

MR.On("MAIL_CLOSED", function()
  if frame then
    frame:Hide()
  end
  ShrinkMailFrame(false)
  if MailFrame then
    MailFrame:SetAlpha(1)
  end
end)
