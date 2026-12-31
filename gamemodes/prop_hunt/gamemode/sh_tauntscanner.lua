local netReq 	= "PHX.scan_ReqTaunts"
local netRecv	= "PHX.scan_SendTauntLists"

if SERVER then
	util.AddNetworkString( netReq )
	util.AddNetworkString( netRecv )
end

--local DefaultPath 	= "sound/taunts_gmi"
local DefaultPath	= "taunts_phx"

-- Reference: http://lua-users.org/wiki/StringRecipes
local function format(first, rest)
   return first:upper()..rest:lower()
end

local function NiceTitle( str )
	str = str:gsub("(%a)([%w_']*)", format)
	return str
end

local Taunts = {}

-- BUG: team.GetName isn't available at early moment, even though moving the inclusion after GM:CreateTeam() ...
local TeamName = {
	[1]	= "Hunters",
	[2]	= "Props"
}

if SERVER then	
	local function AddToTable( idTeam, tauntCat, data )
		PHX:VerboseMsg("[TauntScanner] Adding to Taunt Table: Team[" .. TeamName[idTeam] .. "], Category:" .. tauntCat .. ", Total Taunt Data: " .. tostring(table.Count(data)))
		-- Keep any team already stored under this category, otherwise scanning team 2
		-- wipes team 1's taunts whenever both teams share a category folder name.
		Taunts[tauntCat] = Taunts[tauntCat] or {}
		-- Merge the same team too: two scan folders with the same category name used
		-- to keep only the last folder's taunts. On a name clash the first one wins.
		local dest = Taunts[tauntCat][idTeam]
		if !dest then
			Taunts[tauntCat][idTeam] = data
			return
		end
		for name,path in pairs(data) do
			if dest[name] == nil then
				dest[name] = path
			else
				PHX:VerboseMsg("[TauntScanner] Duplicate taunt name '" .. name .. "' in category " .. tauntCat .. ", keeping the first one.")
			end
		end
	end
	
	local function addtaunt( teamID, tFile, fCat, ext, tblTemp, sTauntPath )
		for _,FileExt in SortedPairs( tFile ) do
			local namenoex = FileExt 				-- just initialize with default "taunt_name.wav"
			if string.find(FileExt, "^taunt_") then	-- this was only used for my taunts for better organizing. otherwise you can name it whatever you want.
				namenoex = string.gsub(FileExt, "taunt_([%w_]+)%."..ext.."$", "%1")
			else
				namenoex = string.gsub(FileExt, "([%w_]+)%."..ext.."$", "%1")
			end
			
			local nicename = NiceTitle( string.Replace(namenoex, "_", " ") ) -- origin: string.upper
			local path = sTauntPath .. "/" .. tostring(teamID) .. "/" .. fCat .. "/" .. FileExt
			
			tblTemp[ nicename ] = path
		end
	end

	function PHX:TauntScanFolder( tauntPath )		
		if !file.Exists("sound/" .. tauntPath, "GAME") then
			ErrorNoHalt("PHX Taunt Scanner Error: Path " .. tauntPath .. " does not exists!"); return;
		end
		
		local err = 0
		
		-- Hunter = 1, Prop = 2
		for TEAM_ID=1,2 do
		
		  if file.Exists("sound/" .. tauntPath .. "/" ..tostring(TEAM_ID), "GAME") then 
		
			  local _,dir = file.Find( "sound/" .. tauntPath .. "/" .. tostring(TEAM_ID) .. "/*", "GAME" )
			  
			  for _,cat in pairs( dir ) do
				local curData = {}
				
				local fmp3,_ = file.Find( "sound/" .. tauntPath .. "/" .. tostring(TEAM_ID) .. "/" .. cat .. "/*.mp3", "GAME" )
				local fwav,_ = file.Find( "sound/" .. tauntPath .. "/" .. tostring(TEAM_ID) .. "/" .. cat .. "/*.wav", "GAME" )
				local fogg,_ = file.Find( "sound/" .. tauntPath .. "/" .. tostring(TEAM_ID) .. "/" .. cat .. "/*.ogg", "GAME" )
				
				-- search for MP3s
				addtaunt(TEAM_ID, fmp3, cat, "mp3", curData, tauntPath)
				-- search for WAVs
				addtaunt(TEAM_ID, fwav, cat, "wav", curData, tauntPath)
				-- search for OGGs
				addtaunt(TEAM_ID, fogg, cat, "ogg", curData, tauntPath)
				
				AddToTable(TEAM_ID, NiceTitle( string.Replace(cat, "_", " ") ), curData) -- origin: string.upper
				
			  end
			  
		  else
			
			err = err + 1
			PHX:VerboseMsg("[TauntScanner] " .. TeamName[TEAM_ID] .. "'s taunt seems to be empty, nothing to add.")
			
		  end
		  
		  if err == 2 then
			print("[TauntScanner] Both Teams have no taunts detected in folder '".. tauntPath .."'. Are you trying to add empty folder?")
		  end
		
		end
	
	end
	
	--[[
		== Adding External Taunt Scan Folder (Usually for Workshop) ==
		
		/!\ CURRENTLY DOES NOT SUPPORT TAUNT LOADER /!\
		
		Usage: list.Set("PHX.TauntScanFolder", "Taunt Name", "folder_name")
		Example: list.Set("PHX.TauntScanFolder", "Awesome Taunt XD", "my_custom_taunts_folder") -- Taunt Folder must be located in: <root>/garrysmod/sound/my_custom_taunts_folder/
		
		== RULES ==
		- Your Custom Folder must contain "1" and "2" Folder. They are used for Team Hunter (ID 1) and Team Props (ID 2)
		- Each Teams Folder must containts folder as a category name. Example: "my_custom_prop_category"
		- Each Category folders must only contains file names. Acceptable File Extensions are: 
			[*] MP3s
			[*] WAVs
			[*] OGGs
			[-] Any subfolders will be ignored.
		- ALL FOLDER & FILE NAMING RULES [IMPORTANT]:
			[*]	Must 'lower case' letters. No Exception!
			[-] No White Spaces
			[-] No Upper Case Letters
			[-] No Weird Symbols.
			[-] In Linux OS, File Names MUST be lower case!
		- Careful by not to use any UTF-8 characters. This is caused by "Title Formating" that uses LUA String Patterns to format file names into "Nice Title".
		  This is not guaranteed 100% will work for non-English words.
		    (this may results a residue of file extensions. e.g: '<some non-english-words>.mp3' instead of '<Some Nice English Words>' in the taunt list.)
		
		File Structures Examples:
		
		sound/
			my_custom_taunts_folder/	(This is your BASE FOLDER. If you want to make it more organized, You can add Subfolders as a base folder and they must contains "1" and "2" folders exists!)
										
										Note: Subfolders ARE NOT SCANNED AUTOMATICALLY! You have to Re-Add the path to the list! e.g: 
											list.Set("PHX.TauntScanFolder", "Awesome Taunt #1", "my_custom_taunts_folder")
											list.Set("PHX.TauntScanFolder", "Awesome Taunt #2", "my_custom_taunts_folder/subfolder1")
											list.Set("PHX.TauntScanFolder", "Awesome Taunt #3", "my_custom_taunts_folder/subfolder2")
											list.Set("PHX.TauntScanFolder", "Awesome Taunt #4", "my_custom_taunts_folder/subfolder1/anotherfolder")
										
				/1  (this is for team hunters. Existing files in this folder will be ignored)
					category_example_1/
						taunt_names1.wav (can be .mp3 or .ogg too, Folders will be skipped)
					category_example_2/
						random_name.wav (can be .mp3 or .ogg too, Folders will be skipped)
				/2	(this is for team props - Same Rules from Hunter for files and folders.)
					category_example_1/
						taunt_names1.wav
					category_example_2/
						random_name.wav
				/subfolder1
					/1
						category
							/example.wav
					/2
						/category
							/example.wav
					...
	]]--
	
	--Add to PHX Taunt Table. Use "Initialize" instead.
	local CompressedTaunt,CompressedTauntSize
	hook.Add("Initialize", "PHX.InitScannedTauntData", function()
		if PHX:QCVar( "ph_enable_taunt_scanner" ) then	-- Disabled = no operation will be done. You also need to restart map to enable this feature!
			-- Scan default taunts
			if PHX:QCVar( "ph_include_default_taunt" ) then
				PHX:TauntScanFolder( DefaultPath )
			end
			-- And then, add external taunts directories, if any.
			for tauntName, tauntFolder in SortedPairs( list.Get("PHX.TauntScanFolder") ) do	-- please sort.
				PHX:VerboseMsg("[TauntScanner:Addon][".. tauntName .."] Scanning custom Taunt folder: 'sound/"..tauntFolder.."'...")
				PHX:TauntScanFolder( tauntFolder )
			end
			
			-- Start adding.
			for category, data in SortedPairs( Taunts ) do
				PHX:ManageTaunt( category, data )
			end
			
			if table.IsEmpty( Taunts ) then
				MsgN("!! WARNING: Taunt Scanner List is EMPTY, this may due to `ph_include_default_taunt` convar is set to 0 or you don't have any custom taunts installed!")
				MsgN("!! Not Broacasting Taunt Scanner List because the list is EMPTY...")
				
				return
			end
			-- Prepare data and compress tables to clients. This is only available after the map is fully loaded.
			-- Do Not Re-broadcast!
			CompressedTaunt,CompressedTauntSize = util.PHXQuickCompress( Taunts )
		else
			print("[TauntScanner] Taunt Scanner is Disabled.")
		end		
	end)
	
	hook.Add("PlayerInitialSpawn", "PHX.SetupScannedTauntData", function(ply)
		--wait for client to request the data. They can't request anymore after they receive the data unless they have to reconnect.
		--Keep this available even though taunt scanner is disabled.
		ply.HasTauntScannedData = false
	end)
	
	-- GMod caps one net message at about 64KB whatever the width of its length
	-- field, so the compressed list goes out in slices the client joins back up.
	-- Slices go out 0.1s apart so a big list doesn't flood the reliable stream.
	local CHUNK_SIZE = 60000
	
	local function SendTauntChunk( ply, index, total )
		if !IsValid(ply) then return end
		
		local chunk = string.sub( CompressedTaunt, (index - 1) * CHUNK_SIZE + 1, index * CHUNK_SIZE )
		net.Start(netRecv)
			net.WriteUInt(index, 16)
			net.WriteUInt(total, 16)
			net.WriteUInt(#chunk, 16)
			net.WriteData(chunk, #chunk)
		net.Send(ply)
		
		if index < total then
			timer.Simple(0.1, function() SendTauntChunk( ply, index + 1, total ) end)
		end
	end
	
    local function SendTauntsInfo( ply )
        if !PHX:QCVar( "ph_enable_taunt_scanner" ) then
			ply:PrintMessage(HUD_PRINTCONSOLE, "[PHX] Taunt Scanner is Disabled.")
			return
		end

		local plName = ply:Nick()

		if table.IsEmpty( Taunts ) or !CompressedTaunt then
			MsgN("!! Not sending Taunt Scanner List to " .. plName .. " because the list is EMPTY!")
			return
		end
	
		if !ply.HasTauntScannedData then
			-- Claim the slot NOW, not inside the timer. Setting it there left a
			-- 0.1s window in which every extra request from the same client
			-- queued another full compressed send of the whole taunt table.
			ply.HasTauntScannedData = true

			PHX:VerboseMsg("[TauntScanner] Sending Taunt Scanner Data to player: " .. plName .. ", Size: " .. tostring(CompressedTauntSize) .. " Bytes")
		    timer.Simple(0.1, function()
				SendTauntChunk( ply, 1, math.ceil( CompressedTauntSize / CHUNK_SIZE ) )
			end)
		else
			ply:PrintMessage(HUD_PRINTCONSOLE, "[PHX] Request Rejected: You have requested Taunt Scanner data ONCE. To refresh, please reconnect to the server!")
		end
		-- you can't request anymore unless reconnect to get a refresh list!
    end
    
	net.Receive( netReq, function( len, ply )
		if ply:IsListenServerHost() then
            timer.Simple(2, function() if IsValid( ply ) then SendTauntsInfo( ply ) end end)
        else
            -- send after next frame
            timer.Simple(0, function() if IsValid( ply ) then SendTauntsInfo( ply ) end end)
        end
	end )
end


if CLIENT then
	hook.Add( "InitPostEntity", "PHX.requestTauntScanner", function()
		net.Start( netReq )
		net.SendToServer()
	end )
	
	-- The list arrives in slices (see SendTauntChunk). Net messages arrive in
	-- order, so the last slice means the whole list is here.
	local chunks = {}
	net.Receive(netRecv, function()
		local index = net.ReadUInt(16)
		local total = net.ReadUInt(16)
		local size = net.ReadUInt(16)
		chunks[index] = net.ReadData(size)
		
		if index < total then return end
		
		for i = 1, total do
			if !chunks[i] then
				chunks = {}
				ErrorNoHalt("[TauntScanner] Taunt scanner data arrived incomplete, ignoring it.\n")
				return
			end
		end
		
		PHX:VerboseMsg("[TauntScanner] Received taunt scanner data, Processing...")
		
		local taunts = table.concat( chunks, "", 1, total )
		chunks = {}
		-- A taunt is named after its file, so 01.mp3 is "01"; turned into the number 1 the
		-- server does not know it.
		local Conv = util.PHXQuickDecompress( taunts, true )
		if !Conv then
			PHX:VerboseMsg("[TauntScanner] Could not decompress the taunt scanner data, ignoring it.", 2)
			return
		end
		
		if PHX and PHX.ManageTaunt ~= nil then
			for cat, teams in pairs(Conv) do
				-- Only the team IDs are numbers.
				local data = {}
				for teamid, sounds in pairs(teams) do data[tonumber(teamid)] = sounds end
				PHX:ManageTaunt(cat, data)
			end
		end

		-- Mark TAUNT_FALLBACK to nil to make sure taunt window is working.
		TAUNT_FALLBACK = nil
		
		PHX:VerboseMsg("[TauntScanner] Taunts successfully added! - Have Fun and Enjoy!")
	end)
end