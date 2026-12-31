"""Taking mail: Open All, one mail (click) and everything down to a chosen mail (Shift+click), against a mailbox that
shifts as mail goes and comes. Run by run_tests.py, or on its own.

    python tools/test_collect.py
"""
import sys

from game import Game, Tests
from test_combat import TOC, WORLD

BOX = WORLD + r"""
-- box: the mails, newest first. { from, subject, money = , items = n, cod = , gm = , player = , name = }
box, onServer, taken, deleted, checked, shift, room = {}, 0, {}, 0, 0, false, 100
ATTACHMENTS_MAX_RECEIVE = 12
function IsShiftKeyDown() return shift end
C_Mail = { IsCommandPending = function() return false end, CanCheckInbox = function() return true, 0 end }
function CheckInbox() checked = checked + 1 end
C_Container.GetContainerNumFreeSlots = function(bag) return bag == 0 and room or 0, 0 end
C_Item.GetItemMaxStackCount = function() return 1 end
C_Item.GetItemFamily = function() return 0 end
bit = { band = function() return 0 end }
function GetInboxNumItems() return #box, #box + onServer end
local function Count(m) local n = 0 for _ in pairs(m.held) do n = n + 1 end return n end
function GetInboxHeaderInfo(i)
  local m = box[i]
  if m then return 1, 1, m[1], m[2], m.money or 0, m.cod or 0, 29, Count(m), false, false, false, m.player, m.gm end
end
function GetInboxItem(i, slot)
  local m = box[i]
  if m and m.held[slot] then return "Thing", 100 + slot, 1, 1, 1 end
end
function GetInboxInvoiceInfo(i) if box[i] and box[i][2]:find("^Auction won") then return "buyer", "x", "y", 5 end end
function InboxItemCanDelete() return true end
-- the answer comes a moment after the request, never inside it
local function Answer(m)
  if (m.money or 0) == 0 and Count(m) == 0 and not m.player and not m.lingers then -- the server deletes emptied ones
    for i, other in ipairs(box) do if other == m then table.remove(box, i) break end end
  end
  if onTake then onTake() end
  Fire("MAIL_INBOX_UPDATE"); Fire("MAIL_SUCCESS")
end
function GetInboxItemLink() return nil end
function TakeInboxMoney(i)
  local m = box[i]
  C_Timer.After(0, function() taken[m.name] = true; m.money = 0; Answer(m) end)
end
function TakeInboxItem(i, slot)
  local m = box[i]
  C_Timer.After(0, function() taken[m.name] = true; m.held[slot] = nil; room = room - 1; Answer(m) end)
end
function DeleteInboxItem(i) deleted = deleted + 1; table.remove(box, i); Fire("MAIL_INBOX_UPDATE") end

function Mail(m)
  m.held = {}
  for slot = 1, m.items or 0 do m.held[slot] = true end
  return m
end
-- "A1 A2 P3": A auction win with one item, S sale with gold, M three items and gold from a player, P one item from a
-- player, C a C.O.D. mail, G a GM's. The number tells them apart; the As are all alike to the add-on.
function Fill(names)
  box = {}
  for name in names:gmatch("%S+") do box[#box + 1] = New(name) end
  OpenMailbox(); checked, onTake = 0, nil
end
function New(name)
  local k = name:sub(1, 1)
  local m = k == "A" and { "Horde Auction House", "Auction won: Vibrant Plume (10)", items = 1 }
    or k == "S" and { "Horde Auction House", "Auction successful: Cloth", money = 500 }
    or k == "M" and { "Friend Ly", "things", items = 3, money = 70, player = true }
    or k == "P" and { "Friend Ly", "Plume", items = 1, player = true }
    or k == "C" and { "Friend Ly", "pay up", items = 1, cod = 900, player = true }
    or k == "G" and { "GM", "hello", items = 1, gm = true }
  m.name = name
  return Mail(m)
end
function Go(seconds)
  for _ = 1, (seconds or 60) * 5 do
    Tick(0.2)
    if not ADDON.Collector.IsRunning() then return end
  end
  error("still running")
end
function Click(name, withShift)
  local index
  for i, m in ipairs(box) do if m.name == name then index = i end end
  local row = CreateFrame("Button"); row.GetElementDataIndex = function() return index end
  INITIALIZERS[1](row, ADDON.Inbox.mails[index])
  shift = withShift == true; row.__scripts.OnClick(row, "LeftButton"); shift = false
  if ADDON.Collector.IsRunning() then Go() end
end
function UpTo(name) Click(name, true) end
function Left() -- mails with something still in them
  local out = {}
  for _, m in ipairs(box) do if (m.money or 0) > 0 or Count(m) > 0 then out[#out + 1] = m.name end end
  return table.concat(out, " ")
end
function Is(got, want) assert(got == want, "\n  got  " .. tostring(got) .. "\n  want " .. tostring(want)) end
"""
tests = Tests()


def lua(code):
    game = Game("Pmail", TOC, absent=["PmailDB", "VendorSniperDB", "BugGrabber", "NUM_TOTAL_EQUIPPED_BAG_SLOTS"],
                setup=BOX.replace('AUCTION_WON_MAIL_SUBJECT,', 'AUCTION_SOLD_MAIL_SUBJECT = "Auction successful: %s"\n'
                                  'AUCTION_WON_MAIL_SUBJECT,', 1)).start()
    game.lua.execute(code)
    assert not game.errors(), "\n".join(game.errors())


@tests.case("Shift+click takes everything down to that mail, and nothing under it")
def up_to():
    lua("""Fill("A1 M2 S3 P4 A5 S6 P7"); UpTo("P4"); Is(Left(), "A5 S6 P7")
      Is(ADDON.Collector.session.items, 5); Is(ADDON.Collector.session.money, 570)
      assert(ADDON.Collector.status:find("^Done"), ADDON.Collector.status)""")


@tests.case("the first and the last mail")
def ends():
    lua("""Fill("P1 A2 A3"); UpTo("P1"); Is(Left(), "A2 A3")
      Fill("P1 A2 A3"); UpTo("A3"); Is(Left(), "")""")


@tests.case("identical auction mails: exactly the ones above the line")
def identical():
    lua("""for stop = 1, 12 do
        Fill("A01 A02 A03 A04 A05 A06 A07 A08 A09 A10 A11 A12"); room = 100
        UpTo(("A%02d"):format(stop))
        local want = {}
        for i = stop + 1, 12 do want[#want + 1] = ("A%02d"):format(i) end
        Is(Left(), table.concat(want, " "))
      end""")


@tests.case("emptied mails that stay listed for a while don't move the line")
def lingering():
    lua("""Fill("A1 A2 A3 A4 A5"); for _, m in ipairs(box) do m.lingers = true end
      UpTo("A3"); Is(Left(), "A4 A5"); Is(deleted, 3)""")


@tests.case("more mail turning up under the line, alike or not, stays")
def refill():
    lua("""Fill("A1 A2 P3 A4 A5"); local n = 0
      onTake = function() n = n + 1; if n <= 4 then box[#box + 1] = New("A" .. 90 + n); box[#box + 1] = New("P" .. 90 + n) end end
      UpTo("A4"); Is(Left(), "A5 A91 P91 A92 P92 A93 P93 A94 P94")""")


@tests.case("new mail at the top during the run never makes it take one from under the line")
def arrivals():
    lua("""Fill("A1 A2 A3 A4 A5"); local n = 0
      onTake = function() n = n + 1; if n == 1 then table.insert(box, 1, New("S9")); table.insert(box, 1, New("A9")) end end
      UpTo("A3"); assert(not taken.A4 and not taken.A5, Left()); assert(not taken.S9, "took mail that wasn't there")""")


@tests.case("C.O.D. and GM mail stays, also when it's the one clicked")
def cod():
    lua("""Fill("A1 C2 G3 A4 C5 A6"); UpTo("C5"); Is(Left(), "C2 G3 C5 A6")""")


@tests.case("with AH mail only ticked, players' mail above the line stays")
def ah_only():
    lua("""Fill("A1 P2 S3 M4 A5 A6"); ADDON.SetSetting("ahOnly", true); UpTo("A5"); Is(Left(), "P2 M4 A6")
      Fill("A1 P2 A3"); UpTo("P2"); Is(Left(), "P2 A3")
      Fill("P1 A2"); UpTo("P1"); Is(Left(), "P1 A2")""")


@tests.case("bags full: gold still comes, items stay, and it stops at the line")
def full():
    lua("""Fill("A1 A2 S3 A4 S5"); room = 1; UpTo("A4"); Is(Left(), "A2 A4 S5")
      assert(ADDON.Collector.status:find("^Bags full: 2 "), ADDON.Collector.status)""")


@tests.case("it doesn't go and get more mail from the server")
def no_refresh():
    lua("""Fill("A1 A2"); onServer = 30; UpTo("A2"); Is(checked, 0); Is(Left(), "")""")


@tests.case("Stop, then a new run, starts afresh")
def stop():
    lua("""Fill("A1 A2 A3 A4 A5 A6"); shift = true; ADDON.Collector.TakeUpTo(5); shift = false; Tick(0.2)
      ADDON.Collector.Stop("stopped"); local left = Left()
      ADDON.Collector.Start(); Go(); Is(Left(), "")""")


@tests.case("a plain click still takes just that mail, and Open All everything")
def unchanged():
    lua("""Fill("P1 M2 A3"); Click("M2"); Is(Left(), "P1 A3")
      Fill("A1 M2 C3 S4 P5"); ADDON.Collector.Start(); Go(); Is(Left(), "C3")
      Fill("A1 M2 S3"); ADDON.Collector.Start(true); Go(); Is(Left(), "A1 M2"); Is(box[2].money, 0)""")


if __name__ == "__main__":
    sys.exit(1 if tests.run() else 0)
