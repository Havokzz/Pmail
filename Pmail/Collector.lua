local _, MR = ...

-- Open All: takes gold and items from the mail one at a time until nothing more fits.
--
-- The game's own Open All (and Postbox) stop as soon as the bags have no empty slot. Here each
-- attachment is checked on its own: it's taken when there's an empty slot it can go in, or when the
-- stacks of the same item already in the bags have room for all of it. So 40 stacks of cloth keep coming
-- while your cloth stacks have room, gold is always taken, and only what really doesn't fit stays behind.
--
-- One request at a time: after taking an item we wait for the bags to update (and for the game to say the
-- mail command is done) before looking again, so the free-room count is never stale. If the game still
-- refuses an item (MAIL_FAILED), that item is skipped until the bags change.
--
-- Every request is counted per attachment (sender, subject, slot, item). One that's been asked for
-- MAX_TRIES times and is still there is given up on for this run, so a mail the game won't hand over
-- (a unique item you already have, an error with no MAIL_FAILED) can't keep Open All going forever.
-- The game's error text (UI_ERROR_MESSAGE) is kept to say why.

MR.Collector = {}
local Collector = MR.Collector

local STEP = 0.15         -- seconds between requests (the game's own Open All uses the same)
local BAG_WAIT = 1.0      -- longest wait for the bags to update after taking an item
local REFRESH_WAIT = 2.0  -- wait after asking the server for more mail

local REAGENT_BAG = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
local BAGS = {}
for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4 do
  BAGS[#BAGS + 1] = bag
end

local running = false
local target           -- when set, only this mail is emptied: { sender, subject, daysLeft }
local failed = {}      -- [itemID] = true: the game refused it; cleared when the bags change
local waitBags = nil   -- GetTime() deadline while waiting for the bags after taking an item
local pending = nil    -- what was just asked for: { money = n, kind = k } or { itemID, count, kind }
local nextStep = 0
local skipped = 0      -- attachments left behind in the last pass (no room)
local MAX_TRIES = 3
local STALL = 15       -- seconds with no request going out (and no wait for the server) = stalled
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
  running, target, pending, waitBags = false, nil, nil, nil
  ticker:Hide()
  local s = Collector.session
  local stuck = 0
  for _ in pairs(givenUp) do stuck = stuck + 1 end
  MR.Log("collect", "stopped: %s; collected %d copper, %d items; %d skipped, %d given up%s", tostring(reason),
    s.money, s.items, skipped, stuck, lastError and (", last error: " .. lastError) or "")
  if stuck > 0 and (reason == "done" or reason == "full") then
    SetStatus(("Couldn't take %d item%s: %s. Collected %s, %d item%s."):format(stuck, stuck == 1 and "" or "s",
      lastError or "the game didn't hand them over", MR.Money(s.money), s.items, s.items == 1 and "" or "s"))
    MR.Fire("COLLECT_STOPPED", reason)
    return
  end
  if reason == "full" then
    SetStatus(("Bags full: %d attachment%s left. Collected %s, %d item%s."):format(skipped,
      skipped == 1 and "" or "s", MR.Money(s.money), s.items, s.items == 1 and "" or "s"))
  elseif reason == "done" then
    SetStatus(("Done. Collected %s, %d item%s."):format(MR.Money(s.money), s.items, s.items == 1 and "" or "s"))
  elseif reason == "stalled" then
    SetStatus(("The mailbox stopped answering, so Open All stopped. Collected %s, %d item%s. Try again."):format(
      MR.Money(s.money), s.items, s.items == 1 and "" or "s"))
  elseif reason == "stopped" then
    SetStatus(("Stopped. Collected %s, %d item%s."):format(MR.Money(s.money), s.items, s.items == 1 and "" or "s"))
  else
    SetStatus("")
  end
  if MR.Setting("sound") and (reason == "done" or reason == "full") and SOUNDKIT then
    PlaySound(SOUNDKIT.AUCTION_WINDOW_CLOSE or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
  end
  MR.Fire("COLLECT_STOPPED", reason)
end

local function Begin(mailTarget)
  if not MR.mailOpen then
    return
  end
  if running then
    Collector.Stop("stopped")
  end
  running, target, pending, waitBags = true, mailTarget, nil, nil
  wipe(failed)
  wipe(tries)
  wipe(givenUp)
  lastActivity = GetTime()
  lastError, lastLoggedSkip = nil, nil
  local numItems, totalItems = GetInboxNumItems()
  local room = BagRoom()
  MR.Log("collect", "start%s: inbox %s/%s, free slots %d, ahOnly %s", mailTarget and (" (one mail from " ..
    tostring(mailTarget.sender) .. ": " .. tostring(mailTarget.subject) .. ")") or "", tostring(numItems),
    tostring(totalItems), room.free, tostring(MR.Setting("ahOnly")))
  nextStep = 0
  SetStatus("Collecting...")
  ticker:Show()
  MR.Fire("COLLECT_STARTED")
end

function Collector.Start()
  Begin(nil)
end

-- Empty a single mail (clicking it in the list).
function Collector.TakeMail(index)
  local mail = MR.Inbox.mails[index]
  if mail then
    Begin({ sender = mail.sender, subject = mail.subject, daysLeft = mail.daysLeft })
  end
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
  local skipList = {}
  skipped = 0

  for index = 1, numItems do
    if MatchesTarget(index) then
      foundTarget = true
      local _, _, _, subject, money, cod, _, itemCount, _, _, _, canReply, isGM = GetInboxHeaderInfo(index)
      local mail = MR.Inbox.mails[index]
      local kind = mail and mail.subject == subject and mail.kind or nil
      local wanted = not isGM and (cod or 0) == 0
      if wanted and ahOnly then
        wanted = kind and MR.Inbox.IsAuctionKind(kind) or (not kind and not canReply)
      end
      if wanted then
        local _, _, sender = GetInboxHeaderInfo(index)
        local mailKey = tostring(sender) .. "|" .. tostring(subject)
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
              pending = { money = money, kind = MoneyKind(kind) }
              MR.Log("collect", "take money: mail %d (%s), %d copper, try %d", index, mailKey, money, tries[key])
              TakeInboxMoney(index)
              return true
            end
          end
        end
        if (itemCount or 0) > 0 then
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
                  pending = { itemID = itemID, count = count or 1, kind = ItemKind(kind) }
                  MR.Log("collect", "take item: mail %d (%s) slot %d, %s (%s) x%s, try %d, free %d, stack room %d",
                    index, mailKey, slot, tostring(name), tostring(itemID), tostring(count), tries[key], room.free,
                    itemID and room.stacks[itemID] or 0)
                  TakeInboxItem(index, slot)
                  waitBags = GetTime() + BAG_WAIT
                  return true
                end
              end
            end
          end
        end
      end
      if target then
        break
      end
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
      SetStatus("Getting more mail...")
    else
      nextStep = GetTime() + math.min(math.max(wait or 1, 1), 5)
      SetStatus(("Waiting %ds for the rest of the mail (%d more)."):format(math.ceil(wait or 0),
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
  if now < nextStep then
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
  if waitBags and now < waitBags then
    return
  end
  if commandPending then
    return
  end
  lastActivity = now
  waitBags = nil
  pending = nil
  nextStep = now + STEP
  if TakeNext() then
    local s, p = Collector.session, pending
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
    SetStatus(("Collecting... %s, %d item%s so far."):format(MR.Money(s.money), s.items,
      s.items == 1 and "" or "s"))
  end
end)

-- Events ------------------------------------------------------------------------------------------------

local events = CreateFrame("Frame")
events:RegisterEvent("MAIL_FAILED")
events:RegisterEvent("BAG_UPDATE_DELAYED")
events:RegisterEvent("UI_ERROR_MESSAGE")
events:SetScript("OnEvent", function(_, event, itemID, message)
  if event == "UI_ERROR_MESSAGE" then
    -- (errorType, message): kept while collecting, to say why something wasn't taken
    if running and type(message) == "string" then
      lastError = message
      MR.Log("collect", "game error: %s", message)
    end
  elseif event == "BAG_UPDATE_DELAYED" then
    waitBags = nil
    wipe(failed)
  elseif event == "MAIL_FAILED" then
    -- the last request was refused: take back what it added to the totals
    waitBags = nil
    local p, s = pending, Collector.session
    if p and p.money then
      s.money = s.money - p.money
      if p.kind == "sale" then
        s.sales = s.sales - p.money
      end
    elseif p then
      s.items = s.items - 1
    end
    local refused = itemID or (p and p.itemID)
    MR.Log("collect", "MAIL_FAILED item %s (pending %s)", tostring(itemID),
      p and (p.money and (p.money .. " copper") or tostring(p.itemID)) or "nothing")
    if refused then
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
