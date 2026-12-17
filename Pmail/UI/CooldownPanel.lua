local _, MR = ...
local L = MR.L

-- The crafting cooldowns panel: a slim window on the right edge of the Pmail window, listing every
-- character with a cooldown craft (Cooldowns.lua) and how long each one has left, or "Ready".
-- It's a child of the Pmail window, so it moves, hides and takes the theme with it. The title bar's
-- clock button shows or hides it (PmailDB.settings.cooldowns).

MR.CooldownPanel = {}
local Panel = MR.CooldownPanel
local UI, T = MR.UI, MR.Theme

local WIDTH = 230
local ROW_HEIGHT = 20
local TICK = 15 -- seconds between countdown refreshes while it's open

local panel, list, title, empty

-- "Ready", "2d 4h", "4h 12m" or "12m".
local function Left(readyAt)
  local seconds = (readyAt or 0) - time()
  if seconds <= 0 then
    return UI.Hex("good") .. L["Ready"] .. "|r", true
  end
  local days = math.floor(seconds / 86400)
  local hours = math.floor(seconds % 86400 / 3600)
  local minutes = math.max(1, math.floor(seconds % 3600 / 60))
  if days > 0 then
    return L["%dd %dh"]:format(days, hours), false
  elseif hours > 0 then
    return L["%dh %dm"]:format(hours, minutes), false
  end
  return L["%dm"]:format(minutes), false
end

-- Rows ----------------------------------------------------------------------------------------------------

local function CreateRow(row)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(16, 16)
  row.icon:SetPoint("LEFT", 14, 0)
  row.name = UI.Text(row, T.font)
  row.name:SetWordWrap(false)
  row.left = UI.Text(row, T.font, "RIGHT")
  row.left:SetPoint("RIGHT", -6, 0)
  row:SetScript("OnEnter", function(self)
    local cd = self.entry and self.entry.cd
    if not cd then
      return
    end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(cd.name or "?", 1, 1, 1)
    GameTooltip:AddLine(self.entry.character, 0.62, 0.66, 0.74)
    if (cd.readyAt or 0) > time() then
      GameTooltip:AddLine(L["Ready at %s"]:format(date(L["%d %b %H:%M"], cd.readyAt)), 1, 1, 1)
    else
      GameTooltip:AddLine(L["Ready"], 0.35, 1, 0.45)
    end
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", GameTooltip_Hide)
end

local function InitRow(row, entry)
  row.entry = entry
  if entry.header then
    row.icon:Hide()
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", 6, 0)
    row.name:SetPoint("RIGHT", -6, 0)
    row.name:SetFontObject(T.fontLarge)
    row.name:SetTextColor(unpack(T.text))
    row.name:SetText(MR.ColoredName(entry.header, entry.class))
    row.left:SetText("")
  else
    local cd = entry.cd
    row.icon:Show()
    row.icon:SetTexture(cd.icon or 134400)
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.name:SetPoint("RIGHT", -70, 0)
    row.name:SetFontObject(T.font)
    row.name:SetText(cd.name or "?")
    row.name:SetTextColor(unpack(T.text))
    row.left:SetText((Left(cd.readyAt)))
    row.left:SetTextColor(unpack(T.text))
  end
end

-- Refresh -------------------------------------------------------------------------------------------------

function Panel.Refresh()
  if not panel or not panel:IsShown() then
    return
  end
  local rows, ready = {}, 0
  for _, character in ipairs(MR.Cooldowns.Characters()) do
    rows[#rows + 1] = { header = character.name, class = character.class }
    for _, cd in ipairs(character.cooldowns) do
      rows[#rows + 1] = { cd = cd, character = character.name }
      if (cd.readyAt or 0) <= time() then
        ready = ready + 1
      end
    end
  end
  list:SetItems(rows)
  title:SetText(ready > 0 and L["Cooldowns (%d ready)"]:format(ready) or L["Cooldowns"])
  empty:SetShown(#rows == 0)
end

function Panel.SetShown(show)
  MR.SetSetting("cooldowns", show)
  if panel then
    panel:SetShown(show)
    Panel.Refresh()
  end
  MR.Fire("COOLDOWN_PANEL", show)
end

function Panel.IsShown()
  return MR.Setting("cooldowns") ~= false
end

function Panel.Build(window)
  panel = UI.Panel(window, "background", "edge")
  panel:SetWidth(WIDTH)
  panel:SetPoint("TOPLEFT", window, "TOPRIGHT", 4, 0)
  panel:SetPoint("BOTTOMLEFT", window, "BOTTOMRIGHT", 4, 0)
  panel:EnableMouse(true)

  title = UI.Color(UI.Text(panel, T.fontLarge), "title")
  title:SetPoint("TOPLEFT", 10, -10)
  title:SetPoint("RIGHT", -10, 0)
  title:SetText(L["Cooldowns"])

  local listBack = UI.Panel(panel)
  listBack:SetPoint("TOPLEFT", 8, -34)
  listBack:SetPoint("BOTTOMRIGHT", -8, 8)
  list = UI.List(listBack, ROW_HEIGHT, CreateRow, InitRow, function(box)
    box:SetPoint("TOPLEFT", listBack, "TOPLEFT", 2, -2)
    box:SetPoint("BOTTOMRIGHT", listBack, "BOTTOMRIGHT", -14, 2)
  end)

  empty = UI.Color(UI.Text(listBack, T.font, "CENTER"), "muted")
  empty:SetPoint("TOPLEFT", 12, -20)
  empty:SetPoint("RIGHT", -12, 0)
  empty:SetText(L["No cooldown crafts yet. A character shows up here once it knows Mooncloth, a transmute or has a Salt Shaker, and logs in with Pmail on."])

  -- count down while it's open
  local elapsed = 0
  panel:SetScript("OnUpdate", function(_, dt)
    elapsed = elapsed + dt
    if elapsed >= TICK then
      elapsed = 0
      Panel.Refresh()
    end
  end)
  panel:SetScript("OnShow", Panel.Refresh)

  MR.On("COOLDOWNS_CHANGED", Panel.Refresh)
  MR.On("THEME_CHANGED", Panel.Refresh)

  panel:SetShown(Panel.IsShown())
end
