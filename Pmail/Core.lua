local addonName, MR = ...

-- Shared bits: saved settings, a tiny event bus, money formatting, and the public API other add-ons
-- (Auctionator: Profiteer) can use.
--
-- PmailDB = {
--   settings = { ahOnly = false, ... },
--   chars    = { [realm] = { [name] = { class = "MAGE", faction = "Horde", level = 60 } } },
--   guilds   = { [realm .. "|" .. guildName] = { [name] = "MAGE" } },   -- name as Ambiguate(..., "mail")
--   recent   = { [realm] = { "Name", ... } },                           -- newest first
--   point    = { "TOPLEFT", x, y },                                      -- only when undocked
-- }

MR.name = addonName
_G.Pmail = MR -- global table, so other add-ons can reach MR.API

local DEFAULTS = {
  ahOnly = false,      -- Open All only takes auction house mail
  theme = "dark",      -- "dark" or "light"
  cooldowns = true,    -- the crafting cooldowns panel beside the window
}

-- Events ---------------------------------------------------------------------------------------------

local listeners = {}

function MR.On(event, fn)
  listeners[event] = listeners[event] or {}
  table.insert(listeners[event], fn)
end

function MR.Fire(event, ...)
  for _, fn in ipairs(listeners[event] or {}) do
    local ok, err = pcall(fn, ...)
    if not ok then
      MR.Log("error", "%s handler: %s", event, tostring(err))
      geterrorhandler()(err)
    end
  end
end

-- Log --------------------------------------------------------------------------------------------------
-- A troubleshooting log, saved in PmailDB.log (newest last) while /pmail log is on. It's read from
-- WTF\Account\<account>\SavedVariables\Pmail.lua after a /reload or logout. The oldest lines go
-- once there are MAX_LOG of them.

local MAX_LOG = 4000

function MR.Logging()
  return PmailDB and PmailDB.logging == true
end

-- MR.Log("collect", "took %d of %s", count, link): one line, "12-07 18:40:02 [collect] took ...".
function MR.Log(category, text, ...)
  if not MR.Logging() then
    return
  end
  if select("#", ...) > 0 then
    local ok, formatted = pcall(string.format, text, ...)
    text = ok and formatted or (text .. " (format failed)")
  end
  local log = PmailDB.log
  -- the clock time, then the game clock (GetTime, seconds to the millisecond) to time steps exactly
  log[#log + 1] = ("%s (%.3f) [%s] %s"):format(date("%m-%d %H:%M:%S"), GetTime(), category, tostring(text))
  if #log > MAX_LOG then
    table.remove(log, 1)
  end
end

local function LogSessionStart()
  local version, build = GetBuildInfo()
  local name, last = UnitFullName("player")
  MR.Log("session", "logged in: %s%s, level %d %s, client %s (%s), addon %s, Profiteer %s",
    tostring(name), last and last ~= "" and (" " .. last) or "", UnitLevel("player") or 0,
    select(2, UnitClass("player")) or "?", tostring(version), tostring(build),
    C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName, "Version") or "?",
    C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("Auctionator_VendorSniper") and "loaded"
      or "not loaded")
end

-- Lua errors in Pmail's files, as BugGrabber catches them
local function WatchErrors()
  if type(BugGrabber) == "table" and BugGrabber.RegisterCallback then
    BugGrabber.RegisterCallback(MR, "BugGrabber_BugGrabbed", function(_, bug)
      local message = bug and tostring(bug.message or "")
      if message and (message:find("AddOns/Pmail/", 1, true) or message:find("AddOns\\Pmail\\", 1, true)) then
        MR.Log("error", "%s | %s", message, (tostring(bug.stack or ""):gsub("\n", " / ")))
      end
    end)
  end
end

-- Helpers --------------------------------------------------------------------------------------------

function MR.Print(text, ...)
  print(("|cff66ccffPmail|r: " .. text):format(...))
end

function MR.Setting(key)
  local value = PmailDB and PmailDB.settings and PmailDB.settings[key]
  if value == nil then
    return DEFAULTS[key]
  end
  return value
end

function MR.SetSetting(key, value)
  PmailDB.settings[key] = value
  MR.Fire("SETTING_CHANGED", key, value)
end

-- Key for per-server data. Forever has no realm names (GetNormalizedRealmName is empty there).
function MR.Realm()
  local realm = GetNormalizedRealmName and GetNormalizedRealmName()
  if not realm or realm == "" then
    realm = (GetRealmName() or ""):gsub("%s", "")
  end
  return realm ~= "" and realm or "Forever"
end

-- Money with the game's gold, silver and copper coin icons ("12[g] 3[s] 40[c]"), leaving out the parts that
-- are 0 (zero shows as "0[c]"). Drawn here rather than with GetCoinTextureString, which shows plain
-- letters on Forever.
local COIN = "|TInterface\\MoneyFrame\\UI-%sIcon:0:0:2:0|t"
local GOLD, SILVER, COPPER = COIN:format("Gold"), COIN:format("Silver"), COIN:format("Copper")

function MR.Money(copper)
  copper = math.floor(copper or 0)
  local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
  local parts = {}
  if g > 0 then parts[#parts + 1] = (BreakUpLargeNumbers and BreakUpLargeNumbers(g) or g) .. GOLD end
  if s > 0 then parts[#parts + 1] = s .. SILVER end
  if c > 0 or #parts == 0 then parts[#parts + 1] = c .. COPPER end
  return table.concat(parts, " ")
end

function MR.ClassColor(classFile)
  local color = classFile and (C_ClassColor and C_ClassColor.GetClassColor(classFile)
    or RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile])
  return color
end

function MR.ColoredName(name, classFile)
  local color = MR.ClassColor(classFile)
  if color and color.WrapTextInColorCode then
    return color:WrapTextInColorCode(name)
  end
  return name
end

-- Public API -------------------------------------------------------------------------------------------
-- Pmail.API.version is 1. Everything else in the Pmail table is internal and may change.
--
--   Pmail.API.IsMailboxOpen()       -> bool
--   Pmail.API.IsCollecting()        -> bool
--   Pmail.API.OpenAll()             -> starts collecting (mailbox must be open)
--   Pmail.API.Stop()
--   Pmail.API.Summary()             -> { mails, onServer, money, salesMoney, wonCount, wonSpent }
--   Pmail.API.Register(event, fn)   -> events below
--
-- Events: "INBOX_CHANGED" (summary), "COLLECT_STARTED", "COLLECT_STOPPED" (reason),
--   "MONEY_TAKEN" (copper, kind) where kind is "sale", "refund" or "other",
--   "ITEM_TAKEN" (itemID, count, kind) where kind is "won", "returned" or "other".

MR.API = { version = 1 }

function MR.API.IsMailboxOpen() return MR.mailOpen == true end
function MR.API.IsCollecting() return MR.Collector and MR.Collector.IsRunning() or false end
function MR.API.OpenAll() if MR.Collector then MR.Collector.Start() end end
function MR.API.Stop() if MR.Collector then MR.Collector.Stop("stopped") end end
function MR.API.Summary() return MR.Inbox and MR.Inbox.summary end
function MR.API.Register(event, fn) MR.On(event, fn) end

-- Loading ----------------------------------------------------------------------------------------------

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function(_, event, arg)
  if event == "ADDON_LOADED" and arg == addonName then
    PmailDB = PmailDB or {}
    PmailDB.settings = PmailDB.settings or {}
    PmailDB.chars = PmailDB.chars or {}
    PmailDB.guilds = PmailDB.guilds or {}
    PmailDB.recent = PmailDB.recent or {}
    PmailDB.log = PmailDB.log or {}
    if (PmailDB.version or 1) < 2 then
      -- 0.1.0 saved alts by first name only; they're recorded again with the surname at login
      PmailDB.chars = {}
      PmailDB.version = 2
    end
    MR.Fire("DB_READY")
    if MR.UI and MR.UI.SetTheme then
      MR.UI.SetTheme(MR.Setting("theme"))
    end
  elseif event == "PLAYER_LOGIN" then
    WatchErrors()
    LogSessionStart()
    MR.Fire("LOGIN")
  end
end)

SLASH_PMAIL1 = "/pmail"
SlashCmdList.PMAIL = function(msg)
  msg = (msg or ""):lower():match("^%s*(.-)%s*$")
  if msg == "ahonly" then
    MR.SetSetting("ahOnly", not MR.Setting("ahOnly"))
    MR.Print(MR.L["Open All takes auction house mail only: %s"], MR.Setting("ahOnly") and MR.L["on"] or MR.L["off"])
  elseif msg == "blizzard" then
    if MR.Window then MR.Window.ShowBlizzard() end
  elseif msg == "log on" then
    PmailDB.logging = true
    MR.Print(MR.L["Logging on. The log is saved when you /reload or log out."])
    LogSessionStart()
  elseif msg == "log off" then
    MR.Log("session", "logging turned off")
    PmailDB.logging = false
    MR.Print(MR.L["Logging off (%d lines kept)."], #PmailDB.log)
  elseif msg == "log clear" then
    wipe(PmailDB.log)
    MR.Print(MR.L["Log cleared."])
  elseif msg == "log" then
    MR.Print(MR.L["Logging is %s, %d lines. /pmail log on, /pmail log off, /pmail log clear"],
      MR.Logging() and MR.L["on"] or MR.L["off"], #PmailDB.log)
  elseif msg == "debug" then
    local list = MR.CollectTab and MR.CollectTab.list
    local numItems, totalItems = GetInboxNumItems()
    MR.Print("mailbox open %s, inbox %s/%s, read %d", tostring(MR.mailOpen), tostring(numItems),
      tostring(totalItems), MR.Inbox and #MR.Inbox.mails or -1)
    if list then
      local provider = list.GetDataProvider and list:GetDataProvider()
      local frames = list.GetFrames and list:GetFrames()
      MR.Print("list %dx%d shown %s, %d entries, %d rows", list:GetWidth(), list:GetHeight(),
        tostring(list:IsVisible()), provider and provider:GetSize() or -1, frames and #frames or -1)
    end
    -- frames drawn over the window (another add-on's window showing through)
    local window = MR.Window and MR.Window.frame
    if window and window:IsVisible() then
      local STRATA = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6,
        FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }
      local ours, level = STRATA[window:GetFrameStrata()] or 0, window:GetFrameLevel()
      local left, bottom, width, height = window:GetRect()
      local found = 0
      local f = EnumerateFrames()
      while f and found < 8 do
        local ok, over = pcall(function()
          if not f:IsVisible() or f:GetEffectiveAlpha() == 0 then return false end
          local fl, fb, fw, fh = f:GetRect()
          if not fl or fl > left + width or fl + fw < left or fb > bottom + height or fb + fh < bottom then
            return false
          end
          local parent = f
          while parent do
            if parent == window then return false end
            parent = parent:GetParent()
          end
          local theirs = STRATA[f:GetFrameStrata()] or 0
          return theirs > ours or (theirs == ours and f:GetFrameLevel() > level)
        end)
        if ok and over then
          found = found + 1
          MR.Print("over the window: %s (%s %d)", f.GetDebugName and f:GetDebugName() or tostring(f:GetName()),
            f:GetFrameStrata(), f:GetFrameLevel())
        end
        f = EnumerateFrames(f)
      end
      if found == 0 then
        MR.Print("nothing is drawn over the window")
      end
    end
  elseif msg == "theme" or msg == "theme dark" or msg == "theme light" then
    local name = msg:match("theme (%a+)") or (MR.Setting("theme") == "light" and "dark" or "light")
    MR.SetSetting("theme", name)
    MR.UI.SetTheme(name)
    MR.Print(name == "light" and MR.L["Light theme."] or MR.L["Dark theme."])
  elseif msg == "reset" then
    PmailDB.point = nil
    if MR.Window then MR.Window.Place() end
    MR.Print(MR.L["The window goes back over the mailbox."])
  elseif msg == "forget" then
    PmailDB.recent[MR.Realm()] = {}
    MR.Print(MR.L["Recent recipients cleared."])
  else
    MR.Print(MR.L["/pmail ahonly - Open All takes auction house mail only (now %s)"],
      MR.Setting("ahOnly") and MR.L["on"] or MR.L["off"])
    MR.Print(MR.L["/pmail blizzard - switch to the game's own mailbox until the next visit"])
    MR.Print(MR.L["/pmail reset - put the window back over the mailbox"])
    MR.Print(MR.L["/pmail theme - switch between the dark and light look"])
    MR.Print(MR.L["/pmail forget - clear the recent recipients list"])
    MR.Print(MR.L["/pmail log on|off|clear - troubleshooting log (now %s, %d lines)"], MR.Logging() and MR.L["on"] or MR.L["off"],
      #PmailDB.log)
  end
end
