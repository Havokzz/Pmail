local _, MR = ...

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
    return "|cff66ccff"
  elseif source == "Guild" then
    return "|cff40ff40"
  elseif source == "Friend" then
    return "|cffffcc66"
  end
  return "|cff999999"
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
      row.source:SetText(SourceColor(entry.source) .. entry.source .. "|r")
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
  suggest = UI.Panel(parent, T.background, T.accent and { T.accent[1], T.accent[2], T.accent[3], 0.6 })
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
    row.selected:SetColorTexture(unpack(T.rowSelected))
    local hover = row:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(unpack(T.rowHover))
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
  picker = UI.Panel(parent, T.background, T.edge)
  picker:SetFrameStrata("FULLSCREEN_DIALOG") -- above the window and its boxes
  picker:SetSize(220, 260)
  picker:EnableMouse(true)
  picker.title = UI.Text(picker, T.fontLarge)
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
      row.info:SetText(entry.online and "|cff40ff40online|r" or "")
    else
      row.info:SetText(entry.level and ("|cff999999%d|r"):format(entry.level) or "")
    end
  end, function(box)
    box:SetPoint("TOPLEFT", 4, -30)
    box:SetPoint("BOTTOMRIGHT", -18, 6)
  end)
  picker.list = list
  picker.empty = UI.Text(picker, T.font, "CENTER")
  picker.empty:SetPoint("TOPLEFT", 12, -40)
  picker.empty:SetPoint("RIGHT", -12, 0)
  picker.empty:SetTextColor(unpack(T.muted))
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
    picker.title:SetText("Your characters")
    entries = MR.Contacts.Alts()
    picker.empty:SetText("No other characters yet. Each one is added when it logs in with Pmail on.")
  else
    picker.title:SetText("Guild")
    MR.Contacts.RequestRoster()
    entries = MR.Contacts.Guild()
    picker.empty:SetText(IsInGuild() and "Loading the guild list..." or "You're not in a guild.")
  end
  picker.list:SetItems(entries)
  picker.empty:SetShown(#entries == 0)
  picker:ClearAllPoints()
  picker:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
  picker:Show()
end

-- Money ------------------------------------------------------------------------------------------------

local function MoneyBox(parent, width, label, color)
  local box = UI.EditBox(parent, width, 22)
  box:SetNumeric(true)
  box:SetMaxLetters(label == "g" and 7 or 2)
  box:SetJustifyH("RIGHT")
  box:SetTextInsets(0, 12, 0, 0)
  local coin = UI.Text(box.holder, T.font)
  coin:SetPoint("RIGHT", -4, 0)
  coin:SetText(color .. label .. "|r")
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
  if g > 0 then parts[#parts + 1] = g .. "g" end
  if s > 0 then parts[#parts + 1] = s .. "s" end
  if c > 0 then parts[#parts + 1] = c .. "c" end
  return table.concat(parts, " ")
end

local function SubjectFor()
  for i = 1, SLOTS do
    if HasSendMailItem and HasSendMailItem(i) then
      local name = GetSendMailItem(i)
      if name then
        return name
      end
    end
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
  postage:SetText(("Postage: %s"):format(MR.Money(price)))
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
      if button == "RightButton" and HasSendMailItem(i) then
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
        GameTooltip:AddLine("Right-click to take it off.", 0.6, 0.6, 0.6)
        GameTooltip:Show()
      else
        GameTooltip:SetText("Attachment", 1, 1, 1)
        GameTooltip:AddLine("Right-click an item in your bags, or drop one here.", nil, nil, nil, true)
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
  statusText:SetTextColor(unpack(bad and T.bad or T.good))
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

local function SetCOD(value)
  cod = value
  codButtons[1]:SetSelected(not cod)
  codButtons[2]:SetSelected(cod)
  if cod then
    codHint:SetText("They pay this to take the items. It arrives in your mail.")
    codHint:SetTextColor(unpack(T.spent))
  else
    codHint:SetText("Gold sent with the mail.")
    codHint:SetTextColor(unpack(T.muted))
  end
  RefreshSubject() -- a C.O.D. amount isn't a subject
end

local function Send()
  local name = strtrim(toBox:GetText() or "")
  if name == "" then
    SetStatus("Who to? Type a name.", true)
    toBox:SetFocus()
    return
  end
  local money = MoneyValue()
  local items = UpdateSlots()
  if cod then
    if C_Mail and C_Mail.IsCODEnabled and not C_Mail.IsCODEnabled() then
      SetStatus("C.O.D. isn't available on this account.", true)
      return
    elseif items == 0 then
      SetStatus("C.O.D. needs at least one attachment.", true)
      return
    elseif money == 0 then
      SetStatus("Type how much they pay to take the items.", true)
      goldBox:SetFocus()
      return
    end
  end
  if money == 0 and items == 0 and strtrim(bodyBox:GetText() or "") == "" then
    SetStatus("Nothing to send.", true)
    return
  end
  local subject = strtrim(subjectBox:GetText() or "")
  if subject == "" then
    subject = SubjectFor()
    if subject == "" then
      subject = "Hi"
    end
  end
  local postageCost = GetSendMailPrice and GetSendMailPrice() or 0
  if cod then
    if postageCost > GetMoney() then
      SetStatus("Not enough gold for the postage.", true)
      return
    end
    SetSendMailMoney(0)
    SetSendMailCOD(money)
    lastCOD = money
  else
    if money + postageCost > GetMoney() then
      SetStatus("Not enough gold.", true)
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
  SetStatus("Sending...")
  SendMail(name, subject, bodyBox:GetText() or "")
end

-- Build ------------------------------------------------------------------------------------------------

local function Label(parent, text)
  local label = UI.Text(parent, T.font)
  label:SetText(text)
  label:SetTextColor(unpack(T.muted))
  return label
end

function SendTab.Build(page)
  local toLabel = Label(page, "To")
  toLabel:SetPoint("TOPLEFT", 2, -2)
  toBox = UI.EditBox(page, 250, 24)
  toBox.holder:SetPoint("TOPLEFT", toLabel, "BOTTOMLEFT", -2, -3)
  toBox:SetMaxLetters(48)

  local alts = UI.Button(page, "Alts", 80, 20, "alt")
  alts:SetPoint("TOPLEFT", toBox.holder, "BOTTOMLEFT", 0, -4)
  alts:SetScript("OnClick", function(self) OpenPicker(self, "alts") end)
  local guild = UI.Button(page, "Guild", 80, 20, "guild")
  guild:SetPoint("LEFT", alts, "RIGHT", 6, 0)
  guild:SetScript("OnClick", function() OpenPicker(alts, "guild") end)
  local last = UI.Button(page, "Last", 70, 20)
  last:SetPoint("LEFT", guild, "RIGHT", 6, 0)
  last:SetScript("OnClick", function()
    local recent = MR.Contacts.Recent()[1]
    if recent then
      PickName(recent)
    end
  end)
  last:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Last recipient", 1, 1, 1)
    GameTooltip:AddLine(MR.Contacts.Recent()[1] or "None yet", nil, nil, nil, true)
    GameTooltip:Show()
  end)
  last:HookScript("OnLeave", GameTooltip_Hide)

  local subjectLabel = Label(page, "Subject")
  subjectLabel:SetPoint("TOPLEFT", alts, "BOTTOMLEFT", 2, -10)
  subjectBox = UI.EditBox(page, 396, 24)
  subjectBox.holder:SetPoint("TOPLEFT", subjectLabel, "BOTTOMLEFT", -2, -3)
  subjectBox.holder:SetPoint("RIGHT", page, "RIGHT", 0, 0)
  subjectBox:SetMaxLetters(64)

  local bodyLabel = Label(page, "Message")
  bodyLabel:SetPoint("TOPLEFT", subjectBox.holder, "BOTTOMLEFT", 2, -8)
  local bodyBack = UI.Panel(page, T.inputBack, T.inputEdge)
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
  scroll:SetScrollChild(bodyBox)
  bodyBack:EnableMouse(true)
  bodyBack:SetScript("OnMouseDown", function() bodyBox:SetFocus() end)

  local attachLabel = Label(page, "Attachments  |cff666666(right-click items in your bags)|r")
  attachLabel:SetPoint("TOPLEFT", bodyBack, "BOTTOMLEFT", 2, -8)
  BuildSlots(page, attachLabel)

  -- Send gold / C.O.D.: the same boxes, either gold sent or what the recipient pays for the attachments
  codButtons = {}
  for i, text in ipairs({ "Send gold", "C.O.D." }) do
    local button = UI.Button(page, text, 84, 20, "tab")
    if i == 1 then
      button:SetPoint("TOPLEFT", attachLabel, "BOTTOMLEFT", -2, -(6 + 2 * (SLOT_SIZE + 4) + 4))
    else
      button:SetPoint("LEFT", codButtons[1], "RIGHT", 4, 0)
    end
    button:SetScript("OnClick", function() SetCOD(i == 2) end)
    codButtons[i] = button
  end
  goldBox = MoneyBox(page, 90, "g", "|cffffd700")
  goldBox.holder:SetPoint("TOPLEFT", codButtons[1], "BOTTOMLEFT", 0, -5)
  silverBox = MoneyBox(page, 46, "s", "|cffc7c7cf")
  silverBox.holder:SetPoint("LEFT", goldBox.holder, "RIGHT", 4, 0)
  copperBox = MoneyBox(page, 46, "c", "|cffeda55f")
  copperBox.holder:SetPoint("LEFT", silverBox.holder, "RIGHT", 4, 0)

  postage = UI.Text(page, T.font, "RIGHT")
  postage:SetPoint("LEFT", copperBox.holder, "RIGHT", 12, 0)
  postage:SetTextColor(unpack(T.muted))

  codHint = UI.Text(page, T.font)
  codHint:SetPoint("TOPLEFT", goldBox.holder, "BOTTOMLEFT", 2, -5)
  SetCOD(false)

  sendButton = UI.Button(page, "Send", 110, 26, "primary")
  sendButton:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
  sendButton:SetScript("OnClick", Send)
  local clear = UI.Button(page, "Clear", 70, 26, "danger")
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
  events:SetScript("OnEvent", function(_, event)
    if event == "MAIL_SEND_INFO_UPDATE" then
      UpdateSlots()
    elseif event == "MAIL_SEND_SUCCESS" then
      sendButton:Enable()
      if lastRecipient then
        MR.Contacts.Remember(lastRecipient)
        MR.Log("send", "sent to %s", lastRecipient)
        if lastCOD then
          SetStatus(("Sent to %s, C.O.D. %s."):format(lastRecipient, MR.Money(lastCOD)))
        else
          SetStatus(("Sent to %s."):format(lastRecipient))
        end
        lastRecipient = nil
      end
      Clear()
      UpdateSlots()
    elseif event == "MAIL_FAILED" then
      sendButton:Enable()
      if lastRecipient then
        MR.Log("send", "failed to %s", lastRecipient)
        SetStatus("The mail wasn't sent.", true)
        lastRecipient = nil
      end
    end
  end)

  page:SetScript("OnShow", function()
    UpdateSlots()
    SetStatus("")
    sendButton:Enable()
  end)
  page:SetScript("OnHide", function()
    HideSuggest()
    picker:Hide()
  end)
end

MR.On("MAIL_CLOSED", function()
  if toBox then
    toBox:SetText("")
    Clear()
    SetCOD(false) -- back to sending gold, so a C.O.D. is never left on by accident
  end
end)
