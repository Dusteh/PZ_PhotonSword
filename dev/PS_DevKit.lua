-- Development kit for testing the photon sword. Not part of the mod: deploy.sh copies it into the
-- deployed copy (media/lua/server/PhotonSword/) unless run with --release, and the Workshop folder
-- never contains it.
-- Manual-only: call PSDevKit.give(getPlayer()) from the debug Lua console to hand out the kit
-- PSDevKit.spawnCairn(dx, dy) places a Meditation Cairn, PSDevKit.ritualKit() gives what its rites take.
-- (a charged, ignited photon sword in both hands, spare batteries and crystals, and Long Blade at KIT.longBlade).
-- Nothing is handed out automatically on spawn or game join.

if isClient() then return end

require "PhotonSword/PS_Core"
local PS = PhotonSword

local KIT = {
    version = 2,
    color = "Blue",    -- the hilt's crystal (PS.BLADE_COLORS)
    crystals = { "Green", "Red" },    -- spare crystals to try other colors
    batteries = 2,
    longBlade = 10,    -- Long Blade skill, 0-10 (deflect and soak chances; 10 allows a whole blast blocked)
}

PSDevKit = PSDevKit or {}

function PSDevKit.give(player)
    local inv = player:getInventory()
    if player.setPerkLevelDebug then player:setPerkLevelDebug(Perks.LongBlade, KIT.longBlade) end

    local hilt = inv:AddItem(PS.HILT_TYPE)
    PS.setCharge(hilt, 1)
    PS.fitCrystal(hilt, KIT.color)
    player:setPrimaryHandItem(hilt)
    player:setSecondaryHandItem(hilt)
    PS.swap(player, hilt, true)
    for _ = 1, KIT.batteries do inv:AddItem(PS.BATTERY_TYPE) end
    for _, color in ipairs(KIT.crystals) do inv:AddItem(PS.crystalType(color)) end

    player:getModData().PS_devKit = KIT.version
    print("PhotonSword dev kit given to " .. player:getUsername() .. ": an ignited sword, Long Blade "
        .. KIT.longBlade .. "; aim to guard against gunfire")
end

-- Auto-give on OnCreatePlayer intentionally disabled; call PSDevKit.give(getPlayer()) manually.

-- Photon powers (PS_Powers.lua, PS_PowersMore.lua):
--   PSDevKit.holos()              one holo of each power (read them to learn)
--   PSDevKit.learnPowers(known)   learns (or with false forgets) every power at once, as reading its holo does
--   PSDevKit.spawnNpc()           a neutral A-Life NPC 3 tiles east (needs Project A-Life; Style Framework's dev kit),
--                                 for Suggestion, Drain, Fear and Grip on an NPC
--   PSDevKit.setup()              ready to try the powers by hand: every power learned, health down 20 (Drain), an
--                                 NPC spawned if none is within 8 tiles
-- Everything at once, with Awakened's spells: SFDevKit.testAll().
require "PhotonSword/PS_Powers"
require "PhotonSword/PS_PowersMore"

function PSDevKit.holos(player)
    player = player or getPlayer()
    for _, power in ipairs(PS.POWERS) do player:getInventory():AddItem(power.holo) end
    print("[PSDevKit] a holo of each power: read them to learn the powers")
end

function PSDevKit.setPowerKnown(player, learn, known)
    if known then
        if player:isRecipeKnown(learn) then return true end
        if type(player.learnRecipe) == "function" and pcall(player.learnRecipe, player, learn)
            and player:isRecipeKnown(learn) then
            return true
        end
        pcall(function() player:getKnownRecipes():add(learn) end)
        return player:isRecipeKnown(learn) == true
    end
    pcall(function() player:getKnownRecipes():remove(learn) end)
    return not player:isRecipeKnown(learn)
end

function PSDevKit.learnPowers(known, player)
    player = player or getPlayer()
    if known == nil then known = true end
    for _, power in ipairs(PS.POWERS) do
        print("[PSDevKit] " .. power.id .. " " .. (PSDevKit.setPowerKnown(player, power.learn, known) and (known
            and "known" or "forgotten")
            or "NOT changed"))
    end
end

function PSDevKit.spawnNpc()
    if not (SFDevKit and SFDevKit.spawnNpc) then return nil, "Style Framework's dev kit isn't loaded" end
    return SFDevKit.spawnNpc()
end

-- Overall health down by `amount`, never below FLOOR. The game's overall health is 100 less the damage on every body
-- part added up, so taking `amount` from each of the 17 parts takes 17 times that from the total (20 each killed the
-- player). Parts take a point at a time in turn, the total worked out after each, until it's low enough.
PSDevKit.HEALTH_FLOOR = 40

function PSDevKit.loseHealth(player, amount)
    local body = player:getBodyDamage()
    local parts = body:getBodyParts()
    body:calculateOverallHealth()
    local target = math.max(PSDevKit.HEALTH_FLOOR, body:getOverallBodyHealth() - amount)
    local i = 0
    for _ = 1, 2000 do
        if body:getOverallBodyHealth() <= target then break end
        local part = parts:get(i % parts:size())
        if part:getHealth() > 50 then
            part:SetHealth(part:getHealth() - 1)
            body:calculateOverallHealth()
        end
        i = i + 1
    end
    return body:getOverallBodyHealth()
end

function PSDevKit.setup(player)
    player = player or getPlayer()
    PSDevKit.learnPowers(true, player)
    PSDevKit.loseHealth(player, 20)
    print("[PSDevKit] health down 20: Drain an NPC to get it back")
    if SFDevKit and SFDevKit.nearestNpc and not SFDevKit.nearestNpc(player, 8) then
        local r, why = PSDevKit.spawnNpc()
        if not r then print("[PSDevKit] no NPC spawned (" .. tostring(why)
            .. "): Suggestion, Drain and Fear need one") end
    end
    print("[PSDevKit] ready: every power learned (slot them on the Abilities tab)")
end

function PSDevKit.spawnSurvivorZombie(dx, dy)
    local p = getPlayer()
    if not p then return nil end
    local outfits = PhotonSword.SURVIVOR_OUTFITS or { "Survivalist" }
    local outfit = outfits[ZombRand(#outfits) + 1]
    local list = addZombiesInOutfit(math.floor(p:getX()) + (dx or 2), math.floor(p:getY()) + (dy or 0),
        math.floor(p:getZ()), 1, outfit, nil)
    local z = list and list:size() > 0 and list:get(0) or nil
    if not z then return nil end
    PhotonSword.markSurvivorZombie(z)
    print("[PSDevKit] spawned " .. outfit .. " zombie (kill it to loot vanilla gear + 1-3 holos & crafting parts)")
    return z
end

local function findRooms(roomName)
    local out, seen = {}, {}
    local mg = getWorld and getWorld() and getWorld():getMetaGrid()
    if not mg then return out end
    local function scanRoom(r)
        if not r or not r.getName or r:getName() ~= roomName then return end
        local x = r.getX and r:getX() or 0
        local y = r.getY and r:getY() or 0
        local z = r.getZ and r:getZ() or -1
        local x2 = r.getX2 and r:getX2() or (x + 6)
        local y2 = r.getY2 and r:getY2() or (y + 6)
        local key = x .. "," .. y .. "," .. z
        if not seen[key] then
            seen[key] = true
            out[#out + 1] = { x = x, y = y, z = z, x2 = x2, y2 = y2 }
        end
    end
    local function scanBuilding(b)
        if not b or not b.getRooms then return end
        local rooms = b:getRooms()
        if not rooms then return end
        for j = 0, rooms:size() - 1 do scanRoom(rooms:get(j)) end
    end
    local okB, bldgs = pcall(function() return mg.Buildings or (mg.getBuildings and mg:getBuildings()) end)
    if okB and bldgs and bldgs.size then
        for i = 0, bldgs:size() - 1 do scanBuilding(bldgs:get(i)) end
    end
    if #out == 0 and mg.getMinX and mg.getMaxX and mg.getMinY and mg.getMaxY and mg.getCellData then
        for cx = mg:getMinX(), mg:getMaxX() do
            for cy = mg:getMinY(), mg:getMaxY() do
                local cell = mg:getCellData(cx, cy)
                local cb = cell and cell.buildings
                if cb and cb.size then
                    for i = 0, cb:size() - 1 do scanBuilding(cb:get(i)) end
                end
            end
        end
    end
    local p = getPlayer and getPlayer()
    if p then
        local px, py = p:getX(), p:getY()
        for _, r in ipairs(out) do
            r.dist = math.floor(math.sqrt((r.x - px) ^ 2 + (r.y - py) ^ 2))
        end
        table.sort(out, function(a, b) return a.dist < b.dist end)
    end
    return out
end

function PSDevKit.findBasements()
    local roomName = PhotonSword.BASEMENT_ROOM or "photonsword_monastic"
    local list = findRooms(roomName)
    if #list == 0 then
        print("[PSDevKit] no " .. roomName
            .. " basements found in this save (start a new save or delete map_basements.bin)")
        return list
    end
    print("[PSDevKit] found " .. #list .. " " .. roomName .. " basement(s); showing nearest:")
    for i = 1, math.min(#list, 10) do
        local r = list[i]
        print(string.format("[PSDevKit]   #%d: (%d, %d, z=%d) dist=%s", i, r.x, r.y, r.z, tostring(r.dist or "?")))
    end
    print("[PSDevKit] run PSDevKit.tpBasement(1) to teleport inside, or PSDevKit.tpBasement(1, true) for ground floor above it") -- luacheck: ignore 631
    return list
end

function PSDevKit.tpBasement(index, above)
    local p = getPlayer()
    if not p then return false end
    local list = PSDevKit.findBasements()
    local target = list[index or 1]
    if not target then return false end
    local tx = target.x + 2.5
    local ty = target.y + 2.5
    local tz = above and 0 or target.z
    if p.teleportTo then
        p:teleportTo(tx, ty, tz)
    else
        p:setX(tx); p:setY(ty); p:setZ(tz)
        if p.setLx then p:setLx(tx); p:setLy(ty); p:setLz(tz) end
    end
    print(string.format("[PSDevKit] teleported to monastic basement #%d at (%d, %d, z=%d)", index or 1, math.floor(tx),
        math.floor(ty), tz))
    return true
end

function PSDevKit.spawnShrine(dx, dy)
    local p = getPlayer()
    if not p then return false end
    local cell = getCell()
    local x = math.floor(p:getX()) + (dx or 1)
    local y = math.floor(p:getY()) + (dy or 0)
    local z = math.floor(p:getZ())
    local sq0 = cell:getGridSquare(x, y, z)
    local sq1 = cell:getGridSquare(x + 1, y, z)
    if not (sq0 and sq1) then return false end
    local o0 = IsoObject.new(cell, sq0, "ps_shrine_01_0")
    local o1 = IsoObject.new(cell, sq1, "ps_shrine_01_1")
    sq0:AddTileObject(o0)
    sq1:AddTileObject(o1)
    print(string.format("[PSDevKit] placed 1x2 Monastic Shrine at (%d,%d)-(%d,%d): right-click or press E to use", x,
        y, x + 1, y))
    return true
end

-- A Meditation Cairn dx, dy tiles off (default 2 east), as if built, and what its rites take: candles, a battery,
-- stones and a Photon crystal. Returns the cairn.
function PSDevKit.spawnCairn(dx, dy)
    require "PhotonSword/PS_Rituals"
    local SFR = require "StyleFramework/SF_Rituals"
    local p = getPlayer()
    if not p then return nil end
    local cell = getCell()
    local sq = cell:getGridSquare(math.floor(p:getX()) + (dx or 2), math.floor(p:getY()) + (dy or 0),
        math.floor(p:getZ()))
    if not sq then return nil end
    local cairn = IsoObject.new(cell, sq, PS.CAIRN_PREFIX .. "0")
    sq:AddTileObject(cairn)
    SFR.markRitualSite(cairn, PS.CAIRN_SITE)
    print(string.format("[PSDevKit] placed a Meditation Cairn at (%d,%d): stand beside it, press E", sq:getX(),
        sq:getY()))
    return cairn
end

function PSDevKit.ritualKit()
    local inv = getPlayer():getInventory()
    local given = {}
    for fullType, count in pairs({ ["Base.Candle"] = 8, ["Base.Battery"] = 2, ["Base.Stone2"] = 4,
        ["ArtifactParts.PhotonCrystal_Cyan"] = 2 }) do
        for _ = 1, count do
            local item = inv:AddItem(fullType)
            if item then given[#given + 1] = item end
        end
    end
    print("[PSDevKit] " .. #given .. " offerings in your inventory")
    return given
end

-- testAll (Style Framework's dev kit) runs every PSTest suite, then this setup.
SFDevRuns = SFDevRuns or {}
SFDevRuns["Photon Sword"] = {
    order = 20,
    start = function() PSTest.run(nil, "duel:") end, -- the A-Life duels on their own: PSTest.run("duel")
    busy = function() return PSTest.busy() end,
    counts = function() return PSTest.lastCounts end,
    after = function() PSDevKit.setup() end,
}
