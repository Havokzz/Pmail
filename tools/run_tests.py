"""Offline checks for Pmail, in the game's Lua version (5.1, through lupa).

    python tools/run_tests.py                 the add-on in this repository
    python tools/run_tests.py <Cooldowns.lua> the cooldown tests against another copy, such as an old version

1. Every Lua file compiles.
2. The cooldown tracker copes with hidden ("secret") values: Forever hides cooldowns at times, such as in
   combat, and comparing a hidden number is an error (2,005 of them in one player's session, 2026-12-29).
3. The mail list (test_mail_list.py): items named in their rarity colour.
4. Taking mail (test_collect.py): all of it, one mail, and down to a chosen one.
5. Sending mail (test_send.py): answered, refused, or never answered.
6. The whole add-on in combat (test_combat.py): hidden values, blocked actions, logging in and out in a fight.
"""
import pathlib
import sys

from lupa import lua51

import test_collect
import test_combat
import test_mail_list
import test_send

ADDON = pathlib.Path(__file__).resolve().parent.parent / "Pmail"

GAME = r"""
-- a hidden value: any comparison or maths on it is an error, as in the game
local secrets = setmetatable({}, { __mode = "k" })
local function Secret() local s = newproxy(true) secrets[s] = true return s end
issecretvalue = function(v) return secrets[v] == true end

clock, epoch = 1000, 1796000000
GetTime = function() return clock end
time = function() return epoch end
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end

known, cooldown, itemCount, itemCooldown = {}, {}, 0, { 0, 0 }
hidden = false      -- cooldown numbers come back hidden
saysHidden = true   -- C_Secrets admits it
C_Secrets = { ShouldCooldownsBeSecret = function() return hidden and saysHidden end }
IsPlayerSpell = function(id) return known[id] == true end
C_Spell = {
  GetSpellName = function(id) return "Spell" .. id end,
  GetSpellTexture = function() return 1 end,
  GetSpellCooldown = function(id)
    if hidden then return { startTime = Secret(), duration = Secret() } end
    local c = cooldown[id] or { 0, 0 }
    return { startTime = c[1], duration = c[2] }
  end,
}
C_Item = { GetItemCount = function() return itemCount end, GetItemInfo = function() return "Salt Shaker" end,
  GetItemIconByID = function() return 1 end }
C_Container = { GetItemCooldown = function()
  if hidden then return Secret(), Secret(), 1 end
  return itemCooldown[1], itemCooldown[2], 1
end }
UnitFullName = function() return "Test", "Person" end
UnitName = function() return "Test" end
UnitClass = function() return "Priest", "PRIEST" end
GetRealmName = function() return "" end
timers = {}
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
RunTimers = function() local t = timers timers = {} for _, fn in ipairs(t) do fn() end end
CreateFrame = function()
  local f = { events = {} }
  function f:RegisterEvent(e) self.events[e] = true end
  function f:SetScript(_, fn) self.fn = fn end
  frame = f
  return f
end
Event = function(e) if frame.events[e] then frame.fn(frame, e) end RunTimers() end

handlers = {}
MR = { L = setmetatable({}, { __index = function(_, k) return k end }), Log = function() end,
  On = function(e, fn) handlers[e] = fn end, Fire = function() end }
PmailDB = {}
List = function() local c = PmailDB.cooldowns and PmailDB.cooldowns["Test-Person"] return c and c.list end
"""

MOONCLOTH = 18560
CASES = {
    "in combat, the saved time is kept": """
        known[18560] = true; cooldown[18560] = { 900, 345600 }
        MR.Cooldowns.Read(); local at = List().mooncloth.readyAt
        assert(at == epoch + 345500, "first read: " .. tostring(at))
        hidden = true; epoch = epoch + 60; clock = clock + 60
        for _ = 1, 5 do Event("SPELL_UPDATE_COOLDOWN") end
        assert(List().mooncloth.readyAt == at, "the saved time changed")""",
    "hidden without the game saying so": """
        known[18560] = true; cooldown[18560] = { 900, 345600 }
        MR.Cooldowns.Read(); local at = List().mooncloth.readyAt
        hidden, saysHidden = true, false; MR.Cooldowns.Read()
        assert(List().mooncloth.readyAt == at, "the saved time changed")""",
    "first login in combat never says Ready": """
        known[18560] = true; hidden, saysHidden = true, false; MR.Cooldowns.Read()
        assert(not (List() and List().mooncloth), "a hidden cooldown was saved")""",
    "read again when combat ends": """
        known[18560] = true; cooldown[18560] = { 1000, 345600 }; hidden = true
        Event("SPELL_UPDATE_COOLDOWN"); assert(not List())
        hidden = false; Event("PLAYER_REGEN_ENABLED")
        assert(List().mooncloth.readyAt == epoch + 345600)""",
    "logging out in combat keeps the times": """
        known[17187] = true; cooldown[17187] = { 1000, 172800 }; MR.Cooldowns.Read()
        local at = List().transmute.readyAt
        hidden = true; Event("PLAYER_LOGOUT"); assert(List().transmute.readyAt == at)""",
    "hidden Salt Shaker keeps its time": """
        itemCount, itemCooldown = 1, { 1000, 259200 }; MR.Cooldowns.Read()
        local at = List().saltshaker.readyAt; assert(at == epoch + 259200)
        hidden, saysHidden = true, false; MR.Cooldowns.Read(); assert(List().saltshaker.readyAt == at)""",
    "Mooncloth has the item's icon, also where the spell's was saved": """
        C_Item.GetItemIconByID = function(id) return id == 14342 and 132895 or 1 end
        known[18560] = true; cooldown[18560] = { 1000, 345600 }; MR.Cooldowns.Read()
        assert(List().mooncloth.icon == 132895)
        PmailDB.cooldowns["An-Alt"] = { name = "An Alt", list = { mooncloth = { name = "Mooncloth", icon = 132149 } } }
        for _, c in ipairs(MR.Cooldowns.Characters()) do assert(c.cooldowns[1].icon == 132895, c.name) end""",
    "Legionite and Arcanite are one transmute": """
        known[17187], known[1317279] = true, true; cooldown[17187] = { 1000, 169200 }; cooldown[1317279] = { 1000, 169200 }
        PmailDB.cooldownRecipes = { [1317279] = true }; MR.Cooldowns.Read()
        assert(List().transmute and not List().recipe1317279)
        PmailDB.cooldowns["An-Alt"] = { name = "An Alt", list = { transmute = { name = "Transmute" },
          recipe1317279 = { name = "Transmute: Legionite" }, recipe5 = { name = "Other" } } }
        for _, c in ipairs(MR.Cooldowns.Characters()) do assert(#c.cooldowns == (c.name == "An Alt" and 2 or 1), #c.cooldowns) end""",
    "ready, global cooldown and no crafts": """
        known[18560] = true; MR.Cooldowns.Read(); assert(List().mooncloth.readyAt == epoch)
        cooldown[18560] = { 1000, 1.5 }; MR.Cooldowns.Read(); assert(List().mooncloth.readyAt == epoch)
        known[18560] = nil; MR.Cooldowns.Read(); assert(List() == nil, "still listed")""",
}


def compile_all():
    lua = lua51.LuaRuntime(encoding="utf-8")
    load = lua.eval("function(s, n) local f, e = loadstring(s, n) return f and '' or e end")
    bad = 0
    files = sorted(ADDON.rglob("*.lua"))
    for path in files:
        error = load(path.read_text(encoding="utf-8"), "@" + path.relative_to(ADDON).as_posix())
        if error:
            bad += 1
            print("FAIL compile:", error)
    print(f"{len(files) - bad} of {len(files)} files compile")
    return bad


def cooldowns(path):
    source = path.read_text(encoding="utf-8")
    bad = 0
    for name, body in CASES.items():
        lua = lua51.LuaRuntime(encoding="utf-8")
        try:
            lua.execute(GAME)
            lua.eval("function(s) assert(loadstring(s, '@Cooldowns.lua'))('Pmail', MR) end")(source)
            lua.execute(body)
            print("ok  ", name)
        except lua51.LuaError as error:
            bad += 1
            print("FAIL", name, "->", str(error).splitlines()[0])
    return bad


if __name__ == "__main__":
    if len(sys.argv) > 1:
        failures = cooldowns(pathlib.Path(sys.argv[1]))
    else:
        failures = compile_all() + cooldowns(ADDON / "Cooldowns.lua") + test_collect.tests.run() + test_mail_list.tests.run() + test_send.tests.run() + test_combat.tests.run()
    sys.exit(1 if failures else 0)
