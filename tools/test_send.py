"""Sending mail, and what happens when the game is slow, busy, asks to confirm or never answers. Run by run_tests.py, or
on its own.

    python tools/test_send.py [path to another copy's Pmail.toc]
"""
import sys

from game import Game, Tests
from test_combat import TOC, WORLD

POST = WORLD + r"""
sent, busy, slots = {}, false, { { "Eternium Lockbox", 5760, 1, 1, 2 }, { "Eternium Lockbox", 5760, 1, 1, 2 } }
C_Mail = { IsCommandPending = function() return busy end, IsCODEnabled = function() return true end,
  CanCheckInbox = function() return true, 0 end }
function HasSendMailItem(i) return slots[i] ~= nil end
function GetSendMailItem(i) if slots[i] then return unpack(slots[i]) end end
function SetSendMailMoney() end
function SetSendMailCOD() end
function SendMail(name, subject, body) sent[#sent + 1] = name .. "|" .. subject .. "|" .. body end
local made = CreateFrame
function CreateFrame(kind, ...)
  local f = made(kind, ...)
  if kind == "Button" then
    f.on = true
    f.Enable = function(self) self.on = true end
    f.Disable = function(self) self.on = false end
  end
  return f
end
function Open(to)
  OpenMailbox(); ADDON.Window.Select(2)
  BOX:SetText(to or "Havokzz Wakuwaku")
end
function Press() if SEND.on then SEND.__scripts.OnClick(SEND, "LeftButton") end end
function Wait(seconds) for _ = 1, seconds * 5 do Tick(0.2) end end
function Status() return STATUS end
function Has(text) assert(tostring(STATUS):find(text, 1, true), "status: " .. tostring(STATUS)) end
"""

# After the files, before the login: remember the Send button, the name box and the status line as they're built.
HOOKS = r"""
local button, box, color = ADDON.UI.Button, ADDON.UI.EditBox, ADDON.UI.Text
ADDON.UI.Button = function(parent, text, ...)
  local b = button(parent, text, ...)
  if text == "Send" and select(1, ...) ~= 100 then SEND = b end
  return b
end
ADDON.UI.EditBox = function(...)
  local b = box(...)
  if not BOX then BOX = b end -- the first one built is the name
  return b
end
ADDON.UI.Text = function(...)
  local t = color(...)
  local set = t.SetText
  t.SetText = function(self, text)
    for _, known in ipairs({ "Sending", "Sent", "The mail", "The game", "Confirm" }) do
      if tostring(text):find(known, 1, true) == 1 then STATUS = text end
    end
    return set(self, text)
  end
  return t
end
"""
tests = Tests()


def lua(code):
    game = Game("Pmail", TOC, absent=["PmailDB", "VendorSniperDB", "BugGrabber", "BOX", "SEND", "STATUS"], setup=POST)
    game.start()
    game.lua.execute(HOOKS)
    game.lua.execute(code)
    assert not game.errors(), "\n".join(game.errors())


@tests.case("sent and answered")
def answered():
    lua("""Open(); Press(); Has("Sending"); assert(not SEND.on); Wait(1)
      Fire("MAIL_SEND_SUCCESS"); Has("Sent to Havokzz Wakuwaku"); assert(SEND.on)
      assert(#sent == 1 and sent[1]:find("^Havokzz Wakuwaku|Eternium Lockbox"), sent[1]); Wait(15); Has("Sent to")""")


@tests.case("never answered: the Send button comes back and it says so")
def silent():
    lua("""Open(); Press(); Wait(8); assert(not SEND.on, "gave up too soon"); Wait(4)
      assert(SEND.on, "still stuck on: " .. tostring(STATUS)); Has("didn't answer")
      Press(); assert(#sent == 2, "can't try again"); Fire("MAIL_SEND_SUCCESS"); Has("Sent to")""")


@tests.case("an answer that comes after all still counts")
def late():
    lua("""Open(); Press(); Wait(12); Fire("MAIL_SEND_SUCCESS"); Has("Sent to Havokzz Wakuwaku"); assert(#sent == 1)""")


@tests.case("the mailbox is busy: it waits, then sends once")
def is_busy():
    lua("""Open(); busy = true; Press(); assert(#sent == 0); Wait(2); assert(#sent == 0); Has("Sending")
      Fire("MAIL_FAILED"); Has("Sending") -- about something else
      busy = false; Wait(1); assert(#sent == 1); Wait(1); assert(#sent == 1); Fire("MAIL_SEND_SUCCESS"); Has("Sent to")
      Open(); busy = true; Press(); Wait(6); assert(#sent == 2, "waited for ever")""")


@tests.case("the game asks to confirm: the window steps back, and waits longer")
def confirm():
    lua("""Open(); local strata; ADDON.Window.frame.SetFrameStrata = function(_, s) strata = s end
      Press(); Fire("SECURE_TRANSFER_CONFIRM_SEND_MAIL"); Has("Confirm it"); assert(strata == "MEDIUM")
      Wait(15); assert(not SEND.on); Fire("MAIL_SEND_SUCCESS"); Has("Sent to"); assert(strata == "DIALOG" and SEND.on)
      Open(); Press(); Fire("SECURE_TRANSFER_CONFIRM_SEND_MAIL"); Wait(32); assert(SEND.on and strata == "DIALOG")""")


@tests.case("refused: says why")
def refused():
    lua("""Open(); Press(); Fire("UI_ERROR_MESSAGE", 1, "Cannot find mail recipient."); Fire("MAIL_FAILED")
      Has("wasn't sent. Cannot find mail recipient."); assert(SEND.on)""")


@tests.case("another tab and back, or closing the mailbox, during a send")
def away():
    lua("""Open(); Press(); ADDON.Window.Select(1); ADDON.Window.Select(2); Has("Sending"); assert(not SEND.on)
      Fire("MAIL_CLOSED"); assert(SEND.on and not ADDON.SendTab.IsSending()); Wait(15); Has("Sending")""")


@tests.case("Open All waits while a mail is on its way out")
def hold():
    lua("""local asked = 0; TakeInboxMoney = function() asked = asked + 1 end
      Open(); Press(); ADDON.Collector.Start(); Wait(3); assert(asked == 0, "took mail during the send")
      Fire("MAIL_SEND_SUCCESS"); Wait(1); assert(asked > 0, "never went on")""")


if __name__ == "__main__":
    sys.exit(1 if tests.run() else 0)
