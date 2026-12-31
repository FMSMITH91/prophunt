AddCSLuaFile()

DEFINE_BASECLASS( "base_anim" )

ENT.PrintName 	= "Prop Decoy Entity"
ENT.Author 		= "Wolvindra-Vinzuerio"
ENT.Information	= "A fake prop entity, which only have 10 damage"
ENT.Category 	= ""
ENT.Editable 	= true
ENT.Spawnable 	= true
ENT.AdminOnly 	= false
ENT.RenderGroup = RENDERGROUP_BOTH
ENT.DefaultColor = Vector(1,1,1)
ENT.health      = 10

function ENT:SetupDataTables()
    self:NetworkVar( "Vector", 0, "fEntityColor" )
	self:NetworkVar( "Int",    0, "ApplyModelFromMap", { KeyName = "takemodelfrommap" } )
	self:NetworkVar( "Int",    1, "OverrideHealth", { KeyName = "health" } )
	self:NetworkVar( "String", 0, "OverrideModel", { KeyName = "model" } )
    
    if SERVER then
        self:SetfEntityColor( self.DefaultColor )
		self:SetApplyModelFromMap( 0 )
		self:SetOverrideHealth( 0 )
		self:SetOverrideModel( "models/player/kleiner.mdl" )
    end
end

function ENT:KeyValue( key, value )
	--[[ if key == "takemodelfrommap" then
		self:SetApplyModelFromMap( math.Clamp(tonumber(value), 0, 2) )
	else
		self:SetNetworkKeyValue(key, value)
	end ]]
	
	if ( self:SetNetworkKeyValue( key, value ) ) then
		return
	end
end

function ENT:Initialize()
	if SERVER then
		-- Checked here rather than by each thing that spawns one: maps place them too.
		if !PHX:QCVar( "ph_enable_decoy_reward" ) then self:Remove() return end
	
		local ModelCondition = self:GetApplyModelFromMap()
		if ModelCondition > 0 then
			
			if ModelCondition == 1 then
				self:TakeModelFromMap()
				self:SetPos( self:GetPos() - Vector(0,0,self:OBBMins().z) )
			elseif ModelCondition == 2 then
				local mdl = self:GetOverrideModel()
				if (mdl) and mdl ~= nil and mdl ~= "" then
					self:SetModel( mdl )
				end
			end
		
		else
		
			self:SetModel( "models/player/kleiner.mdl" )
		
		end
	
        self:PhysicsInit(SOLID_BBOX)
        self:SetSolid(SOLID_BBOX)
		self:SetMoveType(MOVETYPE_NONE)
        self.owner = NULL
        
		if self:GetOverrideHealth() > 0 then
			self.health = self:GetOverrideHealth()
		else
			self.health = GetConVar( "ph_decoy_health" ):GetInt()
		end
		
	end
    
    self.DefaultColor = util.ColorToVector( team.GetColor(TEAM_PROPS) )
end

if CLIENT then
	function ENT:Draw()
		self:DrawModel()
	end
end

ENT.GetPlayerColor = function( self )
    local state = GetGlobalBool( "ph_enable_prop_player_color" , false )
    if state then
        return self:GetfEntityColor()
    else
        return self.DefaultColor
    end
end

ENT.LaughsSound = {
	-- SoundDuration() is broken, we have to put this temporarily.
	-- Todo: use PHX:SoundDuration() instead.
	{ "vo/ravenholm/madlaugh04.wav", 2.5 },
	{ "misc/fakeprop_laugh1.mp3", 11.5 },
	{ "misc/fakeprop_laugh2.mp3", 10 },
    { "misc/fakeprop_laugh3.mp3", 1.4 }
}


if SERVER then	

    function ENT:TakeModelFromMap()
        local physProp = ents.FindByClass("prop_physics*")
        if table.IsEmpty( physProp ) then return end	-- map has no physics props to copy.
        
        local RandomProp = physProp[math.random(1, #physProp)]
        if !IsValid( RandomProp ) then return end
        
        self:SetModel( RandomProp:GetModel() )
        self:SetCollisionBounds( RandomProp:GetCollisionBounds() )
    end

    function ENT:ChangeModel( strEnt, pos )
        if !IsValid( strEnt ) then return end	-- takes an entity, not a model path.
        self:SetModel( strEnt:GetModel() )
        self:SetCollisionBounds( strEnt:GetCollisionBounds() )
    end
    
	-- Unused, but in case if there's something else is needed.
    function ENT:TheOwner( ent )
        self.owner = ent
    end
	
	-- The laugh plays from a stand-in entity that outlives the decoy. Skipped
	-- at the entity limit rather than erroring before the decoy is removed.
	function ENT:PlayDeathLaugh()
		local targ = ents.Create("info_target")
		if !IsValid(targ) then return end
		targ:SetPos(self:GetPos())
		targ:SetAngles(self:GetAngles())
		targ:Spawn()
		
		local randLaugh = self.LaughsSound[math.random(1,#self.LaughsSound)]
		timer.Simple(0, function()
			if IsValid(targ) then targ:EmitSound( randLaugh[1] , 85, math.random(80, 120) ) end
		end)
		
		SafeRemoveEntityDelayed(targ, randLaugh[2])
	end
	
	function ENT:OnTakeDamage(dmg)
		-- Remove() only takes effect at the end of the frame, so a second hit in
		-- the same tick would run the death (and steal frags) again.
		if self.Killed or self:IsMarkedForDeletion() then return end
		
		local attacker = dmg:GetAttacker()
		local inflictor = dmg:GetInflictor()
		local owner = self:GetOwner()

		-- Health
		if GAMEMODE:InRound() and IsValid(attacker) and attacker:IsPlayer() and attacker:Team() == TEAM_HUNTERS and dmg:GetDamage() > 0 then
			self.health = self.health - dmg:GetDamage()
			
			if self.health <= 0 then
				self.Killed = true
				hook.Call("PH_OnFakePropKilled", nil, attacker)
				
				-- Steal attacker's frags and give the frags to the owner of this prop!
                if IsValid(owner) then
                    attacker:SetFrags( attacker:Frags() - 1 )
                    owner:AddFrags( 1 )
                    owner.propdecoy = nil
                    owner:PHXChatInfo( "GOOD", "DECOY_FRAGS_RECEIVED", attacker:Nick() )
                end
				
				self:PlayDeathLaugh()
				
				net.Start("PHX.DeathNoticeDecoy")
                    net.WriteEntity( attacker )
                    net.WriteEntity( inflictor )
                net.Broadcast()
				self:Remove()
			end
		end
	end
    
    -- Remove this shitty props on Round End
    hook.Add("PH_RoundEndResult", "PHX.DestroyDecoys", function(r,rt)
        for _,v in pairs(player.GetAll()) do
            if IsValid(v.propdecoy) then
                v.propdecoy:SetOwner(NULL)
                v.propdecoy = nil
            end
        end
        
        timer.Simple(0.1, function()
            for _,decoys in pairs(ents.FindByClass("ph_fake_prop")) do
                decoys:Remove()
            end
        end)
    end)
	
end