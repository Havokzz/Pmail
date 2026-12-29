"""Pmail in combat: the whole add-on against game.py and combat.py. Run by run_tests.py, or on its own.

    python tools/test_combat.py [path to another copy's Pmail.toc]
"""
import pathlib
import sys

from game import Game, Tests, clean

TOC = pathlib.Path(__file__).resolve().parent.parent / "Pmail" / "Pmail.toc"
if len(sys.argv) > 1 and sys.argv[1].endswith(".toc"):
    TOC = pathlib.Path(sys.argv[1])

# A priest who makes Mooncloth, in a guild, with three mails waiting and a mailbox to open.
WORLD = r"""
MailFrame = CreateFrame("Frame", "MailFrame")
MailFrame:Hide()
mailClosed = 0
function CloseMail() mailClosed = mailClosed + 1 end
function SetSendMailShowing() end
function HasSendMailItem() return false end
function GetSendMailItem() return nil end
function GetSendMailPrice() return 30 end
C_Container.GetContainerNumFreeSlots = function() return 10, 0 end
UNKNOWN = "Unknown"
AUCTION_WON_MAIL_SUBJECT, AUCTION_OUTBID_MAIL_SUBJECT = "Auction won: %s", "Outbid on %s"
function UnitClass() return "Priest", "PRIEST", 5 end
function UnitFullName() return "Test", "Person" end
function UnitName() return "Test" end
function IsPlayerSpell(id) return id == 18560 end
function IsInGuild() return true end
function GetGuildInfo() return "Guild" end
function GetNumGuildMembers() return 1, 1 end
function GetGuildRosterInfo() return "Friend Ly", "Member", 1, 60, "Mage", "", "", "", true, 0, "MAGE" end
C_GuildInfo = { GuildRoster = function() end }
function Ambiguate(name) return name end
cooldown = { 900, 345600 }
C_Spell.GetSpellName = function(id) return "Spell" .. tostring(id) end
C_Spell.GetSpellTexture = function() return 1 end
C_Spell.GetSpellCooldown = function() return { startTime = cooldown[1], duration = cooldown[2], isEnabled = true } end
C_Container.GetItemCooldown = function() return 0, 0, 1 end
inbox = {
  { "Auction House", "Auction successful: Runecloth", 5000, 0 },
  { "Auction House", "Auction won: Silk Cloth", 0, 0 },
  { "Friend Ly", "hello", 100, 0 },
}
function GetInboxNumItems() return #inbox, #inbox end
function GetInboxHeaderInfo(i)
  local m = inbox[i]
  if m then return 1, 1, m[1], m[2], m[3], m[4], 29, 0, false, false, false, i == 3, false end
end
function GetInboxItem() return nil end
function GetInboxText() return "" end
function GetInboxInvoiceInfo(i) if i == 2 then return "buyer", "Silk Cloth", "Seller", 300, 400 end end
Cover("C_Spell.GetSpellCooldown", "C_Container.GetItemCooldown", "GetSpellCooldown", "GetItemCooldown",
  "C_Item.GetItemCooldown", "C_Spell.GetSpellCharges")
function PAYLOAD_UI() return 1, "Inventory is full." end
PAYLOAD = { UI_ERROR_MESSAGE = PAYLOAD_UI, PLAYER_LEVEL_UP = function() return 60 end,
  GET_ITEM_INFO_RECEIVED = function() return 2589, true end }

function OpenMailbox() MailFrame:Show(); Fire("MAIL_SHOW"); Fire("MAIL_INBOX_UPDATE"); RunTimers() end
function Everything()
  EveryEvent()
  OpenMailbox(); Tick(1); Tick(20)
  EveryClick()
  OpenMailbox(); EveryEvent(); Tick(20)
  for _, c in ipairs({ "", "ahonly", "reset", "theme", "log", "blizzard" }) do Command(c) end
  Tick(1)
end
function Mooncloth()
  local c = PmailDB.cooldowns and PmailDB.cooldowns["Test-Person"]
  return c and c.list and c.list.mooncloth and c.list.mooncloth.readyAt
end
"""

tests = Tests()


def pmail(**how):
    return Game("Pmail", TOC, absent=["PmailDB", "VendorSniperDB", "BugGrabber", "NUM_TOTAL_EQUIPPED_BAG_SLOTS"],
                setup=WORLD, **how)


CALM = pmail().start()
CALM.lua.execute("Everything()")
KNOWN = CALM.errors()


@tests.case("out of combat it runs clean, and the mailbox opens")
def calm():
    assert not KNOWN, "\n".join(KNOWN)
    game = pmail().start()
    game.lua.execute("OpenMailbox(); assert(ADDON.Window.frame and ADDON.Window.frame:IsShown(), 'no window')"
                     "assert(#ADDON.Inbox.mails == 3, 'mails read: ' .. #ADDON.Inbox.mails)")


for says in (True, False):
    label = "" if says else ", without the game saying so"

    @tests.case("everything it does in combat, values hidden" + label)
    def fight(says=says):
        game = pmail().start()
        game.lua.execute(f"EnterCombat(true, {str(says).lower()}); Everything(); LeaveCombat(); Tick(1)")
        clean(game, KNOWN)

    @tests.case("logging in during a fight, nothing saved yet" + label)
    def login(says=says):
        game = pmail(combat=True, says=says).start()
        game.lua.execute("Everything(); assert(not Mooncloth(), 'a hidden cooldown was saved')")
        game.lua.execute("assert(not Dump(PmailDB):find('HIDDEN'), 'a hidden value was saved')")
        clean(game, KNOWN)
        game.lua.execute("LeaveCombat(); RunTimers(); assert(Mooncloth() == NOW + 345600 - (GetTime() - 900),"
                         " 'not read after the fight: ' .. tostring(Mooncloth()))")

    @tests.case("logging out in combat saves what it knew before" + label)
    def logout(says=says):
        game = pmail().start()
        game.lua.execute("Fire('SPELL_UPDATE_COOLDOWN'); RunTimers(); assert(Mooncloth(), 'nothing to keep')")
        game.lua.execute(f"before = Dump(PmailDB); EnterCombat(true, {str(says).lower()})")
        game.lua.execute("Fire('SPELL_UPDATE_COOLDOWN'); Fire('BAG_UPDATE_COOLDOWN'); RunTimers()")
        game.lua.execute("Fire('PLAYER_LOGOUT'); local after = Dump(PmailDB);"
                         "assert(after == before, 'saved data changed:\\n' .. before .. '\\n' .. after)")
        clean(game, KNOWN)


@tests.case("the X closes the mailbox in combat")
def close():
    # HideUIPanel does nothing for an add-on in combat but show the "blocked" message
    game = pmail().start()
    game.lua.execute("""
      EnterCombat(); OpenMailbox()
      local close
      for _, f in ipairs(FRAMES) do -- the window's own is the first one made
        if not close and f.template == "UIPanelCloseButton" then close = f end
      end
      assert(close, "no close button"); close.__scripts.OnClick(close, "LeftButton")
      assert(mailClosed == 1, "the mailbox stayed open")
    """)
    clean(game)


if __name__ == "__main__":
    sys.exit(1 if tests.run() else 0)
