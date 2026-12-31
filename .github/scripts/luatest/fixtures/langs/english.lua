-- For t_ci_langs.lua: one entry of each kind the language files use.
local L = {}
L.code = "en_us"
L.AuthorURL = { "https://example.com" }
L["PLAIN"] = "Hello %s"
L["LONG"] = [[First line
Second line with %s and %d.]]
L["JOINED"] = [[Version: ]].. PHX.VERSION ..[[ Revision: ]].. PHX.REVISION ..[[
Made by %s.]]
L["LONG_GONE"] = [[Only english
has this.]]
L.LIST = {  -- a comment here
	"one",
	"two",
}
L.LIST_GONE = { "one" }
L.LIST_AS_TEXT = { "one" }
