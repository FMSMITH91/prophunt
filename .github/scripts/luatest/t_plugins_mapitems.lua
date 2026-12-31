dofile((debug.getinfo(1, "S").source:match("@(.*/)") or "./") .. "runner.lua")

-- Balls, crystals and decoys that are turned off stay off however they are spawned:
-- built into the map, by the map's item spawner, or by the game.
local ENTS = "gamemodes/prop_hunt/entities/entities/"
SOLID_BBOX, SOLID_VPHYSICS, MOVETYPE_NONE, MOVETYPE_VPHYSICS, SIMPLE_USE, RENDERGROUP_BOTH = 2, 6, 0, 6, 3, 7
function AddCSLuaFile() end
function include() end
function DEFINE_BASECLASS() end
function Model(m) return m end
function Sound(s) return s end
function MsgC() end
util.ColorToVector = function() return Vector(1, 1, 1) end

-- The cvars these entities read, as the server has them at map load.
local cv = {}
function PHX:QCVar(n)
  if cv[n] == nil then error("unexpected cvar " .. tostring(n), 2) end
  return cv[n]
end
PHX.GetCVar = PHX.QCVar
local realGetConVar = GetConVar
function GetConVar(n)
  if n == "ph_decoy_health" then return { GetInt = function() return 10 end } end
  return realGetConVar(n)
end

local REG, created, sounds = {}, {}, 0
local Ent = {}
function Ent:Remove() self._removed = true end
function Ent:EmitSound() sounds = sounds + 1 end
function Ent:GetClass() return self._cls end
function Ent:EntIndex() return 1 end
function Ent:GetPos() return Vector(0, 0, 0) end
function Ent:HasSpawnFlags() return false end
function Ent:GetPhysicsObject() return NULL end
function Ent:Spawn() if self.Initialize then self:Initialize() end end
function Ent:NetworkVar(_, _, name)
  self["Get" .. name] = function(e) return e._nv[name] end
  self["Set" .. name] = function(e, v) e._nv[name] = v end
end
for _, m in ipairs{ "SetModel", "PhysicsInit", "SetMoveType", "SetSolid", "SetUseType", "SetHealth", "SetPos",
                    "SetAngles", "Activate", "SetKeyValue", "SetParent" } do
  Ent[m] = function() end
end
function ents.Create(cls)
  local e = setmetatable({ __valid = true, _cls = cls, _nv = {} }, { __index = function(_, k)
    local own = REG[cls] and REG[cls][k]
    if own ~= nil then return own end
    return Ent[k]
  end })
  if e.SetupDataTables then e:SetupDataTables() end
  created[#created + 1] = e
  return e
end
ents.FindInSphere = function() return {} end

local function register(cls, ...)
  ENT = {}
  for _, p in ipairs{ ... } do loadblocks(p, extract(ENTS .. p, "1-99999")) end
  REG[cls], ENT = ENT, nil
end
-- At load the spawner makes its own cvar.
local realCreateConVar = CreateConVar
CreateConVar = function() return { GetBool = function() return true end } end
register("ph_luckyball", "ph_luckyball/shared.lua", "ph_luckyball/init.lua")
register("ph_devilball", "ph_devilball/shared.lua", "ph_devilball/init.lua")
register("ph_fake_prop", "ph_fake_prop.lua")
register("ph_teamitem_spawner", "ph_teamitem_spawner.lua")
CreateConVar = realCreateConVar

local ITEMS = { { "ph_luckyball", "ph_enable_lucky_balls" }, { "ph_devilball", "ph_enable_devil_balls" },
                { "ph_fake_prop", "ph_enable_decoy_reward" } }
local function allSettings(on) for _, i in ipairs(ITEMS) do cv[i[2]] = on end end
-- How many of a class are left at the end of the frame.
local function left(cls)
  local n = 0
  for _, e in ipairs(created) do if e._cls == cls and not e._removed then n = n + 1 end end
  return n
end

print("\n== placed directly in the map ==")
for _, item in ipairs(ITEMS) do
  local cls, setting = item[1], item[2]
  allSettings(true)
  created = {}
  ents.Create(cls):Spawn()
  check(cls .. ": appears with everything on (normal play)", left(cls), 1)
  cv[setting] = false
  created = {}
  check(cls .. ": turned off, spawns without error", attempt(function() ents.Create(cls):Spawn() end), "ok")
  check(cls .. ": turned off, does not appear", left(cls), 0)
  allSettings(false)
  cv[setting] = true
  created = {}
  ents.Create(cls):Spawn()
  check(cls .. ": the other settings do not affect it", left(cls), 1)
end

print("\n== from the map's item spawner ==")
SetGlobalBool("InRound", true)
for i = 1, 2 do
  local cls, setting = ITEMS[i][1], ITEMS[i][2]
  local function trigger()
    local sp = ents.Create("ph_teamitem_spawner")
    sp:Spawn()
    sp:KeyValue("spawnent", tostring(i))
    sp:KeyValue("amount", 1)
    created, sounds = {}, 0
    sp:AcceptInput("Spawn")
  end
  allSettings(true)
  trigger()
  check(cls .. ": the spawner makes one (normal play)", left(cls), 1)
  check(cls .. ": with its sound (normal play)", sounds, 1)
  cv[setting] = false
  trigger()
  check(cls .. ": turned off, none is left", left(cls), 0)
  check(cls .. ": turned off, no spawn sound either", sounds, 0)
end

report()
