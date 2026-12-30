local _, MR = ...
local L = MR.L

-- The History tab: every mail Pmail emptied (History.lua), newest first, with a search box that matches
-- item names, subjects and senders, and totals for what's shown.

MR.HistoryTab = {}
local HistoryTab = MR.HistoryTab
local UI, T = MR.UI, MR.Theme

local ROW_HEIGHT = 34
local COIN_ICON = 133784 -- Interface\Icons\INV_Misc_Coin_01

local list, search, totalCount, totalMoney, empty

local function Matches(entry, text)
  if text == "" then
    return true
  end
  local function Has(value)
    return value and tostring(value):lower():find(text, 1, true) ~= nil
  end
  if Has(entry.subject) or Has(entry.sender) then
    return true
  end
  for _, item in ipairs(entry.items or {}) do
    if Has(item.name) then
      return true
    end
  end
  return false
end

local function ItemIcon(itemID)
  if not itemID then
    return nil
  end
  if C_Item.GetItemIconByID then
    return C_Item.GetItemIconByID(itemID)
  end
  return select(5, C_Item.GetItemInfoInstant(itemID))
end

-- Rows ---------------------------------------------------------------------------------------------------

local function CreateRow(row)
  row.kindBar = row:CreateTexture(nil, "ARTWORK")
  row.kindBar:SetPoint("TOPLEFT", 1, -3)
  row.kindBar:SetPoint("BOTTOMLEFT", 1, 3)
  row.kindBar:SetWidth(3)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(26, 26)
  row.icon:SetPoint("LEFT", 8, 0)
  row.count = UI.Text(row, "NumberFontNormalSmall", "RIGHT")
  row.count:SetPoint("BOTTOMRIGHT", row.icon, "BOTTOMRIGHT", 1, 0)
  row.subject = UI.Text(row, T.font)
  row.subject:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 6, -1)
  row.subject:SetPoint("RIGHT", -110, 0)
  row.subject:SetWordWrap(false)
  row.when = UI.Text(row, T.font)
  row.when:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 6, 1)
  row.when:SetPoint("RIGHT", -110, 0)
  row.when:SetWordWrap(false)
  row.value = UI.Text(row, T.font, "RIGHT")
  row.value:SetPoint("TOPRIGHT", -6, -4)
  row.extra = UI.Text(row, T.font, "RIGHT")
  row.extra:SetPoint("BOTTOMRIGHT", -6, 4)

  row:SetScript("OnEnter", function(self)
    local entry = self.entry
    if not entry then
      return
    end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    -- One item: the game's tooltip for it (from the item's ID, so without a random suffix or enchant the
    -- mail's copy may have had), then the mail's details. Several items are listed by name.
    local only = entry.items and #entry.items == 1 and entry.items[1]
    local single = only and only.itemID and GameTooltip.SetItemByID
    if single then
      GameTooltip:SetItemByID(only.itemID)
      GameTooltip:AddLine(" ")
    else
      GameTooltip:SetText(" ") -- room for the badge
    end
    GameTooltip:AddLine(entry.subject ~= "" and entry.subject or entry.sender or "?", 1, 1, 1)
    GameTooltip:AddLine(("%s, %s"):format(tostring(entry.sender), date(L["%d %b %Y %H:%M"], entry.t)), 0.62, 0.66, 0.74)
    if (entry.money or 0) > 0 then
      GameTooltip:AddLine(MR.Money(entry.money), 1, 1, 1)
    end
    if entry.spent then
      UI.AddPaid(entry.spent, entry.items)
    end
    for _, item in ipairs(single and {} or entry.items or {}) do
      GameTooltip:AddLine(("%s x%d"):format(item.name or ("item " .. tostring(item.itemID)), item.count or 1),
        UI.TooltipQuality(item.quality))
    end
    GameTooltip:Show()
    MR.CollectTab.ShowBadge(entry.kind, single)
  end)
  row:SetScript("OnLeave", GameTooltip_Hide)
end

local function InitRow(row, entry)
  row.entry = entry
  local kindColor = T.kinds[entry.kind] or T.kinds.other
  row.kindBar:SetColorTexture(kindColor[1], kindColor[2], kindColor[3], 0.9)
  local first = entry.items and entry.items[1]
  row.icon:SetTexture(first and ItemIcon(first.itemID) or ((entry.money or 0) > 0 and COIN_ICON) or 134400)
  row.count:SetText(first and (first.count or 1) > 1 and first.count or "")
  local subject = UI.Subject(entry)
  row.subject:SetText(subject ~= "" and subject or tostring(entry.sender))
  row.subject:SetTextColor(unpack(T.text))
  row.when:SetText(("%s  %s"):format(date(L["%d %b %H:%M"], entry.t), tostring(entry.sender)))
  row.when:SetTextColor(unpack(T.muted))

  local value = ""
  if (entry.money or 0) > 0 then
    value = UI.MoneyIn(entry.money)
  elseif entry.spent then
    value = UI.MoneyOut(entry.spent)
  end
  row.value:SetText(value)
  row.value:SetTextColor(unpack(T.text))
  local items = entry.items and #entry.items or 0
  row.extra:SetText(items > 1 and L["%d items"]:format(items) or "")
  row.extra:SetTextColor(unpack(T.muted))
end

-- Refresh ------------------------------------------------------------------------------------------------

local function Refresh()
  if not list then
    return
  end
  local text = (search:GetText() or ""):lower():match("^%s*(.-)%s*$")
  local shown, sales, spent = {}, 0, 0
  for _, entry in ipairs(MR.History.Entries()) do
    if Matches(entry, text) then
      shown[#shown + 1] = entry
      if entry.kind == "sale" then
        sales = sales + (entry.money or 0)
      end
      spent = spent + (entry.spent or 0)
    end
  end
  list:SetItems(shown)
  totalCount:SetText(L["%d mail%s"]:format(#shown, #shown == 1 and "" or "s"))
  totalMoney:SetText(L["%ssales|r %s   %sspent|r %s"]:format(UI.Hex("muted"), MR.Money(sales), UI.Hex("muted"),
    MR.Money(spent)))
  if #shown == 0 then
    empty:SetText(text ~= "" and L["Nothing matches."] or L["Mail you empty with Pmail shows up here."])
    empty:Show()
  else
    empty:Hide()
  end
end

function HistoryTab.Build(page)
  search = UI.EditBox(page, 180, 22) -- leaves room on the right for the totals
  search.holder:SetPoint("TOPLEFT", 0, 0)
  search:SetMaxLetters(40)
  local placeholder = UI.Color(UI.Text(search, T.font), "faint")
  placeholder:SetPoint("LEFT", 0, 0)
  placeholder:SetText(L["Search items or senders"])
  search:SetScript("OnTextChanged", function(self)
    placeholder:SetShown((self:GetText() or "") == "")
    Refresh()
  end)
  search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

  -- Totals to the right of the search box, on two lines of their own: the mail count, then sales and
  -- spent. As one line they wrapped wherever they ran out of room, into the list (2026-12-09).
  totalCount = UI.Color(UI.Text(page, T.font, "RIGHT"), "text")
  totalCount:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, -1)
  totalCount:SetPoint("LEFT", search.holder, "RIGHT", 8, 0)
  totalCount:SetWordWrap(false)
  totalMoney = UI.Color(UI.Text(page, T.font, "RIGHT"), "text")
  totalMoney:SetPoint("TOPRIGHT", totalCount, "BOTTOMRIGHT", 0, -2)
  totalMoney:SetPoint("LEFT", search.holder, "RIGHT", 8, 0)
  totalMoney:SetWordWrap(false)

  local listBack = UI.Panel(page)
  listBack:SetPoint("TOPLEFT", search.holder, "BOTTOMLEFT", 0, -10)
  listBack:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
  list = UI.List(listBack, ROW_HEIGHT, CreateRow, InitRow, function(box)
    box:SetPoint("TOPLEFT", listBack, "TOPLEFT", 2, -2)
    box:SetPoint("BOTTOMRIGHT", listBack, "BOTTOMRIGHT", -16, 2)
  end)

  empty = UI.Color(UI.Text(listBack, T.font, "CENTER"), "muted")
  empty:SetPoint("CENTER")

  MR.On("HISTORY_CHANGED", function()
    if page:IsVisible() then
      Refresh()
    end
  end)
  MR.On("THEME_CHANGED", Refresh)
  MR.On("HISTORY_NAMES", function() -- item names arriving from the item cache
    if page:IsVisible() then
      Refresh()
    end
  end)
  page:SetScript("OnShow", Refresh)
end
