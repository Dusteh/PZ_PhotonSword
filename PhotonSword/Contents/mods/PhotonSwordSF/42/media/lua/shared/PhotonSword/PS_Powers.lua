-- Photon powers: abilities of the one who wields a photon blade, through Style Framework's abilities (slotted and
-- cast like any other: the Abilities window, the slot keys) and powers (SF_Powers.lua: who is in an area, pushing,
-- knocking down, disarming). Holding a photon sword isn't needed. They cost endurance only.
--
-- Each is taught by its holo (scripts/item_photonsword_holos.txt), read with the game's Read action like a recipe
-- magazine: its LearnedRecipes names the power (PS_Power_<Name>), which the game saves and syncs. Holos are found
-- rarely (server/PhotonSword/PS_Distributions.lua). Photon Powers: Known by Everyone gives everyone every power.
--
--   Push   a cone of force the way you face. Every zombie and NPC in it and in sight (never a real player) is
--          pushed back and staggered. Heavy (Caps Lock): farther, wider, everyone knocked down, and closed doors and
--          windows in the cone battered.
--   Pull   the item under the cursor flies into your hands and is equipped: one on the floor, or what a zombie or
--          NPC holds (then it may hold on: the chance grows with your Nimble; heavy pulls harder).
--   Blade Throw  the melee weapon in your hands flies at the cursor, strikes the first zombie or NPC in its way
--          (heavy: up to three, harder) and returns to your hand. Walls stop it.
--   Grip   (channelled: Style Framework's SF_Channels.lua) the zombie or NPC under the cursor is held where it
--          stands while you keep it up, paying endurance each second; an NPC is choked too (a zombie doesn't
--          breathe). Heavy: chokes harder, and it's thrown aside and knocked down when you let go.
--   Meditate  (channelled) standing still, you calm: stress, panic and unhappiness ease and endurance comes back.
--          A zombie coming near (in sight) breaks it.
--
-- Prepared for multiplayer but untested.
local SF = require "StyleFramework/SF_Powers"
require "StyleFramework/SF_Abilities"
require "StyleFramework/SF_Channels"
require "StyleFramework/SF_Environment"
require "StyleFramework/SF_Npcs"
require "PhotonSword/PS_Core"
require "PhotonSword/PS_Mastery"
require "PhotonSword/PS_PowerMoves"
local PS = PhotonSword

PS.POWER_GROUP = "UI_PS_Group_Powers"
PS.PUSH_ID = "photonsword_push"
PS.PULL_ID = "photonsword_pull"
PS.THROW_ID = "photonsword_throw"
PS.GRIP_ID = "photonsword_grip"
PS.MEDITATE_ID = "photonsword_meditate"

local D = { PowersKnown = false, HoloSpawnChance = 100,
    PushRange = 4, PushAngle = 90, PushTiles = 3, PushEndurance = 0.12, PushCooldown = 8,
    PushBreaksDoorsAndWindows = true, PushDoorDamage = 60,
    PullRange = 8, PullMaxWeight = 10, PullEndurance = 0.08, PullCooldown = 4, PullHeldChance = 30,
    PullChancePerNimble = 7, PullHeavyBonus = 20,
    ThrowRange = 8, ThrowDamage = 1.0, ThrowEndurance = 0.1, ThrowCooldown = 6, ThrowPierce = 3,
    GripRange = 12, GripEndurance = 0.05, GripEndurancePerSecond = 0.06, GripSeconds = 8, GripCooldown = 15,
    GripNpcDamage = 4, GripThrowTiles = 3,
    MeditateSeconds = 60, MeditateCooldown = 30, MeditateEndurance = 0, MeditateEndurancePerSecond = 0.01,
        MeditateCalmPerSecond = 2,
    MeditateDisturbRadius = 5 }
PS.POWER_DEFAULTS = D

function PS.power(key)
    local v = SandboxVars and SandboxVars.PhotonSword and SandboxVars.PhotonSword[key]
    if v == nil then return D[key] end
    return v
end

local function log(event, fields)
    local parts = { "[PhotonSword] " .. event }
    local keys = {}
    for k in pairs(fields or {}) do keys[#keys + 1] = k end
    table.sort(keys)
    for _, k in ipairs(keys) do parts[#parts + 1] = k .. "=" .. tostring(fields[k]) end
    print(table.concat(parts, " "))
end
PS.powerLog = log

-- Each power: { id, learn = the holo's LearnedRecipes, holo = the item that teaches it }, in order.
PS.POWERS = {}

function PS.knowsPower(character, learn)
    if PS.power("PowersKnown") == true then return true end
    return character ~= nil and character.isRecipeKnown ~= nil and character:isRecipeKnown(learn) == true
end

-- registerPower(def): a Style Framework ability in the powers group, known through its holo; def.endurance and
-- def.cooldown name its sandbox options; heavy costs half as much again.
local function registerPower(def)
    local learn = "PS_Power_" .. def.name
    PS.POWERS[#PS.POWERS + 1] = { id = def.id, learn = learn, holo = "PhotonSword.Holo" .. def.name }
    local innerShow = def.show
    local moves = def.moves
    local channelId = def.channelId
    local show = function(caster, target, point, data)
        if caster and moves and PS.playPowerAnim then
            PS.playPowerAnim(caster, def.id, moves, channelId)
        end
        if innerShow then innerShow(caster, target, point, data) end
    end
    local server = function(caster, target, point, data)
        -- What the power's own numbers are multiplied by, there and where it's shown (PS_Tracks.lua + PS_Mastery.lua).
        local enh = math.max(0, 1 + SF.getAbilityStat(caster, def.id, "power") / 100)
        local masteryPower = PS.mastery and PS.mastery(caster, "power") or 1
        data.power = enh * masteryPower
        data.reach = PS.mastery and PS.mastery(caster, "reach") or 1
        data.masteryLevel = PS.masteryLevel and PS.masteryLevel(caster) or 0
        if def.server then return def.server(caster, target, point, data) end
    end
    SF.registerAbility{
        id = def.id, group = PS.POWER_GROUP,
        name = "UI_PS_Power_" .. def.name, description = "UI_PS_Power_" .. def.name .. "_Desc",
        colour = def.colour or { 0.55, 0.8, 1.0 },
        known = function(character) return PS.knowsPower(character, learn) end,
        range = def.range,
        projectile = def.projectile,
        technique = moves ~= nil,
        moves = moves,
        cost = function(_, heavy) return { endurance = PS.power(def.endurance) * (heavy and 1.5 or 1) } end,
        cooldown = function() return PS.power(def.cooldown) end,
        aim = def.aim, server = server, show = show,
    }
end

PS.registerPower = registerPower

-- What a use's own numbers are multiplied by, from its data (in a power's server, show or channel).
function PS.castPower(data)
    return type(data) == "table" and tonumber(data.power) or 1
end

local function halo(character, key, good)
    if not (character and character.isLocalPlayer and character:isLocalPlayer() and HaloTextHelper) then return end
    if good then HaloTextHelper.addGoodText(character, getText(key)) else HaloTextHelper.addBadText(character,
        getText(key)) end
end
PS.powerHalo = halo

local function inCone(dx, dy, ux, uy, degrees)
    local d = math.sqrt(dx * dx + dy * dy)
    if d < 0.01 then return true end
    return (dx * ux + dy * uy) / d >= math.cos(math.rad(degrees / 2))
end

-- Push --------------------------------------------------------------------------------------------------------------

function PS.pushShape(heavy, power)
    local k = (heavy and 1.5 or 1) * (power or 1)
    return { range = PS.power("PushRange") * (heavy and 1.25 or 1),
        degrees = math.min(PS.power("PushAngle") * (heavy and 4 / 3 or 1), 180), tiles = PS.power("PushTiles") * k }
end

-- The closed doors and windows in the cone with a clear line from the caster to the side of them facing the caster.
function PS.pushOpenings(caster, ux, uy, shape)
    local found, cell = {}, getCell()
    local cx, cy, z = caster:getX(), caster:getY(), math.floor(caster:getZ())
    local r = shape.range
    for sx = math.floor(cx - r), math.floor(cx + r) do
        for sy = math.floor(cy - r), math.floor(cy + r) do
            local square = cell:getGridSquare(sx, sy, z)
            local objects = square and square:getObjects()
            for i = 0, (objects and objects:size() or 0) - 1 do
                local o = objects:get(i)
                local window = instanceof(o, "IsoWindow") and not o:isSmashed() and not o:IsOpen()
                local door = instanceof(o, "IsoDoor") and not o:IsOpen()
                if window or door then
                    local nx, ny = sx + 0.5, sy + 0.5
                    if o:getNorth() then
                        if cy < sy then ny = sy - 0.5 end
                    elseif cx < sx then
                        nx = sx - 0.5
                    end
                    local dx, dy = nx - cx, ny - cy
                    if dx * dx + dy * dy <= r * r and inCone(dx, dy, ux, uy, shape.degrees)
                            and SF.clearLine(cx, cy, nx, ny, z) then
                        found[#found + 1] = o
                    end
                end
            end
        end
    end
    return found
end

local function facing(character, data)
    local dx, dy = tonumber(data and data.dx), tonumber(data and data.dy)
    if not dx or not dy then
        local dir = character:getForwardDirection()
        dx, dy = dir:getX(), dir:getY()
    end
    local l = math.sqrt(dx * dx + dy * dy)
    if l < 0.01 then return nil end
    return dx / l, dy / l
end
PS.pushFacing = facing

function PS.pushServer(caster, data)
    local heavy = data.heavy == true
    local ux, uy = facing(caster, data)
    if not ux then return false end
    local shape = PS.pushShape(heavy, PS.castPower(data))
    local cx, cy, z = caster:getX(), caster:getY(), math.floor(caster:getZ())
    local battered = 0
    -- On heavy Push, break walls/obstacles FIRST according to the sandbox rules so pushed zombies fly through.
    local canWalls = PS.canCutWalls and PS.canCutWalls() == true
    local canPlayerBuilt = PS.canCutPlayerBuilt and PS.canCutPlayerBuilt() == true
    local canWorld = PS.canCutWorldObjects and PS.canCutWorldObjects() == true
    local canVeg = PS.canCutVegetation and PS.canCutVegetation() == true
    local canDoors = PS.power("PushBreaksDoorsAndWindows") or (PS.canCutDoorsAndWindows and PS.canCutDoorsAndWindows()
        == true)
    if heavy and SF.strikeEnvironment and (canWalls or canPlayerBuilt or canWorld or canVeg) then
        local cell = getCell and getCell()
        local stepX = ux > 0.35 and 1 or (ux < -0.35 and -1 or 0)
        local stepY = uy > 0.35 and 1 or (uy < -0.35 and -1 or 0)
        if cell and (stepX ~= 0 or stepY ~= 0) then
            local envRules = {
                walls = canWalls,
                playerBuilt = canPlayerBuilt,
                doorsAndWindows = canDoors,
                worldObjects = canWorld,
                vegetation = canVeg,
                fire = false,
            }
            local r = math.ceil(shape.range)
            local x0, y0 = math.floor(cx), math.floor(cy)
            local sqs = {}
            for sx = x0 - r, x0 + r do
                for sy = y0 - r, y0 + r do
                    local dx, dy = (sx + 0.5) - cx, (sy + 0.5) - cy
                    local d2 = dx * dx + dy * dy
                    if (sx == x0 and sy == y0) or (d2 <= shape.range * shape.range and inCone(dx, dy, ux, uy,
                        shape.degrees)) then
                        sqs[#sqs + 1] = { sx = sx, sy = sy, d2 = d2 }
                    end
                end
            end
            table.sort(sqs, function(a, b) return a.d2 < b.d2 end)
            for _, item in ipairs(sqs) do
                local sq = cell:getGridSquare(item.sx, item.sy, z)
                if sq then
                    battered = battered + (SF.strikeEnvironment(caster, sq, stepX, stepY, envRules) or 0)
                end
            end
        end
    end
    if heavy and PS.power("PushBreaksDoorsAndWindows") then
        for _, o in ipairs(PS.pushOpenings(caster, ux, uy, shape)) do
            if instanceof(o, "IsoWindow") then
                o:smashWindow()
            else
                SF.damageObject(caster, o, PS.power("PushDoorDamage"))
            end
            battered = battered + 1
        end
    end
    local list = SF.charactersInArea(cx, cy, caster:getZ(), shape.range,
        { except = caster, players = false, floors = SF.MAX_FLOOR_REACH or 3, cone = { ux, uy, shape.degrees } })
    for _, c in ipairs(list) do
        local d = math.sqrt((c:getX() - cx) ^ 2 + (c:getY() - cy) ^ 2)
        if heavy then
            SF.pushDown(c, cx, cy, shape.range - d + shape.tiles, caster)
        else
            SF.push(c, cx, cy, shape.range - d + shape.tiles)
        end
        if not heavy and SF.isMindless(c) then
            c:setStaggerBack(true)
        end
    end
    data.count, data.battered = #list, battered
    log("power_push", { count = #list, heavy = heavy, battered = battered })
    if #list + battered == 0 then return SF.NO_TARGET end
end

SF.registerAbilityGroup(PS.POWER_GROUP, {})

registerPower{
    id = PS.PUSH_ID, name = "Push", range = 1, endurance = "PushEndurance", cooldown = "PushCooldown",
    moves = { "ps.force_push" },
    aim = function(character)
        local ux, uy = facing(character)
        if not ux then return false, "UI_PS_Power_NoFacing" end
        return character, { dx = ux, dy = uy }
    end,
    server = function(caster, target, point, data)
        return PS.pushServer(caster, data)
    end,
    show = function(caster, target, point, data)
        if caster and PS.showPush then
            local ux, uy = facing(caster, data)
            PS.showPush(caster, ux, uy, PS.pushShape(data.heavy == true, PS.castPower(data)), data.heavy == true)
        end
        if caster then
            PS.playSoundAt(caster, PS.swingSound(data.heavy and "Gritty" or "Smooth", 70))
        end
    end,
}

-- Pull --------------------------------------------------------------------------------------------------------------

local function pullable(character)
    return character ~= nil and not character:isDead() and not SF.isRealPlayer(character)
        and character:getPrimaryHandItem() ~= nil
end

-- The chance a held item comes free (percent, 0-95): PullHeldChance, PullChancePerNimble a Nimble level, heavy more.
function PS.pullChance(caster, heavy)
    local nimble = Perks and Perks.Nimble and caster:getPerkLevel(Perks.Nimble) or 0
    local chance = PS.power("PullHeldChance") + PS.power("PullChancePerNimble") * nimble
        + (heavy and PS.power("PullHeavyBonus") or 0)
    return math.max(0, math.min(95, chance))
end

-- The floor item nearest a point within a tile (its world object), its weight under PullMaxWeight.
function PS.floorItemNear(x, y, z)
    return SF.floorItemNear(x, y, z, PS.power("PullMaxWeight"))
end

local function give(caster, item)
    caster:getInventory():AddItem(item)
    if isServer() then sendAddItemToContainer(caster:getInventory(), item) end
end

function PS.pullServer(caster, target, data)
    local z = math.floor(caster:getZ())
    local cx, cy = caster:getX(), caster:getY()
    local range = PS.power("PullRange")
    if target and target ~= caster then
        if not pullable(target) then return false end
        local tx, ty, tz = target:getX(), target:getY(), math.floor(target:getZ())
        if (tx - cx) ^ 2 + (ty - cy) ^ 2 > range * range or not SF.clearLine(cx, cy, tx, ty, z, tz) then return false end
        local chance = PS.pullChance(caster, data.heavy == true)
        local roll = ZombRand(100)
        if roll >= chance then
            data.failed = true
            log("power_pull", { from = SF.npcKind(target) or "zombie", chance = chance, roll = roll, ok = false })
            return SF.NO_TARGET
        end
        local item = SF.disarm(target, caster)
        if not item then
            data.failed = true
            return SF.NO_TARGET
        end
        give(caster, item)
        data.itemId, data.fullType = item:getID(), item:getFullType()
        log("power_pull", { from = SF.npcKind(target) or "zombie", chance = chance, roll = roll, ok = true,
            item = data.fullType })
        return
    end
    local x, y, id = tonumber(data.x), tonumber(data.y), tonumber(data.itemId)
    if not (x and y and id) then return false end
    local w = SF.floorItemById(x, y, z, id)
    if not w then return false end
    local wx, wy = w:getWorldPosX(), w:getWorldPosY()
    if (wx - cx) ^ 2 + (wy - cy) ^ 2 > range * range or not SF.clearLine(cx, cy, wx, wy, z) then return false end
    local item = SF.takeFloorItem(caster, w)
    data.fullType = item:getFullType()
    log("power_pull", { from = "floor", item = data.fullType, ok = true })
end

-- On the caster's client: equip the pulled item once it has arrived (in multiplayer the server's word comes first).
local equipping = {}
function PS.equipPulled(caster, id, delayMs)
    local now = getTimestampMs()
    equipping[#equipping + 1] = { caster = caster, id = id, readyAt = now + (delayMs or 0), untilMs = now + 3000 }
end

function PS.equipTick()
    local now = getTimestampMs()
    for i = #equipping, 1, -1 do
        local e = equipping[i]
        if now >= (e.readyAt or 0) then
            local item = e.caster:getInventory():getItemWithID(e.id)
            if item then
                table.remove(equipping, i)
                e.caster:setPrimaryHandItem(item)
                if item.isTwoHandWeapon and item:isTwoHandWeapon() and e.caster.setSecondaryHandItem then
                    e.caster:setSecondaryHandItem(item)
                end
                if triggerEvent then triggerEvent("OnEquipPrimary", e.caster, item) end
                if PS.isPhotonSword and PS.isPhotonSword(item)
                        and not (PS.isIgnited and PS.isIgnited(item))
                        and not (item.isBroken and item:isBroken())
                        and PS.getCharge and PS.getCharge(item) > 0
                        and PS.hasCrystal and PS.hasCrystal(item)
                        and ISTimedActionQueue and ISPhotonSwordToggle then
                    ISTimedActionQueue.add(ISPhotonSwordToggle:new(e.caster, item, true))
                end
            elseif now > e.untilMs then
                table.remove(equipping, i)
            end
        end
    end
end

registerPower{
    id = PS.PULL_ID, name = "Pull", range = 9, projectile = true, endurance = "PullEndurance",
        cooldown = "PullCooldown",
    moves = { "ps.force_pull" },
    aim = function(character, heavy, point)
        local z = math.floor(character:getZ())
        local target = point and point.target
        if target and pullable(target) then
            return target, {}
        end
        if not point then return false, "UI_PS_Power_Pull_Nothing" end
        local w = PS.floorItemNear(point.x, point.y, z)
        if not w then return false, "UI_PS_Power_Pull_Nothing" end
        return nil, { x = w:getWorldPosX(), y = w:getWorldPosY(), z = z, itemId = w:getItem():getID() }
    end,
    server = function(caster, target, point, data)
        return PS.pullServer(caster, target, data)
    end,
    show = function(caster, target, point, data)
        if not caster then return end
        local tx = (target and target ~= caster) and target:getX() or tonumber(data.x)
        local ty = (target and target ~= caster) and target:getY() or tonumber(data.y)
        local fromHand = target ~= nil and target ~= caster
        if PS.showPull and tx and ty then PS.showPull(caster, tx, ty, not data.failed, data.fullType, fromHand) end
        if data.failed then
            halo(caster, "UI_PS_Power_Pull_Failed", false)
            return
        end
        if target and target ~= caster and data.fullType then
            SF.showDisarm(target, caster, data.fullType)
        end
        PS.playSoundAt(caster, PS.swingSound("Smooth", 120))
        local id = tonumber(data.itemId)
        if id and caster:isLocalPlayer() then
            PS.equipPulled(caster, id, PS.PULL_FLIGHT_MS or 0)
        end
    end,
}

-- Blade Throw -------------------------------------------------------------------------------------------------------

local function thrownWeapon(character)
    local w = character and character:getPrimaryHandItem()
    if not w then return nil end
    if PS.isIgnited then
        return PS.isIgnited(w) and w or nil
    end
    return w:getFullType() and w:getFullType():find("^PhotonSword%.PhotonSword") and w or nil
end
PS.thrownWeapon = thrownWeapon

PS.THROW_STEP = 0.25
PS.THROW_REACH = 0.5 -- tiles from the blade's path to a character's feet that it strikes

-- Where the throw goes, from the caster toward (tx, ty), at most range: the characters it strikes (heavy: up to
-- ThrowPierce, else the first) and where it stops (the last of them, a wall, a solid floor/ceiling, or the end).
-- tz (optional): target floor; defaults to caster's floor (clamped to SF.MAX_FLOOR_REACH floors away).
function PS.throwPath(caster, tx, ty, range, pierce, tz)
    local cx, cy, z0 = caster:getX(), caster:getY(), math.floor(caster:getZ())
    local maxDelta = SF.MAX_FLOOR_REACH or 3
    local z1 = tz ~= nil and math.floor(tz) or z0
    if z1 > z0 + maxDelta then z1 = z0 + maxDelta elseif z1 < z0 - maxDelta then z1 = z0 - maxDelta end
    local dx, dy = tx - cx, ty - cy
    local l = math.sqrt(dx * dx + dy * dy)
    if l < 0.01 then return {}, cx, cy, z0 end
    local ux, uy = dx / l, dy / l
    local hits, struck = {}, {}
    local px, py, pz = cx, cy, z0
    local aimDist = math.max(0.5, math.min(range, l))
    local travelled = 0
    while travelled < range do
        travelled = math.min(travelled + PS.THROW_STEP, range)
        local nx, ny = cx + ux * travelled, cy + uy * travelled
        local nz = z0 == z1 and z0 or math.floor(z0 + 0.5 + (z1 - z0) * math.min(1, travelled / aimDist))
        if not SF.clearLine(px, py, nx, ny, pz, nz) then return hits, px, py, pz end
        px, py, pz = nx, ny, nz
        for _, c in ipairs(SF.charactersInArea(nx, ny, nz, PS.THROW_REACH, { except = caster, players = false,
                sight = false })) do
            if not struck[c] then
                struck[c] = true
                hits[#hits + 1] = c
                if #hits >= pierce then return hits, nx, ny, nz end
            end
        end
    end
    return hits, px, py, pz
end

function PS.throwServer(caster, data)
    local weapon = thrownWeapon(caster)
    if not weapon then return false end
    local tx, ty = tonumber(data.x), tonumber(data.y)
    if not (tx and ty) then return false end
    local tz = tonumber(data.z) or math.floor(caster:getZ())
    local heavy = data.heavy == true
    local pierce = (heavy and PS.power("ThrowPierce") or 1) + SF.getAbilityStat(caster, PS.THROW_ID, "pierce")
    local hits, ex, ey, ez = PS.throwPath(caster, tx, ty, PS.power("ThrowRange"), pierce, tz)
    local scale = PS.power("ThrowDamage") * (heavy and 1.5 or 1)
    for _, c in ipairs(hits) do
        local lo, hi = weapon:getMinDamage(), weapon:getMaxDamage()
        local damage = (lo + (hi - lo) * ZombRandFloat(0, 1)) * scale
        SF.hitNpc(c, caster, weapon, damage)
    end
    data.ex, data.ey, data.ez, data.hits = ex, ey, ez, #hits
    log("power_throw", { weapon = weapon:getFullType(), hits = #hits, heavy = heavy })
    if #hits == 0 then return SF.NO_TARGET end
end

registerPower{
    id = PS.THROW_ID, name = "Throw", range = 9, projectile = true, endurance = "ThrowEndurance",
    cooldown = "ThrowCooldown", moves = { "ps.force_throw" },
    aim = function(character, heavy, point)
        if not thrownWeapon(character) then return false, "UI_PS_Power_Throw_NoBlade" end
        if not point then return false, "UI_PS_Power_NoFacing" end
        local target = point.target
        local x, y = point.x, point.y
        local z = tonumber(point.z) or math.floor(character:getZ())
        if target then
            x, y = target:getX(), target:getY()
            z = target.getZ and math.floor(target:getZ()) or z
        end
        return nil, { x = x, y = y, z = z }
    end,
    server = function(caster, target, point, data)
        return PS.throwServer(caster, data)
    end,
    show = function(caster, target, point, data)
        if not caster then return end
        local weapon = caster:getPrimaryHandItem()
        PS.playSoundAt(caster, PS.swingSound(data.heavy and "Gritty" or "Classic", 90))
        if PS.showThrow and weapon then
            PS.showThrow(caster, weapon, tonumber(data.ex) or caster:getX(), tonumber(data.ey) or caster:getY(),
                tonumber(data.ez) or caster:getZ())
        end
        -- The weapon wears as a hit would, on its owner's client (where the game keeps the inventory).
        if weapon and caster:isLocalPlayer() and (tonumber(data.hits) or 0) > 0 and weapon.getConditionLowerChance then
            local chance = math.max(1, weapon:getConditionLowerChance())
            if ZombRand(chance) == 0 then weapon:setCondition(math.max(0, weapon:getCondition() - 1)) end
        end
    end,
}

-- Grip --------------------------------------------------------------------------------------------------------------

local function grippable(character)
    return character ~= nil and not character:isDead() and not SF.isRealPlayer(character)
end

local function inGripPoint(caster, px, py, extraSlack, pz)
    if not caster or not tonumber(px) or not tonumber(py) then return false end
    local reach = PS.mastery and PS.mastery(caster, "reach") or 1
    local range = PS.power("GripRange") * reach + 1 + (tonumber(extraSlack) or 0)
    local dx, dy = px - caster:getX(), py - caster:getY()
    return dx * dx + dy * dy <= range * range
        and SF.clearLine(caster:getX(), caster:getY(), px, py, math.floor(caster:getZ()), pz)
end

local function inGrip(caster, target, extraSlack)
    if not caster or not target then return false end
    local tz, cz = math.floor(target:getZ()), math.floor(caster:getZ())
    return math.abs(tz - cz) <= (SF.MAX_FLOOR_REACH or 3)
        and inGripPoint(caster, target:getX(), target:getY(), extraSlack, tz)
end
PS.inGrip = inGrip

-- Collects all grippable targets within `radius` of (cx, cy, z) for Heavy Grip AoE, nearest first, up to maxTargets.
function PS.gripTargetsInArea(caster, cx, cy, z, radius, maxTargets, primary)
    local out, seen = {}, {}
    local cap = math.max(1, tonumber(maxTargets) or 6)
    if grippable(primary) then
        out[1] = primary
        seen[primary] = true
    end
    local near = SF.charactersInArea(cx, cy, z, radius,
        { except = caster, players = false, wants = grippable, sight = false })
    table.sort(near, function(a, b)
        local da = (a:getX() - cx) ^ 2 + (a:getY() - cy) ^ 2
        local db = (b:getX() - cx) ^ 2 + (b:getY() - cy) ^ 2
        return da < db
    end)
    for _, c in ipairs(near) do
        if #out >= cap then break end
        if not seen[c] and grippable(c) then
            seen[c] = true
            out[#out + 1] = c
        end
    end
    return out
end

-- Finds a grippable target (NPC or zombie): direct cursor target first, then live cursor lookup (even without
-- RMB aim), then nearest grippable near the aimed point, then nearest grippable in a 65-degree forward cone.
local function findGripTarget(character, point)
    local t = point and point.target
    if grippable(t) and inGrip(character, t) then return t end
    if SF.characterUnderCursor then
        local cur = SF.characterUnderCursor(character, function(c)
            return c ~= character and grippable(c)
        end)
        if grippable(cur) and inGrip(character, cur) then return cur end
    end
    if point and tonumber(point.x) and tonumber(point.y) then
        local near = SF.charactersInArea(point.x, point.y, tonumber(point.z) or character:getZ(), 2.5,
            { except = character, players = false, floors = SF.MAX_FLOOR_REACH or 3, wants = grippable, sight = false })
        for _, c in ipairs(near) do
            if inGrip(character, c) then return c end
        end
    end
    local dir = character.getForwardDirection and character:getForwardDirection()
    if dir then
        local cone = SF.charactersInArea(character:getX(), character:getY(), character:getZ(), PS.power("GripRange"),
            { except = character, players = false, floors = SF.MAX_FLOOR_REACH or 3, wants = grippable,
                cone = { dir:getX(), dir:getY(), 65 } })
        for _, c in ipairs(cone) do
            if inGrip(character, c) then return c end
        end
    end
    return nil
end
PS.findGripTarget = findGripTarget

-- A choke on an NPC, a share of its health (GripNpcDamage percent a second, heavy twice), shown on every client.
PS.CHOKE_EFFECT = "photonsword:grip_choke"
SF.registerEffect(PS.CHOKE_EFFECT, {
    range = 24,
    server = function(caster, target, point, data)
        if not target or not SF.isNpc(target) then return false end
        local ok, result = SF.damageNpc(target, caster, tonumber(data.share) or 0)
        if not ok then return false end
        for k, v in pairs(type(result) == "table" and result or {}) do
            if type(v) == "number" or type(v) == "string" or type(v) == "boolean" then data["d_" .. k] = v end
        end
    end,
    show = function(caster, target, point, data)
        if not target then return end
        local result = {}
        for k, v in pairs(data) do
            local key = type(k) == "string" and k:match("^d_(.+)$")
            if key then result[key] = v end
        end
        SF.showNpcDamage(target, result)
    end,
})

function PS.gripTick(caster, target, data, seconds)
    local list = (data and data.aoeTargets) or (target and { target }) or {}
    local slack = data and data.aoeRadius or 0
    local heavy = data and data.heavy == true
    local lvl = tonumber(data and data.masteryLevel) or (PS.masteryLevel and PS.masteryLevel(caster) or 0)
    -- On Heavy Grip, also pull in any new grippable targets that wander into the singularity radius.
    if heavy and data and data.aoeRadius and data.aoeX and data.aoeY then
        local maxT = PS.gripHeavyMaxTargets and PS.gripHeavyMaxTargets(caster) or 6
        if #list < maxT then
            local seen = {}
            for _, t in ipairs(list) do seen[t] = true end
            local extras = PS.gripTargetsInArea(caster, data.aoeX, data.aoeY, caster:getZ(), data.aoeRadius, maxT, nil)
            for _, e in ipairs(extras) do
                if #list >= maxT then break end
                if not seen[e] and inGrip(caster, e, slack) then
                    seen[e] = true
                    list[#list + 1] = e
                    if e.setVariable then e:setVariable("PSGripped", true) end
                end
            end
        end
    end

    local alive = {}
    for _, t in ipairs(list) do
        if grippable(t) and inGrip(caster, t, slack) then
            SF.applyStatus(t, "frozen", 600, caster)
            alive[#alive + 1] = t
        elseif t and t.setVariable then
            t:setVariable("PSGripped", false)
            SF.clearStatus(t, "frozen")
        end
    end
    if data and data.aoeTargets then
        data.aoeTargets = alive
    end
    if #alive == 0 then
        if heavy and data and data.aoeX and data.aoeY then
            if not inGripPoint(caster, data.aoeX, data.aoeY, slack) then return false end
        else
            return false
        end
    end

    data.choke = (tonumber(data.choke) or 0) + seconds
    if data.choke >= 1 then
        data.choke = data.choke - 1
        local power = PS.castPower(data)
        for _, t in ipairs(alive) do
            if not SF.isMindless(t) then
                local share = PS.power("GripNpcDamage") / 100 * (heavy and 2 or 1) * power
                SF.runEffect(caster, PS.CHOKE_EFFECT, t, { share = share })
            end
        end
    end
end

function PS.gripStop(caster, target, data, why)
    if caster and PS.stopSoundAt then
        PS.stopSoundAt(caster, data and data.gripSoundId, PS.humSound and PS.humSound("Gritty") or nil)
    end
    local list = (data and data.aoeTargets) or (target and { target }) or {}
    local power = PS.castPower(data)
    local throwDist = PS.power("GripThrowTiles") * power
    local heavy = data and data.heavy == true
    local alive = {}
    for _, t in ipairs(list) do
        if t and t.setVariable then t:setVariable("PSGripped", false) end
        if t and not t:isDead() then
            SF.clearStatus(t, "frozen")
            alive[#alive + 1] = t
        end
    end
    if heavy and caster and not caster:isDead() and #alive > 0 then
        local lvl = tonumber(data and data.masteryLevel) or (PS.masteryLevel and PS.masteryLevel(caster) or 0)
        if #alive >= 2 then
            -- Slam all held targets inward toward their shared center in one smooth, violent motion on release.
            local cx, cy = 0, 0
            for _, t in ipairs(alive) do
                cx, cy = cx + t:getX(), cy + t:getY()
            end
            cx, cy = cx / #alive, cy / #alive
            local maxFly = math.max(throwDist, (tonumber(data and data.aoeRadius) or 0) + 1)
            local collideDmg = 0.28 * power * (1 + lvl * 0.18) * math.min(3, #alive - 1)
            local impactShown = false
            for _, t in ipairs(alive) do
                local tx, ty = t:getX(), t:getY()
                local dx, dy = tx - cx, ty - cy
                local dist = math.sqrt(dx * dx + dy * dy)
                local function onCollide(z)
                    if not z or z:isDead() then return end
                    SF.knockDown(z, caster)
                    if z.splatBloodFloor then pcall(z.splatBloodFloor, z) end
                    if SF.isMindless(z) and z.getHealth and z.setHealth then
                        local hp = z:getHealth() or 0
                        if hp <= collideDmg and z.Kill then
                            pcall(SF.killCharacter, caster, z) -- counted as the caster's kill
                        else
                            pcall(z.setHealth, z, math.max(0.01, hp - collideDmg))
                            pcall(SF.creditHit, caster, z, false)
                        end
                    end
                    if not impactShown then
                        impactShown = true
                        if PS.playSoundAt then PS.playSoundAt(z, "ZombieThumpGeneric") end
                        if PS.showGripCollide then PS.showGripCollide(cx, cy, caster:getZ(), data and data.aoeRadius) end
                    end
                end
                if dist > 0.12 then
                    -- High-speed inward slam straight into (cx, cy); collision damage runs on arrival.
                    if not SF.push(t, tx + dx, ty + dy, math.min(dist, maxFly), 28, onCollide) then
                        onCollide(t)
                    end
                else
                    onCollide(t)
                end
                if PS.showGripRelease then PS.showGripRelease(t, false) end
            end
        else
            local t = alive[1]
            SF.pushDown(t, caster:getX(), caster:getY(), throwDist, caster)
            if SF.isMindless(t) and t.getHealth and t.setHealth then
                local slamDmg = 0.22 * power * (1 + lvl * 0.15)
                local hp = t:getHealth() or 0
                if hp <= slamDmg and t.Kill then
                    pcall(SF.killCharacter, caster, t) -- counted as the caster's kill
                else
                    pcall(t.setHealth, t, math.max(0.01, hp - slamDmg))
                    pcall(SF.creditHit, caster, t, false)
                end
            end
            if PS.showGripRelease then PS.showGripRelease(t, true) end
        end
    end
    log("power_grip_released", { why = why, heavy = heavy, targets = #list })
end

SF.registerChannel(PS.GRIP_ID, {
    maxSeconds = function() return PS.power("GripSeconds") end,
    endurancePerSecond = function(_, data) return PS.power("GripEndurancePerSecond") * (data.heavy and 1.5 or 1) end,
    tick = function(caster, target, data, seconds) return PS.gripTick(caster, target, data, seconds) end,
    stop = function(caster, target, data, why) return PS.gripStop(caster, target, data, why) end,
})

registerPower{
    id = PS.GRIP_ID, name = "Grip", range = 24, projectile = true, endurance = "GripEndurance",
        cooldown = "GripCooldown",
    moves = { "ps.force_grip" }, channelId = PS.GRIP_ID,
    aim = function(character, heavy, point)
        if heavy and point and tonumber(point.x) and tonumber(point.y) then
            if not inGripPoint(character, point.x, point.y, 0) then
                return false, "UI_SF_Ability_TooFar"
            end
            local radius = PS.gripHeavyRadius and PS.gripHeavyRadius(character) or 2.0
            local maxT = PS.gripHeavyMaxTargets and PS.gripHeavyMaxTargets(character) or 6
            local found = PS.gripTargetsInArea(character, point.x, point.y, character:getZ(), radius, maxT, nil)
            return found[1], { aoeX = point.x, aoeY = point.y }
        end
        local target = findGripTarget(character, point)
        if target then
            return target, {}
        end
        return false, "UI_PS_Power_Grip_Nothing"
    end,
    server = function(caster, target, point, data)
        local heavy = data.heavy == true
        local radius = heavy and (PS.gripHeavyRadius and PS.gripHeavyRadius(caster) or 2.0) or 0
        if heavy then
            local ax = tonumber(data.aoeX) or (point and tonumber(point.x)) or (target and target:getX())
            local ay = tonumber(data.aoeY) or (point and tonumber(point.y)) or (target and target:getY())
            if not ax or not ay or not inGripPoint(caster, ax, ay, radius) then return false end
            local maxT = PS.gripHeavyMaxTargets and PS.gripHeavyMaxTargets(caster) or 6
            local aoe = PS.gripTargetsInArea(caster, ax, ay, caster:getZ(), radius, maxT, grippable(target) and target or nil)
            data.aoeTargets = aoe
            data.aoeX, data.aoeY, data.aoeRadius = ax, ay, radius
            for _, t in ipairs(aoe) do
                SF.applyStatus(t, "frozen", 600, caster)
                if t.setVariable then t:setVariable("PSGripped", true) end
            end
            SF.startChannel(caster, PS.GRIP_ID, target, data)
            log("power_grip", { npc = target and (SF.npcKind(target) or "zombie") or "area", heavy = true,
                targets = #aoe, radius = radius, mastery = data.masteryLevel or 0 })
        else
            if not grippable(target) or not inGrip(caster, target, 0) then return false end
            SF.applyStatus(target, "frozen", 600, caster)
            if target.setVariable then target:setVariable("PSGripped", true) end
            SF.startChannel(caster, PS.GRIP_ID, target, data)
            log("power_grip", { npc = SF.npcKind(target) or "zombie", heavy = false, targets = 1 })
        end
    end,
    show = function(caster, target, point, data)
        local targets = (data and data.aoeTargets) or (target and { target }) or {}
        for _, t in ipairs(targets) do
            if t and t.setVariable then t:setVariable("PSGripped", true) end
        end
        if caster and caster:isLocalPlayer() then SF.followChannel(caster, PS.GRIP_ID, target, data) end
        local soundName = PS.humSound and PS.humSound("Gritty") or nil
        local soundId = (caster and soundName) and PS.playSoundAt(caster, soundName) or nil
        if data then data.gripSoundId = soundId end
        if caster and (target or (data and data.heavy == true)) and PS.showGrip then
            PS.showGrip(caster, target, data.heavy == true, data.aoeTargets, data.aoeX, data.aoeY, data.aoeRadius,
                soundId, soundName)
        end
    end,
}

-- Meditate ----------------------------------------------------------------------------------------------------------

PS.MEDITATE_LEARN = "PS_Power_Meditate"
PS.MEDITATE_PROGRESSION = {
    { learn = "PS_Power_Push",  nameKey = "UI_PS_Power_Push" },
    { learn = "PS_Power_Pull",  nameKey = "UI_PS_Power_Pull" },
    { learn = "PS_Power_Throw", nameKey = "UI_PS_Power_Throw" },
}
PS.MEDITATE_PROGRESS_SECONDS = 20 -- focused meditation seconds needed per starter power
PS.MEDITATE_PROGRESS_HOURS = 24   -- minimum in-game hours (1 day) between natural unlocks

-- First ignition of a photon sword auto-teaches Meditate so the player can unlock Push, Pull, and Blade Throw
-- naturally.
function PS.onFirstIgnite(character)
    if not character or not character.learnRecipe then return false end
    if SF.isNpc and SF.isNpc(character) then return false end
    if character.isRecipeKnown and character:isRecipeKnown(PS.MEDITATE_LEARN) then return false end
    character:learnRecipe(PS.MEDITATE_LEARN)
    halo(character, "UI_PS_Progress_MeditateLearned", true)
    log("progress_meditate_learned", {})
    return true
end

function PS.nextMeditatePower(character)
    if not character then return nil end
    for _, entry in ipairs(PS.MEDITATE_PROGRESSION) do
        if not (character.isRecipeKnown and character:isRecipeKnown(entry.learn)) then
            return entry
        end
    end
    return nil
end

function PS.meditateProgressTick(caster, seconds)
    if not caster or not caster.learnRecipe or not caster.getModData then return nil end
    if SF.isNpc and SF.isNpc(caster) then return nil end
    local nextPower = PS.nextMeditatePower(caster)
    if not nextPower then return nil end
    local md = caster:getModData()
    local prog = type(md.PS_MeditateProgress) == "table" and md.PS_MeditateProgress or nil
    if not prog then
        prog = { seconds = 0, lastUnlockHours = nil }
        md.PS_MeditateProgress = prog
    end
    local gt = getGameTime and getGameTime() or nil
    local nowHours = (gt and gt.getWorldAgeHours and tonumber(gt:getWorldAgeHours())) or 0
    if prog.lastUnlockHours ~= nil and (nowHours - prog.lastUnlockHours) < PS.MEDITATE_PROGRESS_HOURS then
        return nil
    end
    prog.seconds = (tonumber(prog.seconds) or 0) + (tonumber(seconds) or 0)
    if prog.seconds >= PS.MEDITATE_PROGRESS_SECONDS then
        prog.seconds = 0
        prog.lastUnlockHours = nowHours
        caster:learnRecipe(nextPower.learn)
        if caster.isLocalPlayer and caster:isLocalPlayer() and HaloTextHelper and getText then
            HaloTextHelper.addGoodText(caster, getText("UI_PS_Progress_PowerLearned", getText(nextPower.nameKey)))
        end
        log("progress_power_learned", { power = nextPower.learn, hours = string.format("%.1f", nowHours) })
        return nextPower.learn
    end
    return nil
end

-- A zombie (or a fighting NPC) near enough and in sight to break a meditation.
function PS.meditationDisturbed(caster)
    local near = SF.charactersInArea(caster:getX(), caster:getY(), caster:getZ(), PS.power("MeditateDisturbRadius"),
        { except = caster, players = false, max = 1,
            wants = function(c) return SF.isMindless(c) or (SF.npcInCombat and SF.npcInCombat(c) == true) end })
    return near[1] ~= nil
end

-- Eases each stat by share of its whole range (MeditateCalmPerSecond percent a second),
-- and advances natural starter-power progression (Push -> Pull -> Blade Throw).
function PS.meditateTick(caster, seconds, data)
    if PS.meditationDisturbed(caster) then
        halo(caster, "UI_PS_Power_Meditate_Disturbed", false)
        return false
    end
    local stats = caster:getStats()
    local share = PS.power("MeditateCalmPerSecond") / 100 * seconds * PS.castPower(data)
    for _, stat in ipairs({ CharacterStat.STRESS, CharacterStat.PANIC, CharacterStat.UNHAPPINESS }) do
        local span = stat.getMaximumValue and (stat:getMaximumValue() - stat:getMinimumValue()) or 100
        stats:remove(stat, span * share)
    end
    PS.meditateProgressTick(caster, seconds)
end

PS.MEDITATE_WORTH_SECONDS = 5 -- of meditating, before it gives its progression: not for sitting down and up again

SF.registerChannel(PS.MEDITATE_ID, {
    tick = function(caster, target, data, seconds)
        data._sat = (data._sat or 0) + seconds
        if data._sat >= PS.MEDITATE_WORTH_SECONDS and data._worked then data._worked() end
    end,
    maxSeconds = function() return PS.power("MeditateSeconds") end,
    endurancePerSecond = function() return -PS.power("MeditateEndurancePerSecond") end,
    clientTick = function(caster, target, data, seconds) return PS.meditateTick(caster, seconds, data) end,
})

registerPower{
    id = PS.MEDITATE_ID, name = "Meditate", range = 1, endurance = "MeditateEndurance", cooldown = "MeditateCooldown",
    moves = { "ps.force_meditate" }, channelId = PS.MEDITATE_ID,
    aim = function(character)
        if PS.meditationDisturbed(character) then return false, "UI_PS_Power_Meditate_Disturbed" end
        return character, {}
    end,
    server = function(caster, target, point, data)
        SF.startChannel(caster, PS.MEDITATE_ID, nil, { heavy = data.heavy, power = data.power,
            _worked = SF.awardOnce(caster, PS.MEDITATE_ID) })
        return SF.NO_TARGET -- until it has gone on a while
    end,
    show = function(caster, target, point, data)
        if caster and caster:isLocalPlayer() then
            SF.followChannel(caster, PS.MEDITATE_ID, nil, data)
            halo(caster, "UI_PS_Power_Meditate_Begin", true)
        end
        if caster and PS.showMeditate then PS.showMeditate(caster) end
    end,
}

if SF.registerItemAbilitySlots and SF.ACTIVE_ABILITY_TARGET then
    SF.registerItemAbilitySlots("ps_active_ability", function(item)
        return item == SF.ACTIVE_ABILITY_TARGET and 1 or 0
    end)
end

if Events and Events.OnTick then
    Events.OnTick.Add(function()
        if #equipping > 0 then PS.equipTick() end
    end)
end

return PS
