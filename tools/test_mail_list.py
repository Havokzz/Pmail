"""The rows of the mail list and History: an attached item's name is in its rarity colour. Run by run_tests.py, or on its own.

    python tools/test_mail_list.py
"""
import sys

from game import Game, Tests
from test_combat import TOC, WORLD

# Rows the way UI.List makes them: the first list built is the Collect tab's.
ROWS = WORLD + r"""
AUCTION_EXPIRED_MAIL_SUBJECT = "Auction expired: %s"
ITEM_QUALITY_COLORS = {}
for q, c in pairs({ [0] = { 0.62, 0.62, 0.62 }, { 1, 1, 1 }, { 0.12, 1, 0 }, { 0, 0.44, 0.87 }, { 0.64, 0.21, 0.93 },
  { 1, 0.5, 0 } }) do ITEM_QUALITY_COLORS[q] = { r = c[1], g = c[2], b = c[3] } end
mails = {}
function GetInboxNumItems() return #mails, #mails end
function GetInboxHeaderInfo(i)
  local m = mails[i]
  if m then return 1, 1, "Someone", m.subject, 0, 0, 30, #m, false, false, false, m.player == true, false end
end
function GetInboxItem(i, slot)
  local item = mails[i] and mails[i][slot]
  if item then return item.name, item.id or 2000, 1, item.count or 1, item.quality end
end
function GetInboxItemLink(i, slot)
  local item = mails[i] and mails[i][slot]
  return item and item.link and ("|cff1eff00|Hitem:2000|h[" .. item.link .. "]|h|r") or nil
end
function Rows(list)
  mails = list
  OpenMailbox()
  local out = {}
  for i, mail in ipairs(ADDON.Inbox.mails) do
    local row = CreateFrame("Button")
    row.GetElementDataIndex = function() return i end
    INITIALIZERS[1](row, mail)
    out[i] = row.subject:GetText()
  end
  return unpack(out)
end
-- History rows: lines as they're saved, "time kind money spent items sender subject"
function HistoryRows(list)
  ITEMS = { [2000] = { "Scaled Leather Bracers", 2, "INVTYPE_WRIST" }, [2589] = { "Linen Cloth", 1, "" },
    [14047] = { "Runecloth", 4, "" } }
  C_Item.GetItemInfo = function(id)
    local i = ITEMS[id]
    if i then return i[1], "link", i[2], 1, 1, "", "", 20, i[3] end
  end
  local saved = {}
  for i, line in ipairs(list) do saved[i] = table.concat(line, "\t") end
  for key in pairs(PmailDB.history) do PmailDB.history[key] = saved end
  local out = {}
  for i, entry in ipairs(ADDON.History.Entries()) do -- newest first: the last line comes back first
    local row = CreateFrame("Button")
    row.GetElementDataIndex = function() return i end
    HISTORY(row, entry)
    out[#list - i + 1] = row.subject:GetText()
  end
  return unpack(out)
end
function Is(got, want) assert(got == want, "\n  got  " .. tostring(got) .. "\n  want " .. want) end
"""
tests = Tests()


def lua(code):
    game = Game("Pmail", TOC, absent=["PmailDB", "VendorSniperDB", "BugGrabber"], setup=ROWS).start()
    game.lua.execute(code)
    assert not game.errors(), "\n".join(game.errors())


@tests.case("gear from a player, with a random suffix")
def suffix():
    lua("""Is(Rows({ { subject = "Scaled Leather Bracers of Defense", player = true,
      { name = "Scaled Leather Bracers", link = "Scaled Leather Bracers of Defense", quality = 2 } } }),
      "|cff1eff00Scaled Leather Bracers of Defense|r")""")


@tests.case("auction mail: only the item's name is coloured, not a stack's count")
def auction():
    lua("""local won, expired = Rows({
      { subject = "Auction won: Silk Cloth (20)", { name = "Silk Cloth", count = 20, quality = 1 } },
      { subject = "Auction expired: Gloves of the Bear", { name = "Gloves", quality = 3 } } })
      Is(won, "Auction won: |cffffffffSilk Cloth|r (20)")
      Is(expired, "Auction expired: |cff0070ddGloves of the Bear|r")""")


@tests.case("several items: the one the subject names")
def several():
    lua("""Is(Rows({ { subject = "Runecloth (200)", player = true, { name = "Linen Cloth", quality = 1 },
      { name = "Runecloth", quality = 4 } } }), "|cffa335edRunecloth|r (200)")""")


@tests.case("nothing to colour: no item, a subject that doesn't name it, a rarity that isn't known")
def plain():
    lua("""local a, b, c, d = Rows({ { subject = "hello", player = true },
      { subject = "for you", player = true, { name = "Sword", quality = 2 } },
      { subject = "Sword", player = true, { name = "Sword" } }, { subject = "Sword", player = true, { quality = -1 } } })
      Is(a, "hello"); Is(b, "for you"); Is(c, "Sword"); Is(d, "Sword")""")


@tests.case("a name with symbols in it")
def symbols():
    lua("""Is(Rows({ { subject = "Arcanite Reaper (+5%)", player = true, { name = "Arcanite Reaper (+5%)", quality = 4 } } }),
      "|cffa335edArcanite Reaper (+5%)|r")""")


HISTORY = """OpenMailbox()
  for _, fn in ipairs(INITIALIZERS) do -- History's list is the one whose rows say when
    local row = CreateFrame("Button"); row.GetElementDataIndex = function() return 1 end
    pcall(fn, row, { t = 0, kind = "other", subject = "x", sender = "y", items = {}, money = 0 })
    if row.when then HISTORY = fn end
  end
  assert(HISTORY, "no History list")
"""


@tests.case("History: a suffix it has to work out, a stack, and an auction win")
def history():
    lua(HISTORY + """local gear, stack, won, plain = HistoryRows({
      { 1, "player", 0, "", "2000:1", "Someone", "Scaled Leather Bracers of Defense" },
      { 2, "player", 0, "", "2589:1,14047:20", "Someone", "Runecloth (20)" },
      { 3, "won", 0, 300, "2000:1", "Auction House", "Auction won: Scaled Leather Bracers of the Bear" },
      { 4, "player", 0, "", "2000:1", "Someone", "for you" } })
      Is(gear, "|cff1eff00Scaled Leather Bracers of Defense|r"); Is(stack, "|cffa335edRunecloth|r (20)")
      Is(won, "Auction won: |cff1eff00Scaled Leather Bracers of the Bear|r"); Is(plain, "for you")""")


@tests.case("History: an item the game hasn't loaded yet stays plain")
def not_loaded():
    lua(HISTORY + """Is(HistoryRows({ { 1, "player", 0, "", "99999:1", "Someone", "Odd Sword" } }), "Odd Sword")""")


def contrast(a, b):
    def light(c):
        r, g, b_ = (x / 12.92 if x <= 0.03928 else ((x + 0.055) / 1.055) ** 2.4 for x in c)
        return 0.2126 * r + 0.7152 * g + 0.0722 * b_
    high, low = sorted((light(a), light(b)), reverse=True)
    return (high + 0.05) / (low + 0.05)


@tests.case("the light theme has its own colours, dark enough for parchment")
def light():
    game = Game("Pmail", TOC, absent=["PmailDB", "VendorSniperDB", "BugGrabber"], setup=ROWS).start()
    game.lua.execute("""ADDON.UI.SetTheme("light")
      Is(Rows({ { subject = "Silk Cloth", player = true, { name = "Silk Cloth", quality = 1 } } }),
        "|cff211c16Silk Cloth|r")""")
    themes = game.lua.globals().ADDON.Themes
    panel = list(themes.light.panel.values())[:3]
    for quality in range(6):
        ratio = contrast(list(themes.light.quality[quality].values()), panel)
        assert ratio >= 4.5, f"rarity {quality}: contrast {ratio:.1f}"


if __name__ == "__main__":
    sys.exit(1 if tests.run() else 0)
