local RTV = {}
local MapVote = PHX.MV

-- sv_mapvote.lua loads first and cannot see this file's locals; it resets RTV
-- through here when a vote starts or is cancelled.
MapVote.RTV = RTV

RTV.ChatCommands = {
	"!rtv",
	"/rtv",
	"rtv"
}

RTV.TotalVotes = 0

RTV.Wait = 60 -- The wait time in seconds. This is how long a player has to wait before voting when the map changes. 

RTV._ActualWait = CurTime() + RTV.Wait

-- Read live. This used to snapshot mv_rtvcount at file load, so the cvar's
-- change callback updated MapVote.PHXConfig and RTV carried on using the value
-- it had at boot - changing mv_rtvcount mid-map did nothing at all.
function RTV.GetPlayerCount()
	return MapVote.PHXConfig.RTVPlayerCount or 3
end

function RTV.ChatPrint( mType, ply, bBroadcast, msg, ... )
	
	if !mType or mType == nil then mType = "PRIMARY" end
	if bBroadcast == nil then bBroadcast = false end
	
	if !bBroadcast then
		if ply and ply ~= nil and IsValid(ply) then
			ply:PHXChatInfo( mType, msg, ... )
		end
	else
		-- bBroadcast == true
		for _,v in pairs(player.GetAll()) do
			v:PHXChatInfo( mType, msg, ... )
		end
	end
	
end

-- Humans only: bots never type rtv, so counting them could put the threshold
-- out of reach.
function RTV.ShouldChange()
	return RTV.TotalVotes >= math.Round(#player.GetHumans()*0.66)
end

function RTV.RemoveVote()
	RTV.TotalVotes = math.Clamp( RTV.TotalVotes - 1, 0, math.huge )
end

-- Clears the tally and any countdown. Left at the threshold, every later
-- disconnect or late "rtv" started the vote again, reshuffling the list and
-- wiping everyone's picks.
function RTV.Reset()
	timer.Remove( "PHX.RTV.Start" )
	RTV.Pending = false
	RTV.TotalVotes = 0

	for _,v in pairs(player.GetAll()) do
		v.RTVoted = nil
	end
end

-- The game is over and its vote starts after GAMEMODE.VotingDelay: RTV treats
-- that like a vote already on its way. Only until it starts (sv_mapvote.lua
-- clears it), not for the rest of the map: that left players no way to a vote
-- after EndOfGame(false), or when a custom vote addon never opened one.
local function VoteDue()
	return MapVote.EndOfGameDue
end

function RTV.Start()
	-- A tally that crosses the line in the voting delay (a disconnect) is
	-- spent, not started.
	if VoteDue() then
		RTV.Reset()
		return
	end

	if RTV.Pending or MapVote.Allow then return end

	RTV.Pending = true
	RTV.ChatPrint( "NOTICE", nil, true, "PHXM_MV_VOTEROCKED_IMMINENT" )
	timer.Create( "PHX.RTV.Start", 4, 1, function()
		RTV.Reset()
		-- The game ended during the countdown. Its own vote is seconds away
		-- and is the one that counts; starting here too asked a custom vote
		-- addon twice.
		if VoteDue() then return end
		PHX.StartMapVote()
	end )
end


function RTV.AddVote( ply )

	if RTV.CanVote( ply ) then
		RTV.TotalVotes = RTV.TotalVotes + 1
		ply.RTVoted = true
		MsgN( ply:Nick().." has voted to Rock the Vote." )
		
		RTV.ChatPrint( "NOTICE", nil, true, "PHXM_MV_VOTEROCKED_PLY_TOTAL", ply:Nick(), RTV.TotalVotes, math.Round(#player.GetHumans()*0.66) )
		
		if RTV.ShouldChange() then
			RTV.Start()
		end
	end

end

-- PH:X's own hook names. They used to be the upstream MapVote addon's, which
-- replaced its RTV outright; retire the addon's explicitly instead, so a server
-- running both still keeps a single RTV tally.
hook.Remove( "PlayerDisconnected", "Remove RTV" )
hook.Remove( "PlayerSay", "RTV Chat Commands" )

-- Too few humans for mv_rtvcount, the minimum CanVote holds a vote to. An
-- emptied server is exempt: that is mv_change_when_no_player's call.
function RTV.BelowMinimum()
	local humans = #player.GetHumans()
	return humans >= 1 and humans < RTV.GetPlayerCount()
end

-- Lua timers stop while an empty server hibernates and carry on once the next
-- player connects, so the map change meant for an empty server used to hit that
-- player instead. Somebody is here again: call it off. A vote players asked for,
-- or the end-of-game one, is not ours to stop.
local function ServerInUse()
	RTV.SomeoneJoined = true

	if !RTV.ForEmptyServer or (GAMEMODE and GAMEMODE.IsEndOfGame) then return end
	RTV.ForEmptyServer = nil

	if MapVote.ChangingMap then
		timer.Remove( "PHX.MV.Change" )
		MapVote.ChangingMap = nil
	elseif MapVote.Allow or RTV.Pending then
		MapVote.PHXCancel()
	end
end

-- PlayerConnect comes first, but fires for bots as well (their address is "none").
hook.Add( "PlayerConnect", "PHX.RTV.InUse", function( _, address )
	if address != "none" then ServerInUse() end
end )

hook.Add( "PlayerInitialSpawn", "PHX.RTV.InUse", function( ply )
	if !ply:IsBot() then ServerInUse() end
end )

local function StartForEmptyServer()
	if RTV.SomeoneJoined or !RTV.ShouldChange() then return end	-- SomeoneJoined: still loading in

	local time = MapVote.PHXConfig.TimeLimit or 28
	print("MapVote: Server emptied, attempting to force change map and voting random map in "..time.." seconds!")
	RTV.ForEmptyServer = true
	RTV.Start()
end

hook.Add( "PlayerDisconnected", "PHX.RTV.Remove", function( ply )

	if ply.RTVoted then
		RTV.RemoveVote()
	end

	if !ply:IsBot() then RTV.SomeoneJoined = false end

	timer.Simple( 0.1, function()
		-- Someone leaving a vote that is running, about to run (the end-of-game
		-- one included), or already decided must not start it over.
		if MapVote.Allow or RTV.Pending or MapVote.ChangingMap or VoteDue() or RTV.BelowMinimum() then return end

		if (#player.GetHumans() < 1 && !MapVote.PHXConfig.ChangeMapNoPlayer) then 
			print("MapVote: There is no player to force change map...")
		else
			if #player.GetHumans() < 1 then
				StartForEmptyServer()
			elseif RTV.ShouldChange() then
				RTV.Start()
			end
		end
	end )

end )

function RTV.CanVote( ply )
	local plyCount = #player.GetHumans()
	
	if !IsValid( ply ) then return false, "PHXM_MV_MUST_WAIT" end	-- console/server has no vote.
	
	if RTV._ActualWait >= CurTime() then
		return false, "PHXM_MV_MUST_WAIT"
	end

	-- MapVote.Allow is the real "a vote is running" flag; the old globals here
	-- ("In_Voting" / RTV.ChangingMaps) were never set by anything. Pending
	-- covers RTV's own countdown, when Allow is still false.
	if MapVote.Allow or RTV.Pending then
		return false, "PHXM_MV_VOTEINPROG"
	end

	if MapVote.ChangingMap then
		return false, "PHXM_MV_ALR_IN_VOTE"
	end

	-- The end-of-game vote is on its way: say so, in the words everyone was
	-- just given when the game ended.
	if VoteDue() then
		return false, "CHAT_STARTING_MAPVOTE"
	end

	if ply.RTVoted then
		return false, "PHXM_MV_HAS_VOTED"
	end
	if plyCount < RTV.GetPlayerCount() then
        return false, "PHXM_MV_NEED_MORE_PLY"
    end

	return true

end

function RTV.StartVote( ply )

	local can, err = RTV.CanVote(ply)

	if not can then
		RTV.ChatPrint( "WARNING", ply, false, err )
		return
	end

	RTV.AddVote( ply )

end

concommand.Add( "rtv_start", RTV.StartVote )

hook.Add( "PlayerSay", "PHX.RTV.Chat", function( ply, text )

	if table.HasValue( RTV.ChatCommands, string.lower(text) ) then
		RTV.StartVote( ply )
		return ""
	end

end )