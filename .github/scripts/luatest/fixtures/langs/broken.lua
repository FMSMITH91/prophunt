-- For t_ci_langs.lua: every mistake check_langs.py has to catch, once.
local L = {}
L.code = "xx"
L["PLAIN"] = "Hallo %s"
L["LONG"] = [[Erste Zeile
Zweite Zeile mit %d und %s.]]
L["JOINED"] = [[Version: ]].. PHX.VERSION ..[[ Revision: ]].. PHX.REVISION ..[[
Von %s, %s.]]
L["LONG_TYPO"] = [[A key
english lacks.]]
L.LIST = { "eins" }
L.LIST_AS_TEXT = "eins"
