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

-- Every transmute shares one cooldown, so they're one line: "Transmute".
local TRANSMUTES = {
  17187, -- Arcanite (Arcane Crystal + Thorium Bar)
  11479, -- Iron to Gold
  11480, -- Mithril to Truesilver
  17559, 17560, 17561, 17562, 17563, 17564, 17565, 17566, -- the elemental transmutes
  25146, -- Elemental Fire
}
local MOONCLOTH = 18560
local SALT_SHAKER = 15846 -- an item: its use makes Refined Deeprock Salt

local GCD = 1.6 -- shorter than this is the global cooldown, not a craft's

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

-- Seconds left on a spell's cooldown (0 when ready).
local function SpellRemaining(spellID)
  local start, duration
  if C_Spell and C_Spell.GetSpellCooldown then
    local info = C_Spell.GetSpellCooldown(spellID)
    if info then
      start, duration = info.startTime, info.duration
    end
  elseif GetSpellCooldown then
    start, duration = GetSpellCooldown(spellID)
  end
  if not start or not duration or duration <= GCD or start == 0 then
    return 0
  end
  return math.max(0, start + duration - GetTime())
end

local function ItemRemaining(itemID)
  local start, duration = C_Container.GetItemCooldown(itemID)
  if not start or not duration or duration <= GCD or start == 0 then
    return 0
  end
  return math.max(0, start + duration - GetTime())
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
  if not PmailDB then
    return
  end
  local list = {}
  local now = time()

  -- transmutes: the first one known stands for all of them
  for _, spellID in ipairs(TRANSMUTES) do
    if Knows(spellID) then
      list.transmute = { name = L["Transmute"], icon = SpellIcon(spellID), readyAt = now + SpellRemaining(spellID) }
      break
    end
  end

  if Knows(MOONCLOTH) then
    list.mooncloth = { name = SpellName(MOONCLOTH) or L["Mooncloth"], icon = SpellIcon(MOONCLOTH),
      readyAt = now + SpellRemaining(MOONCLOTH) }
  end

  -- the Salt Shaker counts while it's in the bags (or on the character)
  local count = C_Item.GetItemCount and C_Item.GetItemCount(SALT_SHAKER) or (GetItemCount and GetItemCount(SALT_SHAKER)) or 0
  if count > 0 then
    list.saltshaker = { name = C_Item.GetItemInfo(SALT_SHAKER) or L["Salt Shaker"],
      icon = C_Item.GetItemIconByID and C_Item.GetItemIconByID(SALT_SHAKER) or 134400,
      readyAt = now + ItemRemaining(SALT_SHAKER) }
  end

  -- other cooldown recipes found in a profession window
  for spellID in pairs(PmailDB.cooldownRecipes or {}) do
    if spellID ~= MOONCLOTH and not transmuteSet[spellID] and Knows(spellID) then
      list["recipe" .. spellID] = { name = SpellName(spellID) or ("#" .. spellID), icon = SpellIcon(spellID),
        readyAt = now + SpellRemaining(spellID) }
    end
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
    if cooldown and cooldown > GCD then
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
    for _, cd in pairs(data.list or {}) do
      cds[#cds + 1] = cd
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
