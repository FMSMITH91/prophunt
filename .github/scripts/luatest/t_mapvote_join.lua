local here = (debug.getinfo(1, "S").source:match("@(.*/)") or "./")
dofile(here .. "runner.lua")
local F = dofile(here .. "mapvote_fixture.lua")
local boot, run, count, players, vote = F.boot, F.run, F.count, F.players, F.vote

-- Map votes and who is around for them: a player who joins mid-vote gets the
-- vote, a cancel with nothing to cancel is not reported as one, and a map change
-- started by the server emptying stops when somebody comes back.

local MAPS = { "ph_a", "ph_b", "ph_c", "ph_d" }
local function start(n, o)
  S.files = {}
  o = o or {}
  o.map, o.ulxmaps = "ph_a", MAPS
  boot(o)
  return players(n)
end
local function sentTo(p, name)
  local t = {}
  for _, m in ipairs(S.net.sent) do if m.name == name and m.to == p then t[#t + 1] = m end end
  return t
end
local function quiet(fn, ...)
  local real = print
  print = function() end
  local ok, err = pcall(fn, ...)
  print = real
  return ok and "ok" or tostring(err)
end

print("\n== joining while a vote runs ==")
do
  local ps = start(3)
  PHX.MV.PHXStart(30)
  local offered = F.offered()
  vote(ps[1], 2); vote(ps[2], 1)
  run(10.4)
  local late = S.Player{ name = "late", sid = "STEAM_0:0:99" }
  S.players[#S.players + 1] = late
  S.fire("PHX.PlayerFullLoad", late)
  local msg = sentTo(late, "PHX.MV.Start")
  check("the joiner is sent the vote", #msg, 1)
  local d = msg[1] and msg[1].data or {}
  check("  ...with every map", d[1], #offered)
  local same = true
  for i, m in ipairs(offered) do if d[i + 1] ~= m then same = false end end
  check("  ...in the same order", same, true)
  check("  ...and the time that is left", d[#offered + 2], 20)
  local votes = {}
  for _, m in ipairs(sentTo(late, "PHX.MV.Update")) do votes[m.data[2]] = m.data[1] .. ":" .. m.data[3] end
  check("  ...and the votes cast so far", tostring(votes[ps[1]]) .. " " .. tostring(votes[ps[2]]), "1:2 1:1")
  check("  ...but none for a player who has not voted", votes[ps[3]], nil)
  check("nobody else is sent it again", count("PHX.MV.Start"), 2)
  vote(late, 3)
  check("the joiner's vote counts", PHX.MV.Votes[late:SteamID()], 3)

  start(1)
  late = S.Player{ name = "late" }
  S.fire("PHX.PlayerFullLoad", late)
  check("no vote running: a joiner is sent nothing (normal play)", #S.net.sent, 0)
end

print("\n== a cancel with nothing to cancel ==")
do
  local logs = {}
  ulx.fancyLogAdmin = function(_, msg) logs[#logs + 1] = msg end
  local admin = start(2)[1]; admin._staff = true
  S.ulx["ulx map_vote"](admin, 25, true)
  check("ulx unmap_vote with no vote: nothing is logged", logs[#logs], nil)
  check("  ...the admin is told", #admin.chat, 1)
  admin.chat = {}
  S.concommands["mv_stop"].fn(admin, "mv_stop", {})
  check("mv_stop with no vote: the admin is told", #admin.chat, 1)
  check("  ...from the server console too, without errors", quiet(S.concommands["mv_stop"].fn, NULL, "mv_stop", {}), "ok")

  admin = start(6)[1]; admin._staff = true
  PHX.MV.RTV.Start()
  S.ulx["ulx map_vote"](admin, 25, true)
  check("ulx unmap_vote in the RTV countdown: logged as a cancel", logs[#logs], "#A canceled the votemap!")
  run(5)
  check("  ...and no vote follows", count("PHX.MV.Start"), 0)

  logs = {}
  admin = start(2, { enable = false })[1]; admin._staff = true
  S.ulx["ulx map_vote"](admin, 25, true)
  check("ph_enable_mapvote 0, no vote: nothing is logged", logs[#logs], nil)
end

print("\n== the server empties, and somebody comes back ==")
-- GMod's Lua timers stop while an empty server hibernates and carry on when the
-- next player connects, so these pumps stand for the time after that.
local function emptied()
  local p = start(1)[1]
  S.players = {}
  S.fire("PlayerDisconnected", p)
  p.__valid = false
end
local function joins()
  S.fire("PlayerConnect", "back", "10.0.0.1:27005")
  local p = S.Player{ name = "back", sid = "STEAM_0:0:7" }
  S.players = { p }
  S.fire("PlayerInitialSpawn", p)
  return p
end
local function runOut() quiet(function() run(0.2); run(4); run(30); run(4) end) end

emptied(); runOut()
check("nobody returns: the map changes (normal play)", S.changelevel ~= nil, true)
emptied()
S.fire("PlayerConnect", "back", "10.0.0.1:27005")
runOut()
check("a player connects before anything ran: the map stays", S.changelevel, nil)
emptied(); quiet(run, 0.2); joins(); runOut()
check("joins in the countdown: the map stays", S.changelevel, nil)
check("  ...and no vote opens", count("PHX.MV.Start"), 0)
emptied(); quiet(run, 0.2); run(4)
check("vote for the empty server is open", PHX.MV.Allow, true)
joins()
check("joins during that vote: it is closed", PHX.MV.Allow, false)
runOut()
check("  ...and the map stays", S.changelevel, nil)
emptied(); quiet(run, 0.2); run(4); run(30)
check("the empty server's map is picked", PHX.MV.ChangingMap ~= nil, true)
joins(); runOut()
check("joins in the last seconds: the map stays", S.changelevel, nil)
check("  ...and rounds are not held", PHX.MV.ChangingMap, nil)

emptied(); quiet(run, 0.2)
S.fire("PlayerConnect", "bot", "none")
local bot = S.Player{ name = "bot", bot = true }
S.players = { bot }
S.fire("PlayerInitialSpawn", bot)
runOut()
check("only a bot joins: the map still changes", S.changelevel ~= nil, true)

local ps = start(3)
PHX.MV.PHXStart(30)
joins()
check("a join never closes a vote players started (normal play)", PHX.MV.Allow, true)
ps = start(6)
PHX.MV.RTV.Start()
joins(); run(4)
check("  ...nor their RTV countdown", count("PHX.MV.Start"), 1)

-- Back, then empty again: that counts as empty.
emptied()
local p = joins()
S.players = {}
S.fire("PlayerDisconnected", p)
runOut()
check("comes back and leaves again: the map changes", S.changelevel ~= nil, true)

report()
