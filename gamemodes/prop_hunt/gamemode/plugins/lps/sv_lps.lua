PHX.LPS.SOUND = {}
PHX.LPS.SOUND.ALERT = {}
PHX.LPS.SOUND.MUSIC = {}
PHX.LPS.SOUND.CURRENT = {}
PHX.LPS.SOUND.LASTMUSIC = {}

local strMusicTimer     = "tmr_LPSMusic"
local strAlertTimer     = "tmr_AlertSnd"
-- Allow only LPS after hunters are unblinded. Set 'true' once the hook is called.
local LPSAllowed = false

PHX.LPS.ROUND_LEFT = 1

-- Len is -1 without the duration library, and 0 or NaN for a file it cannot
-- read. Queue the next track only after a real length, or the music restarted
-- every 0.2s; otherwise the track plays once.
local function QueueNextTrack( len, ply )
    if !isnumber( len ) or !( len > 0 and len < math.huge ) then return end
    timer.Create( strMusicTimer, len + 0.2, 1, function()
        PHX.LPS:CreateSound( ply )
    end )
end

function PHX.LPS:CreateSound( ply )

    if IsValid( ply ) and ply:Alive() and ply:Team() == TEAM_PROPS then

        self:RandomizeMusic()
        if not self.SOUND.CURRENT then return end -- no sound/lps/music files mounted.

        local filter = RecipientFilter()
        for _,v in pairs( player.GetAll() ) do
            local listenMusic = v:GetInfoNum("lps_cl_listen_music", 0)
            if tobool(listenMusic) then
                filter:AddPlayer( v )
            end
        end
        
        -- Stop the last track: with a wrong length the next one can start early.
        local last = self.SOUND.LASTPATCH
        if last then last:Stop() end

        local snd = CreateSound( ply, self.SOUND.CURRENT.sound, filter )
        self.SOUND.CURRENT.sndObj = snd
        self.SOUND.CURRENT.Owner = ply
        self.SOUND.LASTPATCH = snd
        snd:SetSoundLevel(0)
        snd:PlayEx(0.95,100)
        
        QueueNextTrack( self.SOUND.CURRENT.Len, ply )
        
    end
    
end

function PHX.LPS:AddSound( tblKey, Directory )

    local files = { "wav", "mp3", "ogg" }
    
    for i=1,#files do
        for _,filename in pairs(file.Find("sound/lps/"..Directory.."/*."..files[i], "GAME")) do
            local t = {}
            t.sound    = "lps/"..Directory.."/"..filename
            if files[i] == "ogg" then
                t.Len = SoundDuration( "lps/"..Directory.."/"..filename )
            else
                t.Len = PHX:SoundDuration( "lps/"..Directory.."/"..filename )
            end
            t.filename  = filename  -- maybe unused, but just in case if you need it.
            t.ext       = files[i]  -- maybe unused, but just in case if you need it.
            table.insert(self.SOUND[tblKey], t)
            
            -- Add to Resources, if any.
            resource.AddFile("sound/lps/"..Directory.."/"..filename)
        end
    end

end

function PHX.LPS:RandomizeMusic()
    self.SOUND.CURRENT = self:GetMusic()
end

function PHX.LPS:GetAlertSound()
    if table.IsEmpty( self.SOUND.ALERT ) then return end
    
    local get   = self.SOUND.ALERT[math.random(1, #self.SOUND.ALERT)]
    return get
end

function PHX.LPS:GetMusic()

    local get
    
    if table.IsEmpty( self.SOUND.MUSIC ) then return end
    
    -- Give up after a few tries: with a single track this could never satisfy
    -- the condition and would hang the server.
    for _ = 1, 10 do
        get = self.SOUND.MUSIC[math.random(1, #self.SOUND.MUSIC)]
        if get ~= self.SOUND.LASTMUSIC then break end
    end
    
    self.SOUND.LASTMUSIC = get
    return get
end

function PHX.LPS:TrailColorTranslate( color )
    local c = self:GetHexColor( color, "lps_trail_color", false )
    return Color(c.R, c.G, c.B)
end

local function ResetPlayerStat( ply )
    ply:SetLPSWeapon( "No Weapon" )
    if ply:IsLastStanding() then 
        ply:SetLastStanding( false )
        SetGlobalBool("LPS.InLastPropStanding", false)
    end
    
    -- In case of disconnect
    if PHX.LPS.SOUND.CURRENT and PHX.LPS.SOUND.CURRENT ~= nil and 
    PHX.LPS.SOUND.CURRENT.Owner and PHX.LPS.SOUND.CURRENT.Owner ~= nil and 
    PHX.LPS.SOUND.CURRENT.sndObj and PHX.LPS.SOUND.CURRENT.sndObj then
        if PHX.LPS.SOUND.CURRENT.Owner == ply then
            PHX.LPS.SOUND.CURRENT.sndObj:Stop()
        end
    end
    
    -- Client side indicator, they are networked.
    ply:SetLPSWeaponState( LPS_WEAPON_UNARMED )
end

-- Hooks
hook.Add("Initialize", "LPS.CreateSoundHook", function()
    PHX.LPS:AddSound( "ALERT", "alert" )
    PHX.LPS:AddSound( "MUSIC", "music" )
end)

hook.Add("PlayerCanPickupWeapon", "LPS.GiveDummyWeapon", function( ply, wep )
    if ply:Team() == TEAM_PROPS and ply:Alive() and ply:IsLastStanding() and GetGlobalBool( "InRound", false ) then
        if ( ply:HasWeapon( wep:GetClass() ) ) then return false end
        if wep:GetClass() == PHX.LPS.DUMMYWEAPON then return true end
    end
end)

hook.Add("PlayerInitialSpawn", "LPS.PrepareData", function( ply )
    ResetPlayerStat( ply )
end)

-- In case an admin tries to respawn when the Event is still running, this needs to be reset as well.
hook.Add("PlayerSpawn", "LPS.ResetWeaponState", function(ply)
    ResetPlayerStat( ply )
end)
-- End of Hooks

local function StopMusic()

    -- Stop Music Background & Timer.
    if PHX.LPS.SOUND.CURRENT and PHX.LPS.SOUND.CURRENT ~= nil and 
        PHX.LPS.SOUND.CURRENT.sndObj and PHX.LPS.SOUND.CURRENT.sndObj ~= nil then
        PHX.LPS.SOUND.CURRENT.sndObj:Stop()
    end
    
    if timer.Exists(strAlertTimer) then timer.Remove(strAlertTimer) end
    if timer.Exists(strMusicTimer) then timer.Remove(strMusicTimer) end

end

hook.Add("PH_RoundEnd", "LPS.RER_ResetWeaponState", function()
    LPSAllowed = false
    for _,ply in ipairs( player.GetAll() ) do
        ResetPlayerStat( ply )
    end
    
    StopMusic()
end)
-- lps_start_random_round's pick for this round, nil until it is needed. Every prop
-- that dies or leaves checks again, and each check used to roll afresh.
local bRandomRound = nil
hook.Add("PostCleanupMap", "LPS.CheckRespawnUnblind", function()
    LPSAllowed = false
    bRandomRound = nil
end)

-- The five preconditions, in their original short-circuit order.
local function CanStartLPS()
    return team.NumPlayers(TEAM_PROPS) >= PHX:GetCVar( "lps_mins_prop_players" ) and LPSAllowed and GAMEMODE:GetTeamAliveCounts()[TEAM_PROPS] == 1 and GAMEMODE:InRound() and (not GetGlobalBool("LPS.InLastPropStanding", false))
end

-- false when lps_start_random_round or lps_start_delayed_rounds skips this round.
local function IsLPSRound()
    local RN = GetGlobalInt( "RoundNumber", 0 )
    local XR = PHX:GetCVar( "lps_start_every_x_rounds" )

    if PHX:GetCVar( "lps_start_random_round" ) then
        if bRandomRound == nil then bRandomRound = math.random(0,1) == 1 end
        return bRandomRound
    elseif PHX:GetCVar( "lps_start_delayed_rounds" ) then
        -- Skip over rounds that passed without LPS (props won on time, too few props...).
        -- Waiting for an exact match stopped LPS for the rest of the map after one miss.
        XR = math.max( XR, 1 )
        while PHX.LPS.ROUND_LEFT < RN do
            PHX.LPS.ROUND_LEFT = PHX.LPS.ROUND_LEFT + XR
        end
        if PHX.LPS.ROUND_LEFT ~= RN then return false end
        PHX.LPS.ROUND_LEFT = RN + XR
    end

    return true
end

-- Fills PHX.LPS.WEAPON2 from lps_weapon, falling back to a random weapon.
local function SelectLPSWeapon()
    local SelWep = PHX:GetCVar( "lps_weapon" )
    if SelWep == "random" then
        PHX.LPS.WEAPON2.DATA,PHX.LPS.WEAPON2.NAME = table.Random( PHX.LPS.WEAPON_NEW )
    else
        local datacheck = PHX.LPS.WEAPON_NEW[ SelWep ]
        if !datacheck or datacheck == nil then
            print("[LPS] WARNING: Weapon data for " .. SelWep .. " was not found in table. Randomizing weapon instead!!")
            PHX.LPS.WEAPON2.DATA,PHX.LPS.WEAPON2.NAME = table.Random( PHX.LPS.WEAPON_NEW )
        else
            PHX.LPS.WEAPON2.DATA = datacheck
            PHX.LPS.WEAPON2.NAME = SelWep
        end
    end
end

local function CreateLPSTrail( pl )
    local TrailCol = PHX.LPS:TrailColorTranslate( PHX:GetCVar( "lps_trail_color" ) )
    local TrailTex = PHX:GetCVar( "lps_trail_texture" )

    if !file.Exists("materials/" .. TrailTex .. ".vmt", "GAME") then
        print("[LPS] Texture file for creating Trail: '" .. TrailTex .. "' was not found! Reverting back to default!!")
        TrailTex = "trails/laser"
    end

    pl:CreateLPSTrail( 0, TrailCol, false, 15, 1, 4, 0.125, TrailTex )
end

-- Arms one surviving prop as the last prop standing.
local function MakeLastProp( pl )
    -- Remove previously weapon attached to player, if any.
    if pl:HasLPSWeapon() then pl:RemoveLPSWeaponEntity() end

    SelectLPSWeapon()
    local ammo = util.LPSgetConValue( PHX.LPS.WEAPON2.DATA.AmmoCount )
    pl:SetLPSAmmoCount( ammo )
    pl:SetLPSWeapon( PHX.LPS.WEAPON2.NAME )
    pl:CreateLPSWeaponEntity( PHX.LPS.WEAPON2.DATA.WorldModel, PHX.LPS.WEAPON2.DATA.FixAngles, PHX.LPS.WEAPON2.DATA.FixPos )
    pl:SetLastStanding( true )
    timer.Simple(0, function() -- Give the dummy weapon. We'll give it on the next frame.
        if IsValid(pl) and pl:Alive() and pl:IsLastStanding() then pl:Give( PHX.LPS.DUMMYWEAPON ) end
    end)
    pl:SetLPSWeaponState( LPS_WEAPON_READY )

    -- Health & Armor Options
    if PHX:GetCVar( "lps_use_normal_health" ) then pl:SetHealthProp(100) end
    if PHX:GetCVar( "ph_allow_armor" ) and PHX:GetCVar( "lps_use_armor" ) then pl:SetArmor(100) end

    pl:PrintCenter( "LASTPROP_ANNOUNCE", Color(240,72,82) )

    if PHX:GetCVar("lps_trail_show") then CreateLPSTrail( pl ) end
end

-- Tells everyone but the last prop, then plays the alert and queues the music.
local function AnnounceLastProp( stand )
    for _,p in pairs(player.GetAll()) do
        if p:IsLastStanding() then
            continue
        else
            p:PrintCenter( "LASTPROP_ANNOUNCE_ALL", Color(180,230,30) )
            p:PHXNotify( "LASTPROP_ANNOUNCE_ALL", "ERROR", 4, true )
        end
    end

    -- nil when no sound/lps/alert files are mounted: skip the alert, start the music at once.
    local AlertSnd = PHX.LPS:GetAlertSound()
    local world = game.GetWorld()
    if AlertSnd then world:EmitSound( AlertSnd.sound, 0, 100, 0.8, CHAN_STATIC ) end

    if PHX:GetCVar( "lps_enable_music" ) then
        timer.Create(strAlertTimer, AlertSnd and AlertSnd.Len or 0, 1, function() PHX.LPS:CreateSound( stand ) end)
    end
end

-- Doesn't need the prop that died, so PH_BlindTimeOver can run it as well.
local function CheckLastProp()
    if not CanStartLPS() or not IsLPSRound() then return end

    local stand = NULL

    -- Clear previously played song, if any.
    StopMusic()

    for _, pl in pairs(team.GetPlayers(TEAM_PROPS)) do
        if pl:Alive() and (not pl:IsLastStanding()) then
            MakeLastProp( pl )
            stand = pl
        end
    end

    SetGlobalBool("LPS.InLastPropStanding", true) -- for Think
    -- FIX 01/30/2023: Replaced 'pl' to 'stand'. pl was nil.
    hook.Call( "PHInLastPropStanding", nil, stand, PHX.LPS.WEAPON2.NAME, PHX.LPS.WEAPON2.DATA ) -- for Something you need to "hook.Add" it.

    AnnounceLastProp( stand )
end

local function DoPlayerCheck(ply)

    if PHX:GetCVar( "lps_enable" ) and ply:Team() == TEAM_PROPS then
        
        -- Gives delay in case hunter throws a grenade or something or 2 player prop were killed simultaneously
        timer.Simple(0.5, CheckLastProp)

    end
end

hook.Add("PH_BlindTimeOver","LPS.BlindTimeOverAllow", function()
    LPSAllowed = true
    -- A prop that died while hunters were blind left one survivor nobody re-checked.
    if PHX:GetCVar( "lps_enable" ) then timer.Simple(0.5, CheckLastProp) end
end)

hook.Add("PostPlayerDeath", "LPS.DoCheckDeath", function( ply )
    ResetPlayerStat( ply )
    DoPlayerCheck( ply )
end)
hook.Add("PlayerDisconnected", "LPS.DisconnectLPS", function( ply ) 
    ResetPlayerStat( ply )
    DoPlayerCheck( ply )
end)