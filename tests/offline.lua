-- Offline tests of Photon Sword's powers (PS_Powers.lua), with the game and Style Framework stubbed: Style
-- Framework's own powers are tested in its tests/offline.lua, these check what Photon Sword does with them.
--
--   lua5.1 tests/offline.lua
local here = arg[0]:match("^(.*)/tests/[^/]+$") or "."
local shared = here .. "/PhotonSword/Contents/mods/PhotonSwordSF/42/media/lua/shared/"
package.path = shared .. "?.lua;" .. package.path
next = nil -- the game's Kahlua has no working next()

local fails, checks = 0, 0
local function check(ok, msg)
    checks = checks + 1
    if not ok then fails = fails + 1 print("FAIL " .. msg) end
end
local realPrint = print
local logged = {}
print = function(s) logged[#logged + 1] = s if tostring(s):find("^FAIL") then realPrint(s) end end

-- Style Framework, as far as the powers use it.
local SF = { abilities = {}, calls = {} }
function SF.registerAbilityGroup() end
SF.NO_TARGET = "no_target"
function SF.awardOnce(_, id) return function() SF.awarded = id end end
function SF.registerAbility(def) SF.abilities[def.id] = def end
function SF.charactersInArea(x, y, z, r, opts) SF.calls.area = { x = x, y = y, r = r, opts = opts } return SF.found
    or {} end
function SF.push(c, fx, fy, tiles) c.pushed = tiles end
function SF.knockDown(c) c.down = true end
function SF.pushDown(c, fx, fy, tiles) c.pushed = tiles c.down = true return true end
function SF.isMindless(c) return c.zombie == true end
function SF.clearLine() return SF.blocked ~= true end
function SF.damageObject(_, o, amount) o.damaged = amount end
function SF.isRealPlayer(c) return c.realPlayer == true end
function SF.npcKind(c) return c.kind end
function SF.disarm(c) local i = c.held c.held = nil return i end
function SF.showDisarm() end
function SF.hitNpc(c, by, weapon, damage) c.hitFor = damage end
isServer = function() return false end
ZombRand = function(n) return SF.roll or 0 end
ZombRandFloat = function() return 0.5 end
Perks = { Nimble = "Nimble" }
package.preload["StyleFramework/SF_Powers"] = function() return SF end
package.preload["StyleFramework/SF_Abilities"] = function() return SF end
package.preload["StyleFramework/SF_Channels"] = function() return SF end
package.preload["StyleFramework/SF_API"] = function() return SF end
package.preload["StyleFramework/SF_Flash"] = function() return dofile(here .. "/../style_framework/StyleFramework/Contents/mods/StyleFramework/42/media/lua/shared/StyleFramework/SF_Flash.lua") end
package.preload["StyleFramework/SF_Npcs"] = function() return SF end
package.preload["StyleFramework/SF_Combat"] = function() return SF end
package.preload["StyleFramework/SF_Moves"] = function() return SF end
package.preload["StyleFramework/SF_Techniques"] = function() return SF end
package.preload["StyleFramework/SF_Progression"] = function() return SF end
-- Progression: what's equipped is SF.stats ({ stat = value }, for every ability).
SF.stats, SF.tracks, SF.enhancements, SF.masteries, SF.itemSkills = {}, {}, {}, {}, {}
function SF.getAbilityStat(_, _, stat) return SF.stats[stat] or 0 end
function SF.getTrackStat(_, _, stat) return SF.stats[stat] or 0 end
function SF.registerProgressionTrack(def) SF.tracks[def.id] = def end
function SF.registerEnhancement(def) SF.enhancements[def.id] = def end
function SF.registerMastery(def) SF.masteries[def.id] = def end
function SF.addItemSkill(itemType, perk) SF.itemSkills[itemType] = perk end
function SF.getMasteryLevel(c, id) return c and c.masteryLevel or 0 end
function SF.masteryScale(c, id, name)
    local m = SF.masteries[id]
    local fn = m and m.scales and m.scales[name]
    return fn and fn(SF.getMasteryLevel(c, id)) or 1
end
SF.moves = {}
function SF.registerMove(def) SF.moves[def.id] = def end
function SF.getMove(id) return SF.moves[id] end
SF.guards = {}
function SF.addHitGuard(id, fn) SF.guards[id] = fn end
function SF.damageCharacter(by, c, zd, share) c.damaged = (c.damaged or 0) + (c.zombie and zd or share) return true,
    {} end
function SF.damageNpc(c, by, share) c.drained = share return true, { hp = 0.5 } end
function SF.showNpcDamage(c, result) c.shownDamage = result end
function SF.reachPoint(x0, y0, x1, y1) if SF.wallAt then return SF.wallAt, y1 end return x1, y1 end
getTimestampMs = function() return SF.now or 0 end
SF.channels, SF.effects, SF.started, SF.sent = {}, {}, {}, {}
function SF.registerChannel(id, def) SF.channels[id] = def end
function SF.startChannel(c, id, target, data) SF.started[#SF.started + 1] = id SF.startedWith = data return true end
function SF.followChannel() end
function SF.registerEffect(id, def) SF.effects[id] = def end
function SF.runEffect(c, id, target, data) SF.sent[#SF.sent + 1] = { id = id, target = target,
    data = data } return true end
function SF.applyStatus(c, name, ms) c.status = name c.statusMs = ms return true end
function SF.clearStatus(c, name) if c.status == name then c.status = nil end end
function SF.isNpc(c) return c.kind ~= nil end
CharacterStat = { STRESS = { getMaximumValue = function() return 1 end, getMinimumValue = function() return 0 end },
    PANIC = { getMaximumValue = function() return 100 end, getMinimumValue = function() return 0 end },
    UNHAPPINESS = { getMaximumValue = function() return 100 end, getMinimumValue = function() return 0 end } }
PhotonSword = { BLADE_TYPE = "PhotonSword.PhotonSword", BLADE_TRACK = "photonsword_blade", swingSound = function(tone, p) return tone .. p end }
package.preload["PhotonSword/PS_Core"] = function() return PhotonSword end

local objects = {}
instanceof = function(o, class) return type(o) == "table" and o.class == class end
getCell = function()
    return { getGridSquare = function(_, x, y)
        local found = {}
        for _, o in ipairs(objects) do if o.sx == x and o.sy == y then found[#found + 1] = o end end
        return { getObjects = function() return { size = function() return #found end, get = function(_,
            i) return found[i + 1] end } end }
    end }
end
local function Opening(class, sx, sy, north)
    local o = { class = class, sx = sx, sy = sy, north = north }
    function o:getNorth() return self.north end
    function o:isSmashed() return self.smashed == true end
    function o:IsOpen() return false end
    function o:smashWindow() self.smashed = true end
    objects[#objects + 1] = o
    return o
end
local function Char(x, y, fields)
    local c = { x = x, y = y }
    for k, v in pairs(fields or {}) do c[k] = v end
    function c:getX() return self.x end
    function c:getY() return self.y end
    function c:getZ() return 0 end
    function c:setStaggerBack() self.staggered = true end
    function c:getForwardDirection() return { getX = function() return 1 end, getY = function() return 0 end } end
    function c:isDead() return false end
    function c:getPrimaryHandItem() return self.held end
    function c:getPerkLevel() return self.nimble or 0 end
    function c:isRecipeKnown(name) return self.recipes and self.recipes[name] == true end
    c.inventory = {}
    function c:getInventory()
        local owner = self
        return { AddItem = function(_, i) owner.inventory[#owner.inventory + 1] = i end }
    end
    return c
end

package.loaded["StyleFramework/SF_Environment"] = SF
local PS = require "PhotonSword/PS_Powers"
require "PhotonSword/PS_PowersMore"
local push = SF.abilities[PS.PUSH_ID]
check(push ~= nil and push.group == PS.POWER_GROUP, "Push is registered in the powers group")
check(push.known(Char(0, 0)) == false, "unknown until its holo is read")
check(push.known(Char(0, 0, { recipes = { PS_Power_Push = true } })) == true,
    "reading the holo teaches it, no sword needed")
SandboxVars = { PhotonSword = { PowersKnown = true } }
check(push.known(Char(0, 0)) == true, "Known by Everyone: everyone knows it")
SandboxVars = nil
local holos = {}
for _, power in ipairs(PS.POWERS) do holos[#holos + 1] = power.holo .. "=" .. power.learn end
check(table.concat(holos, ",") == "PhotonSword.HoloPush=PS_Power_Push,PhotonSword.HoloPull=PS_Power_Pull,"
    .. "PhotonSword.HoloThrow=PS_Power_Throw,PhotonSword.HoloGrip=PS_Power_Grip,PhotonSword.HoloMeditate=PS_Power_Meditate," -- luacheck: ignore 631
    .. "PhotonSword.HoloLeap=PS_Power_Leap,PhotonSword.HoloRush=PS_Power_Rush,"
    .. "PhotonSword.HoloSuggestion=PS_Power_Suggestion,PhotonSword.HoloSense=PS_Power_Sense,"
    .. "PhotonSword.HoloStorm=PS_Power_Storm,PhotonSword.HoloDrain=PS_Power_Drain,PhotonSword.HoloFear=PS_Power_Fear",
    "twelve powers, each with its holo: " .. table.concat(holos, ","))
local scripts = io.open(here
    .. "/PhotonSword/Contents/mods/PhotonSwordSF/42/media/scripts/item_photonsword_holos.txt"):read("*a")
for _, power in ipairs(PS.POWERS) do
    local name = power.holo:match("%.(.+)$")
    check(scripts:find("item " .. name .. "%s*{[^}]*LearnedRecipes = " .. power.learn .. ",") ~= nil,
        name .. " is an item that teaches " .. power.learn)
end
check(math.abs(push.cost(nil, false).endurance - 0.12) < 1e-9 and math.abs(push.cost(nil,
    true).endurance - 0.18) < 1e-9,
    "costs endurance only, heavy half as much again")
local caster = Char(10.5, 10.5)
local target, data = push.aim(caster)
check(target == caster and data.dx == 1 and data.dy == 0, "aims the way the caster faces")

local zed, npc = Char(12.5, 10.5, { zombie = true }), Char(13.5, 10.5)
SF.found = { zed, npc }
local window, door = Opening("IsoWindow", 13, 10, false), Opening("IsoDoor", 12, 11, true)
local behind = Opening("IsoWindow", 9, 10, false)
push.server(caster, nil, nil, { dx = 1, dy = 0 })
local a = SF.calls.area
check(a.r == 4 and a.opts.except == caster and a.opts.players == false and a.opts.cone[1] == 1 and a.opts.cone[3] == 90,
    "a light Push: a 90 degree cone 4 tiles ahead, never the caster or a player")
check(zed.staggered and not npc.staggered and math.abs(zed.pushed - 5) < 1e-9 and math.abs(npc.pushed - 4) < 1e-9,
    "each thrown 3 tiles past the reach; the zombie staggered")
check(not zed.down and not window.smashed and door.damaged == nil, "a light Push knocks no one down, breaks nothing")
push.server(caster, nil, nil, { dx = 1, dy = 0, heavy = true })
a = SF.calls.area
check(a.r == 5 and a.opts.cone[3] == 120 and zed.down and npc.down, "heavy: wider and farther, everyone knocked down")
check(window.smashed and door.damaged == 60 and not behind.smashed,
    "heavy: windows and doors ahead battered, not behind")
SF.blocked = true
window.smashed = false
push.server(caster, nil, nil, { dx = 1, dy = 0, heavy = true })
check(not window.smashed, "... and not through a wall")
SF.blocked = false
check(push.server(caster, nil, nil, { dx = 0, dy = 0 }) == false, "no direction: nothing happens")
-- Pull: a held item by chance (Nimble raises it), else nothing.
local pull = SF.abilities[PS.PULL_ID]
local holder = Char(12.5, 10.5, { kind = "bandits" })
check(PS.pullChance(Char(0, 0), false) == 30 and PS.pullChance(Char(0, 0, { nimble = 5 }), false) == 65
    and PS.pullChance(Char(0, 0, { nimble = 10 }), true) == 95,
        "the chance against a grip: 30%, 7% a Nimble level, heavy +20, 95% at most")
local sword = { getID = function() return 7 end, getFullType = function() return "Base.Katana" end }
holder.held = sword
SF.roll = 50
local d = {}
pull.server(caster, holder, nil, d)
check(d.failed and holder.held == sword and #caster.inventory == 0, "a roll over the chance: it holds on")
caster.nimble = 4
d = {}
pull.server(caster, holder, nil, d)
check(not d.failed and holder.held == nil and caster.inventory[1] == sword and d.itemId == 7,
    "Nimble 4 (58%) beats a roll of 50: the sword comes to the caster")
check(pull.server(caster, Char(12.5, 10.5, { realPlayer = true, held = sword }), nil, {}) == false,
    "never from a real player")
check(pull.server(caster, Char(30.5, 10.5, { held = sword }), nil, {}) == false, "nothing out of reach")
SF.roll = nil

-- Blade Throw: requires an ignited Photon Sword; strikes the first in its path (heavy: up to three), stopping at walls.
local throw = SF.abilities[PS.THROW_ID]
local machete = { class = "HandWeapon", isRanged = function() return false end,
    getFullType = function() return "Base.Machete" end,
    getMinDamage = function() return 1 end, getMaxDamage = function() return 3 end }
local blade = { class = "HandWeapon", isRanged = function() return false end,
    getFullType = function() return "PhotonSword.PhotonSwordBlue" end,
    getMinDamage = function() return 1 end, getMaxDamage = function() return 3 end }
check(select(2, throw.aim(caster, false, { x = 14, y = 10.5 })) == "UI_PS_Power_Throw_NoBlade",
    "nothing to throw: refused")
caster.held = machete
check(select(2, throw.aim(caster, false, { x = 14, y = 10.5 })) == "UI_PS_Power_Throw_NoBlade",
    "plain melee weapon: refused (ignited photon sword only)")
caster.held = blade
local a1, a2, a3 = Char(12.5, 10.5), Char(13.5, 10.5), Char(14.5, 10.5)
local path = { a1, a2, a3 }
function SF.charactersInArea(x, y)
    for _, c in ipairs(path) do if math.abs(c.x - x) < 0.3 and math.abs(c.y - y) < 0.3 then return { c } end end
    return {}
end
d = { x = 18, y = 10.5 }
throw.server(caster, nil, nil, d)
check(d.hits == 1 and a1.hitFor == 2 and a2.hitFor == nil and math.abs(d.ex - 12.5) <= 0.5,
    "a light throw strikes the first in its path for the weapon's damage, and turns back there")
a1.hitFor = nil
d = { x = 18, y = 10.5, heavy = true }
throw.server(caster, nil, nil, d)
check(d.hits == 3 and a3.hitFor == 3, "a heavy throw strikes three, half as hard again")
SF.blocked = true
a1.hitFor = nil
d = { x = 18, y = 10.5 }
throw.server(caster, nil, nil, d)
check(d.hits == 0 and a1.hitFor == nil, "a wall stops it")
SF.blocked = false

-- Grip: held while in reach and sight; an NPC choked once a second, a zombie only held; heavy throws on release.
SF.found = {}
local grip, gripCh = SF.abilities[PS.GRIP_ID], SF.channels[PS.GRIP_ID]
local gz, gn = Char(13.5, 10.5, { zombie = true }), Char(12.5, 10.5, { kind = "alife" })
check(select(2, grip.aim(caster, false, { x = 1, y = 1 })) == "UI_PS_Power_Grip_Nothing",
    "nothing under the cursor: refused")
check(select(2, grip.aim(caster, false, { target = Char(13.5, 10.5, { realPlayer = true }) }))
    == "UI_PS_Power_Grip_Nothing",
    "never a real player")
grip.server(caster, gz, nil, {})
check(gz.status == "frozen" and SF.started[#SF.started] == PS.GRIP_ID,
    "gripping a zombie holds it and starts the channel")
local zd = {}
check(gripCh.tick(caster, gz, zd, 1.5) ~= false and #SF.sent == 0, "a gripped zombie is held, never choked")
local nd = {}
gripCh.tick(caster, gn, nd, 0.6)
check(#SF.sent == 0, "an NPC is choked once a second...")
gripCh.tick(caster, gn, nd, 0.6)
check(#SF.sent == 1 and SF.sent[1].id == PS.CHOKE_EFFECT and math.abs(SF.sent[1].data.share - 0.04) < 1e-9,
    "... 4% of its health")
gn.x = 30
check(gripCh.tick(caster, gn, nd, 0.1) == false, "out of reach, the grip ends")
gn.x = 12.5
SF.blocked = true
check(gripCh.tick(caster, gn, nd, 0.1) == false, "a wall between, the grip ends")
SF.blocked = false
gripCh.stop(caster, gz, { heavy = true }, "released")
check(gz.status == nil and gz.down and gz.pushed == 3, "a heavy grip let go throws it down")
check(math.abs(gripCh.endurancePerSecond(caster, { heavy = true }) - 0.09) < 1e-9, "its upkeep: 6% a second, heavy 9%")

-- Meditate: eases stress, panic and unhappiness; a zombie near breaks it; gives endurance back.
local med, medCh = SF.abilities[PS.MEDITATE_ID], SF.channels[PS.MEDITATE_ID]
local eased = {}
caster.getStats = function() return { remove = function(_, stat, v) eased[stat] = v end } end
SF.found = {}
check(medCh.clientTick(caster, nil, {}, 1) ~= false and math.abs(eased[CharacterStat.PANIC] - 2) < 1e-9
    and math.abs(eased[CharacterStat.STRESS] - 0.02) < 1e-9, "a second's meditation eases 2% of each")
SF.found = { Char(12, 10, { zombie = true }) }
function SF.charactersInArea(x, y, z, r, opts)
    local out = {}
    for _, c in ipairs(SF.found) do if not opts.wants or opts.wants(c) then out[#out + 1] = c end end
    return out
end
check(medCh.clientTick(caster, nil, {}, 1) == false, "a zombie near breaks it")
check(select(2, med.aim(caster)) == "UI_PS_Power_Meditate_Disturbed", "... and won't let it begin")
check(medCh.endurancePerSecond() < 0 and med.cost(nil, false).endurance == 0,
    "it costs nothing and gives endurance back")
SF.found = {}

-- The further powers (PS_PowersMore.lua).
local function A(id) return SF.abilities[id] end
check(PS.REFLECT_ID == nil and A("photonsword_reflect") == nil, "Reflect has been removed (covered by Photon Guard)")
local me = Char(10, 10)
-- Leap: lands where reachPoint lets it, and won't go through a wall.
local leap = A(PS.LEAP_ID)
local lt, ld = leap.aim(Char(10, 10), false, { x = 20, y = 10 })
check(lt == nil and math.abs(ld.x - 15) < 1e-6, "Leap is held to LeapRange (5 tiles)")
SF.wallAt = 10.2
check(select(2, leap.aim(Char(10, 10), false, { x = 13, y = 10 })) == "UI_PS_Power_Leap_Nowhere", "no Leap into a wall")
SF.wallAt = nil
PS.leapGlide(me, 13, 10)
function me:setX(x) self.x = x end
function me:setY(y) self.y = y end
PS.glideTick(PS.LEAP_TAKEOFF_MS * 0.5)
check(math.abs(me.x - 10) < 1e-6, "a Leap stays planted during takeoff crouch (no ground slide)")
PS.glideTick(PS.LEAP_TAKEOFF_MS + PS.LEAP_AIR_MS / 2)
check(math.abs(me.x - 11.5) < 1e-6, "a Leap glides: halfway there halfway through the airborne arc")
PS.glideTick(PS.LEAP_MS * 2)
check(me.x == 13 and not PS.gliding(me), "... and lands")
me.x = 10
-- Cross-floor Leap: only Heavy Leap crosses floors; normal Leap stays on caster's floor and server rejects cross-floor.
do
    local origCell = getCell
    local origFloorBlocks = SF.floorBlocks
    local origEdgeBlocks = SF.edgeBlocks
    local origCoord = ISCoordConversion
    local origMX, origMY = getMouseXScaled, getMouseYScaled
    local function makeSq(x, y, z, solid)
        return {
            getX = function() return x end,
            getY = function() return y end,
            getZ = function() return z end,
            isFree = function() return true end,
            TreatAsSolidFloor = function() return solid end,
        }
    end
    -- Ground floor (z=0) everywhere; flat roof on z=1 for x >= 12 (open sky for x < 12).
    getCell = function()
        return {
            getGridSquare = function(_, x, y, z)
                if z == 0 then return makeSq(x, y, 0, true) end
                if z == 1 and x >= 12 then return makeSq(x, y, 1, true) end
                return nil
            end,
        }
    end
    SF.floorBlocks = function(sq) return sq and sq.TreatAsSolidFloor and sq:TreatAsSolidFloor() or false end
    SF.edgeBlocks = function() return false end
    local _, normalData = leap.aim(me, false, { x = 13, y = 10, z = 1 })
    check(normalData and normalData.z == 0, "normal Leap stays on caster's own floor even if point.z differs")
    check(leap.server(me, nil, nil, { x = 13, y = 10, z = 1, heavy = false }) == false,
        "server refuses cross-floor Leap when not heavy")
    local _, heavyData = leap.aim(me, true, { x = 13, y = 10, z = 1 })
    check(heavyData and heavyData.z == 1, "Heavy Leap aims across floors to a free solid floor")
    check(leap.server(me, nil, nil, { x = 13, y = 10, z = 1, heavy = true }) ~= false,
        "server accepts Heavy Leap across floors")
    -- Isometric roof click: point.z is 0 (ground projection inside building), cursor at z=1 hits roof (13, 10, 1).
    ISCoordConversion = { ToWorld = function(_, _, z) if z == 1 then return 13, 10 end return 10, 10 end }
    getMouseXScaled, getMouseYScaled = function() return 100 end, function() return 100 end
    local _, roofData = leap.aim(me, true, { x = 11.5, y = 10, z = 0 })
    check(roofData and roofData.z == 1 and math.abs(roofData.x - 13) < 1e-6,
        "Heavy Leap picks visible roof under cursor even when ground reachPoint would move >= 0.5 tiles")
    -- Standing indoors under a solid ceiling (x = 12 has roof at z = 1): cannot leap up through ceiling.
    me.x = 12
    check(leap.server(me, nil, nil, { x = 14, y = 10, z = 1, heavy = true }) == false,
        "Heavy Leap refuses to jump up through a solid ceiling directly above the caster")
    me.x = 10
    -- Standing on the roof (z = 1): can Heavy Leap down to open street (10, 10, 0), not through solid roof (14, 10, 0).
    local roofMe = Char(13, 10)
    function roofMe:getZ() return 1 end
    check(leap.server(roofMe, nil, nil, { x = 10, y = 10, z = 0, heavy = true }) ~= false,
        "Heavy Leap down off a roof onto open street succeeds")
    check(leap.server(roofMe, nil, nil, { x = 14, y = 10, z = 0, heavy = true }) == false,
        "Heavy Leap down through a solid roof directly below is refused")
    -- Multi-floor (up to 3 floors) up and down targeting via cursor projection over open air.
    getCell = function()
        return {
            getGridSquare = function(_, x, y, z)
                if z == 0 then return makeSq(x, y, 0, true) end
                if z == 1 and x >= 11 then return makeSq(x, y, 1, true) end
                if (z == 2 or z == 3) and x >= 12 then return makeSq(x, y, z, true) end
                return nil
            end,
        }
    end
    -- 3-floor upward Heavy Leap: street (10, 10, 0) -> roof (13, 10, 3).
    ISCoordConversion = { ToWorld = function(_, _, z) if z == 3 then return 13, 10 end return 10, 10 end }
    local _, up3 = leap.aim(me, true, { x = 11.5, y = 10, z = 0 })
    check(up3 and up3.z == 3 and math.abs(up3.x - 13) < 1e-6,
        "Heavy Leap aims up 3 floors onto a high roof")
    check(leap.server(me, nil, nil, { x = 13, y = 10, z = 3, heavy = true }) ~= false,
        "server accepts 3-floor upward Heavy Leap")
    -- 3-floor downward Heavy Leap: roof (13, 10, 3) -> street (9, 10, 0) when point.z stayed at 3 over open air.
    local highRoofMe = Char(13, 10)
    function highRoofMe:getZ() return 3 end
    ISCoordConversion = {
        ToWorld = function(_, _, z)
            if z == 3 then return 8, 10 end -- open air off roof edge
            if z == 2 or z == 1 then return 8.5, 10 end -- open air
            if z == 0 then return 9, 10 end -- snowy street below
            return 13, 10
        end,
    }
    local _, down3 = leap.aim(highRoofMe, true, { x = 8, y = 10, z = 3 })
    check(down3 and down3.z == 0 and math.abs(down3.x - 9) < 1e-6,
        "Heavy Leap aims down 3 floors over open air onto the street below")
    check(leap.server(highRoofMe, nil, nil, { x = 9, y = 10, z = 0, heavy = true }) ~= false,
        "server accepts 3-floor downward Heavy Leap")
    -- Cursor on a lower balcony (z=1 at x=11) picks the balcony instead of dropping past it to z=0.
    ISCoordConversion = {
        ToWorld = function(_, _, z)
            if z == 3 or z == 2 then return 11, 10 end -- open air above balcony
            if z == 1 then return 11, 10 end -- balcony at z=1
            if z == 0 then return 10, 10 end
            return 13, 10
        end,
    }
    local _, downBalcony = leap.aim(highRoofMe, true, { x = 11, y = 10, z = 3 })
    check(downBalcony and downBalcony.z == 1 and math.abs(downBalcony.x - 11) < 1e-6,
        "Heavy Leap down picks an intermediate balcony (z=1) before ground (z=0)")
    -- Cursor on the current roof (z=3 at x=15) stays on z=3 and does not snap down.
    ISCoordConversion = { ToWorld = function(_, _, z) return 15, 10 end }
    local _, sameRoof = leap.aim(highRoofMe, true, { x = 15, y = 10, z = 3 })
    check(sameRoof and sameRoof.z == 3,
        "Heavy Leap stays on the current roof when cursor is over solid floor at cz")
    local tpX, tpY, tpZ, fallZero
    function me:teleportTo(x, y, z) tpX, tpY, tpZ = x, y, z; self.x, self.y, self.z = x, y, z end
    function me:setFallTime(v) fallZero = (v == 0) end
    PS.leapGlide(me, 13, 10, 1)
    PS.glideTick(PS.LEAP_MS * 2)
    check(tpX == 13 and tpY == 10 and tpZ == 1 and fallZero == true,
        "cross-floor Heavy Leap teleports cleanly to target Z and resets fall time")
    -- Elevated same-floor glide across a roof gap keeps Z held and resets fall time.
    local roofGapMe = Char(13, 10)
    roofGapMe.z = 2
    local heldZ, gapFallZero, gapTpZ
    function roofGapMe:getZ() return self.z end
    function roofGapMe:setX(v) self.x = v end
    function roofGapMe:setY(v) self.y = v end
    function roofGapMe:setZ(v) heldZ = v; self.z = v end
    function roofGapMe:setFallTime(v) gapFallZero = (v == 0) end
    function roofGapMe:teleportTo(x, y, z) self.x, self.y, self.z = x, y, z; gapTpZ = z end
    PS.leapGlide(roofGapMe, 18, 10, 2)
    PS.glideTick(PS.LEAP_TAKEOFF_MS + PS.LEAP_AIR_MS / 2)
    check(heldZ == 2 and gapFallZero == true, "elevated Leap glide holds Z and resets fall time over roof gaps")
    PS.glideTick(PS.LEAP_MS * 2)
    check(gapTpZ == 2 and math.abs(roofGapMe.x - 18) < 1e-6, "elevated Leap glide lands cleanly on far roof at Z=2")
    me.x, me.y, me.z = 10, 10, 0
    me.teleportTo, me.setFallTime = nil, nil
    getCell, SF.floorBlocks, SF.edgeBlocks = origCell, origFloorBlocks, origEdgeBlocks
    ISCoordConversion, getMouseXScaled, getMouseYScaled = origCoord, origMX, origMY
end
-- Cross-floor Sword Throw: passes target Z through aim and throwPath.
do
    local thrower = Char(10, 10)
    thrower.held = blade
    local hiTarget = Char(14, 10, { zombie = true })
    function hiTarget:getZ() return 1 end
    local _, td = throw.aim(thrower, false, { x = 14, y = 10, z = 1, target = hiTarget })
    check(td and td.z == 1, "Sword Throw carries target floor Z")
    local _, _, _, ez = PS.throwPath(thrower, 14, 10, 9, 1, 1)
    check(ez == 1, "Sword Throw path reaches target floor Z")
end
-- Rush: 0.5s focus cast (moving breaks it), then RushSeconds buff, cooldown 0.
check(SF.channels[PS.RUSH_ID] ~= nil and SF.channels[PS.RUSH_ID].still == true
    and SF.channels[PS.RUSH_ID].maxSeconds() == 0.5, "Rush is a 0.5s still cast that movement cancels")
check(PS.power("RushCooldown") == 0, "Rush cooldown defaults to 0")
-- Sense: identical to Awakened Sense (300s default, scaled by Tracking skill).
check(PS.power("SenseSeconds") == 300, "Sense default duration is 300s (5 minutes)")
Perks.Tracking = "Tracking"
local senseMs
SF.sense = function(_, _, ms) senseMs = ms return 0 end
me.isLocalPlayer = function() return true end
me.getPerkLevel = function(_, perk) return perk == Perks.Tracking and 3 or 0 end
A(PS.SENSE_ID).show(me, me, nil, {})
check(senseMs == 900000, "Sense scales 300s per Tracking skill level (level 3 -> 900000 ms, got " .. tostring(senseMs)
    .. ")")
SF.sense = nil
-- Mind powers: never a zombie; Suggestion & Drain find NPCs via direct target, cursor, or forward cone fallback.
local zz = Char(12, 10, { zombie = true })
check(select(2, A(PS.SUGGESTION_ID).aim(me, false, { target = zz })) == "UI_PS_Power_Mindless",
    "Suggestion: no mind in a zombie")
check(select(2, A(PS.DRAIN_ID).aim(me, false, { target = zz })) == "UI_PS_Power_Drain_Zombie",
    "Drain never takes from a zombie")
local bandit = Char(12, 10, { kind = "bandits" })
check(A(PS.SUGGESTION_ID).aim(me, false, { target = bandit }) == bandit, "Suggestion takes an NPC directly")
SF.found = { bandit }
check(A(PS.SUGGESTION_ID).aim(me, false, { x = 12, y = 10, aimed = true }) == bandit,
    "Suggestion finds an NPC near the aimed point even when point.target is nil")
check(A(PS.SUGGESTION_ID).aim(me, false, { x = 18, y = 10, aimed = false }) == bandit,
    "Suggestion finds an NPC in front of the caster when not holding RMB aim")
check(A(PS.DRAIN_ID).aim(me, false, { x = 12, y = 10, aimed = false }) == bandit,
    "Drain finds an NPC in front of the caster when not holding RMB aim")
SF.found = {}
A(PS.SUGGESTION_ID).server(me, bandit, nil, {})
check(bandit.status == "calm" and bandit.statusMs == 30000, "... and calms it for 30 s")
SF.found = { zz, bandit }
local areaWas = SF.charactersInArea
function SF.charactersInArea(x, y, z, r, opts)
    SF.calls.area = { opts = opts }
    local out = {}
    for _, c in ipairs(SF.found) do if not opts.wants or opts.wants(c) then out[#out + 1] = c end end
    return out
end
local fd = {}
A(PS.FEAR_ID).server(me, nil, nil, fd)
check(fd.count == 1 and bandit.status == "fleeing" and zz.status == nil, "Fear: the NPC flees, the zombie doesn't")
check(SF.calls.area.opts.mindful == true, "... asking only for minds")
SF.charactersInArea = areaWas
-- Drain: takes the share, the caster heals on its own client.
local dd = {}
A(PS.DRAIN_ID).server(me, bandit, nil, dd)
check(math.abs(bandit.drained - 0.15) < 1e-9 and dd.d_hp == 0.5 and dd.heal == 15, "Drain takes 15% and heals 15")
local healed = 0
function me:isLocalPlayer() return true end
function me:getBodyDamage() return { AddGeneralHealth = function(_, v) healed = v end } end
A(PS.DRAIN_ID).show(me, bandit, nil, dd)
check(healed == 15 and bandit.shownDamage.hp == 0.5, "... and on the caster's client, health given and the NPC's shown")
-- Storm: a chain of up to StormTargets, each struck once.
local s1, s2, s3 = Char(12, 10, { zombie = true }), Char(13, 10, { zombie = true }), Char(14, 10, { kind = "bandits" })
function SF.charactersInArea(x, y, z, r, opts)
    SF.calls.area = { x = x, y = y, r = r, opts = opts }
    return { s1, s2, s3 }
end
local chain = PS.stormChain(me, s1, 4)
check(#chain == 3 and chain[1] == s1 and chain[2] == s2 and chain[3] == s3, "Storm chains through each once")
check(#PS.stormChain(me, s1, 2) == 2, "... no more than asked")
local sd = {}
A(PS.STORM_ID).server(me, s1, nil, sd)
check(sd.n == 3 and s1.damaged == 0.5 and s1.staggered and s3.status == "frozen" and sd.c3x == 14,
    "Storm hurts each, staggers zombies, stuns the NPC, and sends the points")
SF.found = {}

local sawLog = false
for _, s in ipairs(logged) do if s:find("^%[PhotonSword%] power_push") then sawLog = true end end
check(sawLog, "each Push logs power_push")

-- NPC blades: dark on death (PS_NpcBlades.lua, a client file), lit again for a player who equips it (PS_BladeModel).
do
    local handlers = {}
    local function event(name) return { Add = function(fn) handlers[name] = fn end } end
    Events = { OnTick = event("OnTick"), OnCharacterDeath = event("OnCharacterDeath"),
        OnEquipPrimary = event("OnEquipPrimary") }
    local ignited, holders = {}, {}
    PS.npcLit = setmetatable({}, { __mode = "k" })
    function PS.isIgnited(item) return item ~= nil and ignited[item] == true end
    function PS.isNpcLit(z) return PS.npcLit[z] == true end
    function PS.getBladeColor() return "Purple" end
    function PS.applyBladeColor(item) item.sprite = "PhotonSword_Blade_Purple" end
    function PS.forEachNpcHolder(fn)
        local seen = {}
        for _, z in ipairs(holders) do if not z.dead then seen[z] = true fn(z, z) end end
        return seen
    end
    local fighting = true
    function PS.npcInCombat() return fighting end
    PS.IGNITE_SOUND, PS.EXTINGUISH_SOUND = "on", "off"
    local function Blade()
        local b = { sprite = "PhotonSword_Blade_Purple" }
        function b:getWeaponSprite() return self.sprite end
        function b:setWeaponSprite(s) self.sprite = s end
        ignited[b] = true
        return b
    end
    local function Body(weapon, class)
        local z = { held = weapon, dead = false, resets = 0, class = class or "IsoZombie" }
        function z:getPrimaryHandItem() return self.held end
        function z:isDead() return self.dead end
        function z:playSound() end
        function z:resetEquippedHandsModels() self.resets = self.resets + 1 end
        return z
    end
    dofile(here .. "/PhotonSword/Contents/mods/PhotonSwordSF/42/media/lua/client/PhotonSword/PS_NpcBlades.lua")
    dofile(shared .. "PhotonSword/PS_BladeModel.lua")
    local tick = handlers.OnTick
    local function tickAt(ms) SF.now = ms tick() end

    local npcBlade = Blade()
    local guardNpc = Body(npcBlade)
    holders = { guardNpc }
    tickAt(1000)
    check(PS.isNpcLit(guardNpc) and npcBlade.sprite == "PhotonSword_Blade_Purple", "an NPC in a fight lights its blade")
    guardNpc.dead = true
    tickAt(1200)
    check(not PS.isNpcLit(guardNpc) and npcBlade.sprite == "PhotonSword_Hilt",
        "an NPC that died lit goes dark, model and all")
    check(guardNpc.resets == 0, "... without a hands reset on the dying body")

    local blade2 = Blade()
    local npc2 = Body(blade2)
    holders = { npc2 }
    tickAt(2000)
    handlers.OnCharacterDeath(npc2)
    check(blade2.sprite == "PhotonSword_Hilt" and not PS.isNpcLit(npc2), "OnCharacterDeath darkens it at once")
    local stranger = Blade()
    handlers.OnCharacterDeath(Body(stranger))
    check(stranger.sprite == "PhotonSword_Blade_Purple", "... only for an NPC this has been drawing")

    local blade3 = Blade()
    local missed = Body(blade3)
    holders = { missed }
    tickAt(3000)
    holders = {}
    tickAt(3200)
    check(blade3.sprite == "PhotonSword_Hilt" and missed.resets > 0, "a living NPC a scan missed still goes dark")

    -- The looted blade, still dark: a real player who equips it sees it lit; an NPC doesn't.
    local looter = Body(nil, "IsoPlayer")
    local before = #logged
    check(PS.catchUpHeldModel(looter, npcBlade) and npcBlade.sprite == "PhotonSword_Blade_Purple" and looter.resets
        == 1,
        "a player who equips a dark NPC blade gets its lit model")
    local sawRestore = false
    for i = before + 1,
        #logged do if tostring(logged[i]):find("^%[PhotonSword%] blade_model_restored") then sawRestore = true end end
    check(sawRestore, "... and it logs blade_model_restored")
    check(not PS.catchUpHeldModel(looter, npcBlade), "... once: a lit model is left alone")
    local npcPlayer = Body(nil, "IsoPlayer")
    npcPlayer.kind = "knoxbound"
    blade2.sprite = "PhotonSword_Hilt"
    check(not PS.catchUpHeldModel(npcPlayer, blade2) and blade2.sprite == "PhotonSword_Hilt",
        "an NPC that's a player body (Knoxbound) keeps its dark model")
    check(not PS.catchUpHeldModel(Body(nil, "IsoZombie"), blade2), "a zombie body isn't caught up")
    local hilt = Blade()
    ignited[hilt] = nil
    hilt.sprite = "PhotonSword_Hilt"
    check(not PS.catchUpHeldModel(looter, hilt), "an unlit hilt is left alone")
    check(handlers.OnEquipPrimary == PS.catchUpHeldModel, "it runs on OnEquipPrimary")
end

-- The guard as Style Framework's block ability (PS_Deflect.lua): Photon Guard is registered as one, parries any
-- melee weapon, steps aside for another pick while the Guard key is up, and leaves Guard-key hits to the framework.
do
    local was = { isClient = isClient, instanceof = instanceof, ZombRand = ZombRand, Events = Events }
    isClient = function() return false end
    ZombRand = function() return 0 end
    instanceof = function(o, class)
        if type(o) ~= "table" then return false end
        if class == "HandWeapon" then return o.melee ~= nil end
        if class == "IsoPlayer" then return o.player == true end
        return o.class == class
    end
    Events = setmetatable({}, { __index = function() return { Add = function() end } end })
    local registered, guards, guarding, active = {}, {}, {}, {}
    SF.registerAbility = function(def) registered[def.id] = def end
    SF.addHitGuard = function(id, fn) guards[id] = fn end
    SF.isGuarding = function(c) return guarding[c] == true end
    SF.getActiveGuardAbility = function(c) return active[c] end
    SF.isRealPlayer = function(c) return c.player == true and c.kind == nil end
    package.preload["StyleFramework/SF_Block"] = function() return SF end
    package.preload["PhotonSword/PS_NpcArms"] = function() return PS end
    function PS.isIgnited(item) return item ~= nil and item.lit == true end
    function PS.holdsIgnited(c) return PS.isIgnited(c.held) end
    function PS.readyStance(c) return c.ready == true end
    function PS.yieldsStance() return false end
    package.loaded["PhotonSword/PS_Deflect"] = nil
    require "PhotonSword/PS_Deflect"
    local guardDef = registered[PS.GUARD_ABILITY]
    check(guardDef and guardDef.class == "block" and guardDef.auto == 10 and guardDef.known(),
        "guard: Photon Guard is a block ability, known to all, taken for its items over the framework's (auto 10)")
    local litBlade = { lit = true, melee = true, isRanged = function() return false end }
    local axe = { melee = true, isRanged = function() return false end }
    local pistol = { melee = false, isRanged = function() return true end }
    check(guardDef.fits(nil, litBlade) and not guardDef.fits(nil, axe), "guard: it fits an ignited photon sword only")
    check(PS.meleeStrike(axe) and PS.meleeStrike(litBlade) and not PS.meleeStrike(pistol) and not PS.meleeStrike(nil),
        "guard: any melee weapon's strike is one it parries, not a gun's")
    local guardian = { player = true, held = litBlade, ready = true }
    check(PS.guardUp(guardian), "guard: aimed in the ready stance, the sword guards")
    guarding[guardian] = true
    active[guardian] = { id = "sf_block" }
    check(PS.guardPickedElse(guardian) and not PS.guardUp(guardian),
        "guard: with another block ability up on the Guard key, it steps aside")
    active[guardian] = registered[PS.GUARD_ABILITY]
    check(not PS.guardPickedElse(guardian) and PS.guardUp(guardian), "guard: with Photon Guard up, it guards")
    local zombie = { class = "IsoZombie" }
    local asked = 0
    local judgeBlow = PS.judgeBlow
    PS.judgeBlow = function() asked = asked + 1 return true end
    check(guards.photonsword({ attacker = zombie, target = guardian, weapon = axe, authority = true }) == nil and asked
        == 0,
        "guard: with the Guard key up, its own hit guard leaves the hit to the framework's")
    check(guardDef.block({ attacker = zombie, target = guardian, weapon = axe, authority = true }) == true and asked
        == 1,
        "guard: ... whose block ability parries the axe")
    guarding[guardian] = nil
    check(guards.photonsword({ attacker = zombie, target = guardian, weapon = axe, authority = true }) == true
        and asked == 2,
        "guard: aimed, its own hit guard parries it")
    PS.judgeBlow = judgeBlow
    isClient, instanceof, ZombRand, Events = was.isClient, was.instanceof, was.ZombRand, was.Events
end

-- The guard while walking: the standing block yields while walking, and each walk-speed folder plays the block
-- baked over the game's walk (PS_GuardWalk, named inside as the file is) above the standing node.
do
    local root = here .. "/PhotonSword/Contents/mods/PhotonSwordSF/"
    local nodes = root .. "42/media/AnimSets/player/"
    local file = io.open(nodes .. "idle/PSGuardPose.xml", "r")
    local text = file and file:read("*a")
    if file then file:close() end
    check(text ~= nil and
        text:find("<m_Name>SFWalking</m_Name><m_Type>BOOL</m_Type><m_Value>false</m_Value>", 1, true) ~= nil,
        "guard walk: the standing block yields while walking")
    local c = io.open(root .. "common/media/anims_X/PS/PS_GuardWalk.x", "r")
    local internal = c and c:read("*a"):match("AnimationSet ([%w_]+) {")
    if c then c:close() end
    check(internal == "PS_GuardWalk", "guard walk: PS_GuardWalk.x names itself inside")
    for _, folder in ipairs({ "movement", "strafe", "aim-strafe" }) do
        local w = io.open(nodes .. folder .. "/PSGuardPoseWalk.xml", "r")
        local wt = w and w:read("*a")
        if w then w:close() end
        check(wt ~= nil and wt:find("<m_AnimName>PS_GuardWalk</m_AnimName>", 1, true) ~= nil and
            wt:find("<m_ConditionPriority>130</m_ConditionPriority>", 1, true) ~= nil and
            wt:find("<m_Name>SFWalking</m_Name><m_Type>BOOL</m_Type><m_Value>true</m_Value>", 1, true) ~= nil,
            "guard walk: the block walks in " .. folder .. " on the baked clip")
    end
end

-- Crouched, the picked poses have a node for the ordinary crouch and one for the low one beside a wall or furniture.
do
    local root = here .. "/PhotonSword/Contents/mods/PhotonSwordSF/"
    for _, node in ipairs({ { "idle/PSSneakPose", "PS_RestSneak", "false" }, { "idle/PSSneakPoseLow",
        "PS_RestSneakLow", "true" },
            { "movement/PS_walkSneak", "PS_WalkSneak", "false" }, { "movement/PS_walkSneakLow", "PS_WalkSneakLow",
                "true" } }) do
        local f = io.open(root .. "42/media/AnimSets/player/" .. node[1] .. ".xml")
        local xml = f and f:read("*a") or ""
        if f then f:close() end
        local clip = io.open(root .. "common/media/anims_X/PS/" .. node[2] .. ".x")
        if clip then clip:close() end
        check(clip ~= nil and xml:find("<m_AnimName>" .. node[2] .. "<", 1, true) ~= nil
            and xml:find("<m_Name>nearWallCrouching</m_Name><m_Type>BOOL</m_Type><m_Value>" .. node[3], 1, true) ~= nil,
            "sneak poses: " .. node[1])
    end
end

-- Force-power animations (PS_PowerMoves.lua) and visual effects (PS_PowerShow.lua).
do
    local root = here .. "/PhotonSword/Contents/mods/PhotonSwordSF/"
    local uiText = io.open(root .. "42/media/lua/shared/Translate/EN/UI.json"):read("*a")
    check(uiText:find('"UI_PS_MoveGroup_Powers"', 1, true) ~= nil, "power moves: group key translated")
    check(type(PS.POWER_MOVES) == "table" and #PS.POWER_MOVES == 9, "power moves: all 9 Force-power moves defined")
    for _, m in ipairs(PS.POWER_MOVES) do
        local reg = SF.getMove(m.id)
        check(reg ~= nil and reg.clip == m.clip and reg.grip == nil, "power moves: registered " .. m.id)
        check(uiText:find('"' .. m.name .. '"', 1, true) ~= nil, "power moves: translated " .. m.name)
        local cf = io.open(root .. "common/media/anims_X/PS/" .. m.clip .. ".x", "r")
        local ct = cf and cf:read("*a") or ""
        if cf then cf:close() end
        check(ct:match("AnimationSet%s+([%w_]+)") == m.clip, "power moves: clip names itself inside: " .. m.clip)
        local nodeName = "PSMove" .. m.clip:gsub("^PS_", "")
        local nf = io.open(root .. "42/media/AnimSets/player/melee/photonsword/" .. nodeName .. ".xml", "r")
        local nt = nf and nf:read("*a") or ""
        if nf then nf:close() end
        check(nt:find("<m_AnimName>" .. m.clip .. "</m_AnimName>", 1, true) ~= nil
            and nt:find("<m_Name>SFMove</m_Name><m_Type>STRING</m_Type><m_Value>" .. m.id .. "</m_Value>", 1, true)
                ~= nil,
            "power moves: melee AnimSet node wires SFMove -> clip: " .. nodeName)
        local actName = "PS" .. m.clip:gsub("^PS_", "")
        for _, state in ipairs({ "idle", "aim", "aim-strafe", "strafe", "movement" }) do
            local af = io.open(root .. "42/media/AnimSets/player/" .. state .. "/" .. actName .. ".xml", "r")
            local at = af and af:read("*a") or ""
            if af then af:close() end
            check(at:find("<m_AnimName>" .. m.clip .. "</m_AnimName>", 1, true) ~= nil
                and at:find("<m_Name>PSPower</m_Name><m_Type>STRING</m_Type><m_Value>" .. m.clip .. "</m_Value>", 1,
                    true) ~= nil
                and at:find("<m_Name>PSPowerCasting</m_Name><m_Type>BOOL</m_Type><m_Value>true</m_Value>", 1, true)
                    ~= nil,
                "power moves: state AnimSet node (" .. state .. "): " .. actName)
        end
    end
    for _, power in ipairs(PS.POWERS) do
        local ab = SF.abilities[power.id]
        check(ab and ab.technique == true and type(ab.moves) == "table" and #ab.moves >= 1,
            "power moves: ability " .. power.id .. " has Force-power animation moves")
    end
    local actor = Char(0, 0)
    actor.vars = {}
    function actor:setVariable(k, v) self.vars[k] = v end
    check(PS.playPowerAnim(actor, PS.PUSH_ID, { "ps.force_push" }) == "PS_ForcePush"
        and actor.vars.PSPower == "PS_ForcePush" and actor.vars.PSPowerCasting == true,
        "power moves: playPowerAnim sets PSPower and PSPowerCasting")

    -- Client visual effects file loads cleanly and registers all show hooks + textures exist.
    dofile(root .. "42/media/lua/client/PhotonSword/PS_PowerShow.lua")
    for _, fn in ipairs({ "showPush", "showPull", "showThrow", "showGrip", "showGripRelease", "showMeditate",
            "showLeap", "showRush", "showSuggestion", "showSense",
            "showStorm", "showDrain", "showFear" }) do
        check(type(PS[fn]) == "function", "power visuals: PS." .. fn .. " defined")
    end
    local cf = io.open(root .. "common/media/anims_X/PS/PS_ForceChoked.x", "r")
    local ct = cf and cf:read("*a") or ""
    if cf then cf:close() end
    check(ct:match("AnimationSet%s+([%w_]+)") == "PS_ForceChoked", "power moves: PS_ForceChoked.x names itself inside")
    for _, pth in ipairs({
        "player/idle/PSForceChoked.xml",
        "zombie/idle/PSForceChoked.xml",
        "zombie/pathfind/PSForceChoked.xml",
        "zombie/bumped/PSForceChoked.xml",
        "zombie/walktoward-network/PSForceChoked.xml",
        "zombie/lunge-network/PSForceChoked.xml",
    }) do
        local zf = io.open(root .. "42/media/AnimSets/" .. pth, "r")
        local zt = zf and zf:read("*a") or ""
        if zf then zf:close() end
        check(zt:find("<m_AnimName>PS_ForceChoked</m_AnimName>", 1, true) ~= nil
            and zt:find("<m_ConditionPriority>280</m_ConditionPriority>", 1, true) ~= nil,
            "power moves: choke node exists with priority 280: " .. pth)
    end
    -- Grip targeting fallback: finds an A-Life NPC near the aim point or in front even when point.target is nil.
    do
        local gripCaster = Char(0, 0)
        gripCaster.getForwardDirection = function() return { getX = function() return 1 end,
            getY = function() return 0 end } end
        local alifeNpc = Char(3, 0, { npc = "alife" })
        local realArea = SF.charactersInArea
        SF.charactersInArea = function() return { alifeNpc } end
        local foundNear = PS.findGripTarget(gripCaster, { x = 3.2, y = 0.2, z = 0, target = nil })
        check(foundNear == alifeNpc, "grip: finds A-Life NPC near aim point when point.target is nil")
        local foundCone = PS.findGripTarget(gripCaster, { target = nil })
        check(foundCone == alifeNpc, "grip: finds A-Life NPC in forward cone when no aim point")
        SF.charactersInArea = realArea
    end
    -- Default: Photon Sword preset registered in Style Framework's chain dropdown.
    if SF.getPresetChain then
        local psPreset = SF.getPresetChain("Default: Photon Sword")
        check(psPreset ~= nil and psPreset[1] == "photonsword:cut1" and psPreset[2] == "photonsword:cut2"
            and psPreset[3] == "photonsword:cut3", "style: Default: Photon Sword chain preset registered")
    end
    -- Heavy Push breaks walls according to CutWalls sandbox option BEFORE pushing zombies.
    do
        local order = {}
        local realStrike = SF.strikeEnvironment
        local realArea = SF.charactersInArea
        local realPushDown = SF.pushDown
        local realCanCutWalls = PS.canCutWalls
        local realGetCell = getCell
        PS.canCutWalls = function() return true end
        getCell = function()
            return { getGridSquare = function(_, x, y, z)
                return { x = x, y = y, z = z, getObjects = function() return { size = function() return 0 end } end }
            end }
        end
        SF.strikeEnvironment = function(_, _, _, _, rules)
            if rules and rules.walls then order[#order + 1] = "wall" end
            return 1
        end
        local zTarget = Char(2, 0)
        SF.charactersInArea = function() return { zTarget } end
        SF.pushDown = function() order[#order + 1] = "push" end
        local pc = Char(0, 0)
        pc.getForwardDirection = function() return { getX = function() return 1 end,
            getY = function() return 0 end } end
        PS.pushServer(pc, { heavy = true, dx = 1, dy = 0 })
        check(order[1] == "wall" and order[#order] == "push",
            "push: heavy Push breaks walls via SF.strikeEnvironment BEFORE pushing zombies")
        SF.strikeEnvironment, SF.charactersInArea, SF.pushDown = realStrike, realArea, realPushDown
        PS.canCutWalls, getCell = realCanCutWalls, realGetCell
    end
    for _, tex in ipairs({ "PS_Spark.png", "PS_Ring.png", "PS_Glow.png" }) do
        local tf = io.open(root .. "42/media/textures/" .. tex, "rb")
        check(tf ~= nil, "power visuals: texture exists: " .. tex)
        if tf then tf:close() end
    end

    -- Former Photon Sword Survivor zombie loot (PS_SurvivorZombie.lua)
    do
        package.path = root .. "42/media/lua/server/?.lua;" .. package.path
        require "PhotonSword/PS_SurvivorZombie"
        local colorsWas, crystalFnWas = PS.BLADE_COLORS, PS.crystalType
        PS.BLADE_COLORS = PS.BLADE_COLORS or { "Blue", "Green", "Red" }
        PS.crystalType = PS.crystalType or function(c) return "PhotonSword.Crystal" .. c end
        local seq = 0
        local function detInt(n) seq = seq + 1; return (seq - 1) % n end
        local function detFloat() return 10 end -- below 35% crystal chance

        local loot = PS.rollSurvivorLoot(detInt, detFloat)
        check(#loot.holos >= 1 and #loot.holos <= 3, "survivor zombie: rolls 1-3 holos (" .. #loot.holos .. ")")
        local seen = {}
        local distinct = true
        for _, h in ipairs(loot.holos) do
            if seen[h] then distinct = false end
            seen[h] = true
        end
        check(distinct, "survivor zombie: holos in pack are distinct")
        check(#loot.parts >= PS.SURVIVOR_MIN_PARTS and #loot.parts <= PS.SURVIVOR_MAX_PARTS,
            "survivor zombie: rolls 2-5 hilt crafting parts (" .. #loot.parts .. ")")
        check(loot.crystal ~= nil, "survivor zombie: can include a loose crystal")

        -- Populate mock zombie inventory with survivor bag and verify no double-roll.
        local bagContents = {}
        local zAdded = {}
        local zModData = {}
        local mockZombie = {
            getModData = function() return zModData end,
            getInventory = function()
                return {
                    AddItem = function(_, itemType)
                        zAdded[#zAdded + 1] = itemType
                        if itemType:find("^Base%.Bag_") then
                            return {
                                getInventory = function()
                                    return {
                                        AddItem = function(_, sub) bagContents[#bagContents + 1] = sub end,
                                    }
                                end,
                            }
                        end
                    end,
                }
            end,
        }
        local ok1, l1 = PS.populateSurvivorZombie(mockZombie, true, detInt, detFloat)
        check(ok1 and #zAdded == 1 and #bagContents == (#l1.holos + #l1.parts + (l1.crystal and 1 or 0)),
            "survivor zombie: puts holos, parts and optional crystal inside a survivor pack")
        local ok2 = PS.populateSurvivorZombie(mockZombie, false, detInt, detFloat)
        check(not ok2, "survivor zombie: never double-rolls the same zombie")
        PS.BLADE_COLORS, PS.crystalType = colorsWas, crystalFnWas
    end

    -- Hilts as loot (PS_Distributions.lua): in pawn shops and high-tech places.
    do
        local typeWas, mergeWas, fillWas = PS.HILT_TYPE, Events.OnPreDistributionMerge, Events.OnFillContainer
        PS.HILT_TYPE = "PhotonSword.PhotonSwordHilt"
        local merge
        Events.OnPreDistributionMerge = { Add = function(fn) merge = fn end }
        Events.OnFillContainer = { Add = function() end }
        ProceduralDistributions = { list = setmetatable({}, { __index = function(t, k)
            rawset(t, k, { items = {} })
            return t[k]
        end }) }
        package.loaded["Items/ProceduralDistributions"] = ProceduralDistributions
        require "PhotonSword/PS_Distributions"
        merge()
        local ok = PS.HILT_LOOT.PawnShopCases ~= nil and PS.HILT_LOOT.TestingLab ~= nil
        for listName, weight in pairs(PS.HILT_LOOT) do
            local items, found = ProceduralDistributions.list[listName].items, false
            for i = 1, #items, 2 do
                if items[i] == PS.HILT_TYPE and items[i + 1] == weight then found = true end
            end
            ok = ok and found
        end
        check(ok, "hilt loot: in pawn shops and high-tech places")
        PS.HILT_TYPE, Events.OnPreDistributionMerge, Events.OnFillContainer = typeWas, mergeWas, fillWas
    end

    -- Monastic Chamber Basements (PS_Basements.lua + PS_BasementDistributions.lua + .pzby files).
    do
        local regMap, regDefs
        Basements = {
            getAPIv1 = function()
                return {
                    addBasementDefinitions = function(_, mapName, defs)
                        regMap, regDefs = mapName, defs
                    end,
                }
            end,
        }
        SuburbsDistributions = SuburbsDistributions or {}
        package.loaded["Items/SuburbsDistributions"] = SuburbsDistributions
        require "PhotonSword/PS_Basements"
        package.loaded["ArtifactParts/AP_Distributions"] = { PART_LOOT = { ["ArtifactParts.ClawMount"] = {} },
            placeLoot = function(items, fullType, weight)
                items[#items + 1] = fullType
                items[#items + 1] = weight
            end, getCrystals = function()
            return { { fullType = "PhotonSword.PhotonCrystal_Blue" }, { fullType = "ArtifactParts.Crystal_Ember", effect = "ember" } }
        end }
        require "PhotonSword/PS_BasementDistributions"
        check(PS.registerBasements() and regMap == "Muldraugh, KY"
            and regDefs.photonsword_monastic_n ~= nil and regDefs.photonsword_monastic_w ~= nil,
            "monastic basements: registers N and W variants via Basements.getAPIv1()")
        local dist = SuburbsDistributions[PS.BASEMENT_ROOM]
        check(dist ~= nil and dist.shelves ~= nil and dist.crate ~= nil and #dist.shelves.items > 10,
            "monastic basements: registers SuburbsDistributions.photonsword_monastic with shelves and crates")
        local embers, claws = 0, 0
        for _, entry in ipairs(dist.crate.items) do
            if entry == "ArtifactParts.Crystal_Ember" then embers = embers + 1 end
            if entry == "ArtifactParts.ClawMount" then claws = claws + 1 end
        end
        check(embers == 1 and claws == 1, "monastic basements: the crates hold the crystals with effects and the parts")
        for _, name in ipairs({ "photonsword_monastic_n.pzby", "photonsword_monastic_w.pzby" }) do
            local f = io.open(here .. "/PhotonSword/Contents/mods/PhotonSwordSF/42/media/binmap/" .. name, "rb")
            local hdr = f and f:read(4) or nil
            if f then f:close() end
            check(hdr == "PZBY", "monastic basements: " .. name .. " exists with valid PZBY header")
        end
        Basements = nil
    end

    -- The Monastic Shrine's effects (PS_ShrineShow.lua) are run whole in tests/test_shrine_show.lua.
    -- Monastic Shrine (PS_Shrine.lua): aura, resonance upgrade, recharge/overcharge, holo exchange, deep meditation.
    do
        local prevPath = package.path
        package.path = here
            .. "/../style_framework/StyleFramework/Contents/mods/StyleFramework/42/media/lua/shared/?.lua;"
                .. package.path
        local Shrines = require "StyleFramework/SF_Shrines"
        require "PhotonSword/PS_Shrine"
        -- The shrine's player text is getText's: key and arguments, joined, so checks can read both.
        local getTextWas = rawget(_G, "getText")
        getText = function(key, ...) return table.concat({ key, ... }, "|") end
        package.path = prevPath
        local def = Shrines.getShrine(PS.SHRINE_ID)
        check(def ~= nil and #def.actions == 4 and def.aura ~= nil and def.aura.clearNonZombieInfection == true,
            "monastic shrine: registered on SF_Shrines with 4 actions and sanctuary aura")
        check(Shrines.getShrineForSprite("ps_shrine_01_4") == def, "monastic shrine: matches ps_shrine_01_* sprites")

        local hiltType = PS.HILT_TYPE or "PhotonSword.PhotonSwordHilt"
        PS.HILT_TYPE = hiltType
        local hMd, tooltip = {}, nil
        local mockHilt = {
            getFullType = function() return hiltType end,
            getModData = function() return hMd end,
            setCurrentUsesFloat = function(_, v) hMd._uses = v end,
            setTooltip = function(_, text) tooltip = text end,
        }
        local loggedBefore = #logged
        local okA1 = PS.attuneMonasticResonance(nil, mockHilt)
        local okA2 = PS.attuneMonasticResonance(nil, mockHilt)
        check(okA1 and okA2 and PS.getResonanceTier(mockHilt) == 2,
            "monastic shrine: attunes Monastic Resonance up through tiers")
        check(tooltip == "Tooltip_PS_ResonanceTier|2|30", "monastic shrine: tooltip translated: " .. tostring(tooltip))
        check(#logged == loggedBefore, "monastic shrine: no console line per use with PS.trace off")
        PS.trace = true
        PS.attuneMonasticResonance(nil, mockHilt)
        PS.trace = false
        check(#logged > loggedBefore and tostring(logged[#logged]):find("^%[PhotonSword%] shrine_"),
            "monastic shrine: PS.trace prints the use")
        hMd[PS.RESONANCE_MODDATA] = 2
        local tf = io.open(here .. "/PhotonSword/Contents/mods/PhotonSwordSF/42/media/lua/shared/Translate/EN/"
            .. "Tooltip.json")
        local tjson = tf and tf:read("*a") or ""
        if tf then tf:close() end
        local tierText = tjson:match('"Tooltip_PS_ResonanceTier": "([^"]*)"')
        check(tierText and tierText:find("%%1") and tierText:find("%%2") and not tierText:gsub("%%[12]", ""):find("%%"),
            "monastic shrine: tier tooltip in Tooltip.json, %1/%2 and no bare percent: " .. tostring(tierText))
        local okR, msgR = PS.rechargePowerCell(nil, mockHilt)
        check(okR and hMd._uses == 1.0 and hMd.PSBattery == 1.0,
            "monastic shrine: recharges Photon Sword power cell to 100%")
        check(msgR == "IGUI_PS_Shrine_Overcharged|24" or msgR == "IGUI_PS_Shrine_CellRecharged",
            "monastic shrine: recharge message translated: " .. tostring(msgR))
        local okBad, msgBad = PS.attuneMonasticResonance(nil, { getFullType = function() return "Base.Axe" end })
        check(not okBad and msgBad == "IGUI_PS_Shrine_SelectHilt", "monastic shrine: refusal translated: "
            .. tostring(msgBad))
        -- Every key the shrine asks for is in IG_UI.json, and a literal percent there is %%.
        local shrineSrc = io.open(here .. "/PhotonSword/Contents/mods/PhotonSwordSF/42/media/lua/shared/PhotonSword/"
            .. "PS_Shrine.lua"):read("*a")
        local igf = io.open(here .. "/PhotonSword/Contents/mods/PhotonSwordSF/42/media/lua/shared/Translate/EN/"
            .. "IG_UI.json")
        local ig = igf:read("*a")
        igf:close()
        local missing = {}
        for key in shrineSrc:gmatch('getText%("(IGUI_PS_Shrine_[%w_]+)"') do
            local text = ig:match('"' .. key .. '": "([^"]*)"')
            if not text or text:gsub("%%%%", ""):gsub("%%%d", ""):find("%%") then missing[#missing + 1] = key end
        end
        check(#missing == 0, "monastic shrine: keys in IG_UI.json with %% for percent: " .. table.concat(missing, " "))

        -- Natural progression: first ignition auto-learns Meditate, meditating teaches Push -> Pull -> Blade Throw
        -- (1/day).
        local prevGT = rawget(_G, "getGameTime")
        local worldHours = 10
        getGameTime = function() return { getWorldAgeHours = function() return worldHours end } end
        local known, pMd = {}, {}
        local p = {
            getModData = function() return pMd end,
            isRecipeKnown = function(_, r) return known[r] == true end,
            learnRecipe = function(_, r) known[r] = true end,
            isLocalPlayer = function() return false end,
        }
        check(PS.onFirstIgnite(p) == true and known[PS.MEDITATE_LEARN] == true,
            "natural progression: first ignition auto-teaches Meditate")
        check(PS.onFirstIgnite(p) == false,
            "natural progression: subsequent ignition does not re-trigger Meditate learn")

        check(PS.meditateProgressTick(p, 10) == nil and not known["PS_Power_Push"],
            "natural progression: partial meditation does not unlock yet")
        check(PS.meditateProgressTick(p, 10) == "PS_Power_Push" and known["PS_Power_Push"],
            "natural progression: full meditation session unlocks Push first")
        check(PS.meditateProgressTick(p, 30) == nil and not known["PS_Power_Pull"],
            "natural progression: 24h cooldown blocks second unlock on same day")

        worldHours = worldHours + PS.MEDITATE_PROGRESS_HOURS
        check(PS.meditateProgressTick(p, PS.MEDITATE_PROGRESS_SECONDS) == "PS_Power_Pull" and known["PS_Power_Pull"],
            "natural progression: next day meditation unlocks Pull")
        worldHours = worldHours + PS.MEDITATE_PROGRESS_HOURS
        check(PS.meditateProgressTick(p, PS.MEDITATE_PROGRESS_SECONDS) == "PS_Power_Throw" and known["PS_Power_Throw"],
            "natural progression: third day meditation unlocks Blade Throw")
        worldHours = worldHours + PS.MEDITATE_PROGRESS_HOURS
        check(PS.meditateProgressTick(p, PS.MEDITATE_PROGRESS_SECONDS) == nil,
            "natural progression: stops once all 3 starter powers are learned")
        getGameTime = prevGT
        getText = getTextWas
    end
end

-- The crystal migration's server half (tests/migration.lua).
dofile(here .. "/tests/migration.lua")(check, here)

-- The holster wraps on vanilla's timed actions (tests/holster.lua).
dofile(here .. "/tests/holster.lua")(check, here)

-- Stance and powers OnTick checks (tests/hygiene.lua).
dofile(here .. "/tests/hygiene.lua")(check, here, shared, PS, SF)

-- Progression (PS_Tracks.lua): every power in one track, with its texts, and each stat where it's read.
do
    require "PhotonSword/PS_Tracks"
    local file = io.open(shared .. "Translate/EN/UI.json")
    local strings = file:read("*a")
    file:close()
    local seen, texts = {}, {}
    for _, def in pairs(SF.tracks) do
        texts[#texts + 1], texts[#texts + 2] = def.name, def.description
        for id in pairs(def.abilities) do seen[id] = (seen[id] or 0) + 1 end
    end
    for _, def in pairs(SF.enhancements) do
        texts[#texts + 1], texts[#texts + 2] = def.name, def.description
        for _, target in ipairs(def.target) do check(SF.tracks[target] ~= nil, "tracks: " .. def.id .. " fits " .. target) end
    end
    for _, power in ipairs(PS.POWERS) do check(seen[power.id] == 1, "tracks: " .. power.id .. " is in one track") end
    for _, key in ipairs(texts) do
        check(strings:find('"' .. key .. '"', 1, true) ~= nil, "tracks: " .. key .. " has its text")
    end
    check(SF.tracks.photonsword_blade.items[1] == "PhotonSword.PhotonSword", "tracks: the blade grows with the ignited sword")

    local me = Char(10.5, 10.5)
    local near = function(a, b) return math.abs(a - b) < 1e-6 end
    local zed = Char(12.5, 10.5, { zombie = true })
    local area = SF.charactersInArea
    SF.charactersInArea = function() return SF.found or {} end
    SF.found, SF.stats = { zed }, { power = 50 }
    local data = { dx = 1, dy = 0 }
    SF.abilities[PS.PUSH_ID].server(me, nil, nil, data)
    check(data.power == 1.5 and near(zed.pushed, 2 + 4.5), "enhancements: a potent Push throws half as far again")
    SF.stats = { chain = 2 }
    SF.found = {}
    for i = 1, 9 do SF.found[i] = Char(10.5 + i / 10, 11.5, { zombie = true }) end
    data = {}
    SF.abilities[PS.STORM_ID].server(me, SF.found[1], nil, data)
    check(data.n == 6, "enhancements: Forked Storm arcs to two more (" .. tostring(data.n) .. ")")
    data = { heavy = true }
    SF.abilities[PS.STORM_ID].server(me, SF.found[1], nil, data)
    local values = 0
    for _ in pairs(data) do values = values + 1 end
    check(data.n == 8 and values <= 32, "enhancements: a heavy one to 8, within what an effect carries")
    local asked
    local throwPath, thrown = PS.throwPath, PS.isIgnited
    PS.throwPath = function(_, _, _, _, pierce) asked = pierce return {}, 0, 0 end
    PS.isIgnited = function() return true end
    me.held = { getFullType = function() return "PhotonSword.PhotonSword" end }
    SF.stats = { pierce = 1 }
    PS.throwServer(me, { x = 12, y = 10 })
    check(asked == 2, "enhancements: Through Throw goes through one more")
    PS.throwPath, PS.isIgnited = throwPath, thrown
    local skill = PS.guardSkill
    PS.guardSkill = function() return 0.5 end
    SF.stats = {}
    local chance = PS.deflectChance(me)
    SF.stats = { guard = 10 }
    check(near(PS.deflectChance(me), math.min(100, chance + 10)), "enhancements: Steady Guard, 10 points likelier")
    PS.guardSkill = skill
    SF.stats, SF.found, SF.charactersInArea = {}, nil, area

    -- The battery drain, with one ignited blade carried.
    local minute, charge
    local wasEvents, wasPlayer, wasSync = Events, IsoPlayer, syncItemModData
    Events = { EveryOneMinute = { Add = function(fn) minute = fn end } }
    isClient = isClient or function() return false end
    local blade = { getModData = function() return {} end }
    local carrier = { isDead = function() return false end, getInventory = function()
        return { getAllTypeRecurse = function() return { size = function() return 1 end, get = function() return blade end } end }
    end }
    IsoPlayer = { getPlayers = function() return { size = function() return 1 end, get = function() return carrier end } end }
    syncItemModData = function() end
    local wasPS = { PS.hasBattery, PS.getCharge, PS.setCharge, PS.getDrainPerMinute }
    PS.hasBattery, PS.getCharge = function() return true end, function() return 0.5 end
    PS.setCharge, PS.getDrainPerMinute = function(_, v) charge = v end, function() return 0.04 end
    dofile(shared .. "../server/PhotonSword/PS_PowerDrain.lua")
    minute()
    check(near(charge, 0.46), "enhancements: a blade drains as ever with none")
    SF.stats = { drain = -25 }
    minute()
    check(near(charge, 0.47), "enhancements: Thrifty Cell drains a quarter less")
    SF.stats = {}
    PS.hasBattery, PS.getCharge, PS.setCharge, PS.getDrainPerMinute = wasPS[1], wasPS[2], wasPS[3], wasPS[4]
    Events, IsoPlayer, syncItemModData = wasEvents, wasPlayer, wasSync
end

do -- Points are for a hit or someone affected: a power at nothing is used, and says so (SF.NO_TARGET).
    local me = Char(10.5, 10.5)
    local area, kept = SF.charactersInArea, objects
    SF.charactersInArea = function() return SF.found or {} end
    local function use(id, data, target)
        SF.awarded = nil
        return SF.abilities[id].server(me, target, nil, data or {})
    end
    for i = #objects, 1, -1 do objects[i] = nil end
    local foe = Char(12, 10.5, { kind = "alife" })
    for name, id in pairs({ Push = PS.PUSH_ID, Fear = PS.FEAR_ID, Sense = PS.SENSE_ID }) do
        SF.found = {}
        local nothing = use(id, { dx = 1, dy = 0 })
        SF.found = { foe }
        local something = use(id, { dx = 1, dy = 0 })
        check(nothing == SF.NO_TARGET and something == nil, "points: " .. name .. " gives them only with someone there")
    end
    SF.found = {}
    check(use(PS.SUGGESTION_ID, { heavy = true }) == SF.NO_TARGET, "points: none for a heavy Suggestion to nobody")
    local path, lit = PS.throwPath, PS.isIgnited
    local hits = {}
    PS.isIgnited, PS.throwPath = function() return true end, function() return hits, 12, 10 end
    me.held = { getFullType = function() return "PhotonSword.PhotonSword" end, getMinDamage = function() return 1 end,
        getMaxDamage = function() return 2 end }
    check(use(PS.THROW_ID, { x = 12, y = 10 }) == SF.NO_TARGET, "points: none for a blade thrown at nothing")
    hits = { foe }
    check(use(PS.THROW_ID, { x = 12, y = 10 }) == nil, "points: a blade that strikes gives them")
    PS.throwPath, PS.isIgnited = path, lit
    foe.held = {}
    SF.roll = 99
    check(use(PS.PULL_ID, {}, foe) == SF.NO_TARGET, "points: none for a Pull that fails")
    SF.roll = nil
    -- Meditate and Rush give theirs once they've been gone through with.
    check(use(PS.MEDITATE_ID) == SF.NO_TARGET and SF.awarded == nil, "points: none for sitting down to Meditate")
    local tick = SF.channels[PS.MEDITATE_ID].tick
    tick(me, nil, SF.startedWith, 3)
    local early = SF.awarded
    tick(me, nil, SF.startedWith, 3)
    check(early == nil and SF.awarded == PS.MEDITATE_ID, "points: ... but for meditating a while")
    check(use(PS.RUSH_ID) == SF.NO_TARGET, "points: none yet for a Rush begun")
    SF.channels[PS.RUSH_ID].stop(me, nil, SF.startedWith, "walked")
    local walked = SF.awarded
    SF.channels[PS.RUSH_ID].stop(me, nil, SF.startedWith, "time")
    check(walked == nil and SF.awarded == PS.RUSH_ID, "points: ... walked off it gives none, finished it does")
    SF.charactersInArea, SF.found, objects = area, nil, kept
end

do -- The hotkeys (PS_Hotkeys.lua) are everyone's keys: without a photon sword in hand they do and say nothing.
    local said, queued, held, carried = {}, 0, nil, { "hilt" }
    local was = { Events, HaloTextHelper, getSpecificPlayer, isGamePaused, JoypadState, ISTimedActionQueue, Keyboard, getCell,
        PhotonSword, PhotonSwordOptions, ISPhotonSwordBattery, ISInventoryPaneContextMenu, require, getText, instanceof }
    Events = setmetatable({}, { __index = function() return { Add = function() end } end })
    HaloTextHelper = { addBadText = function(_, text) said[#said + 1] = text end }
    local who = { isDead = function() return false end, isPerformingAttackAnimation = function() return false end,
        getVehicle = function() end, isAiming = function() return false end, getPrimaryHandItem = function() return held end }
    getSpecificPlayer, isGamePaused = function() return who end, function() return false end
    JoypadState, ISTimedActionQueue = { players = {} }, { queues = {}, add = function() queued = queued + 1 end }
    Keyboard, getText = { KEY_NONE = 0 }, function(key) return key end
    getCell, instanceof = function() return { getDrag = function() end } end, function() return false end
    local blade = { isSharpenable = function() return false end }
    PhotonSword = { getHeld = function() return held end, hasBattery = function() return false end, getCharge = function() return 0 end,
        isIgnited = function() return false end, hasCrystal = function() return false end, findInInventory = function() return carried[1] end,
        findBestBattery = function() return carried[2] end }
    local function bound(key) return { getValue = function() return key end } end
    PhotonSwordOptions = { toggleKey = bound(44), batteryKey = bound(19) }
    ISPhotonSwordBattery, ISInventoryPaneContextMenu = { new = function() return {} end }, { transferIfNeeded = function() end }
    require = function() end
    dofile(shared .. "../client/PhotonSword/PS_Hotkeys.lua")
    PhotonSword.onHotkey(19)
    PhotonSword.onHotkey(44)
    check(#said == 0 and queued == 0, "hotkeys: no sword in hand (one in the pack), nothing happens or is said")
    held = blade
    PhotonSword.onHotkey(19)
    check(said[1] == "IGUI_PS_NoBetterBattery" and queued == 0, "hotkeys: in hand with no battery to swap in, it says so")
    carried[2] = {}
    PhotonSword.onHotkey(19)
    check(#said == 1 and queued == 1, "hotkeys: in hand with a fresher battery, it's swapped in")
    Events, HaloTextHelper, getSpecificPlayer, isGamePaused, JoypadState, ISTimedActionQueue, Keyboard, getCell, PhotonSword,
        PhotonSwordOptions, ISPhotonSwordBattery, ISInventoryPaneContextMenu, require, getText, instanceof = unpack(was, 1, 15)
end

do -- Force Mastery base skill + level-scaling Heavy Grip AoE
    check(SF.masteries[PS.MASTERY] ~= nil and SF.masteries[PS.MASTERY].perk == PS.MASTERY_PERK,
        "mastery: Force Mastery registered on PhotonMastery perk")
    check(SF.itemSkills[PS.BLADE_TYPE] == PS.MASTERY_PERK,
        "mastery: ignited photon sword bound to PhotonMastery skill")

    local nov = Char(0, 0, { masteryLevel = 0 })
    local vet = Char(0, 0, { masteryLevel = 10 })
    check(math.abs(PS.gripHeavyRadius(nov) - 2.0) < 0.001 and math.abs(PS.gripHeavyRadius(vet) - 5.5) < 0.001,
        "mastery: Heavy Grip AoE radius scales from 2.0 (L0) to 5.5 (L10)")
    check(PS.gripHeavyMaxTargets(nov) == 6 and PS.gripHeavyMaxTargets(vet) == 11,
        "mastery: Heavy Grip max targets scales from 6 (L0) to 11 (L10)")
    check(math.abs(PS.mastery(vet, "power") - 2.0) < 0.001 and math.abs(PS.mastery(vet, "reach") - 1.4) < 0.001,
        "mastery: power and reach scales grow with Force Mastery level")

    local z1 = Char(3, 0, { zombie = true, hp = 1.0 })
    local z2 = Char(3.5, 0.5, { zombie = true, hp = 1.0 })
    local z3 = Char(2.5, -0.5, { zombie = true, hp = 1.0 })
    for _, z in ipairs({ z1, z2, z3 }) do
        function z:getHealth() return self.hp end
        function z:setHealth(v) self.hp = v end
    end
    local prevArea = SF.charactersInArea
    SF.charactersInArea = function() return { z1, z2, z3 } end
    local data = { heavy = true }
    SF.abilities[PS.GRIP_ID].server(vet, z1, nil, data)
    check(data.aoeTargets and #data.aoeTargets == 3 and z1.status == "frozen" and z2.status == "frozen" and z3.status == "frozen",
        "heavy grip AoE: freezes all targets within the mastery-scaled radius")
    PS.gripTick(vet, z1, data, 1.0)
    check(z1.x == 3 and z2.x == 3.5 and z3.x == 2.5 and z1.hp == 1.0 and z2.hp == 1.0 and z3.hp == 1.0,
        "heavy grip AoE: held zombies float in place without choppy movement or mid-hold damage")
    local pushOrigins = {}
    local prevPush = SF.push
    SF.push = function(c, fx, fy, tiles, speed, done)
        pushOrigins[c] = { fx = fx, fy = fy, tiles = tiles, done = done }
        prevPush(c, fx, fy, tiles, speed, done)
        if done then done(c) end
        return true
    end
    PS.gripStop(vet, z1, data, "release")
    SF.push = prevPush
    check(z1.down and z2.down and z3.down and z1.status == nil and z2.status == nil and z3.status == nil,
        "heavy grip AoE: release slams and knocks down all held targets")
    -- z2 is at (3.5, 0.5), center is (3.0, 0.0): pushing from behind z2 (fx > 3.5, fy > 0.5) sends it inward!
    check(pushOrigins[z2] and pushOrigins[z2].fx > z2.x and pushOrigins[z2].fy > z2.y
        and pushOrigins[z3] and pushOrigins[z3].fx < z3.x and pushOrigins[z3].fy < z3.y,
        "heavy grip AoE: slams held targets inward toward each other to collide")
    check(z1.hp < 1.0 and z2.hp < 1.0 and z3.hp < 1.0,
        "heavy grip AoE: colliding targets take impact damage on arrival")

    -- Heavy Grip cast on empty ground (no target) centers on cursor point and stays active.
    SF.charactersInArea = function() return {} end
    local emptyTarget, emptyExtra = SF.abilities[PS.GRIP_ID].aim(vet, true, { x = 10, y = 0 })
    check(emptyTarget == nil and emptyExtra and emptyExtra.aoeX == 10 and emptyExtra.aoeY == 0,
        "heavy grip AoE: castable on empty ground at cursor point within extended range")
    local emptyData = { heavy = true, aoeX = 10, aoeY = 0 }
    SF.abilities[PS.GRIP_ID].server(vet, nil, { x = 10, y = 0 }, emptyData)
    check(emptyData.aoeTargets and #emptyData.aoeTargets == 0 and emptyData.aoeX == 10,
        "heavy grip AoE: empty-ground cast starts channel anchored at cursor")
    check(PS.gripTick(vet, nil, emptyData, 0.2) ~= false,
        "heavy grip AoE: empty-ground gravity well stays active during channel")
    SF.charactersInArea = prevArea
end

-- Cutting (PS_Cut.lua) listens to Style Framework's swing handlers: a heavy swing of an ignited blade cuts, a shove
-- (the shove key, or Push Vehicle's shove) never does.
do
    local handlers = {}
    SF.registerSwing = function(id, fn) handlers[id] = fn end
    package.preload["StyleFramework/SF_Attacks"] = function() return SF end
    package.loaded["PhotonSword/PS_Cut"] = nil
    require "PhotonSword/PS_Cut"
    check(handlers.photonsword_cut == PS.onSwing, "cut: registered with Style Framework's swing handlers")
    local realIgnited, realCuts, realHeavy = PS.isIgnited, PS.canCutAnything, SF.isHeavyMode
    PS.isIgnited, PS.canCutAnything, SF.isHeavyMode = function() return true end, function() return true end,
        function() return true end
    local cutter = { class = "IsoPlayer", isLocalPlayer = function() return true end,
        getDir = function() return { dx = function() return 1 end, dy = function() return 0 end } end }
    local realRun, cuts = SF.runEffect, {}
    SF.runEffect = function(_, id, _, data) cuts[#cuts + 1] = { id = id, data = data } return true end
    PS.onSwing(cutter, {}, "shove")
    check(#cuts == 0, "cut: a shove with the blade lit and heavy attacks on cuts nothing")
    PS.onSwing(cutter, {}, "attack")
    check(#cuts == 1 and cuts[1].id == PS.CUT_EFFECT and cuts[1].data.dx == 1,
        "cut: a heavy attack cuts, ahead of the player")
    PS.isIgnited, PS.canCutAnything, SF.isHeavyMode, SF.runEffect = realIgnited, realCuts, realHeavy, realRun
end

-- Rituals (PS_Rituals.lua): tests/test_rituals.lua.
dofile(here .. "/tests/test_rituals.lua")(check, here, shared, PS, SF)

print = realPrint
print(string.format("%d checks, %d failed", checks, fails))
os.exit(fails == 0 and 0 or 1)
