local _, MR = ...

-- Everyone you might send mail to: your alts on this realm, your guild, and people you mailed recently.
-- Alts are recorded as each character logs in. Characters Auctionator: Profiteer has seen
-- (VendorSniperDB.characters, keyed "Name-Realm") count as alts too, so alts made before Pmail was
-- installed show up straight away.

MR.Contacts = {}
local Contacts = MR.Contacts

local MAX_RECENT = 20

-- Forever characters have a first name and a surname ("Cpt Havokzz"). UnitFullName returns them as
-- name and "realm", and mail has to be addressed to both, so the full name is what's stored and offered.
local function FullName(first, last)
  if last and last ~= "" then
    return first .. " " .. last
  end
  return first
end

local function PlayerName()
  local first, last = UnitFullName("player")
  return FullName(first or UnitName("player"), last)
end

local function Faction()
  return (UnitFactionGroup("player"))
end

-- Alts --------------------------------------------------------------------------------------------------

local function RecordSelf()
  local realm = MR.Realm()
  PmailDB.chars[realm] = PmailDB.chars[realm] or {}
  local _, classFile = UnitClass("player")
  PmailDB.chars[realm][PlayerName()] = {
    class = classFile,
    faction = Faction(),
    level = UnitLevel("player"),
  }
end

-- Alts on this realm that can receive mail from this character (same faction, or faction unknown),
-- sorted by name: { { name = "Bob", class = "MAGE", level = 60 }, ... }
function Contacts.Alts()
  local realm, me, faction = MR.Realm(), PlayerName(), Faction()
  local found, list = {}, {}

  for name, info in pairs(PmailDB.chars[realm] or {}) do
    if name ~= me and (not info.faction or info.faction == faction) then
      found[name] = true
      list[#list + 1] = { name = name, class = info.class, level = info.level }
    end
  end

  -- Profiteer's characters (no faction recorded there, so they're offered as-is)
  -- (keyed "First-Surname", the same UnitFullName pair)
  local profiteer = type(VendorSniperDB) == "table" and type(VendorSniperDB.characters) == "table"
    and VendorSniperDB.characters
  if profiteer then
    for key, info in pairs(profiteer) do
      local first, last = tostring(key):match("^(.-)%-(.+)$")
      local name = FullName(first or tostring(key), last)
      if name ~= me and not found[name] then
        found[name] = true
        list[#list + 1] = { name = name, class = type(info) == "table" and info.class or nil }
      end
    end
  end

  table.sort(list, function(a, b) return a.name < b.name end)
  return list
end

-- Guild -------------------------------------------------------------------------------------------------

local function GuildKey()
  local guild = IsInGuild() and GetGuildInfo("player")
  return guild and (MR.Realm() .. "|" .. guild)
end

local function ReadRoster()
  local key = GuildKey()
  local count = GetNumGuildMembers and GetNumGuildMembers() or 0
  if not key or count == 0 then
    return
  end
  local members = {}
  for i = 1, count do
    local fullName, _, _, _, _, _, _, _, _, _, classFile = GetGuildRosterInfo(i)
    if fullName then
      local name = Ambiguate and Ambiguate(fullName, "mail") or fullName
      members[name] = classFile or true
    end
  end
  PmailDB.guilds[key] = members
  if count ~= Contacts.logged then -- it's read every few seconds: only a change is worth a line
    Contacts.logged = count
    MR.Log("contacts", "guild roster read: %d members", count)
  end
  Contacts.online = {}
  for i = 1, count do
    local fullName, _, _, _, _, _, _, _, online = GetGuildRosterInfo(i)
    if fullName and online then
      Contacts.online[Ambiguate and Ambiguate(fullName, "mail") or fullName] = true
    end
  end
  MR.Fire("CONTACTS_CHANGED")
end

function Contacts.RequestRoster()
  if IsInGuild() then
    if C_GuildInfo and C_GuildInfo.GuildRoster then
      C_GuildInfo.GuildRoster()
    elseif GuildRoster then
      GuildRoster()
    end
  end
end

-- Guild members except you, online first then by name: { { name, class, online }, ... }
function Contacts.Guild()
  local key = GuildKey()
  local me = PlayerName()
  local list = {}
  local online = Contacts.online or {}
  for name, classFile in pairs(key and PmailDB.guilds[key] or {}) do
    if name ~= me then
      list[#list + 1] = { name = name, class = classFile ~= true and classFile or nil, online = online[name] }
    end
  end
  table.sort(list, function(a, b)
    if (a.online and 1 or 0) ~= (b.online and 1 or 0) then
      return a.online == true
    end
    return a.name < b.name
  end)
  return list
end

-- Recent recipients ---------------------------------------------------------------------------------------

function Contacts.Remember(name)
  if not name or name == "" then
    return
  end
  local realm = MR.Realm()
  local recent = PmailDB.recent[realm] or {}
  for i = #recent, 1, -1 do
    if recent[i]:lower() == name:lower() then
      table.remove(recent, i)
    end
  end
  table.insert(recent, 1, name)
  while #recent > MAX_RECENT do
    table.remove(recent)
  end
  PmailDB.recent[realm] = recent
end

function Contacts.Recent()
  return PmailDB.recent[MR.Realm()] or {}
end

-- Autocomplete --------------------------------------------------------------------------------------------

-- Names starting with `text` (case-insensitive): alts first, then recent, then guild, then friends.
-- Returns up to `limit` entries { name, class, source = "Alt" | "Recent" | "Guild" | "Friend" }.
function Contacts.Search(text, limit)
  text = (text or ""):lower()
  limit = limit or 8
  local results, seen = {}, {}

  local function Add(name, classFile, source)
    if #results >= limit or not name or seen[name:lower()] then
      return
    end
    if text == "" or name:lower():sub(1, #text) == text then
      seen[name:lower()] = true
      results[#results + 1] = { name = name, class = classFile, source = source }
    end
  end

  for _, alt in ipairs(Contacts.Alts()) do Add(alt.name, alt.class, "Alt") end
  for _, name in ipairs(Contacts.Recent()) do Add(name, nil, "Recent") end
  for _, member in ipairs(Contacts.Guild()) do Add(member.name, member.class, "Guild") end

  if C_FriendList and C_FriendList.GetNumFriends then
    for i = 1, C_FriendList.GetNumFriends() or 0 do
      local info = C_FriendList.GetFriendInfoByIndex(i)
      if info and info.name then
        Add(Ambiguate and Ambiguate(info.name, "mail") or info.name, nil, "Friend")
      end
    end
  end

  -- fill in class colours for recent names we know from elsewhere
  for _, entry in ipairs(results) do
    if not entry.class then
      local alt = (PmailDB.chars[MR.Realm()] or {})[entry.name]
      local key = GuildKey()
      local guildClass = key and PmailDB.guilds[key] and PmailDB.guilds[key][entry.name]
      entry.class = alt and alt.class or (guildClass ~= true and guildClass) or nil
    end
  end
  return results
end

-- Events --------------------------------------------------------------------------------------------------

MR.On("LOGIN", function()
  RecordSelf()
  Contacts.RequestRoster()
end)

local events = CreateFrame("Frame")
events:RegisterEvent("GUILD_ROSTER_UPDATE")
events:RegisterEvent("PLAYER_LEVEL_UP")
events:SetScript("OnEvent", function(_, event)
  if not PmailDB then
    return
  end
  if event == "GUILD_ROSTER_UPDATE" then
    ReadRoster()
  elseif event == "PLAYER_LEVEL_UP" then
    C_Timer.After(1, RecordSelf)
  end
end)
