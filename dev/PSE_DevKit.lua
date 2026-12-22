-- Photon Sword - Echoes of Humanity dev kit (deploy.sh copies it in; release builds leave it out).
-- In single player, with the debug Lua console:
--   PSEDevKit.spawn()         a hostile EoH NPC with a lit photon sword, 3 tiles east of you
--   PSEDevKit.duel()          two EoH NPCs from rival factions, each with a lit photon sword, either
--                             side of you: they fight each other (NPC vs NPC blocks)
--   PSEDevKit.status()        how often the guard has run, EoH NPCs near you, armed ones
--   PSEDevKit.arm()           gives the nearest EoH NPC a lit photon sword (and keeps it armed)
--   PSEDevKit.strike()        your held weapon hits the nearest EoH NPC through the game's Hit, so
--                             Style Framework's combat and Photon Sword's guard run as for a real hit
--   PSEDevKit.alwaysBlock()   NPC block chances at 100% until clear(); PSEDevKit.clear() puts them back
--   PSEDevKit.parry()         the nearest EoH NPC plays its parry now (PSEDevKit.npcs.playParry), and says how it ended
--   PSEDevKit.calm()          a calm EoH civilian with a photon sword, 2 tiles east of you (reused once spawned)
--   PSEDevKit.parryDemo(n)    the parry, shown n times (default 4): the calm NPC blocks your photon sword's strike
--                             through the game's Hit every 6 s and parries; each round says how the parry ended
--   StyleFramework.trace = true   prints each NPC reaction Style Framework plays
--
-- How a parry ended (SF.onNpcReactionEnd, Style Framework's SF_Npcs.lua), with whether the NPC reached the hitreaction
-- state:
--   played    the PS_SurvivorParry node played the clip to its end and cleared the reaction, about 0.9 s in
--   replaced  another hit reaction took over first (a real hit, EoH's own reaction)
-- stuck     nothing ended it within 1.5 s and Style Framework's backstop cleared it: the node didn't play (AnimSet not
--             loaded, or the NPC wasn't in a state that goes to hitreaction)

require "PhotonSword/PS_Core"
require "PhotonSword/PS_NpcArms"
local SF = require "StyleFramework/SF_NpcMods"

local PS = PhotonSword
PSEDevKit = {}

-- What the EoH patch's dev kit and tests read from the patch, now from Style Framework's NPC layer (the echoes kind)
-- and Photon Sword's NPC parry. PSEDevKit.npcs: id, isNpc, bodies, forEachNpc, settings, playParry (the survivor
-- parry played directly, PS.SURVIVOR_PARRY or not), parryCount, onParryEnd, PARRY_ENABLED, PARRY_REACTION.
local PSE = { PARRY_REACTION = "PSParry", parryCount = 0 }
PSEDevKit.npcs = PSE
PSE.PARRY_ENABLED = PS.SURVIVOR_PARRY
local DEV_PARRY = "photonsword.survivor_parry_dev"
SF.registerNpcReaction(DEV_PARRY, { hitReaction = "PSParry", ms = 850 })

function PSE.id(npc)
    local id, kind = SF.npcId(npc)
    return kind == "echoes" and id or nil
end
function PSE.isNpc(npc) return PSE.id(npc) ~= nil end
function PSE.bodies() return SF._Combat.kinds.echoes.bodies() end
function PSE.forEachNpc(fn)
    for _, npc in ipairs(PSE.bodies()) do
        local id = not npc:isDead() and PSE.id(npc)
        if id then fn(npc, id) end
    end
end
function PSE.settings()
    local vars = SandboxVars and SandboxVars.PhotonSword or {}
    return { SpawnChance = vars.NpcSpawnChance, BladeColor = vars.NpcBladeColor }
end
function PSE.playParry(npc)
    return SF.playNpcReaction(npc, DEV_PARRY)
end
function PSE.onParryEnd(fn)
    SF.onNpcReactionEnd(function(npc, _, outcome) fn(npc, outcome) end)
end
-- Counts every reaction an EoH NPC plays (the parry Photon Sword plays, or the dev one).
local playNpcReaction = SF.playNpcReaction
function SF.playNpcReaction(npc, id)
    local played = playNpcReaction(npc, id)
    if played and PSE.isNpc(npc) and not isServer() then PSE.parryCount = PSE.parryCount + 1 end
    return played
end
local saved = nil

local function say(text)
    print("[PSEDevKit] " .. text)
    local player = getPlayer()
    if player then player:Say(text) end
end

-- Spawning, through Echoes of Humanity's own Lua API: KIT definitions are registered once
-- (EchoesOfHumanity.NPC.registerDefinition: a melee loadout, a role and a faction), then spawned
-- beside you (spawnDefinition). EoH builds the body over the next ticks, so new NPCs near the spot
-- are picked up for up to WAIT_MS and handed to then(npc). EoH's refusals are printed with its reason.
local WAIT_MS = 10000
local registered = {}
local pending = {}

local function eoh()
    return EchoesOfHumanity and EchoesOfHumanity.NPC
end

function PSEDevKit.define(id, name, weapon, faction)
    if registered[id] then return true end
    local api = eoh()
    if not api then return say("Echoes of Humanity isn't loaded") end
    local result = api.registerDefinition({
        id = id, displayName = name, role = "RAIDER", factionId = faction,
        loadout = { { itemType = weapon, purpose = "MELEE_FALLBACK", quantity = 1 } },
    })
    local reason = result and result.reason
    if result and (result.accepted or reason == "duplicate_definition_id") then
        registered[id] = true
        return true
    end
    say("EoH refused definition " .. id .. ": " .. tostring(reason))
    return false
end

local function knownIds()
    local ids = {}
    PSE.forEachNpc(function(_, id) ids[id] = true end)
    return ids
end

-- Spawns definitionId dx, dy tiles from you; then(npc) runs once its body appears.
function PSEDevKit.spawnAt(definitionId, dx, dy, name, thenFn)
    local api, player = eoh(), getPlayer()
    if not api then return say("Echoes of Humanity isn't loaded") end
    local x, y, z = player:getX() + dx, player:getY() + dy, player:getZ()
    local before = knownIds()
    local result = api.spawnDefinition({ definitionId = definitionId, x = x, y = y, z = z, displayName = name })
    if not result or not result.accepted then
        return say("EoH refused to spawn " .. definitionId .. ": " .. tostring(result and result.reason))
    end
    pending[#pending + 1] = { x = x, y = y, before = before, until_ = getTimestampMs() + WAIT_MS,
        thenFn = thenFn, what = definitionId }
    print("[PSEDevKit] spawning " .. definitionId .. " (EoH id " .. tostring(result.id) .. ")")
end

Events.OnTick.Add(function()
    if #pending == 0 then return end
    local now = getTimestampMs()
    for i = #pending, 1, -1 do
        local p = pending[i]
        local found = nil
        PSE.forEachNpc(function(npc, id)
            if not found and not p.before[id] and math.abs(npc:getX() - p.x) < 4 and math.abs(npc:getY() - p.y) < 4 then
                found = npc
            end
        end)
        if found then
            table.remove(pending, i)
            if p.thenFn then p.thenFn(found) end
        elseif now > p.until_ then
            table.remove(pending, i)
            say(p.what .. " didn't appear near the spot within " .. (WAIT_MS / 1000) .. " s")
        end
    end
end)

function PSEDevKit.spawn()
    if not PSEDevKit.define("photonsword.dev.blade", "Blade Raider", "Base.Katana",
        "echoesofhumanity.hostile") then return end
    PSEDevKit.spawnAt("photonsword.dev.blade", 3, 0, "Blade Raider", function(npc) PSEDevKit.arm(npc) end)
end

function PSEDevKit.duel()
    if not PSEDevKit.define("photonsword.dev.duelist_a", "Orchard Duelist", "Base.Katana", "BoneOrchard")
            or not PSEDevKit.define("photonsword.dev.duelist_b", "Ranger Duelist", "Base.Katana", "Rangers") then
        return
    end
    PSEDevKit.spawnAt("photonsword.dev.duelist_a", -3, 0, "Orchard Duelist", function(npc) PSEDevKit.arm(npc) end)
    PSEDevKit.spawnAt("photonsword.dev.duelist_b", 3, 0, "Ranger Duelist", function(npc) PSEDevKit.arm(npc) end)
end

function PSEDevKit.nearest()
    local player, best, bestD = getPlayer(), nil, math.huge
    PSE.forEachNpc(function(npc)
        local d = npc:DistTo(player)
        if d < bestD then best, bestD = npc, d end
    end)
    return best
end

function PSEDevKit.status()
    local count, armed = 0, 0
    PSE.forEachNpc(function(npc)
        count = count + 1
        if npc:getModData().PSE_armed then armed = armed + 1 end
    end)
    say(string.format("Guard calls: %d. EoH NPCs loaded: %d, armed: %d. Parries played: %d.",
        PS.guardCalls or 0, count, armed, PSE.parryCount or 0))
    if (PS.guardCalls or 0) == 0 then
        print("[PSEDevKit] No guard calls yet: if NPCs have fought, look for [StyleFramework] lines in console.txt")
    end
end

function PSEDevKit.arm(npc)
    npc = npc or PSEDevKit.nearest()
    if not npc then return say("No EoH NPC loaded") end
    local data = npc:getModData()
    data.PSE_rolled, data.PSE_armed = true, true
    local blade = npc:getInventory():getFirstTypeRecurse(PS.BLADE_TYPE) or npc:getInventory():AddItem(PS.BLADE_TYPE)
    PS.issueNpcBlade(blade, PS.npcBladeColor(PSE.id(npc), PSE.settings().BladeColor))
    npc:setPrimaryHandItem(blade)
    npc:setSecondaryHandItem(blade)
    say("Armed NPC " .. PSE.id(npc))
end

function PSEDevKit.strike(npc)
    npc = npc or PSEDevKit.nearest()
    local player = getPlayer()
    local weapon = player:getPrimaryHandItem()
    if not npc then return say("No EoH NPC loaded") end
    if not weapon or not instanceof(weapon, "HandWeapon") then return say("Hold a weapon first") end
    local before = PS.guardCalls or 0
    local dealt = npc:Hit(weapon, player, 0.5, false, 1, false)
    say(string.format("Hit dealt %.2f; guard %s", dealt or 0, (PS.guardCalls or 0) > before and "ran" or "did NOT run"))
end

-- Parries: how one ended (see the header), from the patch's own report (PSE.onParryEnd), timed in game ticks.
local watching = setmetatable({}, { __mode = "k" }) -- [npc] = { done, ... }

local function describe(outcome)
    local text = {
        played = "played to its end", replaced = "cut off by another hit reaction",
        stuck = "never ended: the PS_SurvivorParry node didn't play",
    }
    return string.format("%s after %d ms (%s the hitreaction state)", text[outcome.how] or outcome.how, outcome.ms,
        outcome.entered and "reached" or "never reached")
end
PSEDevKit.describeParry = describe

-- Calls done(outcome) once the parry npc just started has ended.
function PSEDevKit.watchParry(npc, done)
    watching[npc] = watching[npc] or {}
    table.insert(watching[npc], done)
end

PSE.onParryEnd(function(npc, outcome)
    local list = watching[npc]
    watching[npc] = nil
    for _, done in ipairs(list or {}) do done(outcome) end
end)

function PSEDevKit.parry(npc)
    npc = npc or PSEDevKit.nearest()
    if not npc then return say("No EoH NPC loaded") end
    if not PSE.playParry(npc) then return say("NPC " .. PSE.id(npc) .. " can't parry now (dead or down)") end
    say("NPC " .. PSE.id(npc) .. " parries")
    PSEDevKit.watchParry(npc, function(outcome)
        say("NPC " .. PSE.id(npc) .. "'s parry " .. describe(outcome))
    end)
end

-- A calm NPC to show the parry on: an EoH civilian, who neither charges nor attacks, so each strike is ours. Tagged in
-- its mod data, and reused while it's loaded, since EoH has no despawn.
local CALM_ID, CALM_TAG = "photonsword.dev.calm", "PSE_devCalm"

function PSEDevKit.findCalm()
    local found = nil
    PSE.forEachNpc(function(npc)
        if not found and npc:getModData()[CALM_TAG] then found = npc end
    end)
    return found
end

function PSEDevKit.calm(thenFn)
    local npc = PSEDevKit.findCalm()
    if npc then
        PSEDevKit.arm(npc)
        if thenFn then thenFn(npc) end
        return npc
    end
    local api = eoh()
    if not api then return say("Echoes of Humanity isn't loaded") end
    if not registered[CALM_ID] then
        local result = api.registerDefinition({
            id = CALM_ID, displayName = "Calm Swordsman", role = "CIVILIAN", factionId = "echoesofhumanity.civilians",
            loadout = { { itemType = "Base.Katana", purpose = "MELEE_FALLBACK", quantity = 1 } },
        })
        local reason = result and result.reason
        if not (result and (result.accepted or reason == "duplicate_definition_id")) then
            return say("EoH refused definition " .. CALM_ID .. ": " .. tostring(reason))
        end
        registered[CALM_ID] = true
    end
    PSEDevKit.spawnAt(CALM_ID, 2, 0, "Calm Swordsman", function(spawned)
        spawned:getModData()[CALM_TAG] = true
        PSEDevKit.arm(spawned)
        if thenFn then thenFn(spawned) end
    end)
end

-- The whole path of a block, as in a fight: npc faces you, and a photon sword's strike of yours lands on it through
-- the game's Hit, so Style Framework's combat, Photon Sword's guard (PS.guardHit), PS.npcBlocks and the parry all run.
-- For the
-- strike only: a blade from your inventory (one is made and removed if you have none), the NPC's blade counted
-- lit (it lights only in a fight), and the NPC block chance at 100%.
-- Returns { blocked, parried, hookRan, dealt }.
function PSEDevKit.blockStrike(npc)
    local player = getPlayer()
    local inv = player:getInventory()
    local blade = inv:getFirstTypeRecurse(PS.BLADE_TYPE)
    local made = blade == nil
    if made then blade = inv:AddItem(PS.BLADE_TYPE) end
    local vars = SandboxVars.PhotonSword
    local chance, isLit = vars.NpcBlockChance, PS.isNpcLit
    vars.NpcBlockChance = 100
    PS.isNpcLit = function(who) return who == npc or isLit(who) end
    npc:faceThisObject(player)
    local hooks, parries, health = PS.guardCalls or 0, PSE.parryCount, npc:getHealth()
    local ok, dealt = pcall(npc.Hit, npc, blade, player, 0.5, false, 1, false)
    vars.NpcBlockChance, PS.isNpcLit = chance, isLit
    if made then inv:Remove(blade) end
    if not ok then print("[PSEDevKit] Hit failed: " .. tostring(dealt)) end
    return {
        hookRan = (PS.guardCalls or 0) > hooks, parried = PSE.parryCount > parries,
        blocked = npc:getHealth() >= health, dealt = ok and dealt or nil,
    }
end

-- The demo: the calm NPC blocks a strike of yours every ROUND_MS and parries; each round says how its parry ended.
local ROUND_MS = 6000
local demo = nil

function PSEDevKit.parryDemo(rounds)
    if not PSE.PARRY_ENABLED then
        return say("The EoH parry is off (PS.SURVIVOR_PARRY = false); PSEDevKit.parry() still plays it directly")
    end
    rounds = rounds or 4
    say("Parry demo: " .. rounds .. " rounds, one every " .. (ROUND_MS / 1000) .. " s")
    PSEDevKit.calm(function(npc)
        demo = { npc = npc, left = rounds, next = getTimestampMs() + 1500, played = 0, rounds = rounds }
    end)
end

Events.OnTick.Add(function()
    if not demo or getTimestampMs() < demo.next then return end
    local d, npc = demo, demo.npc
    if d.left == 0 or npc:isDead() then
        demo = nil
        return say(string.format("Parry demo done: %d of %d parries played to their end", d.played, d.rounds))
    end
    d.left, d.next = d.left - 1, getTimestampMs() + ROUND_MS
    local r = PSEDevKit.blockStrike(npc)
    local round = d.rounds - d.left
    if not r.hookRan then
        demo = nil
        return say("Photon Sword's guard didn't see the strike: is Style Framework loaded?")
    end
    if not r.parried then return say(string.format("Round %d: no block (blocked=%s)", round, tostring(r.blocked))) end
    PSEDevKit.watchParry(npc, function(outcome)
        if outcome.how == "played" then d.played = d.played + 1 end
        say(string.format("Round %d: blocked, parry %s", round, describe(outcome)))
    end)
end)

function PSEDevKit.alwaysBlock()
    local vars = SandboxVars.PhotonSword
    saved = saved or { vars.NpcBlockChance, vars.NpcVsNpcBlockChance }
    vars.NpcBlockChance, vars.NpcVsNpcBlockChance = 100, 100
    say("NPC block chances at 100%")
end

function PSEDevKit.clear()
    if saved then
        SandboxVars.PhotonSword.NpcBlockChance, SandboxVars.PhotonSword.NpcVsNpcBlockChance = saved[1], saved[2]
        saved = nil
    end
    say("Dev kit cleared")
end
