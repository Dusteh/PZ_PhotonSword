-- Dedicated loot tables for Photon Sword's Monastic Chamber basement (room "photonsword_monastic").
-- Runs on the server / single-player; PS_Distributions.lua's OnFillContainer hook still applies HoloSpawnChance
-- and fits crystals to spawned hilts at CrystalSpawnChance.
if isClient and isClient() then return end

require "Items/SuburbsDistributions"
require "PhotonSword/PS_Core"
require "PhotonSword/PS_Powers"
require "PhotonSword/PS_PowersMore"
require "PhotonSword/PS_Basements"
local AP = require "ArtifactParts/AP_Distributions"

local PS = PhotonSword

local function buildShelfItems()
    local items = {
        "Base.Battery", 18,
        "Base.Book", 15,
        "Base.Notebook", 12,
        "Base.Candle", 12,
        "Base.Matches", 8,
    }
    for _, power in ipairs(PS.POWERS or {}) do
        if power.holo then
            items[#items + 1] = power.holo
            items[#items + 1] = 8
        end
    end
    return items
end

local function buildCrateItems()
    -- Monastic crates stock crystals, holos, and hilt crafting components (never complete hilts/blades).
    local items = {
        "Base.Battery", 22,
        "Base.ElectronicsScrap", 18,
        "Base.Amplifier", 14,
        "Base.MetalPipe", 10,
        "Base.ElectricWire", 12,
        "Base.Candle", 10,
    }
    for _, color in ipairs(PS.BLADE_COLORS or {}) do
        AP.placeLoot(items, PS.crystalType(color), 4)
    end
    for _, crystal in ipairs(AP.getCrystals()) do
        if crystal.effect then
            AP.placeLoot(items, crystal.fullType, 2)
        end
    end
    for fullType in pairs(AP.PART_LOOT) do
        AP.placeLoot(items, fullType, 2)
    end
    for _, power in ipairs(PS.POWERS or {}) do
        if power.holo then
            items[#items + 1] = power.holo
            items[#items + 1] = 4
        end
    end
    return items
end

if SuburbsDistributions then
    local shelfDist = { rolls = 4, items = buildShelfItems() }
    local crateDist = { rolls = 3, items = buildCrateItems() }
    SuburbsDistributions[PS.BASEMENT_ROOM] = {
        shelves = shelfDist,
        crate = crateDist,
        locker = crateDist,
        all = crateDist,
    }
    print("[PhotonSword] basement_distributions_registered room=" .. PS.BASEMENT_ROOM)
end

return PS
