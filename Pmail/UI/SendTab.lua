local _, MR = ...
local L = MR.L

-- The Send tab: To (names complete as you type from your alts, recent recipients, guild and friends),
-- Alts and Guild buttons that list everyone to pick from, subject, message, gold, and the attachments.
--
-- Attachments live in the game's own send-mail slots: with this tab showing, right-clicking an item in
-- your bags attaches it (Window.lua tells the game the send page is up), and our slots show those
-- slots (GetSendMailItem). Clicking a slot picks the item back up, or drops the item on the cursor there.

MR.SendTab = {}
local SendTab = MR.SendTab
local UI, T = MR.UI, MR.Theme

local SUGGESTIONS = 8
local SLOT_SIZE = 36
local SLOTS = ATTACHMENTS_MAX_SEND or 12

local toBox, subjectBox, bodyBox, goldBox, silverBox, copperBox, sendButton, statusText, postage
local suggest, picker
local slots = {}
local cod = false -- money boxes are a C.O.D. charge rather than gold sent
local codButtons, codHint
local AttachAll -- (defined with the sending code below)
local sendPage

-- Suggestions under the To box -------------------------------------------------------------------------

local function HideSuggest()
  if suggest then
    suggest:Hide()
  end
end

local function PickName(name)
  toBox:SetText(name)
  toBox:SetCursorPosition(#name)
  HideSuggest()
  if picker then
    picker:Hide()
  end
  subjectBox:SetFocus()
end

local function SourceColor(source)
  if source == "Alt" then
    return UI.Hex("sourceAlt")
  elseif source == "Guild" then
    return UI.Hex("sourceGuild")
  elseif source == "Friend" then
    return UI.Hex("sourceFriend")
  end
  return UI.Hex("muted")
end

local function ShowSuggest()
  local text = toBox:GetText() or ""
  local results = MR.Contacts.Search(text, SUGGESTIONS)
  -- nothing to add when the box already holds exactly the only match
  if #results == 0 or (#results == 1 and results[1].name:lower() == text:lower()) then
    HideSuggest()
    return
  end
  suggest.results = results
  suggest.selected = math.min(suggest.selected or 1, #results)
  for i, row in ipairs(suggest.rows) do
    local entry = results[i]
    if entry then
      row.name:SetText(MR.ColoredName(entry.name, entry.class))
      row.source:SetText(SourceColor(entry.source) .. L[entry.source] .. "|r")
      row.selected:SetShown(i == suggest.selected)
      row:Show()
    else
      row:Hide()
    end
  end
  suggest:SetHeight(#results * 20 + 4)
  suggest:Show()
end

local function MoveSelection(delta)
  if not (suggest and suggest:IsShown() and suggest.results) then
    return false
  end
  local count = #suggest.results
  suggest.selected = ((suggest.selected or 1) - 1 + delta) % count + 1
  ShowSuggest()
  return true
end

local function BuildSuggest(parent)
  suggest = UI.Panel(parent, "background", "accentSoft")
  suggest:SetFrameStrata("FULLSCREEN_DIALOG") -- above the window and its boxes
  suggest:SetPoint("TOPLEFT", toBox.holder, "BOTTOMLEFT", 0, -1)
  suggest:SetPoint("TOPRIGHT", toBox.holder, "BOTTOMRIGHT", 0, -1)
  suggest.rows = {}
  for i = 1, SUGGESTIONS do
    local row = CreateFrame("Button", nil, suggest)
    row:SetHeight(20)
    row:SetPoint("TOPLEFT", 2, -2 - (i - 1) * 20)
    row:SetPoint("TOPRIGHT", -2, -2 - (i - 1) * 20)
    row.selected = row:CreateTexture(nil, "BACKGROUND")
    row.selected:SetAllPoints()
    local hover = row:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    UI.Skin(function()
      row.selected:SetColorTexture(unpack(T.rowSelected))
      hover:SetColorTexture(unpack(T.rowHover))
    end)
    row.name = UI.Text(row, T.font)
    row.name:SetPoint("LEFT", 6, 0)
    row.source = UI.Text(row, T.font, "RIGHT")
    row.source:SetPoint("RIGHT", -6, 0)
    row:SetScript("OnClick", function()
      local entry = suggest.results and suggest.results[i]
      if entry then
        PickName(entry.name)
      end
    end)
    suggest.rows[i] = row
  end
  suggest:Hide()
end

-- Alts / Guild picker ----------------------------------------------------------------------------------

local function BuildPicker(parent)
  picker = UI.Panel(parent, "background", "edge")
  picker:SetFrameStrata("FULLSCREEN_DIALOG") -- above the window and its boxes
  picker:SetSize(220, 260)
  picker:EnableMouse(true)
  picker.title = UI.Color(UI.Text(picker, T.fontLarge), "title")
  picker.title:SetPoint("TOPLEFT", 8, -8)
  local close = CreateFrame("Button", nil, picker, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", 2, 2)
  close:SetScript("OnClick", function() picker:Hide() end)

  local list = UI.List(picker, 20, function(row)
    row.name = UI.Text(row, T.font)
    row.name:SetPoint("LEFT", 6, 0)
    row.info = UI.Text(row, T.font, "RIGHT")
    row.info:SetPoint("RIGHT", -6, 0)
    row:SetScript("OnClick", function(self) PickName(self.entry.name) end)
  end, function(row, entry)
    row.entry = entry
    row.name:SetText(MR.ColoredName(entry.name, entry.class))
    if entry.online ~= nil then
      row.info:SetText(entry.online and (UI.Hex("good") .. L["online"] .. "|r") or "")
    else
      row.info:SetText(entry.level and (UI.Hex("muted") .. entry.level .. "|r") or "")
    end
  end, function(box)
    box:SetPoint("TOPLEFT", 4, -30)
    box:SetPoint("BOTTOMRIGHT", -18, 6)
  end)
  picker.list = list
  picker.empty = UI.Text(picker, T.font, "CENTER")
  picker.empty:SetPoint("TOPLEFT", 12, -40)
  picker.empty:SetPoint("RIGHT", -12, 0)
  UI.Color(picker.empty, "muted")
  picker:Hide()
end

local function OpenPicker(anchor, kind)
  if picker:IsShown() and picker.kind == kind then
    picker:Hide()
    return
  end
  HideSuggest()
  picker.kind = kind
  local entries
  if kind == "alts" then
    picker.title:SetText(L["Your characters"])
    entries = MR.Contacts.Alts()
    picker.empty:SetText(L["No other characters yet. Each one is added when it logs in with Pmail on."])
  else
    picker.title:SetText(L["Guild"])
    MR.Contacts.RequestRoster()
    entries = MR.Contacts.Guild()
    picker.empty:SetText(IsInGuild() and L["Loading the guild list..."] or L["You're not in a guild."])
  end
  picker.list:SetItems(entries)
  picker.empty:SetShown(#entries == 0)
  picker:ClearAllPoints()
  picker:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
  picker:Show()
end

-- Money ------------------------------------------------------------------------------------------------

local function MoneyBox(parent, width, label, colorKey)
  local box = UI.EditBox(parent, width, 22)
  box:SetNumeric(true)
  box:SetMaxLetters(label == "g" and 7 or 2)
  box:SetJustifyH("RIGHT")
  box:SetTextInsets(0, 12, 0, 0)
  local coin = UI.Text(box.holder, T.font)
  coin:SetPoint("RIGHT", -4, 0)
  coin:SetText(L[label])
  UI.Color(coin, colorKey)
  return box
end

local function MoneyValue()
  local g = tonumber(goldBox:GetText()) or 0
  local s = tonumber(silverBox:GetText()) or 0
  local c = tonumber(copperBox:GetText()) or 0
  return g * 10000 + math.min(s, 99) * 100 + math.min(c, 99)
end

-- Subject ----------------------------------------------------------------------------------------------
-- The game won't send mail without a subject, so an empty one fills itself in, as the game's own mailbox
-- does: the first attachment's name, or the gold amount ("12g 50s") when only gold is sent. It keeps
-- following the attachments and the gold until you type a subject of your own.

local autoSubject -- the subject we filled in; anything else in the box is the player's own

-- "12g 50s 3c", leaving out the parts that are 0
local function MoneyText(copper)
  local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
  local parts = {}
  if g > 0 then parts[#parts + 1] = g .. L["g"] end
  if s > 0 then parts[#parts + 1] = s .. L["s"] end
  if c > 0 then parts[#parts + 1] = c .. L["c"] end
  return table.concat(parts, " ")
end

-- The first attachment's name with how many of it the mail holds in all, "Runecloth (180)" (no number for
-- a single one), like the auction house's own mail subjects.
local function SubjectFor()
  local name, itemID, total
  for i = 1, SLOTS do
    if HasSendMailItem and HasSendMailItem(i) then
      local slotName, slotItemID, _, count = GetSendMailItem(i)
      if not name and slotName then
        name, itemID, total = slotName, slotItemID, 0
      end
      if name and slotItemID == itemID then
        total = total + (count or 1)
      end
    end
  end
  if name then
    return total > 1 and ("%s (%d)"):format(name, total) or name
  end
  local money = MoneyValue()
  if money > 0 and not cod then
    return MoneyText(money)
  end
  return ""
end

local function RefreshSubject()
  if not subjectBox then
    return
  end
  local current = subjectBox:GetText() or ""
  if current ~= "" and current ~= autoSubject then
    return -- the player's own subject
  end
  local subject = SubjectFor()
  autoSubject = subject ~= "" and subject or nil
  if subject ~= current then
    subjectBox:SetText(subject)
  end
end

-- Attachments ------------------------------------------------------------------------------------------

local function UpdateSlots()
  local count = 0
  for i, slot in ipairs(slots) do
    local has = HasSendMailItem and HasSendMailItem(i)
    if has then
      local _, _, texture, stack = GetSendMailItem(i)
      slot.icon:SetTexture(texture or 134400)
      slot.count:SetText(stack and stack > 1 and stack or "")
      count = count + 1
    else
      slot.icon:SetTexture(nil)
      slot.count:SetText("")
    end
  end
  local price = GetSendMailPrice and GetSendMailPrice() or 30
  postage:SetText(L["Postage: %s"]:format(MR.Money(price)))
  RefreshSubject()
  return count
end

local function BuildSlots(parent, anchor)
  local perRow = 6
  for i = 1, SLOTS do
    local slot = CreateFrame("Button", nil, parent)
    slot:SetSize(SLOT_SIZE, SLOT_SIZE)
    local col, row = (i - 1) % perRow, math.floor((i - 1) / perRow)
    slot:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", col * (SLOT_SIZE + 4), -6 - row * (SLOT_SIZE + 4))
    local back = slot:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetTexture("Interface\\Buttons\\UI-EmptySlot-Disabled")
    back:SetTexCoord(0.14, 0.86, 0.14, 0.86)
    slot.icon = slot:CreateTexture(nil, "ARTWORK")
    slot.icon:SetPoint("TOPLEFT", 2, -2)
    slot.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    slot.count = UI.Text(slot, "NumberFontNormal", "RIGHT")
    slot.count:SetPoint("BOTTOMRIGHT", -2, 2)
    local hl = slot:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.15)
    slot:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    slot:RegisterForDrag("LeftButton")
    local function Click() ClickSendMailItemButton(i) end
    slot:SetScript("OnClick", function(_, button)
      if button == "RightButton" and IsAltKeyDown() and HasSendMailItem(i) then
        -- Alt+right-click an attachment: attach every other stack of it from the bags too
        AttachAll(select(2, GetSendMailItem(i)))
      elseif button == "RightButton" and HasSendMailItem(i) then
        -- right-click puts it straight back in the bags
        ClickSendMailItemButton(i, true)
      else
        Click()
      end
    end)
    slot:SetScript("OnDragStart", Click)
    slot:SetScript("OnReceiveDrag", Click)
    slot:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      if HasSendMailItem(i) then
        GameTooltip:SetSendMailItem(i)
        GameTooltip:AddLine(L["Right-click to take it off."], 0.6, 0.6, 0.6)
        GameTooltip:AddLine(L["Alt+right-click to attach every stack of it."], 0.6, 0.6, 0.6)
        GameTooltip:Show()
      else
        GameTooltip:SetText(L["Attachment"], 1, 1, 1)
        GameTooltip:AddLine(L["Right-click an item in your bags, or drop one here. Alt+right-click an item in your bags to attach every stack of it."], nil, nil, nil, true)
        GameTooltip:Show()
      end
    end)
    slot:SetScript("OnLeave", GameTooltip_Hide)
    slots[i] = slot
  end
end

-- Sending ----------------------------------------------------------------------------------------------

local function SetStatus(text, bad)
  statusText:SetText(text or "")
  statusText.bad = bad
  statusText:SetTextColor(unpack(bad and T.bad or T.good))
end

-- Attach every stack ------------------------------------------------------------------------------------
-- Alt+right-click a stack in the bags (or an attachment) and every stack of that item goes in, up to the 12
-- attachment slots. Postage is per attachment, so it's done in two steps:
--   1. Combine: partial stacks in the bags are merged (the smallest onto the fullest partial one, again
--      and again) until at most one partial stack is left, so the same amount takes fewer slots.
--   2. Attach: full stacks first, then the rest from largest to smallest, so what doesn't fit in one mail
--      is the smallest leftovers.
-- Attaching happens all in the same frame: each stack is picked up from the bag and dropped in the next free
-- slot, and the game attaches it there and then. Slots filled this run are remembered, in case the game's
-- own slot list hasn't caught up yet (dropping a stack on a filled slot would swap them). A stack the game
-- won't take is put back and tried again next frame, up to 3 times.

local BAGS = {}
for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4 do
  BAGS[#BAGS + 1] = bag
end
local MAX_ATTACH_TRIES = 3
local MAX_MERGES = 40       -- a safety limit on combining steps
local MERGE_WAIT = 2        -- longest wait for a merge to settle in the bags
local queue, queueName, queueAdded, queueTotal = {}, nil, 0, 0
local usedSlots = {} -- send slots filled this run
local phase, queueItem, merges, mergeSettle, lastMerge, stuck
local attachedLock = {} -- stacks already attached when this run started (locked for good, not merging)
local attacher = CreateFrame("Frame")
attacher:Hide()

local function FreeSendSlot()
  for i = 1, SLOTS do
    if not usedSlots[i] and not HasSendMailItem(i) then
      return i
    end
  end
end

local function MaxStack(itemID)
  return (C_Item.GetItemMaxStackCount and C_Item.GetItemMaxStackCount(itemID)) or select(8, C_Item.GetItemInfo(itemID)) or 1
end

-- Every stack of itemID in the bags that isn't locked (a stack that's attached already is locked).
local function Stacks(itemID)
  local stacks = {}
  for _, bag in ipairs(BAGS) do
    for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and info.itemID == itemID and not info.isLocked then
        stacks[#stacks + 1] = { bag = bag, slot = slot, itemID = itemID, count = info.stackCount or 1 }
      end
    end
  end
  return stacks
end

local function FinishAttaching(stoppedFull)
  attacher:Hide()
  local left = #queue
  wipe(queue)
  if queueTotal == 0 then
    return
  end
  local combined = merges > 0 and L["Combined %d partial stack%s. "]:format(merges, merges == 1 and "" or "s") or ""
  if stoppedFull and left > 0 then
    SetStatus(combined .. L["Attached %d stack%s of %s. %d more didn't fit: send this, then Alt+right-click again."]:format(
      queueAdded, queueAdded == 1 and "" or "s", queueName or "it", left), true)
  else
    SetStatus(combined .. L["Attached %d stack%s of %s."]:format(queueAdded, queueAdded == 1 and "" or "s",
      queueName or "it"))
  end
  MR.Log("send", "attach all %s: %d merges, %d of %d stacks attached, %d left", tostring(queueName), merges,
    queueAdded, queueTotal, left)
end

-- Step 2: the attach queue, full stacks first, then the largest partials.
local function StartAttaching()
  phase = "attach"
  wipe(queue)
  for _, stack in ipairs(Stacks(queueItem)) do
    queue[#queue + 1] = stack
  end
  table.sort(queue, function(a, b)
    if a.count ~= b.count then
      return a.count > b.count
    end
    return a.bag < b.bag or (a.bag == b.bag and a.slot < b.slot)
  end)
  queueTotal = #queue
  if queueTotal == 0 then
    attacher:Hide()
    SetStatus(L["Every stack of %s is attached already."]:format(queueName))
  end
end

-- Step 1: one merge of the smallest partial stack onto the fullest one; false when there's nothing to do.
local function MergeStep()
  local max = MaxStack(queueItem)
  if max <= 1 or merges >= MAX_MERGES or stuck >= 3 then
    return false
  end
  local partials = {}
  for _, stack in ipairs(Stacks(queueItem)) do
    if stack.count < max then
      partials[#partials + 1] = stack
    end
  end
  if #partials < 2 then
    return false
  end
  table.sort(partials, function(a, b) return a.count < b.count end)
  local from, to = partials[1], partials[#partials]
  -- the same pair again means the last merge changed nothing: give up after a few
  local pair = from.bag .. ":" .. from.slot .. ">" .. to.bag .. ":" .. to.slot .. "=" .. from.count .. "+" .. to.count
  stuck = pair == lastMerge and stuck + 1 or 0
  lastMerge = pair
  C_Container.PickupContainerItem(from.bag, from.slot)
  C_Container.PickupContainerItem(to.bag, to.slot)
  if CursorHasItem() then
    ClearCursor() -- didn't combine: put it back and stop combining
    MR.Log("send", "attach all %s: combining refused (bag %d slot %d onto bag %d slot %d)", tostring(queueName),
      from.bag, from.slot, to.bag, to.slot)
    return false
  end
  merges = merges + 1
  mergeSettle = GetTime() + MERGE_WAIT
  return true
end

attacher:SetScript("OnUpdate", function()
  if not (sendPage and sendPage:IsVisible()) then
    FinishAttaching(false)
    return
  end
  if CursorHasItem() then
    return -- something's on the cursor: wait for the next frame
  end
  if phase == "merge" then
    -- wait for the last merge to land: its stacks are locked until the bags update
    if mergeSettle then
      local busy = false
      for _, bag in ipairs(BAGS) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
          local info = C_Container.GetContainerItemInfo(bag, slot)
          if info and info.itemID == queueItem and info.isLocked and not attachedLock[bag .. ":" .. slot] then
            busy = true
          end
        end
      end
      if busy and GetTime() < mergeSettle then
        return
      end
      mergeSettle = nil
    end
    if not MergeStep() then
      StartAttaching()
    end
    return
  end
  while queue[1] do
    if CursorHasItem() then
      return
    end
    local stack = queue[1]
    local info = C_Container.GetContainerItemInfo(stack.bag, stack.slot)
    if not (info and info.itemID == stack.itemID) or info.isLocked then
      table.remove(queue, 1) -- moved, or attached already
    else
      local slot = FreeSendSlot()
      if not slot then
        FinishAttaching(true)
        return
      end
      C_Container.PickupContainerItem(stack.bag, stack.slot)
      ClickSendMailItemButton(slot)
      if CursorHasItem() then
        ClearCursor() -- not taken: back to the bag, and try it again next frame
        stack.tries = (stack.tries or 0) + 1
        if stack.tries >= MAX_ATTACH_TRIES then
          table.remove(queue, 1)
          MR.Log("send", "attach all: %s in bag %d slot %d was refused", tostring(queueName), stack.bag, stack.slot)
        end
        return
      end
      table.remove(queue, 1)
      usedSlots[slot] = true
      queueAdded = queueAdded + 1
    end
  end
  FinishAttaching(false)
end)

-- Attach every stack of itemID in the bags that isn't attached already, combining partial stacks first.
function AttachAll(itemID)
  if not itemID or attacher:IsShown() then
    return
  end
  wipe(queue)
  wipe(usedSlots)
  -- stacks locked now are attached already: they're not waited on while combining
  attachedLock = {}
  for _, bag in ipairs(BAGS) do
    for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and info.itemID == itemID and info.isLocked then
        attachedLock[bag .. ":" .. slot] = true
      end
    end
  end
  queueItem, queueAdded, queueTotal = itemID, 0, 0
  queueName = C_Item.GetItemInfo(itemID) or ("item " .. itemID)
  merges, mergeSettle, lastMerge, stuck = 0, nil, nil, 0
  local stacks = Stacks(itemID)
  MR.Log("send", "attach all %s: %d stacks in the bags (max %d each), %d free slots", tostring(queueName), #stacks,
    MaxStack(itemID), (function() local n = 0 for i = 1, SLOTS do if not HasSendMailItem(i) then n = n + 1 end end return n end)())
  if #stacks == 0 then
    SetStatus(L["Every stack of %s is attached already."]:format(queueName))
    return
  end
  queueTotal = #stacks
  phase = "merge"
  attacher:Show()
end

-- Alt+right-click in the bags. A modified click on a bag item goes to HandleModifiedItemClick (the game's
-- bags and bag add-ons alike), not to UseContainerItem, so that's where it's caught. It isn't told the
-- mouse button, so GetMouseButtonClicked says which one it was.
if HandleModifiedItemClick then
  hooksecurefunc("HandleModifiedItemClick", function(_, itemLocation)
    if not (IsAltKeyDown() and sendPage and sendPage:IsVisible()) then
      return
    end
    if GetMouseButtonClicked and GetMouseButtonClicked() ~= "RightButton" then
      return
    end
    if type(itemLocation) == "table" and itemLocation.IsBagAndSlot and itemLocation:IsBagAndSlot() then
      local bag, slot = itemLocation:GetBagAndSlot()
      AttachAll(C_Container.GetContainerItemID(bag, slot))
    end
  end)
end

local function Clear()
  autoSubject = nil
  subjectBox:SetText("")
  bodyBox:SetText("")
  goldBox:SetText("")
  silverBox:SetText("")
  copperBox:SetText("")
end

local lastRecipient, lastCOD

-- Waiting for the game ------------------------------------------------------------------------------------
-- A send is normally answered in 1 to 2 seconds (MAIL_SEND_SUCCESS or MAIL_FAILED). Sometimes no answer comes
-- (a player's Send button stayed off, 2027-01-01), so there's a limit, and the button comes back.

local ANSWER_WAIT = 10 -- longest wait for the answer
local BUSY_WAIT = 5    -- longest wait for the mailbox to finish what it's doing before sending

local sending          -- { name, subject, body, sendBy, giveUp, confirm } from pressing Send until it's settled
local lastError        -- the game's last error text meanwhile

local waiter = CreateFrame("Frame")
waiter:Hide()

local function MailboxBusy()
  return C_Mail and C_Mail.IsCommandPending and C_Mail.IsCommandPending() or false
end

-- The game's own confirmation box (sending to a stranger) is on the same layer as our window and could come up
-- under it, so the window steps back while it's asking.
local function StepBack(back)
  local window = MR.Window and MR.Window.frame
  if window then
    window:SetFrameStrata(back and "MEDIUM" or "DIALOG")
  end
end

local function Settled()
  if sending and sending.confirm then
    StepBack(false)
  end
  sending = nil
  waiter:Hide()
  sendButton:Enable()
end

function SendTab.IsSending()
  return sending ~= nil
end

local function Submit()
  sending.giveUp = GetTime() + ANSWER_WAIT
  SendMail(sending.name, sending.subject, sending.body)
end

waiter:SetScript("OnUpdate", function()
  local now = GetTime()
  if not sending then
    waiter:Hide()
  elseif not sending.giveUp then
    if not MailboxBusy() or now >= sending.sendBy then
      MR.Log("send", "mailbox %s, sending now", MailboxBusy() and "still busy" or "free again")
      Submit()
    end
  elseif now >= sending.giveUp then
    MR.Log("send", "no answer to %s after %ds: mailbox busy %s, asked to confirm %s, %d attachments still here%s",
      sending.name, ANSWER_WAIT, tostring(MailboxBusy()), tostring(sending.confirm == true), UpdateSlots(),
      lastError and (", last error: " .. lastError) or "")
    -- lastRecipient stays: an answer that comes after all is still handled
    if sending.confirm then
      SetStatus(L["Confirm the mail in the game's own window, or press Send again."], true)
    else
      SetStatus(L["The game didn't answer. If your items and gold are still here, press Send again."], true)
    end
    Settled()
  end
end)

local function SetCOD(value)
  cod = value
  codButtons[1]:SetSelected(not cod)
  codButtons[2]:SetSelected(cod)
  if cod then
    codHint:SetText(L["They pay this to take the items. It arrives in your mail."])
    codHint:SetTextColor(unpack(T.spent))
  else
    codHint:SetText(L["Gold sent with the mail."])
    codHint:SetTextColor(unpack(T.muted))
  end
  RefreshSubject() -- a C.O.D. amount isn't a subject
end

local function Send()
  local name = strtrim(toBox:GetText() or "")
  if name == "" then
    SetStatus(L["Who to? Type a name."], true)
    toBox:SetFocus()
    return
  end
  local money = MoneyValue()
  local items = UpdateSlots()
  if cod then
    if C_Mail and C_Mail.IsCODEnabled and not C_Mail.IsCODEnabled() then
      SetStatus(L["C.O.D. isn't available on this account."], true)
      return
    elseif items == 0 then
      SetStatus(L["C.O.D. needs at least one attachment."], true)
      return
    elseif money == 0 then
      SetStatus(L["Type how much they pay to take the items."], true)
      goldBox:SetFocus()
      return
    end
  end
  if money == 0 and items == 0 and strtrim(bodyBox:GetText() or "") == "" then
    SetStatus(L["Nothing to send."], true)
    return
  end
  local subject = strtrim(subjectBox:GetText() or "")
  if subject == "" then
    subject = SubjectFor()
    if subject == "" then
      subject = L["Hi"]
    end
  end
  local postageCost = GetSendMailPrice and GetSendMailPrice() or 0
  if cod then
    if postageCost > GetMoney() then
      SetStatus(L["Not enough gold for the postage."], true)
      return
    end
    SetSendMailMoney(0)
    SetSendMailCOD(money)
    lastCOD = money
  else
    if money + postageCost > GetMoney() then
      SetStatus(L["Not enough gold."], true)
      return
    end
    SetSendMailMoney(money)
    if SetSendMailCOD then
      SetSendMailCOD(0)
    end
    lastCOD = nil
  end
  lastRecipient = name
  MR.Log("send", "to %s: %d attachments, %s %d copper, subject %q", name, items, cod and "C.O.D." or "gold",
    money, subject)
  sendButton:Disable()
  SetStatus(L["Sending..."])
  lastError = nil
  sending = { name = name, subject = subject, body = bodyBox:GetText() or "", sendBy = GetTime() + BUSY_WAIT }
  if MailboxBusy() then
    MR.Log("send", "the mailbox is busy, waiting")
  else
    Submit()
  end
  waiter:Show()
end

-- Build ------------------------------------------------------------------------------------------------

local function Label(parent, text)
  local label = UI.Text(parent, T.font)
  label:SetText(text)
  UI.Color(label, "muted")
  return label
end

function SendTab.Build(page)
  sendPage = page
  local toLabel = Label(page, L["To"])
  toLabel:SetPoint("TOPLEFT", 2, -2)
  toBox = UI.EditBox(page, 250, 24)
  toBox.holder:SetPoint("TOPLEFT", toLabel, "BOTTOMLEFT", -2, -3)
  toBox:SetMaxLetters(48)

  local alts = UI.Button(page, L["Alts"], 80, 20, "alt")
  alts:SetPoint("TOPLEFT", toBox.holder, "BOTTOMLEFT", 0, -4)
  alts:SetScript("OnClick", function(self) OpenPicker(self, "alts") end)
  local guild = UI.Button(page, L["Guild"], 80, 20, "guild")
  guild:SetPoint("LEFT", alts, "RIGHT", 6, 0)
  guild:SetScript("OnClick", function() OpenPicker(alts, "guild") end)
  local last = UI.Button(page, L["Last"], 70, 20)
  last:SetPoint("LEFT", guild, "RIGHT", 6, 0)
  last:SetScript("OnClick", function()
    local recent = MR.Contacts.Recent()[1]
    if recent then
      PickName(recent)
    end
  end)
  last:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(L["Last recipient"], 1, 1, 1)
    GameTooltip:AddLine(MR.Contacts.Recent()[1] or L["None yet"], nil, nil, nil, true)
    GameTooltip:Show()
  end)
  last:HookScript("OnLeave", GameTooltip_Hide)

  local subjectLabel = Label(page, L["Subject"])
  subjectLabel:SetPoint("TOPLEFT", alts, "BOTTOMLEFT", 2, -10)
  subjectBox = UI.EditBox(page, 396, 24)
  subjectBox.holder:SetPoint("TOPLEFT", subjectLabel, "BOTTOMLEFT", -2, -3)
  subjectBox.holder:SetPoint("RIGHT", page, "RIGHT", 0, 0)
  subjectBox:SetMaxLetters(64)

  local bodyLabel = Label(page, L["Message"])
  bodyLabel:SetPoint("TOPLEFT", subjectBox.holder, "BOTTOMLEFT", 2, -8)
  local bodyBack = UI.Panel(page, "inputBack", "inputEdge")
  bodyBack:SetPoint("TOPLEFT", bodyLabel, "BOTTOMLEFT", -2, -3)
  bodyBack:SetPoint("RIGHT", page, "RIGHT", 0, 0)
  bodyBack:SetHeight(90)
  local scroll = CreateFrame("ScrollFrame", nil, bodyBack, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", 6, -6)
  scroll:SetPoint("BOTTOMRIGHT", -26, 6)
  bodyBox = CreateFrame("EditBox", nil, scroll)
  bodyBox:SetMultiLine(true)
  bodyBox:SetAutoFocus(false)
  bodyBox:SetFontObject(ChatFontNormal)
  bodyBox:SetWidth(360)
  bodyBox:SetMaxLetters(500)
  bodyBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  UI.Skin(function() bodyBox:SetTextColor(unpack(T.inputText)) end)
  scroll:SetScrollChild(bodyBox)
  bodyBack:EnableMouse(true)
  bodyBack:SetScript("OnMouseDown", function() bodyBox:SetFocus() end)

  local attachLabel = Label(page, L["Attachments"])
  local attachHint = UI.Color(UI.Text(page, T.font), "faint")
  attachHint:SetPoint("LEFT", attachLabel, "RIGHT", 6, 0)
  attachHint:SetText(L["(right-click items in your bags, Alt+right-click for every stack)"])
  attachLabel:SetPoint("TOPLEFT", bodyBack, "BOTTOMLEFT", 2, -8)
  BuildSlots(page, attachLabel)

  -- Send gold / C.O.D.: the same boxes, either gold sent or what the recipient pays for the attachments
  codButtons = {}
  for i, text in ipairs({ L["Send gold"], L["C.O.D."] }) do
    local button = UI.Button(page, text, 84, 20, "tab")
    if i == 1 then
      button:SetPoint("TOPLEFT", attachLabel, "BOTTOMLEFT", -2, -(6 + 2 * (SLOT_SIZE + 4) + 4))
    else
      button:SetPoint("LEFT", codButtons[1], "RIGHT", 4, 0)
    end
    button:SetScript("OnClick", function() SetCOD(i == 2) end)
    codButtons[i] = button
  end
  goldBox = MoneyBox(page, 90, "g", "coinGold")
  goldBox.holder:SetPoint("TOPLEFT", codButtons[1], "BOTTOMLEFT", 0, -5)
  silverBox = MoneyBox(page, 46, "s", "coinSilver")
  silverBox.holder:SetPoint("LEFT", goldBox.holder, "RIGHT", 4, 0)
  copperBox = MoneyBox(page, 46, "c", "coinCopper")
  copperBox.holder:SetPoint("LEFT", silverBox.holder, "RIGHT", 4, 0)

  postage = UI.Text(page, T.font, "RIGHT")
  postage:SetPoint("LEFT", copperBox.holder, "RIGHT", 12, 0)
  UI.Color(postage, "muted")

  codHint = UI.Text(page, T.font)
  codHint:SetPoint("TOPLEFT", goldBox.holder, "BOTTOMLEFT", 2, -5)
  SetCOD(false)
  MR.On("THEME_CHANGED", function()
    SetCOD(cod)
    statusText:SetTextColor(unpack(statusText.bad and T.bad or T.good))
  end)

  sendButton = UI.Button(page, L["Send"], 110, 26, "primary")
  sendButton:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
  sendButton:SetScript("OnClick", Send)
  local clear = UI.Button(page, L["Clear"], 70, 26, "danger")
  clear:SetPoint("RIGHT", sendButton, "LEFT", -6, 0)
  clear:SetScript("OnClick", function()
    Clear()
    toBox:SetText("")
    for i = 1, SLOTS do
      if HasSendMailItem(i) then
        ClickSendMailItemButton(i, true)
      end
    end
    SetStatus("")
  end)
  statusText = UI.Text(page, T.font)
  statusText:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 2, 6)
  statusText:SetPoint("RIGHT", clear, "LEFT", -6, 0)

  BuildSuggest(page)
  BuildPicker(page)

  -- To box: suggestions as you type, arrows to move, Tab/Enter to take one
  toBox:SetScript("OnTextChanged", function(self, userInput)
    if userInput then
      suggest.selected = 1
      ShowSuggest()
    end
  end)
  toBox:HookScript("OnEditFocusGained", function()
    if picker then picker:Hide() end
    suggest.selected = 1
    ShowSuggest()
  end)
  toBox:HookScript("OnEditFocusLost", function()
    -- let a click on a suggestion land first
    C_Timer.After(0.3, HideSuggest)
  end)
  toBox:SetScript("OnArrowPressed", function(_, key)
    if key == "UP" then
      MoveSelection(-1)
    elseif key == "DOWN" then
      MoveSelection(1)
    end
  end)
  local function Accept()
    if suggest:IsShown() and suggest.results and suggest.results[suggest.selected or 1] then
      PickName(suggest.results[suggest.selected or 1].name)
    else
      HideSuggest()
      subjectBox:SetFocus()
    end
  end
  toBox:SetScript("OnTabPressed", Accept)
  toBox:SetScript("OnEnterPressed", Accept)
  subjectBox:SetScript("OnTabPressed", function() bodyBox:SetFocus() end)
  subjectBox:SetScript("OnEnterPressed", function() bodyBox:SetFocus() end)
  for _, box in ipairs({ goldBox, silverBox, copperBox }) do
    box:SetScript("OnTextChanged", RefreshSubject)
  end
  goldBox:SetScript("OnTabPressed", function() silverBox:SetFocus() end)
  silverBox:SetScript("OnTabPressed", function() copperBox:SetFocus() end)
  copperBox:SetScript("OnTabPressed", function() toBox:SetFocus() end)

  local events = CreateFrame("Frame", nil, page)
  events:RegisterEvent("MAIL_SEND_INFO_UPDATE")
  events:RegisterEvent("MAIL_SEND_SUCCESS")
  events:RegisterEvent("MAIL_FAILED")
  events:RegisterEvent("UI_ERROR_MESSAGE")
  pcall(events.RegisterEvent, events, "SECURE_TRANSFER_CONFIRM_SEND_MAIL")
  events:SetScript("OnEvent", function(_, event, _, message)
    if event == "MAIL_SEND_INFO_UPDATE" then
      UpdateSlots()
    elseif event == "UI_ERROR_MESSAGE" then
      if sending and type(message) == "string" then
        lastError = message
        MR.Log("send", "game error: %s", message)
      end
    elseif event == "SECURE_TRANSFER_CONFIRM_SEND_MAIL" then
      if sending then
        MR.Log("send", "the game asks to confirm")
        sending.confirm = true
        sending.giveUp = GetTime() + ANSWER_WAIT * 3 -- its Accept button only works after 3 seconds
        StepBack(true)
        SetStatus(L["Confirm it in the game's own window."])
      end
    elseif event == "MAIL_SEND_SUCCESS" then
      Settled()
      if lastRecipient then
        MR.Contacts.Remember(lastRecipient)
        MR.Log("send", "sent to %s", lastRecipient)
        if lastCOD then
          SetStatus(L["Sent to %s, C.O.D. %s."]:format(lastRecipient, MR.Money(lastCOD)))
        else
          SetStatus(L["Sent to %s."]:format(lastRecipient))
        end
        lastRecipient = nil
      end
      Clear()
      UpdateSlots()
    elseif event == "MAIL_FAILED" and (sending == nil or sending.giveUp) then -- (not one from before ours went out)
      Settled()
      if lastRecipient then
        MR.Log("send", "failed to %s", lastRecipient)
        SetStatus(L["The mail wasn't sent."] .. (lastError and (" " .. lastError) or ""), true)
        lastRecipient = nil
      end
    end
  end)

  page:SetScript("OnShow", function()
    UpdateSlots()
    if not sending then
      SetStatus("")
      sendButton:Enable()
    end
  end)
  page:SetScript("OnHide", function()
    HideSuggest()
    picker:Hide()
  end)
end

MR.On("MAIL_CLOSED", function()
  if toBox then
    Settled()
    lastRecipient = nil
    toBox:SetText("")
    Clear()
    SetCOD(false) -- back to sending gold, so a C.O.D. is never left on by accident
  end
end)
