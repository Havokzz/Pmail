local _, MR = ...

-- Translations. The English text is the key: MR.L["Open All"] is "Open All" unless a locale file (Locales\
-- zhCN.lua, loaded only on that client) gives it another text. A missing translation shows the English.
--
-- Sentences that glue an English plural "s" on ("%d item%s") pass the "s" as an extra argument; a
-- translation without plurals leaves it out and uses numbered arguments where it needs to ("%1$d", "%3$s"),
-- which the game's string.format supports.

MR.Locale = GetLocale()

MR.L = setmetatable({}, {
  __index = function(_, key)
    return key
  end,
})
