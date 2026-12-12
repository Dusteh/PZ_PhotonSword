-- In-game tests for Photon Sword with Bandits' NPCs, through Style Framework's NPC layer (run with PSTest.run(), from
-- Photon Sword's dev kit, PS_DevKitTest.lua). Not part of the mod: deploy.sh copies it into the deployed copy
-- (media/lua/server/PhotonSword/) unless run with --release.
-- Bandits' hits on players are called directly with a plain zombie as the bandit, which is all
-- PlayerDamageModel needs. Not covered here: arming bandits as Bandits spawns them, and a bandit's
-- swing at another NPC (ZASmack), which need a live bandit fight; see docs/NPCS.md.

if isClient() then return end

require "PhotonSword/PS_Deflect"
local PS = PhotonSword

PSTest = PSTest or {}
PSTest.suites = PSTest.suites or {}
local suite = {
    name = "Photon Sword - Bandits NPCs", tests = {},
    available = function()
        if not (PlayerDamageModel and BanditCompatibility) then return false, "Bandits not loaded" end
        return true
    end,
}
PSTest.suites[#PSTest.suites + 1] = suite
local function test(name, fn, timeoutMs)
    suite.tests[#suite.tests + 1] = { name = name, fn = fn, timeoutMs = timeoutMs }
end


-- A sword the way Bandits makes one (BanditCompatibility.InstanceItem, which the patch issues).
local function banditSword(t)
    local item = BanditCompatibility.InstanceItem(PS.BLADE_TYPE)
    t.need(item ~= nil, "Bandits couldn't make the sword")
    return item
end

test("NPC sandbox options load", function(t)
    local vars = SandboxVars.PhotonSword
    t.need(type(vars) == "table", "no PhotonSword sandbox page")
    t.ok(vars.NpcSpawnChance ~= nil, "NpcSpawnChance not loaded")
    t.ok(vars.NpcBladeColor ~= nil, "NpcBladeColor not loaded")
end)

test("swords Bandits makes are issued", function(t)
    local item = banditSword(t)
    t.ok(item:getModData().PS_npcIssued == true, "BanditCompatibility.InstanceItem didn't issue the sword")
    local plain = instanceItem(PS.BLADE_TYPE)
    t.ok(math.abs(item:getMaxDamage() - plain:getMaxDamage() * PS.getDamageMultiplier()) < .001,
        "the damage multiplier wasn't applied")
end)

-- Bandits lands a melee hit on a player through a command (PlayerDamageModel.MeleeHit sends PlayerDamage), which
-- the game runs on a later tick, with healthDrop = a roll between the weapon's min and max damage x 10: a full photon
-- sword's is over 100, which kills. The strike tests use a weakened sword (healthDrop 6, a scratch at most) and wait
-- for the
-- command before checking, so nothing lands after the test has healed the player.
local GENTLE_DAMAGE = 0.6
local LAND_MS = 2000

local function gentleSword(t)
    local item = banditSword(t)
    item:setMinDamage(GENTLE_DAMAGE)
    item:setMaxDamage(GENTLE_DAMAGE)
    return item
end

-- The player's health, the body parts' sum and the overall figure (Bandits' ReduceGeneralHealth may show in either).
local function hurtSince(t, parts, overall)
    return t.health() < parts or t.player:getBodyDamage():getOverallBodyHealth() < overall
end

test("guard blocks a bandit's sword strike", function(t)
    local bandit = t.zombie(1.5, 0)
    t.wait(200)
    t.guard(bandit)
    t.hurts()
    t.sandbox("PhotonSword", "BlockChanceMin", 100)
    t.sandbox("PhotonSword", "BlockChanceMax", 100)
    local before, overall = t.health(), t.player:getBodyDamage():getOverallBodyHealth()
    PlayerDamageModel.MeleeHit(bandit, t.player, gentleSword(t))
    t.ok(not t.waitFor(function() return hurtSince(t, before, overall) end, LAND_MS),
        "the blocked strike hurt the player")
end)

test("an unblocked bandit strike lands", function(t)
    local bandit = t.zombie(1.5, 0)
    t.wait(200)
    t.guard(bandit)
    t.hurts()
    t.mortal()
    t.sandbox("PhotonSword", "BlockChanceMin", 0)
    t.sandbox("PhotonSword", "BlockChanceMax", 0)
    local before, overall = t.health(), t.player:getBodyDamage():getOverallBodyHealth()
    PlayerDamageModel.MeleeHit(bandit, t.player, gentleSword(t))
    t.ok(t.waitFor(function() return hurtSince(t, before, overall) end, LAND_MS),
        "the strike didn't land within " .. LAND_MS .. " ms (is Style Framework blocking everything?)")
end)

test("guard deflects a bandit's bullet back", function(t)
    local bandit = t.zombie(2, 0)
    t.wait(200)
    t.guard(bandit)
    t.hurts()
    t.sandbox("PhotonSword", "DeflectChanceMin", 100)
    t.sandbox("PhotonSword", "DeflectChanceMax", 100)
    t.sandbox("PhotonSword", "DeflectStrikesBack", true)
    local before, banditBefore = t.health(), bandit:getHealth()
    PlayerDamageModel.BulletHit(bandit, instanceItem("Base.Pistol"), t.player)
    t.ok(t.health() >= before, "the deflected bullet hurt the player")
    -- The strike back is the game's Hit, which can take an update to show in the health: wait a moment for it.
    t.ok(t.waitFor(function() return bandit:isDead() or bandit:getHealth() < banditBefore end, 1000),
        string.format("the bandit wasn't struck back (health %.3f -> %.3f)", banditBefore, bandit:getHealth()))
end)

test("a parrying bandit's next swing waits", function(t)
    local Smack = ZombieActions and ZombieActions.Smack
    t.need(Smack and Smack.onStart, "Bandits' Smack isn't there")
    local bandit = t.zombie(1.5, 0)
    t.wait(200)
    bandit:setPrimaryHandItem(banditSword(t))
    PS.playNpcParry(bandit)
    t.eq(bandit:getBumpType(), "PSParry", "the bandit's BumpType")
    t.ok(not Smack.onStart(bandit, { weapon = PS.BLADE_TYPE, eid = "none" }), "the swing started during the parry")
end)
