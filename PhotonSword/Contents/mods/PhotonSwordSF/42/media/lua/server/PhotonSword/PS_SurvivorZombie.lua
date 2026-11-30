-- Former Photon Sword Survivor zombies: a rare chance when a zombie dies (server / single player) that it was
-- a former Photon Sword survivor carrying a pack with 1-3 distinct holos, random crafting parts for building a
-- hilt (recipes_photonsword.txt), and an occasional photon crystal.
-- Prepared for multiplayer (server-authoritative OnZombieDead) but untested in real multiplayer.
if isClient and isClient() then return end

require "PhotonSword/PS_Core"
require "PhotonSword/PS_Powers"
require "PhotonSword/PS_PowersMore"

local PS = PhotonSword

PS.SURVIVOR_OUTFITS = {
    "Survivalist",
    "Survivalist02",
    "Survivalist03",
    "Survivalist04",
    "Survivalist05",
}

PS.SURVIVOR_BAGS = {
    "Base.Bag_BigHikingBag",
    "Base.Bag_DuffelBag",
    "Base.Bag_NormalHikingBag",
    "Base.Bag_ALICEpack",
}

function PS.isSurvivalistZombie(zombie)
    if not zombie or not zombie.getOutfitName then return false end
    local outfit = zombie:getOutfitName()
    return type(outfit) == "string" and outfit:find("^Survivalist") ~= nil
end

-- Crafting parts from recipes_photonsword.txt (MakePhotonSwordHilt) + battery to power the hilt.
PS.SURVIVOR_CRAFT_PARTS = {
    "Base.MetalPipe",
    "Base.Amplifier",
    "Base.ElectronicsScrap",
    "Base.ElectricWire",
    "Base.Screws",
    "Base.DuctTape",
    "Base.HandTorch",
    "Base.Battery",
}

PS.SURVIVOR_MIN_PARTS = 2
PS.SURVIVOR_MAX_PARTS = 5
PS.SURVIVOR_CRYSTAL_CHANCE = 35 -- percent chance the survivor pack also holds a loose crystal

local function sandboxNum(key, default)
    local vars = SandboxVars and SandboxVars.PhotonSword
    local v = vars and vars[key]
    return type(v) == "number" and v or default
end

local function defaultRandInt(n)
    if ZombRand then return ZombRand(n) end
    return math.random(0, n - 1)
end

local function defaultRandFloat(lo, hi)
    if ZombRandFloat then return ZombRandFloat(lo, hi) end
    return lo + (hi - lo) * math.random()
end

--- Pure loot roller: returns { bag = string, holos = { ... }, parts = { ... }, crystal = string|nil }.
function PS.rollSurvivorLoot(randIntFn, randFloatFn)
    local rInt = randIntFn or defaultRandInt
    local rFloat = randFloatFn or defaultRandFloat

    local minH = math.max(1, math.floor(sandboxNum("SurvivorZombieMinHolos", 1)))
    local maxH = math.max(minH, math.floor(sandboxNum("SurvivorZombieMaxHolos", 3)))

    -- Collect available holos and draw 1..3 distinct ones without replacement.
    local pool = {}
    for _, power in ipairs(PS.POWERS or {}) do
        if power.holo then pool[#pool + 1] = power.holo end
    end
    local wantHolos = math.min(#pool, minH + rInt(maxH - minH + 1))
    local holos = {}
    for _ = 1, wantHolos do
        local idx = rInt(#pool) + 1
        holos[#holos + 1] = pool[idx]
        table.remove(pool, idx)
    end

    -- Roll random crafting parts.
    local parts = {}
    local partPool = PS.SURVIVOR_CRAFT_PARTS
    if #partPool > 0 then
        local count = PS.SURVIVOR_MIN_PARTS + rInt(PS.SURVIVOR_MAX_PARTS - PS.SURVIVOR_MIN_PARTS + 1)
        for _ = 1, count do
            parts[#parts + 1] = partPool[rInt(#partPool) + 1]
        end
    end

    -- Optional loose crystal.
    local crystal = nil
    local colors = PS.BLADE_COLORS or {}
    if #colors > 0 and rFloat(0, 100) < PS.SURVIVOR_CRYSTAL_CHANCE then
        crystal = PS.crystalType(colors[rInt(#colors) + 1])
    end

    local bag = PS.SURVIVOR_BAGS[rInt(#PS.SURVIVOR_BAGS) + 1]
    return { bag = bag, holos = holos, parts = parts, crystal = crystal }
end

local function equipBag(zombie, bag)
    if not zombie or not bag or not zombie.setWornItem then return end
    local loc = (bag.canBeEquipped and bag:canBeEquipped()) or (bag.getBodyLocation and bag:getBodyLocation())
    if loc and loc ~= "" then
        zombie:setWornItem(loc, bag)
    end
end

--- Mark a live Survivalist zombie so killing it is guaranteed to add Photon Sword loot alongside its vanilla gear.
function PS.markSurvivorZombie(zombie)
    if not zombie then return false end
    local md = zombie.getModData and zombie:getModData() or nil
    if md then
        md.PSSurvivorGuaranteed = true
        md.PSSurvivorRolled = nil
    end
    return true
end

local function findWornBag(zombie, inv)
    if zombie.getWornItems then
        local worn = zombie:getWornItems()
        if worn then
            for i = 0, worn:size() - 1 do
                local wi = worn:get(i)
                local item = wi and wi:getItem()
                if item and item.getInventory and item:getInventory() then
                    return item
                end
            end
        end
    end
    if inv and inv.getItems then
        local items = inv:getItems()
        if items then
            for i = 0, items:size() - 1 do
                local item = items:get(i)
                if item and item.getInventory and item:getInventory() then
                    return item
                end
            end
        end
    end
    return nil
end

--- Populate a zombie's inventory with a former Photon Sword survivor pack.
--- Should be called on death (OnZombieDead) so ItemPickerJava.fillZombie does not overwrite it.
--- @param zombie IsoZombie
--- @param force boolean|nil skip the sandbox percentage roll when true (for tests / dev kit / guaranteed)
--- @return boolean spawned, table|nil loot
function PS.populateSurvivorZombie(zombie, force, randIntFn, randFloatFn)
    if not zombie or not zombie.getInventory then return false, nil end
    local md = zombie.getModData and zombie:getModData() or nil
    local guaranteed = md and md.PSSurvivorGuaranteed == true
    if md and md.PSSurvivorRolled and not force and not guaranteed then
        return false, nil
    end
    if md then
        md.PSSurvivorRolled = true
        md.PSSurvivorGuaranteed = nil
    end

    if not force and not guaranteed then
        if not PS.isSurvivalistZombie(zombie) then
            return false, nil
        end
        local chance = sandboxNum("SurvivorZombieChance", 25)
        if chance <= 0 then return false, nil end
        local rFloat = randFloatFn or defaultRandFloat
        if rFloat(0, 100) >= chance then
            return false, nil
        end
    end

    local inv = zombie:getInventory()
    if not inv then return false, nil end
    local loot = PS.rollSurvivorLoot(randIntFn, randFloatFn)

    -- Reuse an existing worn bag if present, else add a survivor pack and wear it.
    local targetInv = inv
    local bagItem = findWornBag(zombie, inv)
    if not bagItem and loot.bag then
        bagItem = inv:AddItem(loot.bag)
        equipBag(zombie, bagItem)
    end
    if bagItem and bagItem.getInventory then
        local bagInv = bagItem:getInventory()
        if bagInv then targetInv = bagInv end
    end

    for _, holo in ipairs(loot.holos) do
        targetInv:AddItem(holo)
    end
    for _, part in ipairs(loot.parts) do
        targetInv:AddItem(part)
    end
    if loot.crystal then
        targetInv:AddItem(loot.crystal)
    end

    if md then md.PSSurvivorLoot = true end
    print(string.format("[PhotonSword] survivor_zombie_spawned holos=%d parts=%d crystal=%s",
        #loot.holos, #loot.parts, tostring(loot.crystal ~= nil)))
    return true, loot
end

local function onZombieDead(zombie)
    local md = zombie and zombie.getModData and zombie:getModData() or nil
    PS.populateSurvivorZombie(zombie, md and md.PSSurvivorGuaranteed == true or false)
end

if Events and Events.OnZombieDead then
    Events.OnZombieDead.Add(onZombieDead)
end

return PS
