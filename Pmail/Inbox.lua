local _, MR = ...

-- Reads the inbox list (no mail is taken here) into MR.Inbox.mails and a summary:
--   mails       mails in the list (the game lists at most 50 at a time)
--   onServer    more mail waiting that the game will list once there's room
--   money       gold attached to the listed mails
--   salesMoney  of that, gold from auctions that sold
--   refundMoney of that, bids returned when you were outbid
--   wonCount    items won from the auction house waiting in the mail
--   wonSpent    what those wins cost (from the auction house invoice)
--   items       attachments in the listed mails
--   flips       won items Auctionator: Profiteer bought to resell to a vendor
--
-- Auction house mail is told apart by its subject ("Auction won: %s" and so on, from the game's own
-- strings) and the price of a win is read from the mail's invoice.

MR.Inbox = { mails = {}, summary = {} }
local Inbox = MR.Inbox

local KINDS = {
  { kind = "sale", template = AUCTION_SOLD_MAIL_SUBJECT },
  { kind = "won", template = AUCTION_WON_MAIL_SUBJECT },
  { kind = "outbid", template = AUCTION_OUTBID_MAIL_SUBJECT },
  { kind = "expired", template = AUCTION_EXPIRED_MAIL_SUBJECT },
  { kind = "cancelled", template = AUCTION_REMOVED_MAIL_SUBJECT },
}
for _, entry in ipairs(KINDS) do
  if type(entry.template) == "string" then
    -- "Auction won: %s" -> "^Auction won: (.+)$"
    local escaped = entry.template:gsub("([%^%$%(%)%.%[%]%*%+%-%?])", "%%%1")
    local pattern = escaped:gsub("%%s", "(.+)")
    entry.pattern = "^" .. pattern .. "$"
  end
end

-- a stack in an auction mail's subject: "Silk Cloth (20)", in the client's own form
local STACK = "^" .. (AUCTION_MAIL_ITEM_STACK or "%s (%d)"):gsub("([%^%$%(%)%.%[%]%*%+%-%?])", "%%%1")
  :gsub("%%s", "(.+)"):gsub("%%d", "%%d+") .. "$"

local AH_KINDS = { sale = true, won = true, outbid = true, expired = true, cancelled = true }

function Inbox.IsAuctionKind(kind)
  return AH_KINDS[kind] == true
end

local function KindOf(subject, canReply)
  if type(subject) == "string" and not canReply then
    for _, entry in ipairs(KINDS) do
      if entry.pattern and subject:match(entry.pattern) then
        return entry.kind
      end
    end
  end
  return canReply and "player" or "other"
end

-- An attached item's name in this client's language, with its random suffix when there's a link to read it from.
function Inbox.ItemName(item)
  return item.fullName or (item.link and item.link:match("%[(.-)%]")) or item.name
end

-- Where an attached item's name is in the subject of a mail (or a History entry): first and last letter, and
-- the item. Nil when the subject doesn't name one.
function Inbox.ItemInSubject(mail)
  local subject, first = mail.subject, mail.items[1]
  if not first or subject == "" then
    return nil
  end
  if mail.named then -- a History entry that saved the answer
    return mail.named.from, mail.named.to, mail.named.item
  end
  -- auction mail: whatever is in the item's place in the game's own text, without a stack's count
  for _, entry in ipairs(KINDS) do
    if entry.kind == mail.kind and entry.pattern then
      local name = subject:match(entry.pattern)
      name = name and (name:match(STACK) or name)
      if name and name ~= "" then
        local from, to = subject:find(name, 1, true)
        return from, to, first
      end
    end
  end
  -- other mail: the name in the item's link comes first, as it has a random suffix ("of Defense")
  for _, item in ipairs(mail.items) do
    for _, name in ipairs({ item.link and item.link:match("%[(.-)%]") or "", item.name or "" }) do
      if name ~= "" then
        local from, to = subject:find(name, 1, true)
        if from then
          -- a History entry from 1.4.0 or older: no link, so a random suffix isn't in the name. English only
          -- (Chinese puts it in front); those entries are gone after 30 days
          if not item.link and item.gear then
            to = select(2, subject:find("^ of [^%(]*[^%( ]", to + 1)) or to
          end
          return from, to, item
        end
      end
    end
  end
end

-- Profiteer's "to sell" marks for this character: { [itemID] = units still to sell }, or nil.
local function ProfiteerFlips()
  local db = type(VendorSniperDB) == "table" and VendorSniperDB
  local toSell = db and type(db.toSell) == "table" and db.toSell
  if not toSell then
    return nil
  end
  local name, realm = UnitFullName("player")
  local marks = toSell[("%s-%s"):format(name or "?", realm or GetRealmName() or "?")]
  return type(marks) == "table" and marks or nil
end

-- What a mail holds, as one entry of Inbox.mails.
local function ReadMail(index, flips)
  local packageIcon, stationeryIcon, sender, subject, money, cod, daysLeft, itemCount, wasRead, wasReturned,
    _, canReply, isGM = GetInboxHeaderInfo(index)
  local mail = {
    index = index,
    icon = (packageIcon and not isGM) and packageIcon or stationeryIcon,
    sender = sender or UNKNOWN,
    subject = subject or "",
    money = money or 0,
    cod = cod or 0,
    daysLeft = daysLeft or 0,
    itemCount = itemCount or 0,
    wasRead = wasRead,
    returned = wasReturned,
    isGM = isGM,
    canReply = canReply,
    items = {},
  }
  mail.kind = KindOf(subject, canReply)

  for slot = 1, ATTACHMENTS_MAX_RECEIVE or 16 do
    local name, itemID, texture, count, quality = GetInboxItem(index, slot)
    if name or itemID then
      mail.items[#mail.items + 1] = {
        slot = slot, name = name, itemID = itemID, texture = texture, count = count or 1, quality = quality,
        link = GetInboxItemLink and GetInboxItemLink(index, slot) or nil,
      }
    end
  end

  if mail.kind == "won" then
    -- The invoice holds the price. Some clients only fill it once the mail's text has been read, so
    -- ask for the text when the invoice comes back empty (this only marks auction mail as read).
    local invoiceType, _, _, bid = GetInboxInvoiceInfo(index)
    if not invoiceType and GetInboxText then
      GetInboxText(index)
      invoiceType, _, _, bid = GetInboxInvoiceInfo(index)
    end
    if invoiceType == "buyer" then
      mail.spent = bid or 0
    else
      MR.Log("inbox", "won mail %d (%s) has no buyer invoice (got %s)", index, tostring(subject),
        tostring(invoiceType))
    end
    local first = mail.items[1]
    if flips and first and first.itemID and (tonumber(flips[first.itemID]) or 0) > 0 then
      mail.flip = true
    end
  end
  return mail
end

function Inbox.Read()
  local numItems, totalItems = GetInboxNumItems()
  numItems, totalItems = numItems or 0, totalItems or numItems or 0
  local flips = ProfiteerFlips()
  local mails = {}
  local summary = {
    mails = numItems, onServer = math.max(0, totalItems - numItems), money = 0, salesMoney = 0,
    refundMoney = 0, wonCount = 0, wonSpent = 0, wonUnpriced = 0, items = 0, flips = 0,
  }
  for index = 1, numItems do
    local ok, mail = pcall(ReadMail, index, flips)
    if not ok then
      MR.Log("error", "reading mail %d failed: %s", index, tostring(mail))
    end
    if ok and mail then
      mails[index] = mail
      summary.money = summary.money + mail.money
      if mail.kind == "sale" then
        summary.salesMoney = summary.salesMoney + mail.money
      elseif mail.kind == "outbid" then
        summary.refundMoney = summary.refundMoney + mail.money
      end
      for _, item in ipairs(mail.items) do
        summary.items = summary.items + 1
        if mail.kind == "won" then
          summary.wonCount = summary.wonCount + item.count
          if mail.flip then
            summary.flips = summary.flips + item.count
          end
        end
      end
      if mail.kind == "won" then
        if mail.spent then
          summary.wonSpent = summary.wonSpent + mail.spent
        else
          summary.wonUnpriced = summary.wonUnpriced + 1
        end
      end
    end
  end
  Inbox.mails = mails
  if MR.Logging() then
    local last = Inbox.summary or {}
    if last.mails ~= summary.mails or last.money ~= summary.money or last.items ~= summary.items
      or last.wonSpent ~= summary.wonSpent then
      MR.Log("inbox", "read: %d listed, %d on server, %d copper (sales %d, refunds %d), %d attachments, won %d"
        .. " for %d copper (%d unpriced), flips %d", summary.mails, summary.onServer, summary.money,
        summary.salesMoney, summary.refundMoney, summary.items, summary.wonCount, summary.wonSpent,
        summary.wonUnpriced, summary.flips)
    end
  end
  Inbox.summary = summary
  MR.Fire("INBOX_CHANGED", summary)
end

-- Reading is batched: MAIL_INBOX_UPDATE comes in bursts while mail is being taken.
local queued = false
function Inbox.ReadSoon()
  if queued then
    return
  end
  queued = true
  C_Timer.After(0.05, function()
    queued = false
    if MR.mailOpen then
      Inbox.Read()
    end
  end)
end

-- Opening and closing follow the game's own mailbox. The mailbox can end several ways, and not every one
-- sends MAIL_CLOSED: walking away ends the interaction (PLAYER_INTERACTION_MANAGER_FRAME_HIDE), which
-- hides MailFrame; Escape and other windows taking its place hide MailFrame too. Any of them closes Pmail.

local MAIL_INTERACTION = Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.MailInfo

local function Opened(how)
  if MR.mailOpen then
    return
  end
  MR.mailOpen = true
  MR.Log("mail", "mailbox opened (%s)", how)
  MR.Fire("MAIL_OPENED")
  if CheckInbox then
    CheckInbox()
  end
  Inbox.ReadSoon()
end

local function Closed(how)
  if not MR.mailOpen then
    return
  end
  MR.mailOpen = false
  MR.Log("mail", "mailbox closed (%s)", how)
  MR.Fire("MAIL_CLOSED")
end

-- MailFrame belongs to Blizzard_MailFrame, which may load after us: hook it the first time it exists
local hooked = false
local function HookMailFrame()
  if hooked or not MailFrame then
    return
  end
  hooked = true
  MailFrame:HookScript("OnHide", function() Closed("MailFrame hidden") end)
end

local events = CreateFrame("Frame")
events:RegisterEvent("MAIL_SHOW")
events:RegisterEvent("MAIL_CLOSED")
events:RegisterEvent("MAIL_INBOX_UPDATE")
events:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(_, event, arg)
  if event == "MAIL_SHOW" then
    HookMailFrame()
    -- a close we didn't hear about would otherwise stop this visit from opening the window
    Closed("missed close")
    Opened("MAIL_SHOW")
  elseif event == "MAIL_CLOSED" then
    Closed("MAIL_CLOSED")
  elseif event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" then
    if arg == MAIL_INTERACTION then
      Closed("walked away")
    end
  elseif event == "ADDON_LOADED" then
    HookMailFrame()
  elseif event == "MAIL_INBOX_UPDATE" then
    if MR.mailOpen then
      Inbox.ReadSoon()
    end
  end
end)
