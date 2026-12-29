"""A stand-in for the game, for loading a whole add-on offline under Lua 5.1 (lupa), and a small test runner.

It started as Profiteer's tools/tests/harness.py. Frames and unknown functions answer with more stand-ins, so an
add-on loads and runs; times, money and strings are plain values. Combat is on top of it, in combat.py.

    game = Game("Pmail", "Pmail/Pmail.toc", absent=["PmailDB"], setup="...")   setup: Lua, run before the files
    game.start()                                                              files, ADDON_LOADED, PLAYER_LOGIN
    game.lua.execute("...")
"""
import pathlib
import sys

from lupa.lua51 import LuaError, LuaRuntime

from combat import COMBAT, EVERYTHING

GAME = r"""
function StrictItemInfo(lookup)
  return function(item)
    if item == nil or (type(item) ~= "number" and type(item) ~= "string") then
      error("Usage: local itemInfo = C_Item.GetItemInfo(itemInfo)", 2)
    end
    return lookup(item)
  end
end
MISSING, PRINTED = {}, {} -- MISSING: globals answered with a stand-in
ABSENT = {} -- globals that are nil: saved variables the game hasn't loaded, add-ons that aren't there
local Fake
local FakeMeta = {}
FRAMES, TIMERS = {}, {}
local Methods = {}
function Fake(kind) return setmetatable({ __kind = kind or "fake", __scripts = {}, __events = {} }, FakeMeta) end
FakeMeta.__index = function(self, key)
  local m = Methods[key]
  if m then return m end
  -- the game's methods and templates' parts start with a capital; the rest are the add-on's own fields, and
  -- those have to be nil until it sets them ("has it swung yet?")
  if type(key) ~= "string" or not key:match("^%u") then return nil end
  local child = Fake("field " .. tostring(key))
  rawset(self, key, child)
  return child
end
FakeMeta.__call = function() return Fake("result") end
FakeMeta.__tostring = function(self) return "<" .. rawget(self, "__kind") .. ">" end
FakeMeta.__concat = function(a, b) return tostring(a) .. tostring(b) end
for _, op in ipairs({ "__add", "__sub", "__mul", "__div", "__mod", "__pow", "__unm" }) do
  FakeMeta[op] = function() return 0 end
end
FakeMeta.__len = function() return 0 end
function IsFake(x) return getmetatable(x) == FakeMeta end

-- frames: scripts and events are recorded so the test can fire them
function Methods.SetScript(self, name, fn) self.__scripts[name] = fn end
function Methods.GetScript(self, name) return self.__scripts[name] end
function Methods.HookScript(self, name, fn)
  local old = self.__scripts[name]
  self.__scripts[name] = old and function(...) old(...); fn(...) end or fn
end
function Methods.RegisterEvent(self, e) self.__events[e] = true end
function Methods.RegisterUnitEvent(self, e) self.__events[e] = true end
function Methods.UnregisterEvent(self, e) self.__events[e] = nil end
function Methods.UnregisterAllEvents(self) self.__events = {} end
function Methods.IsEventRegistered(self, e) return self.__events[e] == true end
function Methods.Show(self) self.__shown = true end
function Methods.Hide(self) self.__shown = false end
function Methods.SetShown(self, shown) self.__shown = shown and true or false end
function Methods.IsShown(self) return self.__shown ~= false end
function Methods.IsVisible(self) return self.__shown ~= false end
function Methods.GetName(self) return rawget(self, "__name") end
function Methods.GetObjectType(self) return rawget(self, "__kind") end
function Methods.IsForbidden() return false end
function Methods.GetWidth() return 100 end
function Methods.GetHeight() return 20 end
function Methods.GetSize() return 100, 20 end
function Methods.GetStringWidth() return 50 end
function Methods.GetStringHeight() return 12 end
-- what's drawn is kept, so a test can look at it. A hidden value may be drawn, nil may not
local function Drawable(v, what)
  if v == nil then error(what .. ": nil", 3) end
  return v
end
function Methods.SetText(self, text) self.__text = text end
function Methods.GetText(self) return rawget(self, "__text") or "" end
function Methods.SetFormattedText(self, text, ...)
  local n, r = select("#", ...), { ... }
  for i = 1, n do
    if issecretvalue(r[i]) then self.__text = "HIDDEN" return end -- the game formats it, and hides the result
  end
  self.__text = text:format(...)
end
function Methods.GetNumber() return 0 end
function Methods.SetValue(self, value) self.__value = Drawable(value, "SetValue") end
function Methods.GetValue(self) return rawget(self, "__value") or 0 end
function Methods.SetStatusBarColor(self, r, g, b) self.__color = { r, g, b } end
function Methods.GetChecked() return false end
function Methods.GetNumPoints() return 0 end
function Methods.GetFrameLevel() return 1 end
function Methods.GetVerticalScroll() return 0 end
function Methods.GetScale() return 1 end
function Methods.GetEffectiveScale() return 1 end
function Methods.GetLeft() return 0 end
function Methods.GetRight() return 100 end
function Methods.GetTop() return 100 end
function Methods.GetBottom() return 0 end
function Methods.GetCenter() return 50, 50 end
function Methods.GetID() return 1 end
function Methods.GetAlpha() return 1 end
function Methods.GetNumLines() return 0 end
function Methods.SetMinMaxValues(self, low, high)
  self.__low, self.__high = Drawable(low, "SetMinMaxValues"), Drawable(high, "SetMinMaxValues")
end
function Methods.GetMinMaxValues(self) return rawget(self, "__low") or 0, rawget(self, "__high") or 100 end
function Methods.IsMouseOver() return false end
function Methods.HasFocus() return false end
function Methods.IsEnabled() return true end
-- dropdowns (Blizzard_Menu): SetupMenu builds the menu at once, and building it asks every radio and
-- checkbox whether it's selected
local function MenuRoot()
  local root = Fake("menu")
  local function element() return Fake("menu element") end
  root.CreateRadio = function(_, text, isSelected, setSelected, data) isSelected(data); return element() end
  root.CreateCheckbox = function(_, text, isSelected, setSelected, data) isSelected(data); return element() end
  root.CreateButton = function() return element() end
  root.CreateTitle = function() return element() end
  root.CreateDivider = function() return element() end
  root.CreateSpacer = function() return element() end
  return root
end
function Methods.SetupMenu(self, generator)
  self.__generator = generator
  generator(self, MenuRoot())
end
function Methods.GenerateMenu(self)
  if self.__generator then self.__generator(self, MenuRoot()) end
end
-- scroll lists: the row initializer each list view is given, for a test to build and fill real rows
INITIALIZERS = {}
function Methods.SetElementInitializer(self, template, fn) INITIALIZERS[#INITIALIZERS + 1] = fn end

function CreateFrame(kind, name, parent, template)
  local f = Fake(kind or "Frame")
  rawset(f, "__name", name); rawset(f, "template", template or false)
  if name then rawset(_G, name, f) end
  FRAMES[#FRAMES + 1] = f
  return f
end

-- plain values the add-on does arithmetic, comparisons or string work with
NOW = 1797400000
function time(t) return t and os.time(t) or NOW end
date = os.date
CLOCK = 1000
function GetTime() return CLOCK end
function GetServerTime() return NOW end
function debugprofilestop() return 0 end
function GetMoney() return 1000000 end
function GetRealmName() return "Realm" end
function GetNormalizedRealmName() return "Realm" end
function UnitName() return "Tester", nil end
function UnitFullName() return "Tester", "Realm" end
function UnitFactionGroup() return "Horde", "Horde" end
function UnitLevel() return 60 end
function UnitClass() return "Warrior", "WARRIOR", 1 end
function UnitGUID() return "Player-1-0001" end
function GetLocale() return "enUS" end
function GetBuildInfo() return "1.0.0", "1", "Dec 1 2026", 16001 end
function GetAddOnMetadata(_, field) return field == "Version" and "test" or nil end
C_AddOns = { GetAddOnMetadata = GetAddOnMetadata, IsAddOnLoaded = function() return true end,
  LoadAddOn = function() return true end }
function IsAddOnLoaded() return true end
function GetCVar() return "0" end
function GetCVarBool() return false end
function InCombatLockdown() return false end
function IsShiftKeyDown() return false end
function IsControlKeyDown() return false end
function IsAltKeyDown() return false end
function GetScreenWidth() return 1920 end
function GetScreenHeight() return 1080 end
function GetNumGroupMembers() return 0 end
function IsInGroup() return false end
function GetMerchantNumItems() return 0 end
function GetInboxNumItems() return 0, 0 end
function GetNumBindings() return 0 end
function GetBindingKey() return nil end
function GetCursorPosition() return 0, 0 end
function IsPlayerSpell() return false end
function GetSpellInfo() return nil end
C_Spell = { GetSpellInfo = function() return nil end, GetSpellName = function() return nil end,
  IsSpellKnown = function() return false end }
C_Container = { GetContainerNumSlots = function() return 0 end, GetContainerItemInfo = function() return nil end,
  GetContainerItemLink = function() return nil end, GetContainerItemID = function() return nil end }
C_Item = setmetatable({
  GetItemInfo = StrictItemInfo(function() return nil end),
  GetItemInfoInstant = function() return nil end,
  GetItemNameByID = function() return nil end,
  GetItemIconByID = function() return 134400 end,
  GetItemCount = function() return 0 end,
  GetDetailedItemLevelInfo = function() return nil end,
  IsItemDataCachedByID = function() return false end,
  RequestLoadItemDataByID = function() end,
  GetItemQualityByID = function() return nil end,
}, { __index = function(_, k) return function() return nil end end })
GetItemInfo = C_Item.GetItemInfo
C_Timer = {
  After = function(_, fn) TIMERS[#TIMERS + 1] = fn end,
  NewTimer = function(_, fn) TIMERS[#TIMERS + 1] = fn; return Fake("timer") end,
  NewTicker = function() return Fake("ticker") end,
}
SlashCmdList = {}
hash_SlashCmdList = {}
function hooksecurefunc(a, b, c)
  local tbl, name, fn = a, b, c
  if type(a) == "string" then tbl, name, fn = _G, a, b end
  local old = tbl[name]
  if type(old) == "function" then tbl[name] = function(...) local r = { old(...) }; fn(...); return unpack(r) end end
end
function securecallfunction(fn, ...) return fn(...) end
function issecure() return false end
-- Lua helpers the game adds
strsplit = function(sep, s, n)
  local out, start = {}, 1
  while true do
    local i, j = string.find(s, sep, start, true)
    if not i or (n and #out == n - 1) then out[#out + 1] = s:sub(start); break end
    out[#out + 1] = s:sub(start, i - 1); start = j + 1
  end
  return unpack(out)
end
strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
strjoin = function(sep, ...) return table.concat({ ... }, sep) end
strlower, strupper, strlen, strsub, strfind = string.lower, string.upper, string.len, string.sub, string.find
format, gsub, tinsert, tremove = string.format, string.gsub, table.insert, table.remove
floor, ceil, abs, max, min = math.floor, math.ceil, math.abs, math.max, math.min
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function tContains(t, v) for _, x in ipairs(t) do if x == v then return true end end return false end
function CopyTable(t) local c = {} for k, v in pairs(t) do c[k] = type(v) == "table" and CopyTable(v) or v end return c end
function Mixin(o, ...) for _, m in ipairs({ ... }) do for k, v in pairs(m) do o[k] = v end end return o end
function CreateFromMixins(...) return Mixin({}, ...) end
function CreateColor(r, g, b, a)
  local c = { r = r, g = g, b = b, a = a or 1 }
  function c.WrapTextInColorCode(_, t) return t end
  function c.GenerateHexColor() return "ffffffff" end
  function c.GetRGB() return r, g, b end
  function c.GetRGBA() return r, g, b, a or 1 end
  return c
end
for _, name in ipairs({ "NORMAL_FONT_COLOR", "HIGHLIGHT_FONT_COLOR", "WHITE_FONT_COLOR", "GRAY_FONT_COLOR",
  "RED_FONT_COLOR", "GREEN_FONT_COLOR", "ORANGE_FONT_COLOR", "YELLOW_FONT_COLOR", "DISABLED_FONT_COLOR",
  "LIGHTGRAY_FONT_COLOR", "BLUE_FONT_COLOR" }) do
  _G[name] = CreateColor(1, 1, 1)
end
function GetMoneyString(c) return tostring(c) .. "c" end
function BreakUpLargeNumbers(n) return tostring(n) end
function Round(x) return math.floor(x + 0.5) end
function Clamp(x, a, b) return math.max(a, math.min(b, x)) end
AUCTION_SOLD_MAIL_SUBJECT = "Auction successful: %s"
AUCTION_EXPIRED_MAIL_SUBJECT = "Auction expired: %s"
AUCTION_REMOVED_MAIL_SUBJECT = "Auction cancelled: %s"
Enum = setmetatable({
  ItemQuality = { Poor = 0, Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5 },
  ItemClass = { Consumable = 0, Container = 1, Weapon = 2, Armor = 4, Reagent = 5, Tradegoods = 7, Recipe = 9 },
  TooltipDataType = { Item = 0 },
}, { __index = function(_, k) local t = Fake("Enum." .. k); return t end })
-- any other global: a stand-in, noted
setmetatable(_G, { __index = function(_, k)
  if ABSENT[k] then return nil end
  -- the game's all-capitals globals are constants (numbers, strings): unknown ones are nil, so the add-on's
  -- own fallbacks (NUM_BAG_SLOTS or 4) are used
  if type(k) == "string" and k:match("^[%u%d_]+$") then return nil end
  MISSING[k] = true
  return Fake("global " .. tostring(k))
end })

-- Fires an event at every frame registered for it; errors are collected, not raised.
ERRORS = {}
function geterrorhandler() return function(e) ERRORS[#ERRORS + 1] = tostring(e) end end
print = function(...) PRINTED[#PRINTED + 1] = tostring((...)) end
function Fire(event, ...)
  for _, f in ipairs(FRAMES) do
    local handler = f.__scripts.OnEvent
    if f.__events[event] and handler then
      local ok, err = pcall(handler, f, event, ...)
      if not ok then ERRORS[#ERRORS + 1] = event .. ": " .. tostring(err) end
    end
  end
end
function RunTimers()
  for _ = 1, 20 do
    local list = TIMERS; TIMERS = {}
    if #list == 0 then return end
    for _, fn in ipairs(list) do
      local ok, err = pcall(fn)
      if not ok then ERRORS[#ERRORS + 1] = "timer: " .. tostring(err) end
    end
  end
end
"""


class Game:
    def __init__(self, name, toc, absent=(), setup="", combat=False, says=True):
        """combat: the fight is already on when the add-on loads (a /reload, or logging in during one)."""
        self.name, self.toc = name, pathlib.Path(toc)
        self.lua = LuaRuntime(unpack_returned_tuples=True, encoding="utf-8")
        self.combat, self.says = combat, says
        self.lua.execute(GAME)
        for key in absent:
            self.lua.globals().ABSENT[key] = True
        self.lua.execute(COMBAT)
        self.lua.execute(EVERYTHING)
        self.lua.execute(setup)

    def files(self):
        for line in self.toc.read_text(encoding="utf-8").splitlines():
            line = line.strip().replace("\\", "/")
            if line.endswith(".lua") and not line.startswith("#"):
                yield line

    def start(self, saved=""):
        """The files in the TOC's order, then saved (Lua that sets the saved variables), then the login."""
        run = self.lua.eval("function(src, file, ...) return assert(loadstring(src, '@' .. file))(...) end")
        private = self.lua.table()
        self.private = private
        if self.combat:  # values are hidden from the start; the lockdown comes once the files are in
            self.lua.execute("COMBAT.hidden = true; COMBAT.says = " + ("true" if self.says else "false"))
        for file in self.files():
            run((self.toc.parent / file).read_text(encoding="utf-8"), file, self.name, private)
        self.lua.execute(saved)
        self.lua.globals().ADDON = private
        if self.combat:
            self.lua.execute("COMBAT.on = true")
        self.lua.execute(f'Fire("ADDON_LOADED", "{self.name}"); Fire("PLAYER_LOGIN")')
        self.lua.execute('Fire("PLAYER_ENTERING_WORLD", true, false); RunTimers()')
        return self

    def errors(self):
        return sorted({str(e).splitlines()[0] for e in self.lua.globals().ERRORS.values()})

    def blocked(self):
        return sorted(set(self.lua.globals().COMBAT.blocked.values()))


class Tests:
    """@tests.case("what it shows") def f(): ... An assert or a Lua error in it is a failure."""

    def __init__(self):
        self.cases = []

    def case(self, name):
        def add(fn):
            self.cases.append((name, fn))
            return fn
        return add

    def run(self):
        bad = 0
        for name, fn in self.cases:
            try:
                fn()
                print("ok  ", name)
            except (AssertionError, LuaError) as error:
                bad += 1
                print("FAIL", name)
                print("\n".join("       " + line for line in str(error).splitlines()[:12]))
        print(f"{len(self.cases) - bad} of {len(self.cases)} passed")
        return bad


def clean(game, before=()):
    """No blocked action, and no error that a calm run (before) doesn't have too."""
    new = [e for e in game.errors() if e not in before]
    assert not new, "errors:\n" + "\n".join(new)
    assert not game.blocked(), "blocked in combat:\n" + "\n".join(game.blocked())
