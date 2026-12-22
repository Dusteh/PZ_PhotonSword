require "Items/ProceduralDistributions"
require "PhotonSword/PS_Core"
require "PhotonSword/PS_Powers"
require "PhotonSword/PS_PowersMore"

-- Rare hilt and holo spawns (loose crystals are Artifact Parts' own loot, AP_Distributions.lua). Hilts spawn without a battery, so the player has to power them,
-- and hold a crystal of a random color only at the Crystal Spawn Chance sandbox option.

local PS = PhotonSword

PS.HILT_LOOT = {
    -- Ultra-rare ("legendary") container finds; primary paths are crafting a hilt or taking one from a survivor/NPC
    -- corpse. Only lists some room uses (the in-game test "hilt loot" checks).
    PawnShopKnives = 0.02,
    PawnShopCases = 0.01,
    PawnShopGunsSpecial = 0.02,
    -- High-tech places: laboratories, the radio factory, army electronics, university science stores, electronics stores
    TestingLab = 0.05,
    UniversityStorageScience = 0.03,
    ArmyStorageElectronics = 0.03,
    RadioFactoryComponents = 0.02,
    ElectronicStoreCases = 0.01,
    ElectronicStoreComputers = 0.01,
}

-- Weight for each holo (PS_Powers.lua: each teaches a power). Holo Spawn Chance (percent) thins them further.
local HOLO_SPAWNS = {
    MedievalWeaponsJapan = 0.6,
    Antiques = 0.2,
    PawnShopCases = 0.25,
    PawnShopTools = 0.1,
    -- Electronics stores
    ElectronicStoreMisc = 1.2,
    ElectronicStoreComputers = 1.0,
    ElectronicStoreHAMRadio = 0.8,
    ElectronicStoreCases = 0.8,
    ElectronicStoreMusic = 0.6,
    -- Bookstores
    BookstoreFantasySciFi = 1.5,
    BookstoreOccult = 1.2,
    BookstoreNewAge = 1.0,
    BookstoreBooks = 0.4,
    BookstoreMisc = 0.5,
    -- Video stores
    MovieRentalShelves = 1.2,
    -- RPG / Gaming / Comic stores
    ComicStoreShelfSciFi = 2.0,
    ComicStoreShelfFantasy = 1.8,
    ComicStoreShelfGames = 1.8,
    ComicStoreDisplayBooks = 1.5,
    ComicStoreDisplayDice = 1.2,
    ComicStoreCounter = 0.8,
    CrateRandomJunk = 0.01,
}

-- Target store rooms that guarantee at least MIN_SITE_HOLOS per building (when HoloSpawnChance > 0).
local MIN_SITE_HOLOS = 2
local SITE_ROOMS = {
    bookstore = true,
    electronicstore = true,
    electronicsstorage = true,
    movierental = true,
    videostore = true,
    comicstore = true,
    comicstorage = true,
    gamestore = true,
    hobbystore = true,
    rpgstore = true,
}
local SITE_CONTAINERS = {
    shelves = true, counter = true, displaycase = true, metal_shelves = true,
    crate = true, filingcabinet = true, desk = true, locker = true,
}
local SITE_MODDATA_KEY = "PhotonSword.SiteHolos"
local siteFallback = {}

local function siteStore()
    if ModData and ModData.getOrCreate then
        local d = ModData.getOrCreate(SITE_MODDATA_KEY)
        if type(d) == "table" then return d end
    end
    return siteFallback
end

local function buildingKeyFor(container, roomName)
    local parent = container and container.getParent and container:getParent() or nil
    local sq = parent and parent.getSquare and parent:getSquare() or nil
    local b = sq and sq.getBuilding and sq:getBuilding() or nil
    if b and b.getID then
        return "b:" .. tostring(b:getID())
    end
    local def = b and b.getDef and b:getDef() or nil
    if def and def.getX and def.getY then
        return "d:" .. tostring(def:getX()) .. "," .. tostring(def:getY())
    end
    if sq and sq.getX and sq.getY then
        return "r:" .. tostring(roomName) .. ":" .. tostring(math.floor(sq:getX() / 20)) .. ","
            .. tostring(math.floor(sq:getY() / 20))
    end
    return nil
end

local function addSpawn(listName, itemType, weight)
    local list = ProceduralDistributions.list[listName]
    if list and list.items then
        table.insert(list.items, itemType)
        table.insert(list.items, weight)
    else
        print("[PhotonSword] Missing ProceduralDistributions list: " .. listName)
    end
end

local function addSpawns()
    for listName, weight in pairs(PS.HILT_LOOT) do
        addSpawn(listName, PS.HILT_TYPE, weight)
    end
    for listName, weight in pairs(HOLO_SPAWNS) do
        for _, power in ipairs(PS.POWERS) do
            addSpawn(listName, power.holo, weight)
        end
    end
end

-- Hilts come out of the loot table empty; each one found in a freshly filled container gets a
-- crystal at the sandbox chance. Runs where loot is made: the server, or the single-player game.
local holoSet = {}
for _, power in ipairs(PS.POWERS) do
    holoSet[power.holo] = true
end

function PS.ensureSiteHolos(roomName, containerType, container)
    local rn = type(roomName) == "string" and roomName:lower() or ""
    if not SITE_ROOMS[rn] then return 0 end
    local ct = type(containerType) == "string" and containerType:lower() or ""
    if ct ~= "" and not SITE_CONTAINERS[ct] then return 0 end
    local keep = PS.power("HoloSpawnChance")
    if keep <= 0 or #PS.POWERS == 0 then return 0 end

    local bKey = buildingKeyFor(container, rn)
    if not bKey then return 0 end
    local store = siteStore()
    local rec = store[bKey]
    if type(rec) ~= "table" then
        rec = { count = 0, types = {} }
        store[bKey] = rec
    end

    -- Count holos already placed in this container by procedural rolls.
    local items = container:getItems()
    local existingInContainer = 0
    for i = 0, items:size() - 1 do
        local ft = items:get(i):getFullType()
        if holoSet[ft] then
            existingInContainer = existingInContainer + 1
            rec.types[ft] = true
        end
    end
    rec.count = rec.count + existingInContainer
    if rec.count >= MIN_SITE_HOLOS or existingInContainer > 0 then
        return existingInContainer
    end

    -- Seed 1 distinct holo into this container toward the per-site minimum.
    local pool = {}
    for _, power in ipairs(PS.POWERS) do
        if not rec.types[power.holo] then pool[#pool + 1] = power.holo end
    end
    if #pool == 0 then
        for _, power in ipairs(PS.POWERS) do pool[#pool + 1] = power.holo end
    end
    local pick = pool[ZombRand(#pool) + 1]
    if pick and container.AddItem then
        container:AddItem(pick)
        rec.types[pick] = true
        rec.count = rec.count + 1
        return 1
    end
    return 0
end

local function onFillContainer(roomName, containerType, container)
    -- The event can pass things that aren't ItemContainers (e.g. a zombie body), which
    -- getAllTypeRecurse throws on.
    if not (container and instanceof(container, "ItemContainer")) then return end
    local keep = PS.power("HoloSpawnChance")
    if keep < 100 then
        local items = container:getItems()
        for i = items:size() - 1, 0, -1 do
            local item = items:get(i)
            if holoSet[item:getFullType()] and ZombRand(100) >= keep then
                container:Remove(item)
            end
        end
    end
    PS.ensureSiteHolos(roomName, containerType, container)
    local hilts = container:getAllTypeRecurse(PS.HILT_TYPE)
    if hilts:isEmpty() then return end
    local chance = PS.getCrystalSpawnChance()
    for i = 0, hilts:size() - 1 do
        local hilt = hilts:get(i)
        if not PS.hasCrystal(hilt) and ZombRand(100) < chance then
            PS.fitCrystal(hilt, PS.BLADE_COLORS[ZombRand(#PS.BLADE_COLORS) + 1])
        end
    end
end

Events.OnPreDistributionMerge.Add(addSpawns)
Events.OnFillContainer.Add(onFillContainer)
