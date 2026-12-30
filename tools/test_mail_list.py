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
  if m then return 1, 1, "Someone", m.subject, 0, 0, 30 - i / 100, #m, false, false, false, m.player == true, false end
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


@tests.case("nothing to colour: no item, or a rarity that isn't known")
def plain():
    lua("""local a, b, c = Rows({ { subject = "hello", player = true },
      { subject = "Sword", player = true, { name = "Sword" } }, { subject = "Sword", player = true, { quality = -1 } } })
      Is(a, "hello"); Is(b, "Sword"); Is(c, "Sword")""")


UNNAMED = """
  local GREY = ADDON.UI.Hex("muted")
  local list = {
    { subject = "for you", player = true, { name = "Scaled Leather Bracers",
      link = "Scaled Leather Bracers of Defense", quality = 2 } },
    { subject = "防御之缀鳞皮护腕", player = true, { name = "Scaled Leather Bracers",
      link = "Scaled Leather Bracers of Defense", quality = 2 } },
    { subject = "", player = true, { id = 14047, name = "Runecloth", link = "Runecloth", quality = 4 } } }
  local a, b, c = show(list)
  Is(a, "|cff1eff00Scaled Leather Bracers of Defense|r  " .. GREY .. "for you|r")
  Is(b, "|cff1eff00Scaled Leather Bracers of Defense|r  " .. GREY .. "防御之缀鳞皮护腕|r")
  Is(c, "|cffa335edRunecloth|r")
"""


@tests.case("a subject in another language, or none: the item's name in yours comes first")
def unnamed():
    lua("local show = Rows " + UNNAMED)


@tests.case("the same in History, suffix included")
def unnamed_history():
    lua(HISTORY + RECORD + "local show = Record " + UNNAMED)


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
      Is(won, "Auction won: |cff1eff00Scaled Leather Bracers of the Bear|r")
      -- saved by 1.4.0 or older: only the plain name is known
      Is(plain, "|cff1eff00Scaled Leather Bracers|r  " .. ADDON.UI.Hex("muted") .. "for you|r")""")


RECORD = """
-- takes each mail into History, then shows it as a later session would: from the saved lines
function Record(list)
  mails = list; OpenMailbox()
  for i, m in ipairs(mails) do
    ADDON.History.Record(ADDON.History.Snapshot(i, m.kind or (m.player and "player" or "other")))
  end
  local lines = {}
  for _, saved in pairs(PmailDB.history) do for i, line in ipairs(saved) do lines[i] = { line } end end
  assert(#lines == #list, "saved " .. #lines)
  return HistoryRows(lines)
end
"""

# language -> its texts for a win and a stack (GlobalStrings, 1.60.1.71619), a bracer's plain and full name, a cloth
LANGUAGES = {
    "enUS": ("Auction won: %s", "%s (%d)", "Scaled Leather Bracers", "Scaled Leather Bracers of Defense", "Runecloth"),
    "zhCN": ("竞拍获胜：%s", "%s (%d)", "缀鳞皮护腕", "防御之缀鳞皮护腕", "符文布"),
    "zhTW": ("競拍獲勝：%s", "%s（%d）", "綴鱗皮護腕", "防禦之綴鱗皮護腕", "符文布"),
    "deDE": ("Auktion gewonnen: %s", "%s (%d)", "Schuppenlederarmschienen", "Schuppenlederarmschienen der Verteidigung",
             "Runenstoff"),
    "ruRU": ("Вы выиграли торги: %s", "%s (%d)", "Наручи", "Наручи защиты", "Руническая ткань"),
}
for language, (won, stack, plain, full, cloth) in LANGUAGES.items():
    @tests.case(f"{language}: the whole name, in the mail list and in History")
    def in_language(won=won, stack=stack, plain=plain, full=full, cloth=cloth):
        many = stack.replace("%s", cloth).replace("%d", "20")
        green, purple = f"|cff1eff00{full}|r", many.replace(cloth, f"|cffa335ed{cloth}|r")
        setup = f'AUCTION_WON_MAIL_SUBJECT, AUCTION_MAIL_ITEM_STACK = "{won}", "{stack}"'
        game = Game("Pmail", TOC, absent=["PmailDB", "VendorSniperDB", "BugGrabber"], setup=ROWS + setup).start()
        game.lua.execute(HISTORY + RECORD + f"""
          local list = {{
            {{ subject = "{full}", player = true, {{ name = "{plain}", link = "{full}", quality = 2 }} }},
            {{ subject = "{won.replace('%s', full)}", kind = "won", {{ name = "{full}", link = "{full}", quality = 2 }} }},
            {{ subject = "{won.replace('%s', many)}", kind = "won",
              {{ id = 14047, name = "{cloth}", link = "{cloth}", count = 20, quality = 4 }} }},
            {{ subject = "x: {many}", player = true, {{ id = 2589, name = "?", quality = 1 }},
              {{ id = 14047, name = "{cloth}", link = "{cloth}", count = 20, quality = 4 }} }} }}
          for name, show in pairs({{ list = Rows, history = Record }}) do
            local a, b, c, d = show(list)
            Is(a, "{green}"); Is(b, "{won.replace('%s', green)}"); Is(c, "{won.replace('%s', purple)}")
            Is(d, "x: {purple}")
          end""")
        assert not game.errors(), "\n".join(game.errors())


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
