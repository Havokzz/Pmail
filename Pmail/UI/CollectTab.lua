local _, MR = ...
local L = MR.L

-- The Collect tab: the totals waiting in the mail, Open All / Stop, and the list of mail.
-- Clicking a mail takes everything in it that fits. Shift+clicking one takes every mail from the top down to it.

MR.CollectTab = {}
local CollectTab = MR.CollectTab
local UI, T = MR.UI, MR.Theme

local ROW_HEIGHT = 34

local stats = {}
local openAll, goldButton, stop, status, list

local KIND_LABELS = {
  sale = L["Sold"], won = L["Won"], outbid = L["Outbid"], expired = L["Expired"], cancelled = L["Cancelled"],
}

local function Muted(text)
  return UI.Hex("muted") .. text .. "|r"
end

local function HasProfiteer()
  return C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("Auctionator_VendorSniper")
end

local function TimeLeft(days)
  if days >= 1 then
    return L["%dd"]:format(math.floor(days))
  end
  local hours = math.floor(days * 24)
  return UI.Hex("bad") .. (hours >= 1 and L["%dh"]:format(hours) or L["%dm"]:format(math.floor(days * 1440))) .. "|r"
end

-- Summary ---------------------------------------------------------------------------------------------

local function StatCell(parent, column, row, label, colorKey)
  local name = UI.Text(parent, T.font)
  name:SetPoint("TOPLEFT", 10 + (column - 1) * 196, -7 - (row - 1) * 27)
  name:SetText(label)
  UI.Color(name, "muted")
  local value = UI.Text(parent, T.fontLarge)
  value:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -1)
  UI.Color(value, colorKey or "text")
  value:SetText("-")
  return { name = name, value = value }
end

local function UpdateSummary()
  local s = MR.Inbox.summary or {}
  local mails = tostring(s.mails or 0)
  if (s.onServer or 0) > 0 then
    mails = mails .. " " .. Muted(L["(+%d waiting)"]:format(s.onServer))
  end
  stats.mail.value:SetText(mails)
  stats.gold.value:SetText(MR.Money(s.money or 0))
  stats.won.value:SetText(L["%d item%s"]:format(s.wonCount or 0, s.wonCount == 1 and "" or "s"))
  local spent = MR.Money(s.wonSpent or 0)
  if (s.wonUnpriced or 0) > 0 then
    spent = spent .. " " .. Muted(L["(+%d unknown)"]:format(s.wonUnpriced))
  end
  stats.spent.value:SetText(spent)
  stats.sales.value:SetText(MR.Money(s.salesMoney or 0))
  if HasProfiteer() then
    stats.last.name:SetText(L["Profiteer flips to vendor"])
    stats.last.value:SetText(L["%d item%s"]:format(s.flips or 0, s.flips == 1 and "" or "s"))
    stats.last.value:SetTextColor(unpack(T.good))
  else
    stats.last.name:SetText(L["Outbid refunds"])
    stats.last.value:SetText(MR.Money(s.refundMoney or 0))
    stats.last.value:SetTextColor(unpack("money"))
  end
end

-- Tooltip badge ---------------------------------------------------------------------------------------
-- A coloured box at the top of a mail's tooltip naming its kind, in the same colour as the row's stripe.

local BADGE_TEXT = {
  sale = L["SOLD"], won = L["WON"], outbid = L["OUTBID"], expired = L["EXPIRED"], cancelled = L["CANCELLED"],
  player = L["FROM A PLAYER"], other = L["SYSTEM"],
}

local badge
-- `above`: sit on top of the tooltip instead of inside it, for an item tooltip whose first line is the
-- item's name.
local function ShowBadge(kind, above)
  if not badge then
    badge = CreateFrame("Frame", nil, GameTooltip)
    badge:SetHeight(16)
    badge.back = badge:CreateTexture(nil, "ARTWORK")
    badge.back:SetAllPoints()
    badge.text = badge:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    badge.text:SetPoint("CENTER", 0, 0)
    badge.text:SetTextColor(1, 1, 1)
    badge.text:SetShadowColor(0, 0, 0, 1)
    badge.text:SetShadowOffset(1, -1)
    -- any other tooltip using GameTooltip gets no badge
    GameTooltip:HookScript("OnHide", function() badge:Hide() end)
    if GameTooltip.HasScript and GameTooltip:HasScript("OnTooltipCleared") then
      GameTooltip:HookScript("OnTooltipCleared", function() badge:Hide() end)
    end
  end
  local color = T.kinds[kind] or T.kinds.other
  -- a darker shade of the stripe colour, so white text reads on it
  badge.back:SetColorTexture(color[1] * 0.6, color[2] * 0.6, color[3] * 0.6, 0.95)
  badge.text:SetText(BADGE_TEXT[kind] or BADGE_TEXT.other)
  badge:SetWidth(badge.text:GetStringWidth() + 14)
  badge:ClearAllPoints()
  if above then
    badge:SetPoint("BOTTOMLEFT", GameTooltip, "TOPLEFT", 4, 2)
  else
    badge:SetPoint("TOPLEFT", GameTooltip, "TOPLEFT", 10, -9)
  end
  badge:SetFrameLevel(GameTooltip:GetFrameLevel() + 5)
  badge:Show()
end

CollectTab.ShowBadge = ShowBadge -- the History tab's tooltips use it too

-- Mail list -------------------------------------------------------------------------------------------

local function CreateRow(row)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(26, 26)
  row.icon:SetPoint("LEFT", 8, 0)
  row.kindBar = row:CreateTexture(nil, "ARTWORK")
  row.kindBar:SetPoint("TOPLEFT", 1, -3)
  row.kindBar:SetPoint("BOTTOMLEFT", 1, 3)
  row.kindBar:SetWidth(3)
  row.count = UI.Text(row, "NumberFontNormalSmall", "RIGHT")
  row.count:SetPoint("BOTTOMRIGHT", row.icon, "BOTTOMRIGHT", 1, 0)
  row.sender = UI.Text(row, T.font)
  row.sender:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 6, -1)
  row.sender:SetPoint("RIGHT", -120, 0)
  row.sender:SetWordWrap(false)
  row.subject = UI.Text(row, T.font)
  row.subject:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 6, 1)
  row.subject:SetPoint("RIGHT", -120, 0)
  row.subject:SetWordWrap(false)
  row.value = UI.Text(row, T.font, "RIGHT")
  row.value:SetPoint("TOPRIGHT", -6, -4)
  row.left = UI.Text(row, T.font, "RIGHT")
  row.left:SetPoint("BOTTOMRIGHT", -6, 4)

  row:RegisterForClicks("LeftButtonUp")
  row:SetScript("OnClick", function(self)
    local mail = self.mail
    if not mail then
      return
    end
    if IsShiftKeyDown() then
      MR.Collector.TakeUpTo(mail.index)
      return
    end
    if mail.isGM or mail.cod > 0 then
      MR.Print(L["C.O.D. and GM mail has to be opened in the game's mailbox (the Blizzard button)."])
      return
    end
    MR.Collector.TakeMail(mail.index)
  end)
  row:SetScript("OnEnter", function(self)
    local mail = self.mail
    if not mail then
      return
    end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    -- A mail with one item shows the game's own tooltip for it (stats, armour, level for gear), with the
    -- mail's details under it. Several items are listed by name.
    local single = #mail.items == 1 and mail.items[1].slot and GameTooltip.SetInboxItem
    if single then
      GameTooltip:SetInboxItem(mail.index, mail.items[1].slot)
      GameTooltip:AddLine(" ")
    else
      GameTooltip:SetText(" ") -- room for the badge
    end
    GameTooltip:AddLine(mail.subject ~= "" and mail.subject or mail.sender, 1, 1, 1)
    GameTooltip:AddLine(mail.sender, 0.62, 0.66, 0.74) -- the game's tooltip stays dark in both themes
    if mail.money > 0 then
      GameTooltip:AddLine(MR.Money(mail.money), 1, 1, 1)
    end
    if mail.spent then
      UI.AddPaid(mail.spent, mail.items)
    end
    for _, item in ipairs(single and {} or mail.items) do
      GameTooltip:AddLine(("%s x%d"):format(item.name or "?", item.count), UI.TooltipQuality(item.quality))
    end
    if mail.flip then
      GameTooltip:AddLine(L["Bought by Profiteer to sell to a vendor"], 0.3, 1, 0.3)
    end
    GameTooltip:AddLine(" ")
    if mail.isGM or mail.cod > 0 then
      GameTooltip:AddLine(L["C.O.D. %s: open it in the game's mailbox."]:format(MR.Money(mail.cod)), 1, 0.35, 0.35,
        true)
    else
      GameTooltip:AddLine(L["Click to take everything in this mail."], 0.6, 0.6, 0.6)
    end
    local upTo = L["Shift+click to take all mail from the top down to this one."]
    if MR.Setting("ahOnly") then
      upTo = L["Shift+click to take all auction house mail from the top down to here."]
    end
    GameTooltip:AddLine(upTo, 0.6, 0.6, 0.6)
    GameTooltip:Show()
    ShowBadge(mail.kind, single)
  end)
  row:SetScript("OnLeave", GameTooltip_Hide)
end

local function InitRow(row, mail)
  row.mail = mail
  row.sender:SetTextColor(unpack(T.text))
  row.subject:SetTextColor(unpack(T.muted))
  row.value:SetTextColor(unpack(T.text))
  row.left:SetTextColor(unpack(T.text))
  local kindColor = T.kinds[mail.kind] or T.kinds.other
  row.kindBar:SetColorTexture(kindColor[1], kindColor[2], kindColor[3], 0.9)
  local first = mail.items[1]
  row.icon:SetTexture(first and first.texture or mail.icon or 134400)
  row.icon:SetDesaturated(mail.wasRead and mail.money == 0 and #mail.items == 0)
  row.count:SetText(first and first.count > 1 and first.count or "")

  local sender = mail.sender
  if mail.flip then
    sender = sender .. " " .. UI.Hex("good") .. L["(flip)"] .. "|r"
  end
  row.sender:SetText(sender)
  row.subject:SetText(UI.Subject(mail))

  local value = ""
  if mail.cod > 0 then
    value = UI.Hex("bad") .. L["COD"] .. "|r " .. MR.Money(mail.cod)
  elseif mail.money > 0 then
    value = UI.MoneyIn(mail.money)
  elseif mail.spent then
    value = UI.MoneyOut(mail.spent)
  elseif #mail.items > 1 then
    value = L["%d items"]:format(#mail.items)
  elseif KIND_LABELS[mail.kind] then
    value = Muted(KIND_LABELS[mail.kind])
  end
  row.value:SetText(value)
  row.left:SetText(TimeLeft(mail.daysLeft))
end

local function UpdateList()
  local items = {}
  for index = 1, #MR.Inbox.mails do
    local mail = MR.Inbox.mails[index]
    -- an emptied auction mail is on its way out (the server or Open All deletes it): not listed
    local emptied = mail.money == 0 and #mail.items == 0 and MR.Inbox.IsAuctionKind(mail.kind)
    if not emptied then
      items[#items + 1] = mail
    end
  end
  list:SetItems(items)
end

-- Buttons ---------------------------------------------------------------------------------------------

local function UpdateButtons()
  local running = MR.Collector.IsRunning()
  openAll:SetEnabled(not running and MR.mailOpen == true)
  goldButton:SetEnabled(not running and MR.mailOpen == true)
  stop:SetEnabled(running)
end

function CollectTab.Build(page)
  local summary = UI.Panel(page)
  summary:SetPoint("TOPLEFT")
  summary:SetPoint("TOPRIGHT")
  summary:SetHeight(88)
  stats.mail = StatCell(summary, 1, 1, L["Mail"], "count")
  stats.gold = StatCell(summary, 2, 1, L["Gold in mail"], "money")
  stats.won = StatCell(summary, 1, 2, L["Won from the auction house"], "count")
  stats.spent = StatCell(summary, 2, 2, L["Total spent"], "spent")
  stats.sales = StatCell(summary, 1, 3, L["Gold from sales"], "sales")
  stats.last = StatCell(summary, 2, 3, L["Outbid refunds"], "money")

  openAll = UI.Button(page, L["Open All"], 100, 26, "primary")
  openAll:SetPoint("TOPLEFT", summary, "BOTTOMLEFT", 0, -8)
  openAll:SetScript("OnClick", function() MR.Collector.Start() end)

  -- the gold only: items stay in the mail
  goldButton = UI.Button(page, L["Gold only"], 84, 26, "gold")
  goldButton:SetPoint("LEFT", openAll, "RIGHT", 6, 0)
  goldButton:SetScript("OnClick", function() MR.Collector.Start(true) end)
  goldButton:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText(L["Collect gold only"], 1, 1, 1)
    GameTooltip:AddLine(L["Takes the gold from sales, outbid refunds and players. Items stay in the mail."], nil,
      nil, nil, true)
    GameTooltip:Show()
  end)
  goldButton:HookScript("OnLeave", GameTooltip_Hide)

  stop = UI.Button(page, L["Stop"], 60, 26, "danger")
  stop:SetPoint("LEFT", goldButton, "RIGHT", 6, 0)
  stop:SetScript("OnClick", function() MR.Collector.Stop("stopped") end)

  local ahOnly = UI.CheckBox(page, L["AH mail only"],
    L["Open All skips mail from players and only takes auction house mail."], L["Auction house mail only"])
  ahOnly:SetPoint("LEFT", stop, "RIGHT", 10, 0)
  ahOnly:SetChecked(MR.Setting("ahOnly"))
  ahOnly:SetScript("OnClick", function(self) MR.SetSetting("ahOnly", self:GetChecked()) end)
  MR.On("SETTING_CHANGED", function(key, value)
    if key == "ahOnly" then
      ahOnly:SetChecked(value)
    end
  end)

  status = UI.Text(page, T.font)
  status:SetPoint("TOPLEFT", openAll, "BOTTOMLEFT", 0, -8)
  status:SetPoint("RIGHT", page, "RIGHT", 0, 0)
  UI.Color(status, "status")

  local listBack = UI.Panel(page)
  listBack:SetPoint("TOPLEFT", status, "BOTTOMLEFT", 0, -6)
  listBack:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
  list = UI.List(listBack, ROW_HEIGHT, CreateRow, InitRow, function(box)
    box:SetPoint("TOPLEFT", listBack, "TOPLEFT", 2, -2)
    box:SetPoint("BOTTOMRIGHT", listBack, "BOTTOMRIGHT", -16, 2)
  end)
  CollectTab.list = list

  local empty = UI.Text(listBack, T.font, "CENTER")
  empty:SetPoint("CENTER")
  UI.Color(empty, "muted")
  empty:SetText(L["No mail."])

  MR.On("INBOX_CHANGED", function()
    UpdateSummary()
    UpdateList()
    empty:SetShown(#MR.Inbox.mails == 0)
  end)
  MR.On("COLLECT_STATUS", function(text) status:SetText(text) end)
  MR.On("THEME_CHANGED", function()
    UpdateSummary()
    UpdateList()
  end)
  MR.On("COLLECT_STARTED", UpdateButtons)
  MR.On("COLLECT_STOPPED", UpdateButtons)
  MR.On("MAIL_OPENED", UpdateButtons)

  page:SetScript("OnShow", function()
    UpdateSummary()
    UpdateList()
    UpdateButtons()
    status:SetText(MR.Collector.status or "")
    empty:SetShown(#MR.Inbox.mails == 0)
  end)
end
