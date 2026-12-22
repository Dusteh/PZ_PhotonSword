-- Deflecting gunfire: a raised guard has a chance to turn a bullet back on whoever fired it, and
-- soaks part of a shotgun blast (too wide to send back). Both go by the defender's guard skill
-- (PS.guardSkill, 0-1): a bullet's chance slides between the sandbox's DeflectChanceMin and Max with
-- it, a blast's soaked share between SoakMin and SoakMax, and at full skill there's a SoakFullChance
-- percent chance the guard takes the whole blast. The shooter must be in front of the guard. A
-- blast's pellets arrive together and count as one shot (VOLLEY_MS).
--
-- The guard is the ready stance (aiming the ignited sword in both hands; PS.readyStance), skill is
-- the Long Blade level, and nothing drains. Another mod can change what the guard is with the hooks
-- below (a block of its own, its own skill, a meter to drain):
--   PS.guardUp(player, now)                 whether player's guard is raised
--   PS.guardFacing(player)                  where it faces (x, y) and how wide (the cosine of its half-arc)
--   PS.guardSkill(player)                   skill 0-1, and whether it's full
--   PS.guardDrain(attacker, player, weapon) what a deflection costs the guard
--   PS.drainGuard(player, drain, now)       with authority: pay it; false if the guard broke instead
--   PS.guardPays(player, drain)             on a client, before the server answers: whether it could
--
-- Every hit comes in through Style Framework's combat (SF_Combat.lua): one hit guard ("photonsword", at the end of
-- this file) sees the game's own hits (players, Echoes of Humanity, Knoxbound Survivors) and the NPC mods' it
-- adapts (Project A-Life, Bandits). Where a hit is settled with authority (the server, or single player) it goes
-- to PS.judgeShot or PS.judgeBlow; a client's own view of an NPC's hit at its player goes to PS.judgeLocalShot or
-- PS.judgeLocalBlow, which ask the server to settle the guard with a "deflect" command. A deflected bullet strikes
-- the shooter back (PS.strikeBack: a bullet wound on a player, synced with sendDamage; an NPC's own mod's hit,
-- SF.hitNpc). Clients hear and see it from a server command.
--
-- With Style Framework's Guard key the guard is Photon Sword's block ability ("photonsword_guard", SF_Block.lua):
-- the one the framework's guard uses for an ignited photon sword unless the player picked another (Awakened's Ward,
-- say), in which case the sword doesn't deflect or parry while that guard is up. Aiming in the ready stance still
-- raises the sword's own guard as before. The framework's hit guard ("sf_block") asks the ability for hits on a
-- player whose Guard key is up; this file's own hit guard takes the aimed ready stance and NPCs.

require "PhotonSword/PS_Core"
require "PhotonSword/PS_NpcArms" -- PS.PARRY_REACTION
local SF = require "StyleFramework/SF_Combat"
require "StyleFramework/SF_Block"
require "StyleFramework/SF_Progression"
local SFP = require "StyleFramework/SF_Powers" -- SF.bodyToken, SF.sameBody
local PS = PhotonSword

local VOLLEY_MS = 150
local ARC = .25   -- the guard takes shots within about 75 degrees either side of where it faces
-- Where a deflected bullet strikes a shooting player.
local WOUND_PARTS = { "Torso_Upper", "Torso_Lower", "UpperArm_L", "UpperArm_R", "ForeArm_L", "ForeArm_R",
    "UpperLeg_L", "UpperLeg_R" }
local AUTH = not isClient()
local volleys = setmetatable({}, { __mode = "k" })

-- The sandbox defaults (media/sandbox-options.txt), for when SandboxVars aren't loaded.
local DEFAULTS = {
    DeflectBullets = true, DeflectChanceMin = 10, DeflectChanceMax = 80, DeflectStrikesBack = true,
    SoakShotgunBlasts = true, SoakMin = 10, SoakMax = 50, SoakFullChance = 60,
    BlockPhotonSwords = true, BlockChanceMin = 30, BlockChanceMax = 90, NpcBlockChance = 35,
    NpcVsNpcBlockChance = 20,
}

-- A deflect sandbox option's value.
function PS.deflectSetting(name)
    local vars = SandboxVars and SandboxVars.PhotonSword
    local value = vars and vars[name]
    if value == nil then return DEFAULTS[name] end
    return value
end

-- A low/high pair of percent options as fractions, low no higher than high.
local function range(low, high)
    local a, b = PS.deflectSetting(low) / 100, PS.deflectSetting(high) / 100
    return math.min(a, b), math.max(a, b)
end

PS.GUARD_ABILITY = "photonsword_guard"

-- Whether player's Style Framework guard (the Guard key) is up with another block ability than Photon Sword's.
function PS.guardPickedElse(player)
    if not SF.isGuarding(player) then return false end
    local ability = SF.getActiveGuardAbility(player)
    return not ability or ability.id ~= PS.GUARD_ABILITY
end

function PS.guardUp(player, now)
    return PS.holdsIgnited(player) and PS.readyStance(player) and not PS.yieldsStance(player)
        and not PS.guardPickedElse(player)
end

function PS.guardFacing(player)
    local f = player:getForwardDirection()
    return f:getX(), f:getY(), ARC
end

function PS.guardSkill(player)
    local level = player:getPerkLevel(Perks.LongBlade)
    return level / 10, level >= 10
end

function PS.guardDrain(attacker, player, weapon)
    return 0
end

function PS.drainGuard(player, drain, now)
    return true
end

function PS.guardPays(player, drain)
    return true
end

local function partGuardBonus(player)
    local AP = rawget(_G, "ArtifactParts")
    local held = player and PS.getHeld and PS.getHeld(player) or nil
    if type(AP) == "table" and type(AP.stat) == "function" and held then
        return AP.stat(held, "guardBonus")
    end
    return 0
end

-- Percent chance player's guard deflects a bullet.
function PS.deflectChance(player)
    local low, high = range("DeflectChanceMin", "DeflectChanceMax")
    return math.min(100, 100 * (low + (high - low) * PS.guardSkill(player))
        + SF.getTrackStat(player, PS.BLADE_TRACK, "guard") -- Steady Guard (PS_Tracks.lua)
        + partGuardBonus(player))
end

-- How much of a shotgun blast player's guard soaks (0-1): a share by guard skill, or all of it on a
-- lucky roll at full skill.
function PS.spreadShare(player)
    local skill, full = PS.guardSkill(player)
    if full and ZombRand(100) < PS.deflectSetting("SoakFullChance") then return 1 end
    local low, high = range("SoakMin", "SoakMax")
    return low + (high - low) * skill
end

local function ranged(weapon)
    return weapon ~= nil and instanceof(weapon, "HandWeapon") and weapon:isRanged()
end

local function spread(weapon)
    return weapon:getProjectileCount() > 1
end

-- Whether attacker is within arc (a cosine) of the direction (fx, fy) target faces.
local function faces(target, attacker, fx, fy, arc)
    local dx, dy = attacker:getX() - target:getX(), attacker:getY() - target:getY()
    local d = math.sqrt(dx * dx + dy * dy)
    return d >= .01 and (dx * fx + dy * fy) / d >= arc
end

-- Whether target's raised guard can take a shot or blow from attacker now: raised and facing them.
local function guardFaces(target, attacker, now)
    if not target or not attacker or target == attacker or not instanceof(target, "IsoPlayer") then return false end
    if target:isOnFloor() or not PS.guardUp(target, now) then return false end
    return faces(target, attacker, PS.guardFacing(target))
end

-- The earlier result for this shot, if a pellet of it was already settled.
local function volley(target, attacker, now)
    local v = volleys[target]
    if v and v.attacker == attacker and now - v.at <= VOLLEY_MS then return v end
    return nil
end

-- The deflected bullet strikes the shooter: a bullet wound on a player; on an NPC or a zombie the weapon's hit, dealt
-- the way the NPC's mod expects (SF.hitNpc: A-Life's own damage, Bandits' health sync).
function PS.strikeBack(attacker, target, weapon, damage)
    if not attacker or attacker:isDead() or not PS.deflectSetting("DeflectStrikesBack") then return end
    if SF.isRealPlayer(attacker) then
        local part = attacker:getBodyDamage():getBodyPart(BodyPartType[WOUND_PARTS[ZombRand(#WOUND_PARTS) + 1]])
        part:AddDamage(math.max(5, math.min(40, damage * 10)))
        part:setHaveBullet(true, 0)
        if isServer() then sendDamage(attacker) end
    elseif PS.isNpcBody(attacker) or SF.isNpc(attacker) then
        SF.hitNpc(attacker, target, weapon, damage)
    end
end

-- share: nil for a deflected bullet, else how much of a shotgun blast the guard soaked. parry: the
-- guard blocked a melee strike (the stance plays its parry).
local function announce(target, share, echo, parry)
    if isServer() then
        sendServerCommand("PhotonSword", "deflect",
            { playerID = target:getOnlineID(), share = share, echo = echo == true, parry = parry == true })
    elseif PS.showDeflect then
        PS.showDeflect(target, share, parry)
    end
end

-- Rolls the guard against a shot (once per volley): for a bullet, whether it's deflected; for a
-- blast, the share soaked. pay(drain, share) settles the guard and returns whether it held.
local function judge(attacker, target, weapon, now, pay)
    if not guardFaces(target, attacker, now) then return false, 0 end
    local drain = PS.guardDrain(attacker, target, weapon)
    if spread(weapon) then
        if not PS.deflectSetting("SoakShotgunBlasts") then return false, 0 end
        local share = PS.spreadShare(target)
        return false, share > 0 and pay(drain * share, share) and share or 0
    end
    return PS.deflectSetting("DeflectBullets") and ZombRand(100) < PS.deflectChance(target) and pay(drain), 0
end

-- With authority over target's guard (the server, or single player): settles a shot at target from
-- attacker with weapon (damage: what it would deal, for striking back). Returns whether it was
-- deflected (the shot is stopped and already struck back) and the share (0-1) of a blast soaked (the
-- caller cuts the blast's damage by it, as with PS.soak). Repeats within a volley return the first
-- pellet's result without rolling again.
function PS.judgeShot(attacker, target, weapon, damage)
    if not ranged(weapon) or not target or not instanceof(target, "IsoPlayer") then return false, 0 end
    local now = getTimestampMs()
    local v = volley(target, attacker, now)
    if v then return v.deflected, v.share end
    local deflected, share = judge(attacker, target, weapon, now,
        function(drain) return PS.drainGuard(target, drain, now) end)
    volleys[target] = { attacker = attacker, at = now, deflected = deflected, share = share }
    if deflected then
        PS.strikeBack(attacker, target, weapon, damage or ZombRandFloat(weapon:getMinDamage(), weapon:getMaxDamage()))
        announce(target)
    elseif share > 0 then
        announce(target, share)
    end
    return deflected, share
end

-- Runs fn(...), which damages player, and gives back share of the health each body part lost to it.
PS.soak = SF.soak

-- Blocking melee strikes: a raised guard also stops a melee weapon's strike from in front of it (any melee
-- weapon, a photon sword's or not, since 2026-11-27), another player's or an NPC's (any NPC mod Style Framework knows).
-- The ready stance rolls PS.blockChance, which
-- slides between the sandbox's BlockChanceMin and Max with guard skill (a mod's own guard can set its own
-- chance). Each block costs PS.guardDrain, as a deflection does, and
-- shows as "Blocked" with the spark. Two more hooks:
--   PS.blockChance(player)                  percent chance player's guard blocks a strike
--   PS.meleeGuardHandled(attacker, player)  true when another mod settles that strike itself (its own block
--                                           already settles players' blows)
-- And an NPC holding a photon sword blocks a melee strike from in front: a player's at NpcBlockChance,
-- -- another NPC's at NpcVsNpcBlockChance (PS.npcBlocks). All of them come in through the hit guard below.

local NPC_BLOCK_MS = 300   -- an NPC mod asking again about the same strike gets the same answer
local npcBlocked = setmetatable({}, { __mode = "k" })

-- A strike the guard can parry: any melee weapon's.
local function meleeStrike(weapon)
    return weapon ~= nil and instanceof(weapon, "HandWeapon") and not weapon:isRanged()
end
PS.meleeStrike = meleeStrike

function PS.blockChance(player)
    local low, high = range("BlockChanceMin", "BlockChanceMax")
    return math.min(100, 100 * (low + (high - low) * PS.guardSkill(player)) + partGuardBonus(player))
end

function PS.meleeGuardHandled(attacker, player)
    return false
end

-- Rolls target's guard against a melee strike. pay(drain) settles the guard and returns
-- whether it held.
local function judgeBlow(attacker, target, weapon, now, pay)
    if not meleeStrike(weapon) or not PS.deflectSetting("BlockPhotonSwords") then return false end
    if not guardFaces(target, attacker, now) then return false end
    return ZombRand(100) < PS.blockChance(target) and pay(PS.guardDrain(attacker, target, weapon))
end

-- With authority over target's guard (the server, or single player): whether target's guard blocks
-- attacker's strike with weapon. A blocked strike deals no damage; the caller stops it.
function PS.judgeBlow(attacker, target, weapon)
    if not target or not instanceof(target, "IsoPlayer") then return false end
    local now = getTimestampMs()
    local blocked = judgeBlow(attacker, target, weapon, now,
        function(drain) return PS.drainGuard(target, drain, now) end)
    if blocked then announce(target, 1, nil, true) end
    return blocked
end

-- On a client, for a strike it runs itself (another mod's NPC) at one of its local players: as
-- PS.judgeBlow, going by this client's view of the guard, with a "deflect" command asking the
-- server to settle it (in single player it's settled here).
function PS.judgeLocalBlow(attacker, player, weapon)
    if not player or not IsoPlayer.isLocalPlayer(player) then return false end
    local now = getTimestampMs()
    local blocked = judgeBlow(attacker, player, weapon, now, function(drain)
        if AUTH then return PS.drainGuard(player, drain, now) end
        sendClientCommand(player, "PhotonSword", "deflect", { drain = drain, share = 1, parry = true })
        return PS.guardPays(player, drain)
    end)
    if blocked and PS.showDeflect then PS.showDeflect(player, 1, true) end
    return blocked
end

-- Whether npc (an NPC holding a photon sword, on a zombie or survivor body) blocks attacker's photon sword strike: on
-- its feet, facing the attacker, at NpcBlockChance for a player's strike or NpcVsNpcBlockChance for
-- another NPC's. On a client its blade must also be lit
-- (PS_NpcBlades.lua; the server doesn't track that). One roll per strike, however often it's asked.
-- How an NPC shows its block: the parry (PS_Parry, the ready stance's), a Style Framework NPC reaction
-- (PS.PARRY_REACTION, PS_NpcArms.lua) played its NPC mod's way: by BumpType in the zombie "bumped" state (the PS_parry
-- zombie AnimSet, tools/gen_animsets.py), as a Project A-Life preset, or as a survivor's hit reaction. While it
-- plays, the NPC mod's hurt reactions and next swing wait. It runs where the block is decided.
function PS.playNpcParry(npc)
    if npc:isDead() or npc:isOnFloor() then return end
    PS.noteParry(npc)
    SF.playNpcReaction(npc, PS.PARRY_REACTION)
end

function PS.npcBlocks(attacker, npc, weapon)
    if not attacker or not npc or npc == attacker or not PS.isNpcBody(npc) or not meleeStrike(weapon) then
        return false
    end
    local now = getTimestampMs()
    local last = npcBlocked[npc]
    -- Kept for the same strike: the same attacker, the same weapon item, and the same NPC. The game pools zombie bodies
    -- (a new NPC in a reused body was handed the last one's answer), so the body is checked with Style Framework's
    -- token, which a reuse's wipe of the mod data breaks.
    if last and last.attacker == attacker and last.weapon == weapon and SFP.sameBody(npc, last.body)
            and now - last.at <= NPC_BLOCK_MS then
        return last.blocked
    end
    local f = npc:getForwardDirection()
    local blocked = PS.deflectSetting("BlockPhotonSwords") and not npc:isDead() and not npc:isOnFloor()
        and PS.isIgnited(npc:getPrimaryHandItem()) and (isServer() or PS.isNpcLit(npc))
        and faces(npc, attacker, f:getX(), f:getY(), ARC)
        and ZombRand(100) < PS.deflectSetting(instanceof(attacker, "IsoPlayer") and "NpcBlockChance"
            or "NpcVsNpcBlockChance")
    npcBlocked[npc] = { attacker = attacker, weapon = weapon, at = now, blocked = blocked, body = SFP.bodyToken(npc) }
    -- Showing the block runs under pcall: a failure there (an NPC mod's body, its animations) must not undo it.
    if blocked then pcall(PS.playNpcParry, npc) end
    if blocked and isServer() then
        sendServerCommand("PhotonSword", "npcBlock", { id = npc:getOnlineID() })
    elseif blocked and PS.showNpcBlock then
        pcall(PS.showNpcBlock, npc)
    end
    return blocked
end

-- On a client, for gunfire it runs itself (another mod's NPCs) at one of its local players: settles a
-- shot at player from attacker with weapon, as PS.judgeShot does where the guard is settled. The roll
-- goes by this client's view of the guard (PS.guardPays), and a "deflect" command asks the server to
-- settle it (in single player it's settled here). Returns whether it was deflected (stopped and
-- already struck back) and the share (0-1) of a blast soaked.
function PS.judgeLocalShot(attacker, player, weapon, damage)
    if not player or not IsoPlayer.isLocalPlayer(player) or not ranged(weapon) then return false, 0 end
    local now = getTimestampMs()
    local v = volley(player, attacker, now)
    if v then return v.deflected, v.share end
    local deflected, share = judge(attacker, player, weapon, now, function(drain, soaked)
        if AUTH then return PS.drainGuard(player, drain, now) end
        sendClientCommand(player, "PhotonSword", "deflect", { drain = drain, share = soaked })
        return PS.guardPays(player, drain)
    end)
    volleys[player] = { attacker = attacker, at = now, deflected = deflected, share = share }
    if deflected then
        PS.strikeBack(attacker, player, weapon, damage or ZombRandFloat(weapon:getMinDamage(), weapon:getMaxDamage()))
    end
    if (deflected or share > 0) and PS.showDeflect then PS.showDeflect(player, not deflected and share or nil) end
    return deflected, share
end

-- The server's side of PS.judgeLocalShot: settle the guard and let the other clients see it.
local function settle(player, drain, share, parry)
    if type(drain) ~= "number" or drain ~= drain or drain < 0 or drain > 300 then return end
    if share ~= nil and (type(share) ~= "number" or share ~= share or share <= 0 or share > 1) then return end
    local now = getTimestampMs()
    if not PS.guardUp(player, now) then return end
    if PS.drainGuard(player, drain, now) then announce(player, share, true, parry == true and share == 1) end
end

local lastDeflect = setmetatable({}, { __mode = "k" })
Events.OnClientCommand.Add(function(module, command, player, args)
    if module ~= "PhotonSword" or command ~= "deflect" or not player or type(args) ~= "table" then return end
    local now = getTimestampMs()
    if lastDeflect[player] and now - lastDeflect[player] < 100 then return end
    lastDeflect[player] = now
    settle(player, args.drain, args.share, args.parry)
end)

-- A hit on a real player's guard: a shot deflected (true: stopped, and struck back) or a blast soaked (the share); a
-- melee strike parried, unless another mod settles players' blows on players itself (PS.meleeGuardHandled). From the
-- aimed ready stance (PS.guardHit) or from Style Framework's guard with Photon Sword's block ability.
function PS.guardPlayerHit(hit)
    local attacker, target, weapon = hit.attacker, hit.target, hit.weapon
    if not attacker or not weapon then return nil end
    if hit.ranged then
        local deflected, share
        if hit.authority then
            deflected, share = PS.judgeShot(attacker, target, weapon, hit.damage)
        else
            deflected, share = PS.judgeLocalShot(attacker, target, weapon, hit.damage)
        end
        return deflected or share
    end
    if not meleeStrike(weapon) then return nil end
    if SF.isRealPlayer(attacker) and PS.meleeGuardHandled(attacker, target) then return nil end
    if hit.authority then return PS.judgeBlow(attacker, target, weapon) end
    return PS.judgeLocalBlow(attacker, target, weapon)
end

-- The guard (SF_Combat.lua), for every hit Style Framework's combat sees, settled where that hit is.
--   At a player: as PS.guardPlayerHit, unless their Guard key is up: then Style Framework's guard asks the active
--     block ability (Photon Sword's, below, or the one they picked).
--   At an NPC or a zombie holding a photon sword: a melee strike blocked now and then (PS.npcBlocks).
function PS.guardHit(hit)
    PS.guardCalls = (PS.guardCalls or 0) + 1   -- the dev kits show it
    local attacker, target, weapon = hit.attacker, hit.target, hit.weapon
    if not attacker or not weapon then return nil end
    if SF.isRealPlayer(target) then
        if SF.isGuarding(target) then return nil end
        return PS.guardPlayerHit(hit)
    end
    if PS.isNpcBody(target) or SF.isNpc(target) then
        return PS.npcBlocks(attacker, target, weapon)
    end
    return nil
end

SF.addHitGuard("photonsword", PS.guardHit)

-- Photon Sword's block ability: the guard of an ignited photon sword (deflecting gunfire, soaking blasts, parrying
-- any melee strike), which Style Framework's guard takes for the sword over the framework's own block (auto 10).
SF.registerAbility({
    id = PS.GUARD_ABILITY,
    class = "block",
    group = "UI_PS_Group_Guard",
    name = "UI_PS_Guard_Name",
    description = "UI_PS_Guard_Desc",
    colour = { 0.45, 0.75, 1.0 },
    known = function() return true end,
    auto = 10,
    fits = function(character, item) return PS.isIgnited(item) end,
    block = function(hit) return PS.guardPlayerHit(hit) end,
})

return PS
