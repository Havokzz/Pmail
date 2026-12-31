local _, MR = ...
local L = MR.L

-- Crafting cooldowns on every character: Mooncloth, transmutes (Arcanite and the rest share one cooldown)
-- and the Salt Shaker, plus any other recipe seen on cooldown in a profession window (Forever may have
-- crafts of its own).
--
-- A character's timers can only be read while it's logged in, so each one's ready time is saved as a
-- clock time (time(), not GetTime(), which restarts with the game) and counted down from there for
-- characters that are logged off. Saved in PmailDB.cooldowns["Name-Realm"]:
--   { name = "Cpt Havokzz", class = "PALADIN", list = { [key] = { name, icon, readyAt } } }
-- Recipes found on cooldown in a profession window are remembered account-wide in
-- PmailDB.cooldownRecipes[spellID] = true, so every character checks them from then on.

MR.Cooldowns = {}
local Cooldowns = MR.Cooldowns

-- Every transmute shares one cooldown (spell category 310), so they're one line: "Transmute". The first one a
-- character knows is the one that's read.
local TRANSMUTES = {
  17187, -- Arcanite (Arcane Crystal + Thorium Bar)
  1317279, -- Legionite (new in Forever)
  17559, 17560, 17561, 17562, 17563, 17564, 17565, 17566, -- the elemental transmutes
  1289305, -- Red Power Crystal to Blue Power Crystal (new in Forever)
  25146, -- Elemental Fire
  11479, 11480, -- Iron to Gold, Mithril to Truesilver: an hour each of their own, so only without any of the above
}
local MOONCLOTH = 18560
local MOONCLOTH_ITEM = 14342
local SALT_SHAKER = 15846 -- an item: its use makes Refined Deeprock Salt

local GCD = 1.6 -- shorter than this is the global cooldown, not a craft's

-- The game hides cooldowns from add-ons at times, such as in combat: the numbers come back "secret", and
-- comparing one is an error. Every number is checked before it's used, and a hidden one counts as unknown.
local IsSecret = issecretvalue or function() return false end

local function CooldownsHidden()
  return C_Secrets and C_Secrets.ShouldCooldownsBeSecret and C_Secrets.ShouldCooldownsBeSecret() or false
end

local transmuteSet = {}
for _, id in ipairs(TRANSMUTES) do
  transmuteSet[id] = true
end

local function CharacterKey()
  local name, realm = UnitFullName("player")
  return ("%s-%s"):format(name or "?", realm or GetRealmName() or "?")
end

local function FullName()
  local first, last = UnitFullName("player")
  if last and last ~= "" then
    return first .. " " .. last
  end
  return first or UnitName("player")
end

local function Knows(spellID)
  if IsPlayerSpell then
    return IsPlayerSpell(spellID)
  end
  return IsSpellKnown and IsSpellKnown(spellID) or false
end

local function SpellName(spellID)
  if C_Spell and C_Spell.GetSpellName then
    return C_Spell.GetSpellName(spellID)
  end
  return (GetSpellInfo(spellID))
end

local function SpellIcon(spellID)
  if C_Spell and C_Spell.GetSpellTexture then
    return C_Spell.GetSpellTexture(spellID)
  end
  return select(3, GetSpellInfo(spellID))
end

-- Mooncloth's own icon, as the profession window shows it. The spell's is a net (Ability_Ensnare).
local function MoonclothIcon()
  return C_Item.GetItemIconByID and C_Item.GetItemIconByID(MOONCLOTH_ITEM) or SpellIcon(MOONCLOTH)
end

-- Seconds left on a cooldown: 0 when it's ready, nil when the game hides it or doesn't say.
local function Remaining(start, duration)
  if IsSecret(start) or IsSecret(duration) or not start or not duration then
    return nil
  end
  if duration <= GCD or start == 0 then
    return 0
  end
  return math.max(0, start + duration - GetTime())
end

local function SpellRemaining(spellID)
  if C_Spell and C_Spell.GetSpellCooldown then
    local info = C_Spell.GetSpellCooldown(spellID)
    if not info then
      return nil
    end
    return Remaining(info.startTime, info.duration)
  elseif GetSpellCooldown then
    return Remaining(GetSpellCooldown(spellID))
  end
  return nil
end

local function ItemRemaining(itemID)
  return Remaining(C_Container.GetItemCooldown(itemID))
end

-- Reading the logged-in character ---------------------------------------------------------------------

local function CharacterData()
  PmailDB.cooldowns = PmailDB.cooldowns or {}
  local key = CharacterKey()
  local data = PmailDB.cooldowns[key] or { list = {} }
  data.name = FullName()
  data.class = select(2, UnitClass("player"))
  PmailDB.cooldowns[key] = data
  return data
end

function Cooldowns.Read()
  -- hidden right now: keep what's saved, and read again when combat ends (below)
  if not PmailDB or CooldownsHidden() then
    return
  end
  local saved = PmailDB.cooldowns and PmailDB.cooldowns[CharacterKey()]
  local before = saved and saved.list or {}
  local list, unknown = {}, false
  local now = time()

  -- A cooldown that can't be read keeps the time saved for it. Never "Ready" by default: that would be a
  -- wrong answer, and it would overwrite the right one.
  local function Add(key, name, icon, remaining)
    if remaining then
      list[key] = { name = name, icon = icon, readyAt = now + remaining }
    else
      list[key] = before[key]
      unknown = true
    end
  end

  -- transmutes: the first one known stands for all of them
  for _, spellID in ipairs(TRANSMUTES) do
    if Knows(spellID) then
      Add("transmute", L["Transmute"], SpellIcon(spellID), SpellRemaining(spellID))
      break
    end
  end

  if Knows(MOONCLOTH) then
    Add("mooncloth", SpellName(MOONCLOTH) or L["Mooncloth"], MoonclothIcon(), SpellRemaining(MOONCLOTH))
  end

  -- the Salt Shaker counts while it's in the bags (or on the character)
  local count = C_Item.GetItemCount and C_Item.GetItemCount(SALT_SHAKER) or (GetItemCount and GetItemCount(SALT_SHAKER)) or 0
  if count > 0 then
    Add("saltshaker", C_Item.GetItemInfo(SALT_SHAKER) or L["Salt Shaker"],
      C_Item.GetItemIconByID and C_Item.GetItemIconByID(SALT_SHAKER) or 134400, ItemRemaining(SALT_SHAKER))
  end

  -- other cooldown recipes found in a profession window
  for spellID in pairs(PmailDB.cooldownRecipes or {}) do
    if spellID ~= MOONCLOTH and not transmuteSet[spellID] and Knows(spellID) then
      Add("recipe" .. spellID, SpellName(spellID) or ("#" .. spellID), SpellIcon(spellID), SpellRemaining(spellID))
    end
  end

  if next(list) == nil and unknown then
    return -- nothing could be read: that isn't the same as having no cooldown crafts
  end
  local data = CharacterData()
  data.list = list
  if next(list) == nil then
    PmailDB.cooldowns[CharacterKey()] = nil -- no cooldown crafts: not listed
  end
  MR.Fire("COOLDOWNS_CHANGED")
end

-- A profession window is open: note every recipe on cooldown, so crafts Pmail doesn't know about are
-- tracked from then on.
local function Discover()
  if not (PmailDB and C_TradeSkillUI and C_TradeSkillUI.GetAllRecipeIDs and C_TradeSkillUI.GetRecipeCooldown) then
    return
  end
  local found = false
  for _, recipeID in ipairs(C_TradeSkillUI.GetAllRecipeIDs() or {}) do
    local cooldown = C_TradeSkillUI.GetRecipeCooldown(recipeID)
    if not IsSecret(cooldown) and cooldown and cooldown > GCD then
      PmailDB.cooldownRecipes = PmailDB.cooldownRecipes or {}
      if not PmailDB.cooldownRecipes[recipeID] and recipeID ~= MOONCLOTH and not transmuteSet[recipeID] then
        PmailDB.cooldownRecipes[recipeID] = true
        MR.Log("cooldowns", "found a cooldown recipe: %s (%d)", tostring(SpellName(recipeID)), recipeID)
        found = true
      end
    end
  end
  if found then
    Cooldowns.Read()
  end
end

-- Showing --------------------------------------------------------------------------------------------

-- Every character with a cooldown craft, sorted by name; this character first.
-- { { name, class, current, cooldowns = { { name, icon, readyAt }, ... } } }
function Cooldowns.Characters()
  local out = {}
  local me = CharacterKey()
  for key, data in pairs(PmailDB and PmailDB.cooldowns or {}) do
    local cds = {}
    for id, cd in pairs(data.list or {}) do
      if id == "mooncloth" then
        cd.icon = MoonclothIcon() -- 1.5.0 and older saved the spell's, also for characters that are logged off
      end
      -- a transmute found before Pmail knew it as one was saved on a line of its own
      if not (data.list.transmute and transmuteSet[tonumber(id:match("^recipe(%d+)$"))]) then
        cds[#cds + 1] = cd
      end
    end
    table.sort(cds, function(a, b) return (a.name or "") < (b.name or "") end)
    if #cds > 0 then
      out[#out + 1] = { name = data.name or key, class = data.class, current = key == me, cooldowns = cds }
    end
  end
  table.sort(out, function(a, b)
    if a.current ~= b.current then
      return a.current
    end
    return a.name < b.name
  end)
  return out
end

-- Events ----------------------------------------------------------------------------------------------

local queued = false
local function ReadSoon(delay)
  if queued then
    return
  end
  queued = true
  C_Timer.After(delay or 1, function()
    queued = false
    Cooldowns.Read()
  end)
end

local discoverQueued = false
local events = CreateFrame("Frame")
events:RegisterEvent("SPELL_UPDATE_COOLDOWN")
events:RegisterEvent("BAG_UPDATE_COOLDOWN")
events:RegisterEvent("BAG_UPDATE_DELAYED")
events:RegisterEvent("TRADE_SKILL_LIST_UPDATE")
events:RegisterEvent("PLAYER_REGEN_ENABLED") -- combat over: cooldowns can be read again
events:RegisterEvent("PLAYER_LOGOUT")
events:SetScript("OnEvent", function(_, event)
  if not PmailDB then
    return
  end
  if event == "PLAYER_LOGOUT" then
    Cooldowns.Read()
  elseif event == "TRADE_SKILL_LIST_UPDATE" then
    if not discoverQueued then
      discoverQueued = true
      C_Timer.After(1, function()
        discoverQueued = false
        pcall(Discover)
      end)
    end
  else
    ReadSoon(1)
  end
end)

-- cooldown information can take a moment to arrive after logging in
MR.On("LOGIN", function() ReadSoon(5) end)
