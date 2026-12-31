dofile((debug.getinfo(1, "S").source:match("@(.*/)") or "./") .. "runner.lua")

-- base_phx's GM:Think ends a timed game once its limit passes, and the client
-- half of GM:AddRoundTime. Both use the shipped code.

print("\n== GM:Think: no time limit (-1) never ends the game ==")
-- The class loop's `continue` can't be parsed by stock LuaJIT (CI); with no
-- players the loop never runs, so that line is dropped.
local thinkSrc, stripped = extract("gamemodes/base_phx/gamemode/init.lua", [[^function GM:Think]])
  :gsub("if %(%s*not Class %) then continue end", "")
check("harness: the one `continue` line was stripped", stripped, 1)
loadblocks("init.lua@Think", thinkSrc)

local ended = 0
GAMEMODE.BaseClass = { Think = function() end }
function GAMEMODE:EndOfGame() ended = ended + 1 end
S.players = {}

local function tick(limit, canEnd)
  ended, GAMEMODE.IsEndOfGame, GAMEMODE.RoundBased = 0, false, true
  function GAMEMODE:CanEndRoundBasedGame() return canEnd end
  function GAMEMODE:GetTimeLimit() return limit end
  GAMEMODE:Think()
  return ended
end

check("round-based, can end mid-round, no limit: game goes on", tick(-1, true), 0)
check("round-based, can end mid-round, limit passed: game ends", tick(CurTime() - 1, true), 1)
check("round-based, can end mid-round, limit ahead: game goes on", tick(CurTime() + 60, true), 0)
check("round-based, cannot end mid-round, limit passed: left to PreRoundStart", tick(CurTime() - 1, false), 0)

print("\n== the client handles PHX.RoundAddedTime ==")
loadblocks("cl_hud.lua@AddedTime", extractAll("gamemodes/base_phx/gamemode/cl_hud.lua",
  { [[^function GM:UpdateHUD_AddedTime]], [[^net\.Receive\( "PHX\.RoundAddedTime"]] }))
check("receiver is registered", type(S.receivers["PHX.RoundAddedTime"]), "function")
local got
function GAMEMODE:UpdateHUD_AddedTime(t) got = t end
net.ReadFloat = function() return 60 end
S.receivers["PHX.RoundAddedTime"]()
check("  ... and passes the added time to GM:UpdateHUD_AddedTime", got, 60)


print("\n== seensplash from the server console ==")
S.concommands = {}
loadblocks("init.lua@SeenSplash", extractAll("gamemodes/base_phx/gamemode/init.lua",
  { [[^local function SeenSplash]], [[^concommand\.Add\( "seensplash"]] }))
check("seensplash from the console -> no error", attempt(S.concommands["seensplash"].fn, NULL), "ok")
local joiner = S.Player{}
S.concommands["seensplash"].fn(joiner)
check("seensplash from a player marks the splash seen (normal play)", joiner.m_bSeenSplashScreen, true)

print("\n== autoteam and changeclass from the server console ==")
loadblocks("init.lua@Commands", extractAll("gamemodes/base_phx/gamemode/init.lua", {
  [[^function GM:AutoTeam]], [[^concommand\.Add\( "autoteam"]],
  [[^function GM:PlayerRequestClass]], [[^concommand\.Add\( "changeclass"]] }))
hook.Call = function(name, gm, ...) return gm[name](gm, ...) end
GAMEMODE.AllowAutoTeam, GAMEMODE.TeamBased = true, true
team.GetClass = function() return { "Hunter" } end
local asked
function GAMEMODE:PlayerRequestTeam(p, t) asked = p:Nick() .. ":" .. t end
function GAMEMODE:PlayerJoinClass(p, c) asked = p:Nick() .. ":" .. c end
check("autoteam from the console -> no error", attempt(S.concommands["autoteam"].fn, NULL, "autoteam", {}), "ok")
check("  ... and asks for no team", asked, nil)
check("changeclass from the console -> no error", attempt(S.concommands["changeclass"].fn, NULL, "changeclass", { "1" }), "ok")
S.concommands["autoteam"].fn(S.Player{ name = "p" }, "autoteam", {})
check("autoteam from a player (normal play)", asked, "p:" .. TEAM_PROPS)
S.concommands["changeclass"].fn(S.Player{ name = "p", alive = false }, "changeclass", { "1" })
check("changeclass from a player (normal play)", asked, "p:Hunter")

print("\n== timeleft ==")
HUD_PRINTCONSOLE = 2
loadblocks("init.lua@TimeLeft", extractAll("gamemodes/base_phx/gamemode/init.lua",
  { [[^local function TimeLeft]], [[^concommand\.Add\( "timeleft"]] }))
local function timeleft(tl)
  function GAMEMODE:GetGameTimeLeft() return tl end
  local p = S.Player{}
  S.concommands["timeleft"].fn(p)
  return p.chat[1] and p.chat[1][2]
end
check("90s left (normal play)", timeleft(90), "01:30")
check("no time limit: says nothing (normal play)", timeleft(-1), nil)
check("limit passed mid-round: no negative time", timeleft(-75), "No time left: the game ends after this round.")
check("exactly at the limit", timeleft(0), "No time left: the game ends after this round.")

report()
