-- More photon powers (see PS_Powers.lua for how powers work: Style Framework abilities, endurance only, no sword
-- needed, each taught by its holo). Powers of the mind (Suggestion, Fear) never touch zombies: there's nothing left
-- in them to work on. Drain never takes from a zombie either. None of them touch a real player.
--
--   Leap        you leap in an arc to the aim (LeapRange tiles), over fences and low walls, never through a wall.
--               Heavy: farther, and you land hard: whoever is beside you is knocked down
--   Rush        0.5s focus cast (moving breaks the cast), then a burst of speed for RushSeconds with a remaining-time
--               bar; cooldown 0
--   Suggestion  (mind) the NPC you aim at is talked down: calm (its blows do nothing, Bandits not hostile) for
--               SuggestionSeconds. Heavy: every NPC near you
--   Sense       every zombie and NPC within SenseRadius tiles is outlined through walls, for 5 minutes per Tracking
--               skill level (heavy: twice as long)
--   Storm       lightning from your hand to the zombie or NPC at the cursor, then arcing on to others near each in
--               turn (StormTargets; heavy more): each is hurt and stunned
--   Drain       (never a zombie) health drawn from the NPC you aim at into you
--   Fear        (mind) every NPC near you, in sight, flees or cowers from you for FearSeconds
--
-- Prepared for multiplayer but untested.
local SF = require "StyleFramework/SF_Powers"
require "StyleFramework/SF_Channels"
require "StyleFramework/SF_Npcs"
require "StyleFramework/SF_Combat"
local PS = require "PhotonSword/PS_Powers"

local D = PS.POWER_DEFAULTS
D.LeapRange, D.LeapEndurance, D.LeapCooldown = 5, 0.1, 4
D.RushSeconds, D.RushSpeed, D.RushEndurance, D.RushEndurancePerSecond, D.RushCooldown = 8, 3, 0.03, 0, 0
D.SuggestionSeconds, D.SuggestionRange, D.SuggestionRadius, D.SuggestionEndurance, D.SuggestionCooldown = 30, 8, 6,
    0.1, 30
D.SenseRadius, D.SenseSeconds, D.SenseEndurance, D.SenseCooldown = 20, 300, 0.05, 20
D.StormRange, D.StormArc, D.StormTargets, D.StormDamage, D.StormNpcDamage = 8, 3, 4, 0.5, 10
D.StormEndurance, D.StormCooldown = 0.18, 15
D.DrainRange, D.DrainShare, D.DrainHeal, D.DrainEndurance, D.DrainCooldown = 5, 15, 15, 0.15, 20
D.FearRadius, D.FearSeconds, D.FearEndurance, D.FearCooldown = 6, 8, 0.15, 25

PS.LEAP_ID, PS.RUSH_ID = "photonsword_leap", "photonsword_rush"
PS.SUGGESTION_ID, PS.SENSE_ID, PS.STORM_ID = "photonsword_suggestion", "photonsword_sense", "photonsword_storm"
PS.DRAIN_ID, PS.FEAR_ID = "photonsword_drain", "photonsword_fear"
PS.MIND_COLOUR = { 0.85, 0.8, 1.0 }
PS.STORM_COLOUR = { 0.6, 0.75, 1.0 }

local log = PS.powerLog
local halo = PS.powerHalo

local function within(caster, x, y, range)
    local dx, dy = x - caster:getX(), y - caster:getY()
    return dx * dx + dy * dy <= range * range
end

local function inSight(caster, x, y)
    return SF.clearLine(caster:getX(), caster:getY(), x, y, math.floor(caster:getZ()))
end

local function reachable(caster, c, range)
    return c ~= nil and not c:isDead() and not SF.isRealPlayer(c) and within(caster, c:getX(), c:getY(), range)
        and inSight(caster, c:getX(), c:getY())
end

local function minded(c)
    return c ~= nil and SF.isNpc(c) and not SF.isMindless(c)
end

local function perkLevel(character, perk)
    if not (character and perk and character.getPerkLevel) then return 0 end
    local ok, lvl = pcall(character.getPerkLevel, character, perk)
    return ok and tonumber(lvl) or 0
end

-- Finds an eligible NPC target: direct cursor target first, then live cursor lookup (even without RMB aim),
-- then nearest eligible NPC near the aimed point, then nearest eligible NPC in a 65-degree forward cone.
-- Returns target, or (nil, "mindless") if the player directly targeted a zombie.
local function findTargetNpc(character, point, range)
    local t = point and point.target
    if t then
        if SF.isMindless(t) then return nil, "mindless" end
        if minded(t) and reachable(character, t, range) then return t end
    end
    if SF.characterUnderCursor then
        local cur = SF.characterUnderCursor(character, function(c)
            return c ~= character and not c:isDead() and not SF.isRealPlayer(c)
        end)
        if cur then
            if SF.isMindless(cur) then return nil, "mindless" end
            if minded(cur) and reachable(character, cur, range) then return cur end
        end
    end
    if point and point.aimed and tonumber(point.x) and tonumber(point.y) then
        local near = SF.charactersInArea(point.x, point.y, character:getZ(), 2.5,
            { except = character, players = false, mindful = true, wants = SF.isNpc, sight = false })
        for _, c in ipairs(near) do
            if minded(c) and reachable(character, c, range) then return c end
        end
    end
    local dir = character.getForwardDirection and character:getForwardDirection()
    if dir then
        local cone = SF.charactersInArea(character:getX(), character:getY(), character:getZ(), range,
            { except = character, players = false, mindful = true, wants = SF.isNpc,
                cone = { dir:getX(), dir:getY(), 65 } })
        for _, c in ipairs(cone) do
            if minded(c) and reachable(character, c, range) then return c end
        end
    end
    return nil
end
PS.findTargetNpc = findTargetNpc

-- Leap --------------------------------------------------------------------------------------------------------------

local glides = {} -- caster -> { fromX, fromY, toX, toY, fromMs, takeoffMs, airMs }
PS.LEAP_TAKEOFF_MS = 140 -- stay planted during takeoff crouch so there's no ground slide
PS.LEAP_AIR_MS = 460
PS.LEAP_MS = PS.LEAP_TAKEOFF_MS + PS.LEAP_AIR_MS

function PS.leapRange(heavy)
    return PS.power("LeapRange") * (heavy and 1.5 or 1)
end

function PS.leapGlide(caster, x, y)
    glides[caster] = { fromX = caster:getX(), fromY = caster:getY(), toX = x, toY = y, fromMs = getTimestampMs(),
        takeoffMs = PS.LEAP_TAKEOFF_MS, airMs = PS.LEAP_AIR_MS }
end

function PS.gliding(caster)
    return glides[caster] ~= nil
end

function PS.glideTick(now)
    for caster, g in pairs(glides) do
        local elapsed = now - g.fromMs
        if caster:isDead() then
            glides[caster] = nil
        elseif elapsed >= g.takeoffMs then
            local k = math.min(1, (elapsed - g.takeoffMs) / g.airMs)
            caster:setX(g.fromX + (g.toX - g.fromX) * k)
            caster:setY(g.fromY + (g.toY - g.fromY) * k)
            if k >= 1 then glides[caster] = nil end
        end
    end
end

PS.registerPower{
    id = PS.LEAP_ID, name = "Leap", range = 10, projectile = true, endurance = "LeapEndurance",
        cooldown = "LeapCooldown",
    moves = { "ps.force_leap" },
    aim = function(character, heavy, point)
        if not point then return false, "UI_PS_Power_NoFacing" end
        local cx, cy = character:getX(), character:getY()
        local tx, ty = point.x, point.y
        local dx, dy = tx - cx, ty - cy
        local l = math.sqrt(dx * dx + dy * dy)
        local range = PS.leapRange(heavy)
        if l > range then tx, ty = cx + dx / l * range, cy + dy / l * range end
        local lx, ly = SF.reachPoint(cx, cy, tx, ty, math.floor(character:getZ()), { hop = true })
        if not lx or (lx - cx) ^ 2 + (ly - cy) ^ 2 < 0.5 then return false, "UI_PS_Power_Leap_Nowhere" end
        return nil, { x = lx, y = ly, z = math.floor(character:getZ()) }
    end,
    server = function(caster, target, point, data)
        local lx, ly = tonumber(data.x), tonumber(data.y)
        if not (lx and ly) or not within(caster, lx, ly, PS.leapRange(data.heavy) + 0.5) then return false end
        local rx, ry = SF.reachPoint(caster:getX(), caster:getY(), lx, ly, math.floor(caster:getZ()), { hop = true })
        if not rx or (rx - lx) ^ 2 + (ry - ly) ^ 2 > 0.5 then return false end
        local downed = 0
        if data.heavy then
            for _, c in ipairs(SF.charactersInArea(lx, ly, caster:getZ(), 1.2, { except = caster, players = false })) do
                SF.knockDown(c, caster)
                downed = downed + 1
            end
        end
        log("power_leap", { heavy = data.heavy == true, downed = downed })
    end,
    show = function(caster, target, point, data)
        local fx, fy = caster and caster:getX(), caster and caster:getY()
        local tx, ty = tonumber(data.x), tonumber(data.y)
        if caster and caster:isLocalPlayer() and tx then
            PS.leapGlide(caster, tx, ty)
        end
        if caster and tx and PS.showLeap then PS.showLeap(caster, fx, fy, tx, ty, data.heavy == true) end
        if caster then PS.playSoundAt(caster, PS.swingSound("Smooth", 110)) end
    end,
}

-- Rush --------------------------------------------------------------------------------------------------------------

PS.RUSH_CAST_SECONDS = 0.5

local rushBuffs = {} -- caster -> { fromMs, untilMs, lastMs, durationMs }
local rushCasts = {} -- caster -> { fromMs, ms, heavy }

-- A moment of Rush: when the caster is moving, a little more ground the way it faces, never into anything.
function PS.rushStep(caster, seconds)
    if not (caster.isPlayerMoving and caster:isPlayerMoving()) then return end
    local dir = caster:getForwardDirection()
    local step = math.min(PS.power("RushSpeed") * seconds, 0.3)
    local x, y = caster:getX() + dir:getX() * step, caster:getY() + dir:getY() * step
    local here = caster:getCurrentSquare()
    local there = getCell():getGridSquare(math.floor(x), math.floor(y), math.floor(caster:getZ()))
    if not here or not there or (there ~= here and (here:isBlockedTo(there) or not there:isFree(false))) then return end
    caster:setX(x)
    caster:setY(y)
end

function PS.startRushBuff(caster, seconds)
    local now = getTimestampMs()
    local dur = math.max(1000, (seconds or PS.power("RushSeconds")) * 1000)
    rushBuffs[caster] = { fromMs = now, untilMs = now + dur, lastMs = now, durationMs = dur }
    if PS.showRush then PS.showRush(caster) end
end

function PS.rushTimeLeft(caster)
    local b = rushBuffs[caster]
    if not b then return 0, 0 end
    local left = (b.untilMs - getTimestampMs()) / 1000
    if left <= 0 then
        rushBuffs[caster] = nil
        return 0, 0
    end
    return left, b.durationMs / 1000
end

function PS.rushCasting(caster)
    local c = rushCasts[caster]
    if not c then return nil end
    local elapsed = getTimestampMs() - c.fromMs
    return math.min(1, math.max(0, elapsed / c.ms))
end

function PS.rushTick(now)
    for caster, c in pairs(rushCasts) do
        if not caster or caster:isDead() then
            rushCasts[caster] = nil
        elseif caster.isPlayerMoving and caster:isPlayerMoving() then
            rushCasts[caster] = nil
            if SF.stopChannel then SF.stopChannel(caster, PS.RUSH_ID, "walked") end
        elseif now - c.fromMs >= c.ms then
            rushCasts[caster] = nil
            local secs = PS.power("RushSeconds") * (c.heavy and 1.5 or 1) * (c.power or 1)
            PS.startRushBuff(caster, secs)
            halo(caster, "UI_PS_Power_Rush_Begin", true)
        end
    end
    for caster, b in pairs(rushBuffs) do
        if not caster or caster:isDead() or now >= b.untilMs then
            rushBuffs[caster] = nil
        else
            local dt = math.min(0.1, (now - b.lastMs) / 1000)
            b.lastMs = now
            if dt > 0 and caster.isLocalPlayer and caster:isLocalPlayer() then
                PS.rushStep(caster, dt)
            end
        end
    end
end

SF.registerChannel(PS.RUSH_ID, {
    maxSeconds = function() return PS.RUSH_CAST_SECONDS end,
    endurancePerSecond = 0,
    still = true,
    stop = function(_, _, data, why)
        if why == "time" and data._worked then data._worked() end
    end,
})

PS.registerPower{
    id = PS.RUSH_ID, name = "Rush", range = 1, endurance = "RushEndurance", cooldown = "RushCooldown",
    moves = { "ps.force_surge" }, channelId = PS.RUSH_ID,
    aim = function(character) return character, {} end,
    server = function(caster, target, point, data)
        SF.startChannel(caster, PS.RUSH_ID, nil, { heavy = data.heavy, _worked = SF.awardOnce(caster, PS.RUSH_ID) })
        return SF.NO_TARGET -- until the casting is done: walking off breaks it
    end,
    show = function(caster, target, point, data)
        if not caster then return end
        if caster:isLocalPlayer() then
            SF.followChannel(caster, PS.RUSH_ID, nil, data)
            rushCasts[caster] = {
                fromMs = getTimestampMs(),
                ms = PS.RUSH_CAST_SECONDS * 1000,
                heavy = data.heavy == true,
                power = PS.castPower(data),
            }
        end
    end,
}

-- Suggestion ----------------------------------------------------------------------------------------------------

PS.registerPower{
    id = PS.SUGGESTION_ID, name = "Suggestion", range = 12, projectile = true, endurance = "SuggestionEndurance",
    cooldown = "SuggestionCooldown", colour = PS.MIND_COLOUR, moves = { "ps.force_mind" },
    aim = function(character, heavy, point)
        if heavy then return character, {} end
        local t, why = findTargetNpc(character, point, PS.power("SuggestionRange"))
        if why == "mindless" then return false, "UI_PS_Power_Mindless" end
        if not t then return false, "UI_PS_Power_Suggestion_Nothing" end
        return t, {}
    end,
    server = function(caster, target, point, data)
        local list
        if data.heavy then
            list = SF.charactersInArea(caster:getX(), caster:getY(), caster:getZ(), PS.power("SuggestionRadius"),
                { except = caster, players = false, mindful = true, wants = SF.isNpc })
        else
            if not (minded(target) and reachable(caster, target, PS.power("SuggestionRange") + 1)) then return false end
            list = { target }
        end
        local n = 0
        for _, c in ipairs(list) do
            if SF.applyStatus(c, "calm", PS.power("SuggestionSeconds") * 1000 * PS.castPower(data), caster) then n = n + 1 end
        end
        data.count = n
        log("power_suggestion", { count = n, heavy = data.heavy == true })
        if n == 0 then return SF.NO_TARGET end
    end,
    show = function(caster, target, point, data)
        local n = tonumber(data.count) or 0
        if caster and PS.showSuggestion then
            local list = {}
            if n > 0 then
                if data.heavy then
                    list = SF.charactersInArea(caster:getX(), caster:getY(), caster:getZ(),
                        PS.power("SuggestionRadius") + 1,
                        { except = caster, players = false, mindful = true, wants = SF.isNpc })
                elseif target then
                    list = { target }
                end
            end
            PS.showSuggestion(caster, list, PS.power("SuggestionSeconds") * 1000 * PS.castPower(data), data.heavy == true)
        end
        halo(caster, n > 0 and "UI_PS_Power_Suggestion_Done" or "UI_PS_Power_Suggestion_Nothing", n > 0)
    end,
}

-- Sense -------------------------------------------------------------------------------------------------------------

PS.registerPower{
    id = PS.SENSE_ID, name = "Sense", range = 1, endurance = "SenseEndurance", cooldown = "SenseCooldown",
    colour = PS.MIND_COLOUR, moves = { "ps.force_mind" },
    aim = function(character) return character, {} end,
    server = function(caster)
        local near = SF.charactersInArea(caster:getX(), caster:getY(), caster:getZ(), PS.power("SenseRadius"),
            { except = caster, players = false, sight = false, max = 1 })
        if #near == 0 then return SF.NO_TARGET end
    end,
    show = function(caster, target, point, data)
        if caster and PS.showSense then PS.showSense(caster, data.heavy == true) end
        if caster and caster:isLocalPlayer() and SF.sense then
            local tracking = math.max(1, perkLevel(caster, Perks and Perks.Tracking))
            local ms = PS.power("SenseSeconds") * 1000 * tracking * (data.heavy and 2 or 1) * PS.castPower(data)
            local n = SF.sense(caster, PS.power("SenseRadius"), ms, PS.MIND_COLOUR)
            log("power_sense", { count = n, tracking = tracking, ms = ms })
        end
    end,
}

-- Storm -------------------------------------------------------------------------------------------------------------

PS.STORM_MAX = 8 -- the effect carries each link's point (two numbers each), within its 32 values

-- The chain: the first zombie or NPC (never a player), then the nearest not yet struck within StormArc tiles of the
-- last, in sight of it, until StormTargets.
function PS.stormChain(caster, first, count)
    local chain, struck = {}, {}
    local last = first
    while last and #chain < math.min(count, PS.STORM_MAX) do
        chain[#chain + 1] = last
        struck[last] = true
        local nextOne = nil
        for _, c in ipairs(SF.charactersInArea(last:getX(), last:getY(), last:getZ(), PS.power("StormArc"),
                { except = caster, players = false })) do
            if not struck[c] then nextOne = c break end
        end
        last = nextOne
    end
    return chain
end

PS.registerPower{
    id = PS.STORM_ID, name = "Storm", range = 12, projectile = true, endurance = "StormEndurance",
    cooldown = "StormCooldown", colour = PS.STORM_COLOUR, moves = { "ps.force_storm" },
    aim = function(character, heavy, point)
        local t = point and point.target
        if not reachable(character, t, PS.power("StormRange")) then return false, "UI_PS_Power_Storm_Nothing" end
        return t, {}
    end,
    server = function(caster, target, point, data)
        if not reachable(caster, target, PS.power("StormRange") + 1) then return false end
        local count = PS.power("StormTargets") + (data.heavy and 2 or 0) + SF.getAbilityStat(caster, PS.STORM_ID, "chain")
        local chain = PS.stormChain(caster, target, count)
        local scale = (data.heavy and 1.5 or 1) * PS.castPower(data)
        for i, c in ipairs(chain) do
            data["c" .. i .. "x"], data["c" .. i .. "y"] = c:getX(), c:getY()
            SF.damageCharacter(caster, c, PS.power("StormDamage") * scale, PS.power("StormNpcDamage") / 100 * scale)
            if not c:isDead() then
                if SF.isMindless(c) then c:setStaggerBack(true) else SF.applyStatus(c, "frozen", 1000, caster) end
            end
        end
        data.n = #chain
        log("power_storm", { struck = #chain, heavy = data.heavy == true })
    end,
    show = function(caster, target, point, data)
        if not caster then return end
        local points = { { caster:getX(), caster:getY() } }
        for i = 1, tonumber(data.n) or 0 do
            local x, y = tonumber(data["c" .. i .. "x"]), tonumber(data["c" .. i .. "y"])
            if x and y then points[#points + 1] = { x, y } end
        end
        if PS.showStorm then PS.showStorm(points, caster:getZ()) end
        PS.playSoundAt(caster, PS.hitSound("Gritty", 130))
    end,
}

-- Drain -------------------------------------------------------------------------------------------------------------

PS.registerPower{
    id = PS.DRAIN_ID, name = "Drain", range = 8, projectile = true, endurance = "DrainEndurance",
    cooldown = "DrainCooldown", colour = { 0.8, 0.2, 0.3 }, moves = { "ps.force_mind" },
    aim = function(character, heavy, point)
        local t, why = findTargetNpc(character, point, PS.power("DrainRange"))
        if why == "mindless" then return false, "UI_PS_Power_Drain_Zombie" end
        if not t then return false, "UI_PS_Power_Drain_Nothing" end
        return t, {}
    end,
    server = function(caster, target, point, data)
        if not (target and SF.isNpc(target) and not SF.isMindless(target)
                and reachable(caster, target, PS.power("DrainRange") + 1)) then
            return false
        end
        local share = PS.power("DrainShare") / 100 * (data.heavy and 5 / 3 or 1) * PS.castPower(data)
        local ok, result = SF.damageNpc(target, caster, share)
        if not ok then return false end
        for k, v in pairs(type(result) == "table" and result or {}) do
            if type(v) ~= "table" then data["d_" .. k] = v end
        end
        data.heal = PS.power("DrainHeal") * (data.heavy and 5 / 3 or 1) * PS.castPower(data)
        log("power_drain", { share = string.format("%.2f", share), npc = SF.npcKind(target) })
    end,
    show = function(caster, target, point, data)
        if caster and target and PS.showDrain then PS.showDrain(caster, target, data.heavy == true) end
        if target then
            local result = {}
            for k, v in pairs(data) do
                local key = type(k) == "string" and k:match("^d_(.+)$")
                if key then result[key] = v end
            end
            SF.showNpcDamage(target, result)
        end
        -- The caster's body is kept on its own client.
        if caster and caster:isLocalPlayer() and tonumber(data.heal) then
            caster:getBodyDamage():AddGeneralHealth(tonumber(data.heal))
            halo(caster, "UI_PS_Power_Drain_Done", true)
        end
    end,
}

-- Fear --------------------------------------------------------------------------------------------------------------

PS.registerPower{
    id = PS.FEAR_ID, name = "Fear", range = 1, endurance = "FearEndurance", cooldown = "FearCooldown",
    colour = PS.MIND_COLOUR, moves = { "ps.force_mind" },
    aim = function(character) return character, {} end,
    server = function(caster, target, point, data)
        local k = data.heavy and 1.5 or 1
        local list = SF.charactersInArea(caster:getX(), caster:getY(), caster:getZ(), PS.power("FearRadius") * k,
            { except = caster, players = false, mindful = true, wants = SF.isNpc })
        local n = 0
        for _, c in ipairs(list) do
            if SF.applyStatus(c, "fleeing", PS.power("FearSeconds") * 1000 * k * PS.castPower(data), caster) then n = n + 1 end
        end
        data.count = n
        log("power_fear", { count = n, heavy = data.heavy == true })
        if n == 0 then return SF.NO_TARGET end
    end,
    show = function(caster, target, point, data)
        local n = tonumber(data.count) or 0
        if caster and PS.showFear then
            local k = data.heavy and 1.5 or 1
            local list = n > 0 and SF.charactersInArea(caster:getX(), caster:getY(), caster:getZ(),
                PS.power("FearRadius") * k + 1, { except = caster, players = false, mindful = true, wants = SF.isNpc })
                    or {}
            PS.showFear(caster, list, PS.power("FearSeconds") * 1000 * k * PS.castPower(data), data.heavy == true)
        end
        halo(caster, "UI_PS_Power_Fear_Done", n > 0)
        if caster then PS.playSoundAt(caster, PS.humSound("Gritty")) end
    end,
}

if Events and Events.OnTick then
    Events.OnTick.Add(function()
        local now = getTimestampMs()
        -- "Is the table non-empty?" without next(), which the game's Kahlua lacks (see tests/offline.lua).
        for _ in pairs(glides) do PS.glideTick(now) break end -- luacheck: ignore 512
        for _ in pairs(rushCasts) do PS.rushTick(now) return end -- luacheck: ignore 512
        for _ in pairs(rushBuffs) do PS.rushTick(now) break end -- luacheck: ignore 512
    end)
end

return PS
