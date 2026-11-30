-- Development kit for testing the photon sword. Not part of the mod: deploy.sh copies it into the
-- deployed copy (media/lua/server/PhotonSword/) unless run with --release, and the Workshop folder
-- never contains it.
-- Each character gets the kit once, when it spawns: a charged, ignited photon sword in both hands,
-- spare batteries and crystals, and Long Blade at KIT.longBlade (the guard skill that deflects gunfire,
-- PS_Deflect.lua).
-- Bump KIT.version to hand it out again to existing characters, or run PSDevKit.give(getPlayer())
-- in the debug Lua console.
-- Single player (or the host's own player) only; a dedicated server doesn't get OnCreatePlayer.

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

Events.OnCreatePlayer.Add(function(_, player)
    if player and player:getModData().PS_devKit ~= KIT.version then PSDevKit.give(player) end
end)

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
        if type(player.learnRecipe) == "function" and pcall(player.learnRecipe, player, learn) and player:isRecipeKnown(learn) then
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
        print("[PSDevKit] " .. power.id .. " " .. (PSDevKit.setPowerKnown(player, power.learn, known) and (known and "known" or "forgotten")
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
        if not r then print("[PSDevKit] no NPC spawned (" .. tostring(why) .. "): Suggestion, Drain and Fear need one") end
    end
    print("[PSDevKit] ready: every power learned (slot them on the Abilities tab)")
end

function PSDevKit.spawnSurvivorZombie(dx, dy)
    local p = getPlayer()
    if not p then return nil end
    local outfits = PhotonSword.SURVIVOR_OUTFITS or { "Survivalist" }
    local outfit = outfits[ZombRand(#outfits) + 1]
    local list = addZombiesInOutfit(math.floor(p:getX()) + (dx or 2), math.floor(p:getY()) + (dy or 0), math.floor(p:getZ()), 1, outfit, nil)
    local z = list and list:size() > 0 and list:get(0) or nil
    if not z then return nil end
    PhotonSword.markSurvivorZombie(z)
    print("[PSDevKit] spawned " .. outfit .. " zombie (kill it to loot vanilla gear + 1-3 holos & crafting parts)")
    return z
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
