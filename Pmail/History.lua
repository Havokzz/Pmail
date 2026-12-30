local _, MR = ...
local L = MR.L

-- A record of every mail Pmail emptied, so auction mail that's been taken and deleted can still be looked
-- up. Saved per character in PmailDB.history["Name-Realm"], oldest first.
--
-- Sniping can mean hundreds of mails a session, and every character's saved variables sit in memory the
-- whole time, so each entry is one short string rather than a table (about 60-90 bytes, against 400+ for
-- a table of tables), and the list is kept to the last MAX_DAYS days and at most MAX_ENTRIES mails per
-- character: about 80 KB at the very most. An entry is tab-separated:
--   time, kind, gold (copper), paid (copper, wins only), items ("14047:9,4338:3"), sender, subject, named
-- named ("1-34-1") is where the subject has an item's name: first and last byte, and which of the items. It's
-- worked out while the mail is still there, as the name in the item's link is complete ("of Defense", which goes
-- in front in Chinese) and an item ID gives only the plain one. When the subject doesn't name an item, it's the
-- first item's complete name instead ("=Scaled Leather Bracers of Defense"). Left out when the mail has no items.
-- For auction house mail the sender is left out (it's always the auction house) and only the part of the
-- subject after "Auction won: " and so on is kept; both are rebuilt when the entry is read. Item names
-- aren't stored: they come from the item cache when shown.
--
-- A mail is recorded once, when the first thing taken from it goes through. Its contents are read just
-- before that first request, while the mail still holds everything (Collector.lua calls Snapshot).

MR.History = {}
local History = MR.History

local MAX_ENTRIES = 1000
local MAX_DAYS = 30
local SEP = "\t"

local TEMPLATES = {
  sale = AUCTION_SOLD_MAIL_SUBJECT, won = AUCTION_WON_MAIL_SUBJECT, outbid = AUCTION_OUTBID_MAIL_SUBJECT,
  expired = AUCTION_EXPIRED_MAIL_SUBJECT, cancelled = AUCTION_REMOVED_MAIL_SUBJECT,
}
local PATTERNS = {}
for kind, template in pairs(TEMPLATES) do
  if type(template) == "string" then
    local escaped = template:gsub("([%^%$%(%)%.%[%]%*%+%-%?])", "%%%1")
    PATTERNS[kind] = "^" .. escaped:gsub("%%s", "(.+)") .. "$"
  end
end

local recorded = {} -- mails recorded this visit, by MailID

local function CharacterKey()
  local name, realm = UnitFullName("player")
  return ("%s-%s"):format(name or "?", realm or GetRealmName() or "?")
end

local function Store()
  PmailDB.history = PmailDB.history or {}
  local key = CharacterKey()
  PmailDB.history[key] = PmailDB.history[key] or {}
  return PmailDB.history[key]
end

-- Drops entries older than MAX_DAYS and the oldest past MAX_ENTRIES.
local function Prune(list)
  local cutoff = time() - MAX_DAYS * 86400
  local first = 1
  while list[first] and (tonumber(list[first]:match("^(%d+)")) or 0) < cutoff do
    first = first + 1
  end
  first = math.max(first, #list - MAX_ENTRIES + 1)
  if first > 1 then
    local kept = {}
    for i = first, #list do
      kept[#kept + 1] = list[i]
    end
    wipe(list)
    for i, line in ipairs(kept) do
      list[i] = line
    end
  end
end

-- Encoding ----------------------------------------------------------------------------------------------

local function Clean(text)
  return (tostring(text or ""):gsub("[\t\n]", " "))
end

local function Encode(entry)
  local subject, sender = entry.subject or "", entry.sender or ""
  local pattern = PATTERNS[entry.kind]
  local part = pattern and subject:match(pattern)
  local from, to, named
  if part then
    subject, sender = part, ""
  else
    from, to, named = MR.Inbox.ItemInSubject({ kind = entry.kind, subject = subject, items = entry.items })
  end
  local items, which, note = {}, nil, nil
  for _, item in ipairs(entry.items) do
    if item.itemID then
      items[#items + 1] = item.itemID .. ":" .. (item.count or 1)
      if item == named then
        which = #items
      end
    end
  end
  if which then
    note = ("%d-%d-%d"):format(from, to, which)
  elseif not part and entry.items[1] and entry.items[1].itemID and MR.Inbox.ItemName(entry.items[1]) then
    note = "=" .. Clean(MR.Inbox.ItemName(entry.items[1]))
  end
  -- Clean swaps one byte for one, so the places stay right
  return table.concat({ time(), entry.kind, entry.money or 0, entry.spent or "", table.concat(items, ","),
    Clean(sender), Clean(subject), note }, SEP)
end

local function Decode(line)
  local t, kind, money, spent, items, sender, subject, named = strsplit(SEP, line)
  local entry = {
    t = tonumber(t) or 0, kind = kind or "other", money = tonumber(money) or 0, spent = tonumber(spent),
    items = {},
  }
  for itemID, count in (items or ""):gmatch("(%d+):(%d+)") do
    itemID = tonumber(itemID)
    local name, _, quality, _, _, _, _, _, equipLoc = C_Item.GetItemInfo(itemID)
    if not name and C_Item.RequestLoadItemDataByID then
      C_Item.RequestLoadItemDataByID(itemID)
    end
    entry.items[#entry.items + 1] = { itemID = itemID, count = tonumber(count), name = name,
      quality = quality, gear = equipLoc ~= nil and equipLoc ~= "" and equipLoc ~= "INVTYPE_NON_EQUIP_IGNORE" }
  end
  local template = TEMPLATES[kind]
  if (sender or "") == "" and template then
    entry.sender = L["Auction House"]
    entry.subject = template:format(subject or "")
  else
    entry.sender = sender ~= "" and sender or UNKNOWN
    entry.subject = subject or ""
    local from, to, which = (named or ""):match("^(%d+)%-(%d+)%-(%d+)$")
    local item = which and entry.items[tonumber(which)]
    if item then
      entry.named = { from = tonumber(from), to = tonumber(to), item = item }
    elseif entry.items[1] then
      entry.items[1].fullName = (named or ""):match("^=(.+)$")
    end
  end
  return entry
end

-- Recording ---------------------------------------------------------------------------------------------

-- Tells mails apart: sender, subject and when it runs out. Identical auction mails (five "Auction won:
-- Mageweave Cloth") were sent at different times, so their expiry differs.
local function MailID(index)
  local _, _, sender, subject, _, _, daysLeft = GetInboxHeaderInfo(index)
  local expiry = math.floor((time() + (daysLeft or 0) * 86400) / 10)
  return ("%s|%s|%d"):format(tostring(sender), tostring(subject), expiry)
end

-- What the mail holds right now, or nil if it's already been recorded this visit.
function History.Snapshot(index, kind)
  local id = MailID(index)
  if recorded[id] then
    return nil
  end
  local _, _, sender, subject, money = GetInboxHeaderInfo(index)
  local entry = { id = id, kind = kind or "other", sender = sender, subject = subject, money = money or 0, items = {} }
  for slot = 1, ATTACHMENTS_MAX_RECEIVE or 16 do
    local name, itemID, _, count = GetInboxItem(index, slot)
    if name or itemID then
      entry.items[#entry.items + 1] = { itemID = itemID, count = count or 1, name = name,
        link = GetInboxItemLink and GetInboxItemLink(index, slot) or nil }
    end
  end
  if kind == "won" then
    local invoiceType, _, _, bid = GetInboxInvoiceInfo(index)
    if invoiceType == "buyer" then
      entry.spent = bid
    end
  end
  return entry
end

-- The first take from the mail went through: keep it.
function History.Record(entry)
  if not entry or recorded[entry.id] then
    return
  end
  recorded[entry.id] = true
  local list = Store()
  list[#list + 1] = Encode(entry)
  Prune(list)
  MR.Fire("HISTORY_CHANGED")
end

-- This character's history, newest first, as tables.
function History.Entries()
  local list = PmailDB and PmailDB.history and PmailDB.history[CharacterKey()] or {}
  local out = {}
  for i = #list, 1, -1 do
    out[#out + 1] = Decode(list[i])
  end
  return out
end

MR.On("MAIL_OPENED", function() wipe(recorded) end)
MR.On("LOGIN", function() Prune(Store()) end)

-- refresh names once the item cache has them
local events = CreateFrame("Frame")
events:RegisterEvent("GET_ITEM_INFO_RECEIVED")
local pendingRefresh = false
events:SetScript("OnEvent", function()
  if not pendingRefresh then
    pendingRefresh = true
    C_Timer.After(0.5, function()
      pendingRefresh = false
      MR.Fire("HISTORY_NAMES")
    end)
  end
end)
