local _, MR = ...
local L = MR.L

-- Open All: takes gold and items from the mail one at a time until nothing more fits.
--
-- The game's own Open All (and Postbox) stop as soon as the bags have no empty slot. Here each
-- attachment is checked on its own: it's taken when there's an empty slot it can go in, or when the
-- stacks of the same item already in the bags have room for all of it. So 40 stacks of cloth keep coming
-- while your cloth stacks have room, gold is always taken, and only what really doesn't fit stays behind.
--
-- One request at a time, and each one answered before the next: the inbox has to update (or the game has
-- to refuse it, MAIL_FAILED) and, after an item, the bags too. Asking again before the inbox list caught
-- up asked for the same attachment twice, or for a mail that had moved up the list, and the server
-- answered "The item was not found" or "Internal mail database error" (log of 2026-12-07). What was
-- collected is only counted once the game has answered. If the game still
-- refuses an item (MAIL_FAILED), that item is skipped until the bags change.
--
-- Every request is counted per attachment (sender, subject, slot, item). One that's been asked for
-- MAX_TRIES times in a row without being taken is given up on for this run, so a mail the game won't hand over
-- (a unique item you already have, an error with no MAIL_FAILED) can't keep Open All going forever.
-- The game's error text (UI_ERROR_MESSAGE) is kept to say why.

MR.Collector = {}
local Collector = MR.Collector

local STEP = 0.15         -- seconds between requests (the game's own Open All uses the same)
local BAG_WAIT = 1.0      -- longest wait for the bags to update after taking an item
-- With fewer empty slots than this, wait for the bags to update after each item before choosing the
-- next (a stale free-slot or stack-room count could ask for something that no longer fits). With more,
-- a one-item-stale count can't matter, so the next take goes as soon as the last one is confirmed.
local TIGHT = 3
local REFRESH_WAIT = 2.0  -- wait after asking the server for more mail

local REAGENT_BAG = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
local BAGS = {}
for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4 do
  BAGS[#BAGS + 1] = bag
end

local running = false
local goldOnly = false -- the Gold button: take gold, leave every item in the mail
local target           -- when set, only this mail is emptied: { sender, subject, daysLeft }
-- When set, only the mails from the top of the list down to one of them are emptied (Shift+click):
-- [MailKey] = how many mails with that sender and subject are still to be emptied. The list shifts under us as
-- emptied mails go and more arrive from the server, so a row number wouldn't hold. The list is newest first, so
-- the first that many of each are the right ones, also among identical mails that go on below the line.
local upTo
local failed = {}      -- [itemID] = true: the game refused it; cleared when the bags change
local waitBags = nil   -- GetTime() deadline while waiting for the bags after taking an item
local pending = nil    -- what was just asked for: { money = n, kind = k } or { itemID, count, kind }
local nextStep = 0
local skipped = 0      -- attachments left behind in the last pass (no room)
local MAX_TRIES = 3
local STALL = 15       -- seconds with no request going out (and no wait for the server) = stalled
local CONFIRM_WAIT = 3 -- longest wait for the game to answer a request (the inbox updating, or MAIL_FAILED)
local FAIL_BACKOFF = 1 -- pause after the game refuses a request, so a busy mail server can catch up
local awaiting         -- GetTime() deadline while a request is unanswered
local Confirmed        -- (defined below the ticker)


-- How many listed mails still hold what `p` asks for: mails from the same sender with the same subject
-- that still have that gold, or that item and count in that slot. Several identical auction mails are
-- common (five "Auction won: Mageweave Cloth"), so the request counts as done when this number drops,
-- not when the mail list merely updates: MAIL_INBOX_UPDATE comes several times per request, and the
-- first one can still show the attachment (log of 2026-12-07 21:35).
local function StillThere(p)
  local n = 0
  for index = 1, GetInboxNumItems() or 0 do
    local _, _, sender, subject, money, _, _, itemCount = GetInboxHeaderInfo(index)
    if sender == p.sender and subject == p.subject then
      if p.delete then
        if (money or 0) == 0 and (itemCount or 0) == 0 then
          n = n + 1
        end
      elseif p.money then
        if money == p.money then
          n = n + 1
        end
      else
        local _, itemID, _, count = GetInboxItem(index, p.slot)
        if itemID == p.itemID and (count or 1) == p.count then
          n = n + 1
        end
      end
    end
  end
  return n
end
local lastActivity = 0
local tries = {}       -- [attachment key] = requests sent this run
local givenUp = {}     -- [attachment key] = true: asked MAX_TRIES times, still there
local lastError        -- the game's last error text while collecting
local lastLoggedSkip   -- so a pass that skips the same things isn't logged again and again

Collector.session = { money = 0, items = 0, sales = 0 }
Collector.status = ""

local function SetStatus(text)
  Collector.status = text
  MR.Fire("COLLECT_STATUS", text)
end

-- Bag room --------------------------------------------------------------------------------------------

local function MaxStack(itemID)
  local max = C_Item.GetItemMaxStackCount and C_Item.GetItemMaxStackCount(itemID)
  if not max then
    max = select(8, C_Item.GetItemInfo(itemID))
  end
  return max
end

local function IsReagent(itemID)
  return select(17, C_Item.GetItemInfo(itemID)) == true
end

-- { free = empty general slots, special = { { family, free } }, reagentFree, stacks = { [itemID] = room } }
local function BagRoom()
  local room = { free = 0, special = {}, reagentFree = 0, stacks = {} }
  for _, bag in ipairs(BAGS) do
    local free, family = C_Container.GetContainerNumFreeSlots(bag)
    free = free or 0
    if bag == REAGENT_BAG then
      room.reagentFree = room.reagentFree + free
    elseif (family or 0) == 0 then
      room.free = room.free + free
    elseif free > 0 then
      room.special[#room.special + 1] = { family = family, free = free }
    end
    for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and info.itemID and not info.isLocked then
        local max = MaxStack(info.itemID)
        if max and max > 1 and (info.stackCount or 1) < max then
          room.stacks[info.itemID] = (room.stacks[info.itemID] or 0) + (max - (info.stackCount or 1))
        end
      end
    end
  end
  return room
end

local function Fits(room, itemID, count)
  if not itemID then
    return room.free > 0
  end
  if (room.stacks[itemID] or 0) >= (count or 1) then
    return true -- tops up stacks already in the bags
  end
  if room.free > 0 then
    return true
  end
  local itemFamily = C_Item.GetItemFamily and C_Item.GetItemFamily(itemID) or (GetItemFamily and GetItemFamily(itemID))
  if itemFamily and itemFamily > 0 then
    for _, bag in ipairs(room.special) do
      if bit.band(itemFamily, bag.family) ~= 0 then
        return true
      end
    end
  end
  return room.reagentFree > 0 and IsReagent(itemID)
end

-- What a mail is known by. Identical auction mails share one.
local function MailKey(sender, subject)
  return tostring(sender) .. "|" .. tostring(subject)
end

-- Whether a run may take from this mail at all: never C.O.D. or GM mail, and only auction house mail with that box
-- ticked. Second: the mail's kind, when it's known.
local function Wanted(index, ahOnly)
  local _, _, _, subject, _, cod, _, _, _, _, _, canReply, isGM = GetInboxHeaderInfo(index)
  local mail = MR.Inbox.mails[index]
  local kind = mail and mail.subject == subject and mail.kind or nil
  local wanted = not isGM and (cod or 0) == 0
  if wanted and ahOnly then
    wanted = kind and MR.Inbox.IsAuctionKind(kind) or (not kind and not canReply)
  end
  return wanted, kind
end

-- Start / stop -------------------------------------------------------------------------------------------

local ticker = CreateFrame("Frame")
ticker:Hide()

function Collector.IsRunning()
  return running
end

function Collector.Stop(reason)
  if not running then
    return
  end
  running, target, upTo, pending, waitBags, awaiting = false, nil, nil, nil, nil, nil
  ticker:Hide()
  local s = Collector.session
  local stuck = 0
  for _ in pairs(givenUp) do stuck = stuck + 1 end
  MR.Log("collect", "stopped: %s; collected %d copper, %d items; %d skipped, %d given up%s", tostring(reason),
    s.money, s.items, skipped, stuck, lastError and (", last error: " .. lastError) or "")
  if stuck > 0 and (reason == "done" or reason == "full") then
    SetStatus(L["Couldn't take %d item%s: %s. Collected %s, %d item%s."]:format(stuck, stuck == 1 and "" or "s",
      lastError or L["the game didn't hand them over"], MR.Money(s.money), s.items, s.items == 1 and "" or "s"))
    MR.Fire("COLLECT_STOPPED", reason)
    return
  end
  if reason == "full" then
    SetStatus(L["Bags full: %d attachment%s left. Collected %s, %d item%s."]:format(skipped,
      skipped == 1 and "" or "s", MR.Money(s.money), s.items, s.items == 1 and "" or "s"))
  elseif reason == "done" then
    SetStatus(L["Done. Collected %s, %d item%s."]:format(MR.Money(s.money), s.items, s.items == 1 and "" or "s"))
  elseif reason == "stalled" then
    SetStatus(L["The mailbox stopped answering, so Open All stopped. Collected %s, %d item%s. Try again."]:format(
      MR.Money(s.money), s.items, s.items == 1 and "" or "s"))
  elseif reason == "stopped" then
    SetStatus(L["Stopped. Collected %s, %d item%s."]:format(MR.Money(s.money), s.items, s.items == 1 and "" or "s"))
  else
    SetStatus("")
  end
  MR.Fire("COLLECT_STOPPED", reason)
end

local function Begin(mailTarget, onlyGold, range)
  if not MR.mailOpen then
    return
  end
  if running then
    Collector.Stop("stopped")
  end
  running, target, upTo, pending, waitBags, awaiting = true, mailTarget, range, nil, nil, nil
  goldOnly = onlyGold == true
  wipe(failed)
  wipe(tries)
  wipe(givenUp)
  lastActivity = GetTime()
  lastError, lastLoggedSkip = nil, nil
  local numItems, totalItems = GetInboxNumItems()
  local room = BagRoom()
  MR.Log("collect", "start%s: inbox %s/%s, free slots %d, ahOnly %s", mailTarget and (" (one mail from " ..
    tostring(mailTarget.sender) .. ": " .. tostring(mailTarget.subject) .. ")") or range and " (down to one mail)"
    or "", tostring(numItems),
    tostring(totalItems), room.free, tostring(MR.Setting("ahOnly")))
  nextStep = 0
  SetStatus(L["Collecting..."])
  ticker:Show()
  MR.Fire("COLLECT_STARTED")
end

-- Open All; with goldOnly, only the gold (sales, refunds, gold from players) and no items.
function Collector.Start(onlyGold)
  Begin(nil, onlyGold)
end

-- Empty a single mail (clicking it in the list).
function Collector.TakeMail(index)
  local mail = MR.Inbox.mails[index]
  if mail then
    Begin({ sender = mail.sender, subject = mail.subject, daysLeft = mail.daysLeft })
  end
end

-- Everything from the top of the list down to and including this mail (Shift+clicking it). Keeps to the "AH mail
-- only" box, as Open All does.
function Collector.TakeUpTo(index)
  if not (MR.mailOpen and MR.Inbox.mails[index]) then
    return
  end
  local range, ahOnly = {}, MR.Setting("ahOnly")
  for i = 1, math.min(index, GetInboxNumItems() or 0) do
    local _, _, sender, subject, money, _, _, itemCount = GetInboxHeaderInfo(i)
    if ((money or 0) > 0 or (itemCount or 0) > 0) and Wanted(i, ahOnly) then
      local key = MailKey(sender, subject)
      range[key] = (range[key] or 0) + 1
    end
  end
  Begin(nil, false, range)
end

-- One step ----------------------------------------------------------------------------------------------

local function MatchesTarget(index)
  if not target then
    return true
  end
  local _, _, sender, subject, _, _, daysLeft = GetInboxHeaderInfo(index)
  return sender == target.sender and subject == target.subject
    and math.abs((daysLeft or 0) - (target.daysLeft or 0)) < 0.01
end

local function ItemKind(mailKind)
  if mailKind == "won" then
    return "won"
  elseif mailKind == "expired" or mailKind == "cancelled" then
    return "returned"
  end
  return "other"
end

local function MoneyKind(mailKind)
  if mailKind == "sale" then
    return "sale"
  elseif mailKind == "outbid" then
    return "refund"
  end
  return "other"
end

-- Ask for the next thing; true if a request went out.
local function TakeNext()
  local numItems = GetInboxNumItems() or 0
  local ahOnly = MR.Setting("ahOnly") and not target
  local room = BagRoom()
  local foundTarget = false
  local emptyMail -- the first emptied auction mail seen in this pass
  local skipList = {}
  local seen = {} -- [MailKey] = mails with something in them so far this pass, for a run down to one mail
  skipped = 0

  for index = 1, numItems do
    if MatchesTarget(index) then
      foundTarget = true
      local _, _, sender, subject, money, cod, _, itemCount, _, _, _, canReply, isGM = GetInboxHeaderInfo(index)
      local wanted, kind = Wanted(index, ahOnly)
      local mailKey = MailKey(sender, subject)
      if wanted and upTo then
        if (money or 0) > 0 or (itemCount or 0) > 0 then
          seen[mailKey] = (seen[mailKey] or 0) + 1
          wanted = seen[mailKey] <= (upTo[mailKey] or 0)
        else
          wanted = upTo[mailKey] ~= nil -- one we emptied: it may be deleted
        end
      end
      if wanted then
        if (money or 0) > 0 then
          local key = mailKey .. "|money|" .. money
          if givenUp[key] then
            skipped = skipped + 1
          else
            tries[key] = (tries[key] or 0) + 1
            if tries[key] > MAX_TRIES then
              givenUp[key] = true
              MR.Log("collect", "gave up on %d copper from %s (%d tries)", money, mailKey, MAX_TRIES)
              skipped = skipped + 1
            else
              pending = { money = money, kind = MoneyKind(kind), sender = sender, subject = subject, key = key,
                last = (itemCount or 0) == 0 and mailKey }
              pending.before = StillThere(pending)
              pending.record = MR.History.Snapshot(index, kind)
              MR.Log("collect", "take money: mail %d (%s), %d copper, try %d", index, mailKey, money, tries[key])
              TakeInboxMoney(index)
              return true
            end
          end
        end
        if (itemCount or 0) > 0 and not goldOnly then
          for slot = 1, ATTACHMENTS_MAX_RECEIVE or 16 do
            local name, itemID, _, count = GetInboxItem(index, slot)
            if name or itemID then
              local key = mailKey .. "|" .. slot .. "|" .. tostring(itemID)
              local fits = Fits(room, itemID, count)
              if givenUp[key] or (itemID and failed[itemID]) or not fits then
                skipped = skipped + 1
                skipList[#skipList + 1] = ("%s x%s (%s)"):format(tostring(name), tostring(count),
                  givenUp[key] and "given up" or not fits and "no room" or "refused")
              else
                tries[key] = (tries[key] or 0) + 1
                if tries[key] > MAX_TRIES then
                  givenUp[key] = true
                  MR.Log("collect", "gave up on %s x%s from %s slot %d (%d tries)", tostring(name), tostring(count),
                    mailKey, slot, MAX_TRIES)
                  skipped = skipped + 1
                else
                  pending = { itemID = itemID, count = count or 1, kind = ItemKind(kind), sender = sender,
                    subject = subject, slot = slot, key = key, last = (money or 0) == 0 and itemCount == 1 and mailKey }
                  pending.before = StillThere(pending)
                  pending.record = MR.History.Snapshot(index, kind)
                  -- for the timing log: how many are in the bags before, to see when this take lands there
                  pending.bagCount = itemID and C_Item.GetItemCount and C_Item.GetItemCount(itemID) or nil
                  MR.Log("collect", "take item: mail %d (%s) slot %d, %s (%s) x%s, try %d, free %d, stack room %d",
                    index, mailKey, slot, tostring(name), tostring(itemID), tostring(count), tries[key], room.free,
                    itemID and room.stacks[itemID] or 0)
                  TakeInboxItem(index, slot)
                  waitBags = room.free < TIGHT and GetTime() + BAG_WAIT or nil
                  return true
                end
              end
            end
          end
        end
        -- An emptied auction house mail: noted, and deleted once there's nothing left to take (below).
        -- Never a player's letter (canReply), and never a sale still waiting on its gold
        -- ("seller_temp_invoice": the invoice is all there is until the gold arrives).
        if not emptyMail and (money or 0) == 0 and (itemCount or 0) == 0 and not canReply and (cod or 0) == 0
          and not isGM and (not InboxItemCanDelete or InboxItemCanDelete(index))
          and GetInboxInvoiceInfo(index) ~= "seller_temp_invoice" and not givenUp[mailKey .. "|delete"] then
          emptyMail = { index = index, key = mailKey .. "|delete", sender = sender, subject = subject }
        end
      end
      if target then
        break
      end
    end
  end

  -- Nothing left to take: delete an emptied auction mail, one per step. The server deletes most of them
  -- by itself once they're empty (log of 2026-12-18), so deleting each one between takes cost a whole
  -- round trip per mail; left to the end, most are already gone. Ones the client still lists are
  -- deleted here, like the game's own mailbox does when you close a mail.
  if emptyMail then
    local key = emptyMail.key
    tries[key] = (tries[key] or 0) + 1
    if tries[key] > MAX_TRIES then
      givenUp[key] = true
      MR.Log("collect", "gave up deleting empty mail %s (%d tries)", key, MAX_TRIES)
    else
      pending = { delete = true, sender = emptyMail.sender, subject = emptyMail.subject, key = key }
      pending.before = StillThere(pending)
      MR.Log("collect", "delete empty mail: mail %d (%s), try %d", emptyMail.index, key, tries[key])
      DeleteInboxItem(emptyMail.index)
      return true
    end
  end

  local skipText = table.concat(skipList, ", ")
  if skipText ~= "" and skipText ~= lastLoggedSkip then
    lastLoggedSkip = skipText
    MR.Log("collect", "left behind (free slots %d): %s", room.free, skipText)
  end
  if target then
    Collector.Stop(foundTarget and skipped > 0 and "full" or "done")
    return false
  end
  if skipped > 0 then
    Collector.Stop("full")
    return false
  end
  if upTo then
    Collector.Stop("done")
    return false
  end

  -- Everything listed is taken. More mail on the server? Ask for it when the game allows.
  local _, totalItems = GetInboxNumItems()
  if (totalItems or 0) > numItems then
    local can, wait = true, 0
    if C_Mail and C_Mail.CanCheckInbox then
      can, wait = C_Mail.CanCheckInbox()
    end
    MR.Log("collect", "listed mail done, %d more on the server; can check %s, wait %s", totalItems - numItems,
      tostring(can), tostring(wait))
    if can then
      CheckInbox()
      nextStep = GetTime() + REFRESH_WAIT
      SetStatus(L["Getting more mail..."])
    else
      nextStep = GetTime() + math.min(math.max(wait or 1, 1), 5)
      SetStatus(L["Waiting %ds for the rest of the mail (%d more)."]:format(math.ceil(wait or 0),
        totalItems - numItems))
    end
    return false
  end

  Collector.Stop("done")
  return false
end

ticker:SetScript("OnUpdate", function()
  if not running then
    ticker:Hide()
    return
  end
  if not MR.mailOpen then
    Collector.Stop("closed")
    return
  end
  local now = GetTime()
  if now < nextStep or MR.SendTab.IsSending() then -- (one thing at a time: a mail on its way out goes first)
    lastActivity = now -- waiting on purpose (the server's refresh timer)
    return
  end
  local commandPending = C_Mail and C_Mail.IsCommandPending and C_Mail.IsCommandPending()
  if now - lastActivity > STALL then
    MR.Log("collect", "stalled %ds: command pending %s, waiting for bags %s, pending %s", STALL,
      tostring(commandPending), tostring(waitBags ~= nil), pending and (pending.money and "money" or
      tostring(pending.itemID)) or "nothing")
    Collector.Stop("stalled")
    return
  end
  -- Gone from the mail means taken: count it right away, without waiting for the bags or the command
  -- flag first (that wait made each item take about two seconds; log of 2026-12-18).
  if awaiting and pending and StillThere(pending) < pending.before then
    Confirmed()
    nextStep = math.max(nextStep, now + STEP)
    return
  end
  if waitBags and now < waitBags then
    return
  end
  if commandPending then
    return
  end
  if awaiting then
    if now < awaiting then
      lastActivity = now -- waiting for the game's answer
      return
    end
    if pending and pending.success then
      -- The game said yes, but the mail list holds as many like it as before: another just like it arrived in the
      -- same moment (more of the same auction, with over 50 mails waiting).
      Confirmed()
      return
    end
    MR.Log("collect", "no answer to the last request after %ds", CONFIRM_WAIT)
    awaiting, pending = nil, nil
  end
  lastActivity = now
  waitBags = nil
  pending = nil
  nextStep = now + STEP
  if TakeNext() then
    awaiting = now + CONFIRM_WAIT
  end
end)

-- The game took what was asked for: count it.
function Confirmed()
  local p = pending
  awaiting, pending = nil, nil
  if not (running and p) then
    return
  end
  -- Identical mails (five "Auction won: Mageweave Cloth" x1) share one key, so a take that worked
  -- clears its count: only requests the game didn't carry out count toward giving up.
  tries[p.key] = nil
  MR.History.Record(p.record) -- the mail as it was before this first take (once per mail)
  if p.delete then
    MR.Log("collect", "deleted empty mail: %s", tostring(p.subject))
    return -- nothing to count
  end
  if upTo and p.last and upTo[p.last] then -- that emptied the mail: one fewer to go
    upTo[p.last] = math.max(0, upTo[p.last] - 1)
  end
  local s = Collector.session
  MR.Log("collect", "taken: %s", p.money and (p.money .. " copper") or (tostring(p.itemID) .. " x" .. p.count))
  if p.money then
    s.money = s.money + p.money
    if p.kind == "sale" then
      s.sales = s.sales + p.money
    end
    MR.Fire("MONEY_TAKEN", p.money, p.kind)
  else
    s.items = s.items + 1
    MR.Fire("ITEM_TAKEN", p.itemID, p.count, p.kind)
  end
  SetStatus(L["Collecting... %s, %d item%s so far."]:format(MR.Money(s.money), s.items, s.items == 1 and "" or "s"))
end

-- Timing log ---------------------------------------------------------------------------------------------
-- While Open All runs with the log on, notes when each part of the game's answer to an item take arrives:
-- the item landing in the bags (its count going up), the mail list updating, MAIL_SUCCESS. Compared with
-- the "take item" and "taken" lines, it shows the server's pace. As of 2026-12-19: the item is in the bags
-- after ~0.16s, but the take's MAIL_SUCCESS and the list update come together at ~1.5s, and the next request
-- has to wait for that; confirming early on MAIL_SUCCESS (a "fast path") gained nothing and was removed.

local timing = CreateFrame("Frame")
timing:RegisterEvent("BAG_UPDATE")
timing:RegisterEvent("MAIL_INBOX_UPDATE")
timing:RegisterEvent("MAIL_SUCCESS")
timing:SetScript("OnEvent", function(_, event, arg)
  if not (running and MR.Logging()) then
    return
  end
  local p = pending
  if event == "BAG_UPDATE" then
    if p and p.itemID and p.bagCount and not p.landed then
      local now = C_Item.GetItemCount(p.itemID)
      if now >= p.bagCount + (p.count or 1) then
        p.landed = true
        MR.Log("timing", "in bags: %s x%d (bag %s)", tostring(p.itemID), p.count or 1, tostring(arg))
      end
    end
  elseif event == "MAIL_INBOX_UPDATE" then
    MR.Log("timing", "MAIL_INBOX_UPDATE%s", p and (" (waiting on " .. (p.money and "gold" or p.delete and "delete"
      or tostring(p.itemID)) .. ")") or "")
  elseif event == "MAIL_SUCCESS" then
    MR.Log("timing", "MAIL_SUCCESS %s", tostring(arg))
  end
end)

-- Events ------------------------------------------------------------------------------------------------

local events = CreateFrame("Frame")
events:RegisterEvent("MAIL_FAILED")
events:RegisterEvent("MAIL_SUCCESS")
events:RegisterEvent("BAG_UPDATE_DELAYED")
events:RegisterEvent("UI_ERROR_MESSAGE")
events:SetScript("OnEvent", function(_, event, itemID, message)
  if event == "UI_ERROR_MESSAGE" then
    -- (errorType, message): kept while collecting, to say why something wasn't taken
    if running and type(message) == "string" then
      lastError = message
      MR.Log("collect", "game error: %s", message)
    end
  elseif event == "MAIL_SUCCESS" then
    if awaiting and pending then
      pending.success = true
    end
  elseif event == "BAG_UPDATE_DELAYED" then
    waitBags = nil
    wipe(failed)
  elseif event == "MAIL_FAILED" then
    -- the last request was refused: nothing to count, and give the server a moment before the next one
    waitBags = nil
    local p = pending
    if awaiting then
      awaiting = nil
      nextStep = GetTime() + FAIL_BACKOFF
    end
    local refused = itemID or (p and p.itemID)
    MR.Log("collect", "MAIL_FAILED item %s (pending %s)", tostring(itemID),
      p and (p.money and (p.money .. " copper") or tostring(p.itemID)) or "nothing")
    if refused and p then
      failed[refused] = true
    end
    pending = nil
  end
end)

MR.On("MAIL_OPENED", function()
  Collector.session = { money = 0, items = 0, sales = 0 }
  SetStatus("")
end)

MR.On("MAIL_CLOSED", function()
  Collector.Stop("closed")
end)
