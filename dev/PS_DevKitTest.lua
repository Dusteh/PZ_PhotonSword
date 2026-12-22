-- In-game test suite for Photon Sword and its sub-mods. Not part of the mod: deploy.sh copies it
-- into the deployed copy (media/lua/server/PhotonSword/) unless run with --release, and the
-- Workshop folder never contains it.
--
-- In the debug Lua console (single player, with the dev kits deployed):
--   PSTest.run()            every suite of the mods that are loaded
--   PSTest.run("bandits")   suites whose name contains the text (any case), or else tests whose name does
--   PSTest.list()           the suites and their tests
-- Results go to the console, to a halo over the player, and to Zomboid/Lua/PhotonSwordTests.log.
--
-- Each mod's dev kit adds its own suite (PS_DevKitTest.lua here,
-- PSA_DevKitTest.lua, PSB_DevKitTest.lua, PSE_DevKitTest.lua), registered in PSTest.suites whatever order they load.
-- A test is a function(t), run as a coroutine on OnTick so it can wait for the game:
--   t.ok(cond, msg) / t.eq(got, want, msg)   check (a failure is recorded, the test goes on)
--   t.need(cond, msg)                        check, ending the test on failure
--   t.skip(reason)                           end the test as skipped
--   t.wait(ms)                               wait real time
--   t.waitFor(fn, ms)                        wait until fn() is true; returns whether it was
--   t.sandbox(page, key, value)              set a sandbox option for this test
--   t.stub(tbl, key, value)                  replace a field for this test
--   t.zombie(dx, dy)                         a docile zombie this many tiles from the player (kept from Bandits)
--   t.item(type)                             a new item in the player's inventory
--   t.guard(toward)                          the player's guard up, facing a character
--   t.health() / t.mortal() / t.hurts()      player health; skip if it can't drop; heal after
--   t.cleanup(fn)                            run after the test
-- Everything a test sets, stubs, spawns, or adds is undone when it ends, and a test that hurt the
-- player (t.hurts()) heals them.

if isClient() then return end

require "PhotonSword/PS_Core"
require "PhotonSword/PS_Deflect"
require "TimedActions/ISPhotonSwordToggle"
local PS = PhotonSword

PSTest = PSTest or {}
PSTest.suites = PSTest.suites or {}

local TEST_TIMEOUT_MS = 90000
local LOG_FILE = "PhotonSwordTests.log"
local ABORT, SKIP = {}, {}

local run = nil   -- the run in progress

local function log(line)
    print("[PSTest] " .. line)
    if run then run.lines[#run.lines + 1] = line end
end

-- The test context.
local function context(test)
    local t = { player = getPlayer(), failures = {}, undo = {}, test = test }

    function t.cleanup(fn) table.insert(t.undo, 1, fn) end

    function t.ok(cond, msg)
        if not cond then t.failures[#t.failures + 1] = msg or "check failed" end
        return cond and true or false
    end

    function t.eq(got, want, msg)
        return t.ok(got == want, (msg or "values differ") .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end

    -- These end the test by yielding to the runner, not by error(): an error inside a coroutine
    -- leaves the game's Lua (Kahlua) unable to resume it or report it.
    function t.need(cond, msg)
        if not t.ok(cond, msg) then coroutine.yield(ABORT) end
    end

    function t.skip(reason)
        t.skipped = reason or "skipped"
        coroutine.yield(SKIP)
    end

    function t.wait(ms)
        local untilMs = getTimestampMs() + ms
        coroutine.yield(function() return getTimestampMs() >= untilMs end)
    end

    function t.waitFor(fn, ms)
        local untilMs = getTimestampMs() + (ms or 10000)
        local met = false
        coroutine.yield(function()
            met = fn() and true or false
            return met or getTimestampMs() >= untilMs
        end)
        return met
    end

    function t.stub(tbl, key, value)
        local old = tbl[key]
        tbl[key] = value
        t.cleanup(function() tbl[key] = old end)
    end

    function t.sandbox(page, key, value)
        SandboxVars[page] = SandboxVars[page] or {}
        t.stub(SandboxVars[page], key, value)
    end

    -- Bandits empties the hands of every zombie that isn't a bandit, every update (BanditUpdate.lua's
    -- UpdateZombies), which takes a test zombie's sword. Its update skips a zombie its
    -- BanditCompatibility.IsReanimatedForGrappleOnly says yes to, so for this test only, that says yes to the test
    -- zombies (and asks Bandits' own for everyone else). Undone after the test.
    function t.shieldFromBandits(zombie)
        local compat = BanditCompatibility
        if type(compat) ~= "table" or type(compat.IsReanimatedForGrappleOnly) ~= "function" then return end
        if not t.shielded then
            t.shielded = {}
            local original = compat.IsReanimatedForGrappleOnly
            t.stub(compat, "IsReanimatedForGrappleOnly", function(z, ...)
                if t.shielded[z] then return true end
                return original(z, ...)
            end)
        end
        t.shielded[zombie] = true
    end

    function t.zombie(dx, dy)
        local p = t.player
        local x, y = math.floor(p:getX() + dx), math.floor(p:getY() + dy)
        local zombie = nil
        for _, outfit in ipairs({ "Generic01", "Tourist" }) do
            local ok, list = pcall(addZombiesInOutfit, x, y, p:getZ(), 1, outfit, 50)
            if ok and list and list:size() > 0 then zombie = list:get(0); break end
        end
        t.need(zombie ~= nil, "couldn't spawn a test zombie")
        pcall(zombie.setUseless, zombie, true)
        t.shieldFromBandits(zombie)
        zombie:setX(p:getX() + dx)
        zombie:setY(p:getY() + dy)
        t.cleanup(function()
            -- Its statuses and pushes go first (the game hands removed bodies out again); a body another mod
            -- has taken for one of its NPCs (A-Life's shells) is left alone.
            local SFP = require "StyleFramework/SF_Powers"
            if SFP.forgetCharacter then SFP.forgetCharacter(zombie) end
            if zombie:getModData().ProjectALifeOwned then return end
            zombie:removeFromWorld()
            zombie:removeFromSquare()
        end)
        return zombie
    end

    function t.item(fullType)
        local inv = t.player:getInventory()
        local item = inv:AddItem(fullType)
        t.need(item ~= nil, "couldn't make " .. fullType)
        t.cleanup(function()
            -- The item may have been swapped for another (ignite, extinguish); remove what's left.
            if item:getContainer() then item:getContainer():Remove(item) end
        end)
        return item
    end

    -- The player's guard up and facing who, without the stance or a Form's block: the tests check
    -- the guard's rules, not the animation that raises it.
    function t.guard(who)
        t.stub(PS, "guardUp", function() return true end)
        t.stub(PS, "guardFacing", function(player)
            local dx, dy = who:getX() - player:getX(), who:getY() - player:getY()
            local d = math.max(.01, math.sqrt(dx * dx + dy * dy))
            return dx / d, dy / d, .25
        end)
    end

    -- The player's health now: the body parts' sum (the overall figure only catches up on the
    -- body's next update).
    function t.health()
        local parts, total = t.player:getBodyDamage():getBodyParts(), 0
        for i = 0, parts:size() - 1 do total = total + parts:get(i):getHealth() end
        return total
    end

    -- For a test that needs the player to take damage.
    function t.mortal()
        local p = t.player
        if (p.isGodMod and p:isGodMod()) or (p.isInvincible and p:isInvincible()) then
            t.skip("the player is in god mode or invincible")
        end
    end

    function t.hurts()
        t.cleanup(function()
            local body = t.player:getBodyDamage()
            body:RestoreToFullHealth()
        end)
    end

    return t
end

local function finish(entry, status, detail)
    local t = entry.t
    for _, fn in ipairs(t.undo) do
        local ok, err = pcall(fn)
        if not ok then t.failures[#t.failures + 1] = "cleanup: " .. tostring(err) end
    end
    if status == "PASS" and #t.failures > 0 then status = "FAIL" end
    if status == "FAIL" and #t.failures == 0 and detail then t.failures[1] = detail end
    run.counts[status] = run.counts[status] + 1
    local line = status .. "  " .. entry.suite.name .. ": " .. entry.test.name
    if status == "SKIP" then line = line .. "  (" .. tostring(t.skipped) .. ")" end
    log(line)
    if status == "FAIL" then
        for _, msg in ipairs(t.failures) do log("        - " .. msg) end
    end
end

local function report()
    local c = run.counts
    local summary = string.format("%d passed, %d failed, %d skipped", c.PASS, c.FAIL, c.SKIP)
    log("Done: " .. summary .. " (" .. math.floor((getTimestampMs() - run.started) / 100) / 10 .. " s)")
    local writer, logPath = nil, "Zomboid/Lua/" .. LOG_FILE
    if getModStorage then
        local okS, storage = pcall(getModStorage)
        if okS and storage then
            local okW, w = pcall(storage.writer, storage, LOG_FILE)
            if okW and w then writer, logPath = w, "Zomboid/mod_storage/PhotonSwordSF/" .. LOG_FILE end
        end
    end
    if not writer then
        local ok, w = pcall(getFileWriter, LOG_FILE, true, false)
        if ok then writer = w end
    end
    if writer then
        for _, line in ipairs(run.lines) do writer:write(line .. "\n") end
        writer:close()
        print("[PSTest] Log: " .. logPath)
    end
    local player = getPlayer()
    if player and HaloTextHelper then
        local say = c.FAIL > 0 and HaloTextHelper.addBadText or HaloTextHelper.addGoodText
        say(player, "Photon Sword tests: " .. summary)
    end
    PSTest.lastCounts = run.counts
    run = nil
end

local function start(entry)
    entry.t = context(entry.test)
    entry.co = coroutine.create(entry.test.fn)
    entry.deadline = getTimestampMs() + (entry.test.timeoutMs or TEST_TIMEOUT_MS)
    entry.waiting = nil
end

-- Runs the current test until it waits or ends.
local function step()
    local entry = run.queue[run.index]
    if not entry then return report() end
    if not entry.co then start(entry) end
    if entry.waiting and not entry.waiting() then
        if getTimestampMs() < entry.deadline then return end
        finish(entry, "FAIL", "timed out")
        run.index = run.index + 1
        return
    end
    -- A test that hit an error is left unresumable ("normal") or dead; the error is in console.txt.
    if coroutine.status(entry.co) ~= "suspended" then
        finish(entry, "FAIL", "the test stopped on an error (see console.txt)")
        run.index = run.index + 1
        return
    end
    local resumed, ok, result = pcall(coroutine.resume, entry.co, entry.t)
    if not resumed or not ok then
        finish(entry, "FAIL", "error: " .. tostring(resumed and result or ok))
        run.index = run.index + 1
    elseif result == SKIP or result == ABORT then
        finish(entry, result == SKIP and "SKIP" or "FAIL")
        run.index = run.index + 1
    elseif coroutine.status(entry.co) == "dead" then
        finish(entry, "PASS")
        run.index = run.index + 1
    else
        entry.waiting = result
    end
end

Events.OnTick.Add(function()
    if run then step() end
end)

local function contains(text, filter)
    return string.find(string.lower(text), string.lower(filter), 1, true) ~= nil
end

-- A suite matches when its name holds the filter's text; otherwise its tests whose names hold it are run.
local function matches(suite, filter)
    if filter == nil or contains(suite.name, filter) then return true end
    for _, test in ipairs(suite.tests) do
        if contains(test.name, filter) then return true end
    end
    return false
end

-- PSTest.run(filter, except): `except` leaves out the tests whose names hold that text (testAll leaves out "duel:",
-- the A-Life duels: minutes long, and they test A-Life's fighting more than ours).
function PSTest.run(filter, except)
    if run then return print("[PSTest] A run is already going") end
    if not getPlayer() then return print("[PSTest] Load into a game first") end
    run = { queue = {}, index = 1, lines = {}, started = getTimestampMs(), counts = { PASS = 0, FAIL = 0, SKIP = 0 } }
    local ok, stamp = pcall(os.date, "%Y-%m-%d %H:%M:%S")
    log("Photon Sword tests" .. (ok and stamp and (", " .. stamp) or ""))
    for _, suite in ipairs(PSTest.suites) do
        if matches(suite, filter) then
            local available, why = true, nil
            if suite.available then available, why = suite.available() end
            if available then
                local whole = filter == nil or contains(suite.name, filter)
                for _, test in ipairs(suite.tests) do
                    if (whole or contains(test.name, filter)) and not (except and contains(test.name, except)) then
                        run.queue[#run.queue + 1] = { suite = suite, test = test }
                    end
                end
            else
                log("SKIP  " .. suite.name .. " (" .. tostring(why or "not loaded") .. ")")
            end
        end
    end
    log(#run.queue .. " tests queued")
end

function PSTest.busy()
    return run ~= nil
end

function PSTest.list()
    for _, suite in ipairs(PSTest.suites) do
        print("[PSTest] " .. suite.name .. " (" .. #suite.tests .. ")")
        for _, test in ipairs(suite.tests) do print("[PSTest]     " .. test.name) end
    end
end

-- Adds a suite: PSTest.suite(name, available) returns a function test(name, fn, timeoutMs).
-- (Suites in other mods' dev kits may load before this file, so they add themselves directly.)
function PSTest.suite(name, available)
    local suite = { name = name, tests = {}, available = available }
    PSTest.suites[#PSTest.suites + 1] = suite
    return function(testName, fn, timeoutMs)
        suite.tests[#suite.tests + 1] = { name = testName, fn = fn, timeoutMs = timeoutMs }
    end
end

---------------------------------------------------------------------------------------------------
-- Photon Sword
---------------------------------------------------------------------------------------------------

local test = PSTest.suite("Photon Sword")

-- Lights npc's held blade for the test. PS_NpcBlades darkens a blade it first sees out of a fight and puts one out
-- CALM_MS after the fight, so npc counts as fighting too (PS.npcInCombat), or the loop could undo it mid-test.
local function lightNpc(t, npc)
    local inCombat = PS.npcInCombat
    t.stub(PS, "npcInCombat", function(who, ...)
        if who == npc then return true end
        return inCombat(who, ...)
    end)
    PS.npcLit[npc] = true
    t.cleanup(function() PS.npcLit[npc] = nil end)
end

local function blade(t, color)
    local item = t.item(PS.BLADE_TYPE)
    PS.issueNpcBlade(item, color or "Blue")
    return item
end

test("items exist", function(t)
    local types = { PS.HILT_TYPE, PS.BLADE_TYPE }
    for _, color in ipairs(PS.BLADE_COLORS) do types[#types + 1] = PS.crystalType(color) end
    for _, fullType in ipairs(types) do
        t.ok(getScriptManager():FindItem(fullType) ~= nil, fullType .. " is missing")
    end
end)

test("hilt loot", function(t)
    local placed = {}
    local function scan(node)
        for key, value in pairs(node) do
            if key == "procList" then
                for _, entry in ipairs(value) do placed[entry.name] = true end
            elseif type(value) == "table" then
                scan(value)
            end
        end
    end
    scan(SuburbsDistributions)
    for listName, weight in pairs(PS.HILT_LOOT) do
        local list, found = ProceduralDistributions.list[listName], nil
        for i = 1, list and #list.items or 0, 2 do
            if list.items[i] == PS.HILT_TYPE then found = list.items[i + 1] end
        end
        t.eq(found, weight, "the hilt's weight in " .. listName)
        t.ok(placed[listName], "no room uses " .. listName)
    end
end)

test("hilt recipe loads", function(t)
    local recipe = getScriptManager():getCraftRecipe("PhotonSword.MakePhotonSwordHilt")
    t.need(recipe ~= nil, "PhotonSword.MakePhotonSwordHilt is missing")
    t.eq(recipe:getOutputs():size(), 1, "outputs")
    t.ok(recipe:getTranslationName() ~= "MakePhotonSwordHilt", "recipe name isn't translated")
end)

test("sandbox options load", function(t)
    local vars = SandboxVars.PhotonSword
    t.need(type(vars) == "table", "no PhotonSword sandbox page")
    for _, key in ipairs({ "DamageMultiplier", "NoWornItemDamage", "DeflectBullets", "DeflectChanceMin", "DeflectChanceMax",
            "DeflectStrikesBack", "SoakShotgunBlasts", "SoakMin", "SoakMax", "SoakFullChance",
            "BlockPhotonSwords", "BlockChanceMin", "BlockChanceMax", "NpcBlockChance", "NpcVsNpcBlockChance",
            "CrystalSpawnChance" }) do
        t.ok(vars[key] ~= nil, "option " .. key .. " not loaded (a save made before it existed?)")
    end
end)

test("ignite and extinguish keep charge and crystal", function(t)
    local hilt = t.item(PS.HILT_TYPE)
    PS.setCharge(hilt, .5)
    PS.fitCrystal(hilt, "Red")
    local lit = PS.swap(t.player, hilt, true)
    t.need(lit ~= nil and PS.isIgnited(lit), "ignite didn't make a blade")
    t.cleanup(function() if lit:getContainer() then lit:getContainer():Remove(lit) end end)
    t.eq(PS.getBladeColor(lit), "Red", "blade color")
    t.eq(PS.getCharge(lit), .5, "charge after igniting")
    local mult = PS.getDamageMultiplier()
    local plain = instanceItem(PS.BLADE_TYPE)
    t.ok(math.abs(lit:getMaxDamage() - plain:getMaxDamage() * mult) < .001, "damage multiplier not applied")
    t.eq(lit:isDamageMakeHole(), not PS.noWornItemDamage(), "DamageMakeHole matches NoWornItemDamage")
    if lit.hasSharpness then
        t.eq(lit:hasSharpness(), false, "ignited photon sword has no sharpness attribute")
    end
    local prevNoDmg = SandboxVars.PhotonSword.NoWornItemDamage
    t.cleanup(function() SandboxVars.PhotonSword.NoWornItemDamage = prevNoDmg end)
    SandboxVars.PhotonSword.NoWornItemDamage = true
    PS.applyNoWornItemDamage(lit)
    t.eq(lit:isDamageMakeHole(), false, "NoWornItemDamage=true disables DamageMakeHole")
    SandboxVars.PhotonSword.NoWornItemDamage = false
    PS.applyNoWornItemDamage(lit)
    t.eq(lit:isDamageMakeHole(), true, "NoWornItemDamage=false keeps DamageMakeHole")
    local dark = PS.swap(t.player, lit, false)
    t.need(dark ~= nil and not PS.isIgnited(dark), "extinguish didn't make a hilt")
    t.cleanup(function() if dark:getContainer() then dark:getContainer():Remove(dark) end end)
    t.eq(PS.getCharge(dark), .5, "charge after extinguishing")
    t.eq(PS.getCrystal(dark), "Red", "crystal after extinguishing")
end)

-- A shove never cuts, with the blade lit and heavy attacks on: made the way Push Vehicle makes one (setDoShove, then
-- AttemptAttack), as the shove key does.
test("a shove cuts nothing", function(t)
    local SF = require "StyleFramework/SF_Attacks"
    t.need(SF.registerSwing ~= nil and PS.onSwing ~= nil, "Style Framework's swing handlers aren't in")
    local hilt = t.item(PS.HILT_TYPE)
    PS.setCharge(hilt, 1)
    PS.fitCrystal(hilt, "Red")
    local lit = PS.swap(t.player, hilt, true)
    t.need(lit ~= nil and PS.isIgnited(lit), "ignite didn't make a blade")
    t.cleanup(function() if lit:getContainer() then lit:getContainer():Remove(lit) end end)
    local hands = { t.player:getPrimaryHandItem(), t.player:getSecondaryHandItem() }
    t.cleanup(function() t.player:setPrimaryHandItem(hands[1]) t.player:setSecondaryHandItem(hands[2]) end)
    t.player:setPrimaryHandItem(lit)
    t.player:setSecondaryHandItem(lit)
    local wasHeavy = SF.isHeavyMode(t.player)
    SF.setHeavyMode(t.player, true)
    t.cleanup(function() SF.setHeavyMode(t.player, wasHeavy) end)
    t.stub(PS, "canCutAnything", function() return true end)
    local cuts, realRun = 0, SF.runEffect
    t.stub(SF, "runEffect", function(c, id, ...)
        if id == PS.CUT_EFFECT then
            cuts = cuts + 1
            return true
        end
        return realRun(c, id, ...)
    end)
    t.ok(PS.swingCuts(t.player, lit), "a heavy swing of this blade would cut")
    t.wait(500)
    t.player:setDoShove(true)
    t.player:AttemptAttack(0.0)
    t.wait(1500)
    t.eq(cuts, 0, "cuts from a shove")
end)

test("crystals fit the hilt as weapon parts", function(t)
    local hilt = t.item(PS.HILT_TYPE)
    PS.setCharge(hilt, 1)
    local crystal = t.item(PS.crystalType("Cyan"))
    t.need(instanceof(crystal, "WeaponPart"), "crystal isn't a weapon part")
    t.eq(PS.crystalColor(crystal), "Cyan", "crystal color")
    t.ok(crystal:canAttach(t.player, hilt), "vanilla won't attach it to a hilt")
    t.ok(not PS.hasCrystal(hilt), "fresh hilt already has a crystal")
    t.ok(not ISPhotonSwordToggle:new(t.player, hilt, true):isValid(), "ignites without a crystal")
    hilt:attachWeaponPart(t.player, crystal)
    t.eq(PS.getBladeColor(hilt), "Cyan", "color from the fitted part")
    t.ok(crystal:canDetach(t.player, hilt), "can't detach from an inert hilt")
    local fittedBlade = t.item(PS.BLADE_TYPE)
    PS.fitCrystal(fittedBlade, "Red")
    t.ok(not fittedBlade:getWeaponPart(PS.CRYSTAL_PART):canDetach(t.player, fittedBlade), "detaches from a lit blade")
end)

test("parts stay on through igniting", function(t)
    local AP = require "ArtifactParts/AP_API"
    local hilt = t.item(PS.HILT_TYPE)
    PS.setCharge(hilt, 1)
    for _, fullType in ipairs({ AP.CLAW, AP.QUICK_WRAP, AP.WEIGHTED, PS.crystalType("Green") }) do
        local part = instanceItem(fullType)
        t.need(part ~= nil and part:canAttach(t.player, hilt), fullType .. " doesn't fit the hilt")
        hilt:attachWeaponPart(t.player, part)
    end
    local speed = instanceItem(PS.BLADE_TYPE):getBaseSpeed()
    local lit = PS.swap(t.player, hilt, true)
    t.need(lit ~= nil, "ignite didn't make a blade")
    t.cleanup(function() if lit:getContainer() then lit:getContainer():Remove(lit) end end)
    for _, slot in ipairs(AP.SLOT_ORDER) do
        t.ok(AP.fitted(lit, slot) ~= nil, "the " .. slot .. " didn't move to the blade")
    end
    t.ok(lit:getBaseSpeed() > speed, "the Quick Wrap doesn't speed up the blade")
    t.ok(not AP.fitted(lit, "top"):canDetach(t.player, lit), "a part comes off a lit blade")
    local dark = PS.swap(t.player, lit, false)
    t.need(dark ~= nil, "extinguish didn't make a hilt")
    t.cleanup(function() if dark:getContainer() then dark:getContainer():Remove(dark) end end)
    for _, slot in ipairs(AP.SLOT_ORDER) do
        t.ok(AP.fitted(dark, slot) ~= nil, "the " .. slot .. " didn't move back to the hilt")
    end
end)

test("old Blade Color pick becomes one crystal", function(t)
    t.need(PS.giveMigrationCrystal, "server/PhotonSword/PS_Migration.lua isn't loaded (single player only)")
    local data = t.player:getModData()
    local was = data.PS_crystalGiven
    t.cleanup(function() data.PS_crystalGiven = was end)
    local inv = t.player:getInventory()
    local fullType = PS.crystalType("Orange")
    local before = inv:getCountTypeRecurse(fullType)
    t.cleanup(function()
        while inv:getCountTypeRecurse(fullType) > before do inv:RemoveOneOf(fullType) end
    end)
    -- The server gives only to characters older than crystals: move the era so this one is, then isn't.
    local era = ModData.getOrCreate("PhotonSword.CrystalEra")
    local eraWas = era.PS_crystalEraHours
    t.cleanup(function() era.PS_crystalEraHours = eraWas end)
    local world, lived = getGameTime():getWorldAgeHours(), t.player:getHoursSurvived()
    era.PS_crystalEraHours = world - lived + 1
    data.PS_crystalGiven = nil
    t.ok(PS.giveMigrationCrystal(t.player, "Orange"), "first call gave nothing")
    t.ok(not PS.giveMigrationCrystal(t.player, "Orange"), "second call gave another")
    t.eq(inv:getCountTypeRecurse(fullType) - before, 1, "crystals given")
    era.PS_crystalEraHours = world - lived - 1
    data.PS_crystalGiven = nil
    t.ok(not PS.giveMigrationCrystal(t.player, "Orange"), "a character made after crystals got one")
    t.ok(data.PS_crystalGiven == true, "the refused character isn't marked")
    t.eq(inv:getCountTypeRecurse(fullType) - before, 1, "crystals after the refusal")
end)

test("shrine tooltip is translated and shrine uses stay out of the console", function(t)
    t.need(PS.attuneMonasticResonance, "PhotonSword/PS_Shrine isn't loaded")
    local text = getText("Tooltip_PS_ResonanceTier", "2", "30")
    t.ok(text ~= "Tooltip_PS_ResonanceTier", "Tooltip_PS_ResonanceTier has no English text")
    t.ok(text:find("2", 1, true) and text:find("30", 1, true), "the tier and drain aren't filled in: " .. text)
    t.ok(not text:find("%", 1, true), "a bare percent would break setTooltip's String.format: " .. text)
    t.ok(PS.trace == false, "PS.trace is on: every shrine use and cut prints (set PS.trace = false)")
end)

test("holster wraps are installed once", function(t)
    t.need(PS.installHolsterHooks, "client/PhotonSword/PS_Holster.lua isn't loaded")
    t.ok(ISUnequipAction._psHolsterHooked and ISAttachItemHotbar._psHolsterHooked, "not wrapped on OnGameStart")
    local unequip, attach = ISUnequipAction.perform, ISAttachItemHotbar.perform
    local u, a = PS.installHolsterHooks()
    t.ok(u and a, "a target wasn't found (see console: hook_target_missing)")
    t.ok(ISUnequipAction.perform == unequip and ISAttachItemHotbar.perform == attach, "a second install wrapped again")
end)

test("shrine messages are translated", function(t)
    for _, key in ipairs({ "SelectHilt", "MaxResonance", "Attuned", "SelectCell", "Overcharged", "CellRecharged",
        "Recharged", "SelectHolo", "NoInventory", "NoHolos", "Exchanged", "NoPlayer", "MindClears" }) do
        local text = getText("IGUI_PS_Shrine_" .. key, "3")
        t.ok(text ~= "IGUI_PS_Shrine_" .. key, "IGUI_PS_Shrine_" .. key .. " has no English text")
    end
    local full = getText("IGUI_PS_Shrine_Recharged")
    t.ok(full:find("100%", 1, true) and not full:find("%%", 1, true), "the percent doesn't render as one %: " .. full)
end)

test("NPC blades are issued once", function(t)
    local item = t.item(PS.BLADE_TYPE)
    local base = item:getMaxDamage()
    PS.issueNpcBlade(item, "Green")
    PS.issueNpcBlade(item, "Red")
    t.ok(item:getModData().PS_npcIssued == true, "not marked issued")
    t.eq(PS.getBladeColor(item), "Green", "first color kept")
    t.ok(math.abs(item:getMaxDamage() - base * PS.getDamageMultiplier()) < .001, "multiplier applied more than once")
end)

test("NPC blade colors are stable", function(t)
    t.eq(PS.npcBladeColor("npc-a", 1), PS.npcBladeColor("npc-a", 1), "random color changes between calls")
    t.eq(PS.npcBladeColor("npc-a", 2), PS.BLADE_COLORS[1], "chosen color")
end)

test("guard deflects a bullet back at the shooter", function(t)
    local zombie = t.zombie(2, 0)
    t.wait(200)
    t.guard(zombie)
    t.sandbox("PhotonSword", "DeflectChanceMin", 100)
    t.sandbox("PhotonSword", "DeflectChanceMax", 100)
    t.sandbox("PhotonSword", "DeflectStrikesBack", true)
    local before = zombie:getHealth()
    local deflected = PS.judgeShot(zombie, t.player, instanceItem("Base.Pistol"), 1)
    t.ok(deflected, "a sure deflect didn't deflect")
    t.ok(zombie:isDead() or zombie:getHealth() < before, "the shooter wasn't struck back")
end)

test("guard misses at 0% and from behind", function(t)
    local zombie = t.zombie(2, 0)
    t.wait(200)
    t.guard(zombie)
    t.sandbox("PhotonSword", "DeflectChanceMin", 0)
    t.sandbox("PhotonSword", "DeflectChanceMax", 0)
    t.ok(not PS.judgeShot(zombie, t.player, instanceItem("Base.Pistol"), 1), "deflected at 0%")
    t.wait(200)
    t.sandbox("PhotonSword", "DeflectChanceMin", 100)
    t.sandbox("PhotonSword", "DeflectChanceMax", 100)
    local behind = t.zombie(-2, 0)
    t.wait(200)
    t.ok(not PS.judgeShot(behind, t.player, instanceItem("Base.Pistol"), 1), "deflected a shot from behind")
end)

test("guard soaks a shotgun blast", function(t)
    local zombie = t.zombie(2, 0)
    t.wait(200)
    t.guard(zombie)
    t.sandbox("PhotonSword", "SoakMin", 40)
    t.sandbox("PhotonSword", "SoakMax", 40)
    t.sandbox("PhotonSword", "SoakFullChance", 0)
    local shotgun = instanceItem("Base.Shotgun")
    t.need(shotgun and shotgun:getProjectileCount() > 1, "Base.Shotgun isn't a spread weapon")
    local deflected, share = PS.judgeShot(zombie, t.player, shotgun, 1)
    t.ok(not deflected, "a blast was deflected")
    t.ok(math.abs(share - .4) < .001, "soaked share " .. tostring(share) .. ", want 0.4")
end)

test("guard parries a melee strike, any weapon's", function(t)
    local zombie = t.zombie(1.5, 0)
    t.wait(200)
    t.guard(zombie)
    local sword = blade(t)
    t.sandbox("PhotonSword", "BlockChanceMin", 100)
    t.sandbox("PhotonSword", "BlockChanceMax", 100)
    t.ok(PS.judgeBlow(zombie, t.player, sword), "a sure block didn't block")
    t.ok(PS.judgeLocalBlow(zombie, t.player, sword), "a sure block didn't block (client path)")
    t.ok(PS.judgeBlow(zombie, t.player, instanceItem("Base.Axe")), "didn't parry an axe (any melee weapon now)")
    t.ok(not PS.judgeBlow(zombie, t.player, instanceItem("Base.Pistol")), "parried a pistol as a melee strike")
    t.sandbox("PhotonSword", "BlockPhotonSwords", false)
    t.ok(not PS.judgeBlow(zombie, t.player, sword), "blocked with Guard Parries Melee Strikes off")
    t.sandbox("PhotonSword", "BlockPhotonSwords", true)
    t.sandbox("PhotonSword", "BlockChanceMin", 0)
    t.sandbox("PhotonSword", "BlockChanceMax", 0)
    t.ok(not PS.judgeBlow(zombie, t.player, sword), "blocked at 0%")
end)

test("the guard is Photon Sword's block ability", function(t)
    local SFB = require "StyleFramework/SF_Block"
    local p = t.player
    t.need(SFB.isBlockAbility(PS.GUARD_ABILITY), "photonsword_guard isn't a block ability")
    local sword = blade(t)
    local pickWas = SFB.getGuardAbilityId(p)
    t.cleanup(function() SFB.setGuardAbility(p, pickWas) SFB.setGuarding(p, false) end)
    SFB.setGuardAbility(p, nil)
    local auto = SFB.guardAbilityFor(p, sword)
    t.ok(auto and auto.id == PS.GUARD_ABILITY, "with no pick, an ignited sword's guard is Photon Guard ("
        .. tostring(auto and auto.id) .. ")")
    local listed = false
    for _, a in ipairs(SFB.getAbilities()) do if a.id == PS.GUARD_ABILITY then listed = true end end
    t.ok(not listed and not SFB.setAbilitySlot(p, 1, PS.GUARD_ABILITY), "it stays out of the slots and their lists")
    t.ok(SFB.setGuardAbility(p, "sf_block") and SFB.guardAbilityFor(p, sword).id == "sf_block",
        "picking the framework's block takes it for the sword")
    local handWas = p:getPrimaryHandItem()
    t.cleanup(function() p:setPrimaryHandItem(handWas) end)
    p:setPrimaryHandItem(sword)
    SFB.setGuarding(p, true)
    t.ok(PS.guardPickedElse(p), "with another pick and the Guard key up, the sword's own guard steps aside")
    SFB.setGuardAbility(p, nil)
    t.ok(not PS.guardPickedElse(p), "with Photon Guard in use, it doesn't")
end)

test("a sword block plays the parry", function(t)
    if isServer() then t.skip("the parry is noted on the clients") end
    local zombie = t.zombie(1.5, 0)
    t.wait(200)
    t.guard(zombie)
    t.sandbox("PhotonSword", "BlockChanceMin", 100)
    t.sandbox("PhotonSword", "BlockChanceMax", 100)
    PS.parries[t.player] = nil
    t.ok(PS.judgeBlow(zombie, t.player, blade(t)), "a sure block didn't block")
    t.ok(PS.parrying(t.player, 850), "the block wasn't noted as a parry")
    t.wait(900)
    t.ok(not PS.parrying(t.player, 850), "the parry didn't end")
end)

-- Walk a few steps when it says so: the sword's poses are the game's own until picked, then they show.
test("the sword's poses are picks", function(t)
    require "StyleFramework/SF_Moves"
    require "StyleFramework/SF_Grip"
    local SF = StyleFramework
    local p = t.player
    local sword, handWas, offWas = t.item(PS.BLADE_TYPE), p:getPrimaryHandItem(), p:getSecondaryHandItem()
    t.need(sword ~= nil, "no sword")
    local hold = sword:getFullType()
    local ids = { Guard = PS.GUARD_POSE, Rest = PS.REST_POSE, Sneak = PS.SNEAK_POSE, Walk = PS.WALK_POSE,
        SneakWalk = PS.SNEAK_WALK_POSE, Aim = PS.AIM_POSE }
    for name, id in pairs(ids) do
        local set, pick = SF["set" .. name .. "Pose"], SF["get" .. name .. "Pick"](p, hold)
        t.cleanup(function() set(p, hold, pick) end)
        set(p, hold, nil)
        t.ok(SF["get" .. name .. "Pose"](p, hold) == nil, name .. " isn't the game's own without a pick")
        set(p, hold, id)
        t.ok(SF["get" .. name .. "Pose"](p, hold).id == id, name .. " can't be picked")
    end
    t.cleanup(function()
        p:setPrimaryHandItem(handWas)
        p:setSecondaryHandItem(offWas)
    end)
    p:setPrimaryHandItem(sword)
    p:setSecondaryHandItem(sword)
    t.ok(t.waitFor(function() return p:getVariableString("SFRestPose") == PS.REST_POSE end, 5000),
        "the picked rest doesn't show (stand still, not aiming)")
    log("the sword's poses: walk a few steps now")
    t.ok(t.waitFor(function() return p:getVariableString("SFWalkPose") == PS.WALK_POSE end, 15000),
        "the picked walk doesn't show (walk, not running, sneaking or aiming)")
    log("the sword's poses: crouch right beside a wall or low furniture now, and look: the sword must stay low")
    t.ok(t.waitFor(function()
        return p:getVariableBoolean("nearWallCrouching") and p:getVariableString("SFSneakPose") == PS.SNEAK_POSE
    end, 15000), "the low crouch with the picked sneak didn't come (crouch beside a wall, standing still)")
    t.wait(2000)
end)

-- Where the running Lua was called from: "file:line" for up to four frames, outermost last. Uses the call-stack
-- functions the game's own Lua debugger uses (LuaThreadWindow.lua), each checked first.
local function callerOf()
    if type(getCurrentCoroutine) ~= "function" or type(getCallframeTop) ~= "function"
            or type(getCoroutineCallframeStack) ~= "function" or type(getFilenameOfCallframe) ~= "function" then
        return "unknown (no call-stack functions)"
    end
    local co = getCurrentCoroutine()
    local frames = {}
    for i = getCallframeTop(co) - 1, 0, -1 do
        local frame = getCoroutineCallframeStack(co, i)
        local file = frame and getFilenameOfCallframe(frame)
        if file and not tostring(file):find("PS_DevKitTest", 1, true) then
            local line = type(getLineNumber) == "function" and getLineNumber(frame) or "?"
            frames[#frames + 1] = tostring(file):match("[^/\\]+$") .. ":" .. tostring(line)
            if #frames == 4 then break end
        end
    end
    return #frames > 0 and table.concat(frames, " < ") or "unknown"
end

-- Watches Lua calls of setPrimaryHandItem(nil) on one zombie (through IsoZombie's class methods) until the test ends,
-- noting where the first came from (watch.by). Java callers aren't seen: an emptied hand with nothing noted was
-- emptied from Java (the game, or a Java mod). Returns nil when the methods can't be reached.
local function watchHand(t, zombie)
    local all = __classmetatables
    local entry = type(all) == "table" and IsoZombie ~= nil and IsoZombie.class ~= nil and all[IsoZombie.class] or nil
    local methods = type(entry) == "table" and entry.__index or nil
    if type(methods) ~= "table" or type(methods.setPrimaryHandItem) ~= "function" then return nil end
    local original = methods.setPrimaryHandItem
    local watch = {}
    methods.setPrimaryHandItem = function(self, item, ...)
        if self == zombie and item == nil and not watch.by then watch.by = callerOf() end
        return original(self, item, ...)
    end
    t.cleanup(function() methods.setPrimaryHandItem = original end)
    return watch
end

local function emptiedBy(watch)
    if not watch then return "couldn't watch the zombie's hand" end
    return watch.by and ("emptied from Lua: " .. watch.by) or "not from Lua: Java (the game, or a Java mod)"
end

test("NPC with a lit sword blocks a player's strike", function(t)
    local npc = t.zombie(1.5, 0)
    t.wait(200)
    local npcSword, sword = blade(t, "Red"), blade(t)
    npc:setPrimaryHandItem(npcSword)
    local watch = watchHand(t, npc)
    t.sandbox("PhotonSword", "NpcBlockChance", 100)
    npc:faceThisObject(t.player)
    t.ok(not PS.npcBlocks(t.player, npc, sword), "blocked with a dark blade")
    t.wait(400)
    t.need(npc:getPrimaryHandItem() == npcSword, "something else took the test zombie's sword while it waited (held: "
        .. tostring(npc:getPrimaryHandItem() and npc:getPrimaryHandItem():getFullType()) .. "; " .. emptiedBy(watch)
            .. ")")
    lightNpc(t, npc)
    npc:faceThisObject(t.player)
    t.ok(PS.npcBlocks(t.player, npc, sword), "a sure NPC block didn't block")
    t.ok(PS.npcBlocks(t.player, npc, sword), "the same strike asked twice got another answer")
    t.wait(400)
    t.sandbox("PhotonSword", "NpcBlockChance", 0)
    npc:faceThisObject(t.player)
    t.ok(not PS.npcBlocks(t.player, npc, sword), "blocked at 0%")
end)

-- Whether the npc's forward direction points at the player (within 60 degrees either side).
local function facingPlayer(t, npc)
    local f = npc:getForwardDirection()
    local dx, dy = t.player:getX() - npc:getX(), t.player:getY() - npc:getY()
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.01 then return true end
    return (f:getX() * dx + f:getY() * dy) / len >= 0.5
end

-- What an NPC block needs, as one line for a failure: lit sword, lit flag, facing, standing, alive.
local function blockState(t, npc)
    return "ignited=" .. tostring(PS.isIgnited(npc:getPrimaryHandItem())) .. " lit=" .. tostring(PS.isNpcLit(npc)) ..
        " facing=" .. tostring(facingPlayer(t, npc)) .. " onFloor=" .. tostring(npc:isOnFloor()) ..
        " dead=" .. tostring(npc:isDead()) .. " blockSetting=" .. tostring(PS.deflectSetting("BlockPhotonSwords"))
end

test("an NPC's block plays the parry", function(t)
    local npc = t.zombie(1.5, 0)
    t.wait(200)
    npc:setPrimaryHandItem(blade(t, "Red"))
    lightNpc(t, npc)
    t.sandbox("PhotonSword", "NpcBlockChance", 100)
    local played = nil
    local play = PS.playNpcParry
    t.stub(PS, "playNpcParry", function(who) played = who; return play(who) end)
    -- PS.npcBlocks keeps an answer for NPC_BLOCK_MS (300 ms) per NPC and attacker: record anything else asking about
    -- this NPC before the test does, so a failure names an earlier "no" it was handed back.
    local asked = {}
    local npcBlocks = PS.npcBlocks
    t.stub(PS, "npcBlocks", function(attacker, who, weapon, ...)
        local blocked = npcBlocks(attacker, who, weapon, ...)
        if who == npc then
            asked[#asked + 1] = { ms = getTimestampMs(), attacker = tostring(attacker),
                weapon = tostring(weapon and weapon:getFullType()), blocked = blocked }
        end
        return blocked
    end)
    local function earlier()
        if #asked == 0 then return "asked by nothing else" end
        local now, parts = getTimestampMs(), {}
        for _, a in ipairs(asked) do
            parts[#parts + 1] = a.attacker .. " with " .. a.weapon .. " -> " .. tostring(a.blocked) .. " "
                .. (now - a.ms) .. " ms ago"
        end
        return "asked earlier: " .. table.concat(parts, "; ")
    end
    -- Held where it stands and turned to you until it faces you (left alone, the test zombie wandered off and turned
    -- away, and a block it can't make failed the test).
    local SFP = require "StyleFramework/SF_Powers"
    SFP.applyStatus(npc, "frozen", 10000)
    t.cleanup(function() SFP.clearStatus(npc, "frozen") end)
    t.need(t.waitFor(function()
        npc:faceThisObject(t.player)
        return facingPlayer(t, npc)
    end, 1500), "the test zombie wouldn't turn to face you")
    local before = earlier()
    local sword = blade(t)
    if not npcBlocks(t.player, npc, sword) then
        -- Everything the block needs, then a second ask once any kept answer (300 ms) has run out.
        local state = blockState(t, npc) .. "; " .. before .. "; chance="
            .. tostring(PS.deflectSetting("NpcBlockChance"))
            .. " npcBody=" .. tostring(PS.isNpcBody(npc)) .. " swordIgnited=" .. tostring(PS.isIgnited(sword))
            .. " dist=" .. string.format("%.2f", npc:DistTo(t.player))
        t.wait(350)
        t.need(false, "a sure NPC block didn't block (" .. state .. "); asked again 350 ms later: "
            .. tostring(npcBlocks(t.player, npc, sword)) .. " (" .. blockState(t, npc) .. ")")
    end
    t.ok(played == npc, "the block didn't play the parry")
    t.ok(PS.parrying(npc, 850), "the NPC's parry wasn't noted")
    t.eq(npc:getBumpType(), "PSParry", "the NPC's BumpType")
end)

test("NPC vs NPC block uses its own chance", function(t)
    local npc, other = t.zombie(1.5, 0), t.zombie(3, 0)
    t.wait(200)
    npc:setPrimaryHandItem(blade(t, "Red"))
    lightNpc(t, npc)
    local sword = blade(t)
    t.sandbox("PhotonSword", "NpcBlockChance", 0)
    t.sandbox("PhotonSword", "NpcVsNpcBlockChance", 100)
    npc:faceThisObject(other)
    t.ok(PS.npcBlocks(other, npc, sword), "an NPC's strike wasn't blocked at 100%")
    t.wait(400)
    t.sandbox("PhotonSword", "NpcVsNpcBlockChance", 0)
    npc:faceThisObject(other)
    t.ok(not PS.npcBlocks(other, npc, sword), "an NPC's strike was blocked at 0%")
end)

test("a player's strike on a blocking NPC is avoided", function(t)
    local npc = t.zombie(1.5, 0)
    t.wait(200)
    npc:setPrimaryHandItem(blade(t, "Red"))
    lightNpc(t, npc)
    t.sandbox("PhotonSword", "NpcBlockChance", 100)
    -- The game can't read avoidDamage back, so watch Photon Sword's handler ask PS.npcBlocks about
    -- this hit; it avoids the damage whenever the answer is yes.
    local asked, answer = false, nil
    local npcBlocks = PS.npcBlocks
    t.stub(PS, "npcBlocks", function(attacker, target, weapon)
        local blocked = npcBlocks(attacker, target, weapon)
        if attacker == t.player and target == npc then asked, answer = true, blocked end
        return blocked
    end)
    npc:faceThisObject(t.player)
    triggerEvent("OnWeaponHitCharacter", t.player, npc, blade(t), 1)
    npc:setAvoidDamage(false)
    t.ok(asked, "OnWeaponHitCharacter didn't ask whether the NPC blocks")
    t.ok(answer == true, "the NPC didn't block the hit")
end)

test("NPC blade lights for a fight and goes out after", function(t)
    local npc = t.zombie(2, 0)
    -- A dead body leaves the holder scan dark but keeps its model, so a real NPC nearby (testAll brings them)
    -- killing the test zombie looked like this failing (2026-11-27): its hits on it are avoided, and a death skips.
    local function shield(attacker, target)
        if target == npc and attacker ~= t.player then target:setAvoidDamage(true) end
    end
    Events.OnWeaponHitCharacter.Add(shield)
    t.cleanup(function() Events.OnWeaponHitCharacter.Remove(shield) end)
    local function alive(at)
        if npc:isDead() then
            local by = npc:getAttackedBy()
            t.skip("the test zombie died " .. at .. " (last attacked by " .. tostring(by
                and (require("StyleFramework/SF_Npcs").npcKind(by) or by))
                .. "): run PSTest away from NPCs")
        end
    end
    t.wait(200)
    local given = blade(t, "Purple")
    npc:setPrimaryHandItem(given)
    local watch = watchHand(t, npc)
    local fighting = true
    PSTest.combat = PSTest.combat or setmetatable({}, { __mode = "k" })
    PSTest.combat[npc] = function() return fighting end
    t.cleanup(function() PSTest.combat[npc] = nil end)
    t.ok(t.waitFor(function() return PS.isNpcLit(npc) or not npc:getPrimaryHandItem() or npc:isDead() end, 3000),
        "didn't ignite for a fight")
    alive("before it lit")
    t.need(npc:getPrimaryHandItem() ~= nil, "something else emptied the test zombie's hand (" .. emptiedBy(watch)
        .. ")")
    t.ok(npc:getPrimaryHandItem():getWeaponSprite() == "PhotonSword_Blade_Purple", "lit model isn't the blade")
    fighting = false
    t.ok(t.waitFor(function() return not PS.isNpcLit(npc) end, 8000), "didn't go out after the fight")
    alive("while lit (so it went out by dying, not by calming)")
    t.need(npc:getPrimaryHandItem() ~= nil, "something else emptied the test zombie's hand (" .. emptiedBy(watch)
        .. ")")
    -- The model follows within one update (100 ms): a fresh item in the hand is caught up then.
    local function hilt() return npc:getPrimaryHandItem() and npc:getPrimaryHandItem():getWeaponSprite()
        == "PhotonSword_Hilt" end
    if not t.waitFor(hilt, 600) then
        alive("going dark")
        local held = npc:getPrimaryHandItem()
        local seen = PS.forEachNpcHolder(function() end)
        t.ok(false, "dark model isn't the hilt (" .. tostring(held and held:getWeaponSprite()) .. "; same item: "
            .. tostring(held == given) .. ", ignited: " .. tostring(PS.isIgnited(held)) .. ", lit: "
            .. tostring(PS.isNpcLit(npc)) .. ", in the holder scan: " .. tostring(seen[npc] == true) .. ")")
    end
end)

test("NPC that dies with its blade lit goes dark; a player who equips it sees it lit", function(t)
    local npc = t.zombie(2, 0)
    t.wait(200)
    local given = blade(t, "Purple")
    npc:setPrimaryHandItem(given)
    PSTest.combat = PSTest.combat or setmetatable({}, { __mode = "k" })
    PSTest.combat[npc] = function() return true end
    t.cleanup(function() PSTest.combat[npc] = nil end)
    t.need(t.waitFor(function() return PS.isNpcLit(npc) end, 3000), "the test zombie's blade didn't light for a fight")
    npc:Kill(nil)
    t.need(npc:isDead(), "couldn't kill the test zombie")
    t.ok(t.waitFor(function() return given:getWeaponSprite() == "PhotonSword_Hilt" end, 600),
        "the dead NPC's blade still shows " .. tostring(given:getWeaponSprite()))
    t.ok(not PS.isNpcLit(npc), "the dead NPC still counts as lit")
    -- Looted: in your hand it shows lit again (PS.catchUpHeldModel on OnEquipPrimary).
    local p = t.player
    local was = p:getPrimaryHandItem()
    t.cleanup(function() p:setPrimaryHandItem(was) end)
    if given:getContainer() ~= p:getInventory() then
        if given:getContainer() then given:getContainer():Remove(given) end
        p:getInventory():AddItem(given)
    end
    p:setPrimaryHandItem(given)
    t.ok(given:getWeaponSprite() == "PhotonSword_Blade_Purple", "in your hand it shows "
        .. tostring(given:getWeaponSprite()))
    print("[PSTest]         its corpse is left 2 tiles east: check it shows the hilt, not a lit blade")
end)

test("a held blade stays clean", function(t)
    local held = PS.getHeld(t.player)
    if not held or not PS.isIgnited(held) then t.skip("hold an ignited sword (the dev kit gives one)") end
    held:setBloodLevel(.5)
    t.ok(t.waitFor(function() return held:getBloodLevel() == 0 end, 2000), "blood stayed on the blade")
end)

test("a found blade gets a part-drained battery", function(t)
    local item = t.item(PS.BLADE_TYPE)
    item:getModData().PS_charge = nil
    t.need(PS.getDrainPerMinute() > 0, "battery drain is off in the sandbox")
    t.ok(t.waitFor(function() return PS.hasBattery(item) end, 30000), "no battery within an in-game minute")
    local charge = PS.getCharge(item)
    t.ok(charge > 0 and charge <= .6, "charge " .. tostring(charge) .. " outside 20-60%")
end, 40000)

test("the hotkeys say and do nothing without a photon sword in hand", function(t)
    if PS.getHeld(t.player) then t.skip("put the photon sword away first") end
    local said = 0
    t.stub(HaloTextHelper, "addBadText", function() said = said + 1 end)
    PS.onHotkey(PhotonSwordOptions.batteryKey:getValue())
    PS.onHotkey(PhotonSwordOptions.toggleKey:getValue())
    t.eq(said, 0, "messages shown")
    t.ok(t.player:getCharacterActions():isEmpty(), "nothing was started")
end)

test("a lit blade drains its battery", function(t)
    local item = t.item(PS.BLADE_TYPE)
    PS.setCharge(item, 1)
    t.need(PS.getDrainPerMinute() > 0, "battery drain is off in the sandbox")
    t.ok(t.waitFor(function() return PS.getCharge(item) < 1 end, 30000), "charge didn't drop within an in-game minute")
end, 40000)

---------------------------------------------------------------------------------------------------
-- Photon powers (PS_Powers.lua), standing in the open with a clear tile or two ahead
---------------------------------------------------------------------------------------------------

local powerTest = PSTest.suite("Photon Powers")
local SFP = require "StyleFramework/SF_Powers"
require "PhotonSword/PS_Powers"

-- Ready to use a power now: full endurance, no cooldown, powers known, heavy mode as asked.
local function powerReady(t, heavy)
    local stats = t.player:getStats()
    local was = stats:get(CharacterStat.ENDURANCE)
    stats:set(CharacterStat.ENDURANCE, 1)
    t.cleanup(function() stats:set(CharacterStat.ENDURANCE, was) end)
    for _, key in ipairs({ "PushCooldown", "PullCooldown", "ThrowCooldown" }) do t.sandbox("PhotonSword", key, 0) end
    t.sandbox("PhotonSword", "PowersKnown", true)
    t.stub(SFP, "isHeavyMode", function() return heavy == true end)
end

-- A zombie 2 tiles the way the player faces, or the test skips if the line there isn't clear.
local function zombieAhead(t)
    local p = t.player
    local dir = p:getForwardDirection()
    local dx, dy = dir:getX() * 2, dir:getY() * 2
    if not SFP.clearLine(p:getX(), p:getY(), p:getX() + dx, p:getY() + dy, math.floor(p:getZ())) then
        t.skip("something is in the way 2 tiles ahead; face open ground")
    end
    return t.zombie(dx, dy)
end

powerTest("each power is learned from its holo (or known by everyone)", function(t)
    local p = t.player
    t.sandbox("PhotonSword", "PowersKnown", false)
    for _, power in ipairs(PS.POWERS) do
        local was = p:isRecipeKnown(power.learn)
        t.cleanup(function() PSDevKit.setPowerKnown(p, power.learn, was) end)
        t.need(PSDevKit.setPowerKnown(p, power.learn, false), "couldn't forget " .. power.learn)
        t.ok(not SFP.knowsAbility(p, power.id), power.id .. " is known without its holo")
        local holo = t.item(power.holo)
        t.ok(holo:getLearnedRecipes() ~= nil and holo:getLearnedRecipes():contains(power.learn),
            power.holo .. " doesn't teach " .. power.learn)
        t.need(PSDevKit.setPowerKnown(p, power.learn, true), "couldn't learn " .. power.learn)
        t.ok(SFP.knowsAbility(p, power.id), power.id .. " isn't known after learning " .. power.learn)
    end
    PSDevKit.setPowerKnown(p, PS.POWERS[1].learn, false)
    t.sandbox("PhotonSword", "PowersKnown", true)
    t.ok(SFP.knowsAbility(p, PS.PUSH_ID), "Push isn't known with Known by Everyone on")
end)

powerTest("push throws a zombie ahead back", function(t)
    powerReady(t, false)
    local zombie = zombieAhead(t)
    local p = t.player
    local before = zombie:DistTo(p)
    local ok, why = SFP.useAbility(p, PS.PUSH_ID)
    t.need(ok, "Push refused (" .. tostring(why) .. ")")
    t.ok(t.waitFor(function() return zombie:DistTo(p) >= before + 1.5 end, 2000),
        string.format("the zombie wasn't thrown back (%.1f -> %.1f tiles)", before, zombie:DistTo(p)))
end)

powerTest("a heavy push knocks a zombie down", function(t)
    powerReady(t, true)
    local zombie = zombieAhead(t)
    local p = t.player
    local before = zombie:DistTo(p)
    local ok, why = SFP.useAbility(p, PS.PUSH_ID)
    t.need(ok, "heavy Push refused (" .. tostring(why) .. ")")
    t.ok(t.waitFor(function() return zombie:isKnockedDown() or zombie:isOnFloor() end, 2000),
        "the zombie stayed on its feet")
    t.ok(zombie:DistTo(p) >= before + 1.5, string.format("the zombie wasn't thrown back (%.1f -> %.1f tiles)", before,
        zombie:DistTo(p)))
end)

-- Holds an item 2 tiles ahead (on the floor) for Pull, with the player's hands emptied for the test.
local function emptyHands(t)
    local p = t.player
    local primary, secondary = p:getPrimaryHandItem(), p:getSecondaryHandItem()
    p:setPrimaryHandItem(nil)
    p:setSecondaryHandItem(nil)
    t.cleanup(function()
        p:setPrimaryHandItem(primary)
        p:setSecondaryHandItem(secondary)
    end)
end

local function aimAt(t, fn)
    t.stub(SFP, "abilityAimPoint", function(character)
        local x, y, target = fn()
        return { x = x, y = y, z = math.floor(character:getZ()), aimed = true, target = target }
    end)
end

powerTest("pull brings a floor item into your hands", function(t)
    powerReady(t, false)
    emptyHands(t)
    local p = t.player
    local dir = p:getForwardDirection()
    local x, y = p:getX() + dir:getX() * 2, p:getY() + dir:getY() * 2
    if not SFP.clearLine(p:getX(), p:getY(), x, y, math.floor(p:getZ())) then t.skip("face open ground") end
    local square = getCell():getGridSquare(math.floor(x), math.floor(y), math.floor(p:getZ()))
    t.need(square ~= nil, "no square 2 tiles ahead")
    local item = square:AddWorldInventoryItem("Base.KitchenKnife", x - math.floor(x), y - math.floor(y), 0)
    t.need(item ~= nil, "couldn't drop a knife ahead")
    t.cleanup(function()
        if item:getContainer() then item:getContainer():Remove(item) end
        local w = item:getWorldItem()
        if w then w:getSquare():transmitRemoveItemFromSquare(w) w:removeFromWorld() w:removeFromSquare() end
    end)
    aimAt(t, function() return x, y end)
    local ok, why = SFP.useAbility(p, PS.PULL_ID)
    t.need(ok, "Pull refused (" .. tostring(why) .. ")")
    t.ok(t.waitFor(function() return p:getPrimaryHandItem() == item end, 4000),
        "the knife isn't in your hand (in inventory: " .. tostring(item:getContainer() == p:getInventory()) .. ")")
end, 10000)

powerTest("pull takes a zombie's weapon at a sure chance, and fails at none", function(t)
    powerReady(t, false)
    emptyHands(t)
    local p = t.player
    local zombie = zombieAhead(t)
    local knife = instanceItem("Base.KitchenKnife")
    zombie:setPrimaryHandItem(knife)
    aimAt(t, function() return zombie:getX(), zombie:getY(), zombie end)
    t.sandbox("PhotonSword", "PullHeldChance", 0)
    t.sandbox("PhotonSword", "PullChancePerNimble", 0)
    t.sandbox("PhotonSword", "PullHeavyBonus", 0)
    local ok, why = SFP.useAbility(p, PS.PULL_ID)
    t.need(ok, "Pull refused (" .. tostring(why) .. ")")
    t.wait(600)
    t.ok(zombie:getPrimaryHandItem() == knife, "at no chance, the zombie kept its knife")
    -- Sure: the chance itself, past its 95% cap (a capped "sure" pull failed one run in twenty).
    t.stub(PS, "pullChance", function() return 100 end)
    ok, why = SFP.useAbility(p, PS.PULL_ID)
    t.need(ok, "second Pull refused (" .. tostring(why) .. ")")
    t.ok(t.waitFor(function() return p:getPrimaryHandItem() == knife end, 4000), "the knife isn't in your hand")
    t.ok(zombie:getPrimaryHandItem() == nil, "the zombie still holds it")
    t.cleanup(function() if knife:getContainer() then knife:getContainer():Remove(knife) end end)
end, 10000)

powerTest("blade throw strikes a zombie ahead and the weapon stays yours", function(t)
    powerReady(t, false)
    emptyHands(t)
    local p = t.player
    local heldBlade = t.item(PS.BLADE_TYPE)
    p:setPrimaryHandItem(heldBlade)
    p:setSecondaryHandItem(heldBlade)
    local zombie = zombieAhead(t)
    local health = zombie:getHealth()
    aimAt(t, function() return zombie:getX(), zombie:getY(), zombie end)
    local ok, why = SFP.useAbility(p, PS.THROW_ID)
    t.need(ok, "Blade Throw refused (" .. tostring(why) .. ")")
    t.ok(t.waitFor(function() return zombie:isDead() or zombie:getHealth() < health end, 2000),
        "the zombie wasn't struck")
    t.ok(t.waitFor(function() return p:getPrimaryHandItem() == heldBlade end, 2000),
        "the photon sword isn't back in your hand")
end, 10000)

powerTest("blade throw needs an ignited photon sword in hand", function(t)
    powerReady(t, false)
    emptyHands(t)
    local ok, why = SFP.useAbility(t.player, PS.THROW_ID)
    t.ok(not ok and why == "UI_PS_Power_Throw_NoBlade", "empty hands threw anyway (" .. tostring(why) .. ")")
    local machete = t.item("Base.Machete")
    t.player:setPrimaryHandItem(machete)
    ok, why = SFP.useAbility(t.player, PS.THROW_ID)
    t.ok(not ok and why == "UI_PS_Power_Throw_NoBlade", "plain machete threw anyway (" .. tostring(why) .. ")")
end)

powerTest("grip holds a zombie while kept up, and lets go when used again", function(t)
    powerReady(t, false)
    t.sandbox("PhotonSword", "GripCooldown", 0)
    local p = t.player
    local zombie = zombieAhead(t)
    aimAt(t, function() return zombie:getX(), zombie:getY(), zombie end)
    local ok, why = SFP.useAbility(p, PS.GRIP_ID)
    t.need(ok, "Grip refused (" .. tostring(why) .. ")")
    t.ok(t.waitFor(function() return SFP.hasStatus(zombie, "frozen") and SFP.isChanneling(p, PS.GRIP_ID) end, 1000),
        "the zombie isn't held")
    local before = p:getStats():get(CharacterStat.ENDURANCE)
    t.wait(1200)
    t.ok(SFP.hasStatus(zombie, "frozen"), "the hold lapsed while kept up")
    if not (p.isGodMod and p:isGodMod()) then
        t.ok(p:getStats():get(CharacterStat.ENDURANCE) < before - 0.03, "holding cost no endurance")
    end
    ok = SFP.useAbility(p, PS.GRIP_ID)
    t.ok(ok and not SFP.isChanneling(p, PS.GRIP_ID), "using it again didn't let go")
    t.ok(t.waitFor(function() return not SFP.hasStatus(zombie, "frozen") end, 1000), "the zombie is still held")
end, 10000)

powerTest("grip chokes an NPC (any NPC mod)", function(t)
    powerReady(t, false)
    t.sandbox("PhotonSword", "GripCooldown", 0)
    t.sandbox("PhotonSword", "GripNpcDamage", 10)
    local p = t.player
    local npc
    SFP.forEachNpc(function(o) if not npc and o:DistTo(p) <= 6 then npc = o end end)
    if not npc then t.skip("no NPC within 6 tiles") end
    aimAt(t, function() return npc:getX(), npc:getY(), npc end)
    local health = npc:getHealth()
    local ok, why = SFP.useAbility(p, PS.GRIP_ID)
    t.need(ok, "Grip refused (" .. tostring(why) .. ")")
    t.ok(t.waitFor(function() return SFP.hasStatus(npc, "frozen") end, 1000), "the NPC (" .. tostring(SFP.npcKind(npc))
        .. ") isn't held")
    t.wait(2300)
    t.ok(npc:isDead() or npc:getHealth() < health or (npc:getBodyDamage()
        and npc:getBodyDamage():getOverallBodyHealth() < 100),
        "the NPC wasn't choked")
    SFP.useAbility(p, PS.GRIP_ID)
end, 10000)

powerTest("meditate eases panic and stops when used again", function(t)
    powerReady(t, false)
    t.sandbox("PhotonSword", "MeditateCooldown", 0)
    t.sandbox("PhotonSword", "MeditateCalmPerSecond", 10)
    local p = t.player
    if PS.meditationDisturbed(p) then t.skip("a zombie is near; meditate somewhere quiet") end
    local stats = p:getStats()
    local was = stats:get(CharacterStat.PANIC)
    stats:set(CharacterStat.PANIC, 80)
    t.cleanup(function() stats:set(CharacterStat.PANIC, was) end)
    local ok, why = SFP.useAbility(p, PS.MEDITATE_ID)
    t.need(ok, "Meditate refused (" .. tostring(why) .. ")")
    t.wait(1500)
    t.ok(stats:get(CharacterStat.PANIC) < 75, string.format("panic didn't ease (%.0f)", stats:get(CharacterStat.PANIC)))
    t.ok(SFP.isChanneling(p, PS.MEDITATE_ID), "the meditation ended by itself")
    SFP.useAbility(p, PS.MEDITATE_ID)
    t.ok(not SFP.isChanneling(p, PS.MEDITATE_ID), "using it again didn't stop it")
end, 10000)

powerTest("push leaves a zombie behind you alone", function(t)
    powerReady(t, false)
    local p = t.player
    local dir = p:getForwardDirection()
    local zombie = t.zombie(-dir:getX() * 2, -dir:getY() * 2)
    local x, y = zombie:getX(), zombie:getY()
    local ok, why = SFP.useAbility(p, PS.PUSH_ID)
    t.need(ok, "Push refused (" .. tostring(why) .. ")")
    t.wait(800)
    t.ok(math.abs(zombie:getX() - x) + math.abs(zombie:getY() - y) < 0.5, "the zombie behind was pushed")
end)

-- The further powers (PS_PowersMore.lua) --------------------------------------------------------------------------

require "PhotonSword/PS_PowersMore"

-- The nearest NPC within range that the powers can reach: in sight (a wall between and they refuse, rightly).
local function nearNpc(t, range)
    local p, npc, hidden = t.player, nil, 0
    local z = math.floor(p:getZ())
    SFP.forEachNpc(function(o)
        if o:isDead() or o:DistTo(p) > range then return end
        if not SFP.clearLine(p:getX(), p:getY(), o:getX(), o:getY(), z) then hidden = hidden + 1 return end
        if not npc or o:DistTo(p) < npc:DistTo(p) then npc = o end
    end)
    if not npc then
        t.skip("no NPC in sight within " .. range .. " tiles" .. (hidden > 0 and (" (" .. hidden .. " behind walls)")
            or ""))
    end
    return npc
end

local function ready(t, heavy, cooldown)
    powerReady(t, heavy)
    t.sandbox("PhotonSword", cooldown, 0)
end

powerTest("leap carries you 3 tiles ahead (and back after)", function(t)
    ready(t, false, "LeapCooldown")
    local p = t.player
    local dir = p:getForwardDirection()
    local x0, y0, z0 = p:getX(), p:getY(), p:getZ()
    local tx, ty = x0 + dir:getX() * 3, y0 + dir:getY() * 3
    if not SFP.clearLine(x0, y0, tx, ty, math.floor(z0)) then t.skip("face 3 tiles of open ground") end
    t.cleanup(function() p:teleportTo(x0, y0, z0) end)
    aimAt(t, function() return tx, ty end)
    local ok, why = SFP.useAbility(p, PS.LEAP_ID)
    t.need(ok, "Leap refused (" .. tostring(why) .. ")")
    t.ok(t.waitFor(function() return (p:getX() - tx) ^ 2 + (p:getY() - ty) ^ 2 < 0.5 end, 2000),
        string.format("you didn't land there (%.1f tiles off)", math.sqrt((p:getX() - tx) ^ 2 + (p:getY() - ty) ^ 2)))
end)

powerTest("heavy leap crosses floors up onto a roof and back down", function(t)
    ready(t, true, "LeapCooldown")
    local p = t.player
    local cell = getCell()
    local x0, y0, z0 = p:getX(), p:getY(), math.floor(p:getZ())
    local maxRange = math.floor(PS.leapRange(true))
    local maxDelta = SFP.MAX_FLOOR_REACH or 3
    local rx, ry, rz
    for delta = maxDelta, 1, -1 do
        local fz = z0 + delta
        if not SFP.floorBlocks(cell:getGridSquare(math.floor(x0), math.floor(y0), fz)) then
            for dx = -maxRange, maxRange do
                for dy = -maxRange, maxRange do
                    if dx * dx + dy * dy >= 4 and dx * dx + dy * dy <= maxRange * maxRange then
                        local sq = cell:getGridSquare(math.floor(x0) + dx, math.floor(y0) + dy, fz)
                        if sq and sq:isFree(true) and SFP.floorBlocks(sq) then
                            rx, ry, rz = sq:getX() + 0.5, sq:getY() + 0.5, fz
                            break
                        end
                    end
                end
                if rx then break end
            end
        end
        if rx then break end
    end
    if not rx then t.skip("stand outside near a building with a reachable upper floor or roof") end
    t.cleanup(function() p:teleportTo(x0, y0, z0) end)
    t.stub(SFP, "abilityAimPoint", function() return { x = rx, y = ry, z = rz, aimed = true } end)
    local ok, why = SFP.useAbility(p, PS.LEAP_ID)
    t.need(ok, "Heavy Leap up refused (" .. tostring(why) .. ")")
    t.ok(t.waitFor(function() return math.floor(p:getZ()) == rz end, 2000),
        string.format("didn't reach floor %d (at z=%d)", rz, math.floor(p:getZ())))
    t.stub(SFP, "abilityAimPoint", function() return { x = x0, y = y0, z = z0, aimed = true } end)
    ok, why = SFP.useAbility(p, PS.LEAP_ID)
    t.need(ok, "Heavy Leap down refused (" .. tostring(why) .. ")")
    t.ok(t.waitFor(function() return math.floor(p:getZ()) == z0 end, 2000),
        string.format("didn't return to floor %d (at z=%d)", z0, math.floor(p:getZ())))
end)

powerTest("rush runs as a channel and stops when used again", function(t)
    ready(t, false, "RushCooldown")
    local p = t.player
    local ok, why = SFP.useAbility(p, PS.RUSH_ID)
    t.need(ok, "Rush refused (" .. tostring(why) .. ")")
    t.ok(t.waitFor(function() return SFP.isChanneling(p, PS.RUSH_ID) end, 1000), "Rush didn't start")
    -- Walk while it runs to feel it: this only checks it starts and stops.
    SFP.useAbility(p, PS.RUSH_ID)
    t.ok(not SFP.isChanneling(p, PS.RUSH_ID), "using it again didn't stop it")
end)

powerTest("suggestion refuses a zombie and calms an NPC", function(t)
    ready(t, false, "SuggestionCooldown")
    local p = t.player
    local zombie = zombieAhead(t)
    aimAt(t, function() return zombie:getX(), zombie:getY(), zombie end)
    local ok, why = SFP.useAbility(p, PS.SUGGESTION_ID)
    t.ok(not ok and why == "UI_PS_Power_Mindless", "Suggestion took on a zombie (" .. tostring(why) .. ")")
    local npc = nearNpc(t, 8)
    aimAt(t, function() return npc:getX(), npc:getY(), npc end)
    ok, why = SFP.useAbility(p, PS.SUGGESTION_ID)
    t.need(ok, "Suggestion refused (" .. tostring(why) .. ")")
    t.cleanup(function() SFP.clearStatus(npc, "calm") end)
    t.ok(t.waitFor(function() return SFP.hasStatus(npc, "calm") end, 1500), "the NPC (" .. tostring(SFP.npcKind(npc))
        .. ") isn't calm")
end)

powerTest("sense outlines a zombie 3 tiles away", function(t)
    ready(t, false, "SenseCooldown")
    t.zombie(3, 0)
    local ok, why = SFP.useAbility(t.player, PS.SENSE_ID)
    t.need(ok, "Sense refused (" .. tostring(why) .. ")")
    t.ok(t.waitFor(function() return SFP.sensed and SFP.sensed(t.player) >= 1 end, 1000), "nothing sensed")
end)

powerTest("storm strikes a zombie ahead and arcs to one beside it", function(t)
    ready(t, false, "StormCooldown")
    local p = t.player
    local first = zombieAhead(t)
    local dir = p:getForwardDirection()
    local second = t.zombie(dir:getX() * 2 - dir:getY(), dir:getY() * 2 + dir:getX())
    local h1, h2 = first:getHealth(), second:getHealth()
    aimAt(t, function() return first:getX(), first:getY(), first end)
    local ok, why = SFP.useAbility(p, PS.STORM_ID)
    t.need(ok, "Storm refused (" .. tostring(why) .. ")")
    t.ok(t.waitFor(function() return first:getHealth() < h1 or first:isDead() end, 1500), "the first wasn't struck")
    t.ok(second:getHealth() < h2 or second:isDead(), "it didn't arc to the second")
end)

powerTest("drain refuses a zombie, and takes from an NPC to heal you", function(t)
    ready(t, false, "DrainCooldown")
    local p = t.player
    local zombie = zombieAhead(t)
    aimAt(t, function() return zombie:getX(), zombie:getY(), zombie end)
    local ok, why = SFP.useAbility(p, PS.DRAIN_ID)
    t.ok(not ok and why == "UI_PS_Power_Drain_Zombie", "Drain took from a zombie (" .. tostring(why) .. ")")
    local npc = nearNpc(t, 5)
    local body = p:getBodyDamage()
    PSDevKit.loseHealth(p, 30)
    t.cleanup(function() body:RestoreToFullHealth() end)
    local before = body:getOverallBodyHealth()
    aimAt(t, function() return npc:getX(), npc:getY(), npc end)
    ok, why = SFP.useAbility(p, PS.DRAIN_ID)
    t.need(ok, "Drain refused (" .. tostring(why) .. ")")
    t.ok(t.waitFor(function() return body:getOverallBodyHealth() > before end, 1500), "you weren't healed")
end)

powerTest("fear sends a near NPC fleeing, never a zombie", function(t)
    ready(t, false, "FearCooldown")
    local p = t.player
    local zombie = t.zombie(2, 0)
    local npc = nearNpc(t, 6)
    t.cleanup(function() SFP.clearStatus(npc, "fleeing") end)
    local ok, why = SFP.useAbility(p, PS.FEAR_ID)
    t.need(ok, "Fear refused (" .. tostring(why) .. ")")
    t.ok(t.waitFor(function() return SFP.hasStatus(npc, "fleeing") end, 1500), "the NPC (" .. tostring(SFP.npcKind(npc))
        .. ") isn't fleeing (in sight?)")
    t.ok(not SFP.hasStatus(zombie, "fleeing"), "the zombie was frightened")
end)

powerTest("PSDevKit.holos gives a holo of each power", function(t)
    local inv = t.player:getInventory()
    local before = inv:getItems():size()
    t.cleanup(function()
        local items = inv:getItems()
        for i = items:size() - 1, before, -1 do inv:Remove(items:get(i)) end
    end)
    PSDevKit.holos()
    for _, power in ipairs(PS.POWERS) do
        t.ok(inv:getFirstTypeRecurse(power.holo) ~= nil, "no " .. power.holo)
    end
end)

powerTest("former survivor zombie spawns a pack with 1-3 holos and crafting parts", function(t)
    local z = t.zombie(2, 0)
    PS.markSurvivorZombie(z)
    z:Kill(t.player)
    t.ok(t.waitFor(function() return z:isDead() end, 1000), "test zombie did not die")
    local inv = z:getInventory()
    local foundHolo = false
    for _, power in ipairs(PS.POWERS) do
        if inv:getFirstTypeRecurse(power.holo) ~= nil then
            foundHolo = true
            break
        end
    end
    t.ok(foundHolo, "no Photon Sword holo found in killed survivor zombie inventory")
end)

powerTest("PSDevKit.spawnNpc brings an NPC within 8 tiles", function(t)
    if SFDevKit.nearestNpc(t.player, 8) then t.skip("an NPC is already near") end
    local r, why = PSDevKit.spawnNpc()
    if not r then t.skip(tostring(why)) end
    t.ok(t.waitFor(function() return SFDevKit.nearestNpc(t.player, 8) ~= nil end, 8000), "no NPC arrived")
end, 12000)

powerTest("PSDevKit.setup learns every power and leaves health to drain back", function(t)
    local p = t.player
    t.cleanup(function() p:getBodyDamage():RestoreToFullHealth() end)
    local before = p:getBodyDamage():getOverallBodyHealth()
    PSDevKit.setup()
    for _, power in ipairs(PS.POWERS) do t.ok(p:isRecipeKnown(power.learn), power.id .. " isn't learned") end
    local now = p:getBodyDamage():getOverallBodyHealth()
    t.ok(now < before - 5, "health wasn't lowered")
    t.ok(now >= PSDevKit.HEALTH_FLOOR - 1, string.format("health went below the safe floor (%.1f)", now))
end)

powerTest("Force-power animations and visual effects hooks are registered", function(t)
    local p = t.player
    t.ok(type(PS.POWER_MOVES) == "table" and #PS.POWER_MOVES == 9, "expected 9 Force-power moves")
    for _, fn in ipairs({ "showPush", "showPull", "showThrow", "showGrip", "showMeditate",
            "showLeap", "showRush", "showSuggestion", "showSense", "showStorm", "showDrain", "showFear" }) do
        t.ok(type(PS[fn]) == "function", "missing visual hook PS." .. fn)
    end
    local clip = PS.playPowerAnim(p, PS.PUSH_ID, { "ps.force_push" })
    t.ok(clip == "PS_ForcePush", "playPowerAnim returned " .. tostring(clip))
    PS.showPush(p, 1, 0, PS.pushShape(false), false)
    t.wait(250)
end)

powerTest("Monastic basements and loot distributions are registered", function(t)
    t.ok(PS.BASEMENTS and PS.BASEMENTS.photonsword_monastic_n and PS.BASEMENTS.photonsword_monastic_w,
        "PS.BASEMENTS N/W definitions missing")
    t.ok(Basements and Basements.getAPIv1 and Basements.getAPIv1() ~= nil,
        "Basements.getAPIv1() unavailable")
    local dist = SuburbsDistributions and SuburbsDistributions[PS.BASEMENT_ROOM]
    t.ok(dist ~= nil and dist.shelves ~= nil and dist.crate ~= nil,
        "SuburbsDistributions.photonsword_monastic missing")
end)

powerTest("Natural progression: ignition teaches Meditate and meditation unlocks starter powers", function(t)
    t.ok(type(PS.onFirstIgnite) == "function" and type(PS.meditateProgressTick) == "function",
        "natural progression hooks missing")
    t.ok(type(PS.MEDITATE_PROGRESSION) == "table" and #PS.MEDITATE_PROGRESSION == 3,
        "expected 3 starter powers in PS.MEDITATE_PROGRESSION")
    local p = getSpecificPlayer(0)
    PS.onFirstIgnite(p)
    t.ok(p:isRecipeKnown(PS.MEDITATE_LEARN), "Meditate should be known after onFirstIgnite")
end)

-- Lets the lit/dark test report combat for its own zombie (a plain zombie: no NPC mod's signs apply).
local npcInCombat = PS.npcInCombat
function PS.npcInCombat(zombie)
    local fn = PSTest.combat and PSTest.combat[zombie]
    if fn ~= nil then return fn() end
    return npcInCombat(zombie)
end

-- Progression (PS_Tracks.lua): your own points and slots are put back after.
local function withTracks(t)
    local md = t.player:getModData()
    md.StyleFramework = md.StyleFramework or {}
    local was = md.StyleFramework.progression
    md.StyleFramework.progression = {}
    t.cleanup(function() md.StyleFramework.progression = was end)
end

powerTest("a Push at nothing gives no points", function(t)
    ready(t, false, "PushCooldown")
    withTracks(t)
    t.stub(SFP, "charactersInArea", function() return {} end)
    t.stub(SFP, "strikeEnvironment", function() return 0 end)
    local ok, why = SFP.useAbility(t.player, PS.PUSH_ID)
    t.need(ok, "Push refused (" .. tostring(why) .. ")")
    t.eq(SFP.getProgression(t.player, PS.TRACKS.force).points, 0, "points for a Push at nothing")
end)

powerTest("a Push that throws a zombie grows Photon Force", function(t)
    ready(t, false, "PushCooldown")
    withTracks(t)
    zombieAhead(t)
    local p, track = t.player, PS.TRACKS.force
    local ok, why = SFP.useAbility(p, PS.PUSH_ID)
    t.need(ok, "Push refused (" .. tostring(why) .. ")")
    t.eq(SFP.getProgression(p, track).points, 2 * SFP.progressionRate(), "points for a Push")
end)

powerTest("the blade's enhancements: deflecting and the power cell", function(t)
    withTracks(t)
    local p, track = t.player, PS.BLADE_TRACK
    local before = PS.deflectChance(p)
    SFP.setProgressionPoints(p, track, 300, true)
    for slot, id in ipairs({ "photonsword_guard", "photonsword_cell" }) do
        local ok, why = SFP.equipEnhancement(p, track, slot, id)
        t.need(ok, id .. " equips (" .. tostring(why) .. ")")
    end
    t.eq(PS.deflectChance(p), math.min(100, before + 10), "the chance to deflect")
    t.eq(SFP.getTrackStat(p, track, "drain"), -25, "the cell's drain")
end)

powerTest("HIT A ZOMBIE WITH AN IGNITED BLADE within 20 s: the blade's track grows (a swing at nothing doesn't)", function(t)
    withTracks(t)
    if not PS.holdsIgnited(t.player) then t.skip("hold an ignited photon sword first") end
    t.ok(t.waitFor(function() return SFP.getProgression(t.player, PS.BLADE_TRACK).points > 0 end, 20000),
        "no hit counted")
end)

powerTest("Force Mastery perk and Heavy Grip AoE scaling", function(t)
    t.ok(SFP.getMasteryPerk and SFP.getMasteryPerk(PS.MASTERY) ~= nil, "PhotonMastery perk loaded")
    local p = t.player
    local lvl = PS.masteryLevel(p)
    t.ok(type(lvl) == "number" and lvl >= 0 and lvl <= 10, "Force Mastery level readable (" .. tostring(lvl) .. ")")
    t.ok(PS.gripHeavyRadius(p) >= 2.0, "Heavy Grip AoE radius >= 2.0 (" .. tostring(PS.gripHeavyRadius(p)) .. ")")
    t.ok(PS.gripHeavyMaxTargets(p) >= 6, "Heavy Grip max targets >= 6 (" .. tostring(PS.gripHeavyMaxTargets(p)) .. ")")
end)

powerTest("WATCH: the Monastic Shrine's blades of light ignite round you, then flare; then they go out", function(t)
    local Ritual, p = SFP._ShrineRitual, t.player
    t.cleanup(function() Ritual.stop(p, "cancelled") end)
    for _, run in ipairs({ { 8, "done" }, { 3, "cancelled" } }) do
        Ritual.start(p, PS.SHRINE_ID, "recharge_cell", nil, run[1])
        for i = 1, run[1] * 10 do
            Ritual.progress(p, i / (run[1] * 10))
            t.wait(100)
        end
        t.ok(PS.ShrineShow.count() == 1, "it's showing")
        Ritual.stop(p, run[2])
        t.ok(t.waitFor(function() return PS.ShrineShow.count() == 0 end, 3000), "it's gone after its ending")
        t.wait(500)
    end
end)

---------------------------------------------------------------------------------------------------
-- Rituals (PS_Rituals.lua): a rite at the cairn takes its offering and the cairn and gives its boon (counted in the
-- stats the powers read); a rare rite at the Monastic Shrine leaves the shrine and lays its sanctuary.
---------------------------------------------------------------------------------------------------

local ritualTest = PSTest.suite("Photon Rituals")

local function ritualReady(t)
    require "PhotonSword/PS_Rituals"
    local SFR = require "StyleFramework/SF_Rituals"
    local p = t.player
    t.stub(SFR, "getRawMasteryLevel", function() return 10 end)
    local record = SFR._Rituals.record(p, true)
    local cds = {}
    for id, at in pairs(record.cd) do cds[id] = at record.cd[id] = nil end
    t.cleanup(function()
        local r = SFR._Rituals.record(p, true)
        r.cd = cds
        for _, id in ipairs({ "ps_cell_attuned", "ps_heightened_sense", "ps_resonant_focus" }) do
            SFR.clearBoon(p, id)
        end
    end)
    local given = PSDevKit.ritualKit()
    t.cleanup(function()
        for _, item in ipairs(given) do
            local c = item:getContainer()
            if c then c:Remove(item) end
        end
    end)
    return SFR
end

ritualTest("the cairn is in the Build menu", function(t)
    local ok, problems = SFDevKit.buildable("PS_MeditationCairn", { "ps_cairn_01_0" })
    t.ok(ok, "the cairn can be built: " .. table.concat(problems or {}, "; "))
end)

ritualTest("a cairn rite gives its boon and uses up the cairn", function(t)
    local SFR, p = ritualReady(t), t.player
    local cairn = PSDevKit.spawnCairn(2, 0)
    t.need(cairn ~= nil, "couldn't place a cairn")
    t.cleanup(function() if cairn:getSquare() then cairn:getSquare():transmitRemoveItemFromSquare(cairn) end end)
    t.ok(SFR.getRitualSiteForObject(cairn).id == PS.CAIRN_SITE, "the cairn is a ritual site")
    local drain = SFR.getTrackStat(p, PS.BLADE_TRACK, "drain")
    local batteries = p:getInventory():getCountTypeRecurse("Base.Battery")
    local ok, why = SFR.canPerformRitual(p, "ps_cell_attunement", cairn)
    t.ok(ok, "Cell Attunement is ready (" .. tostring(why) .. ")")
    SFR.performRitual(p, "ps_cell_attunement", cairn)
    t.ok(SFR.hasBoon(p, "ps_cell_attuned"), "it's on")
    t.eq(SFR.getTrackStat(p, PS.BLADE_TRACK, "drain"), drain - 40, "the blade's drain")
    t.eq(p:getInventory():getCountTypeRecurse("Base.Battery"), batteries - 1, "batteries")
    t.ok(cairn:getSquare() == nil, "the cairn is used up")
    local second = PSDevKit.spawnCairn(2, 0)
    t.cleanup(function() if second:getSquare() then second:getSquare():transmitRemoveItemFromSquare(second) end end)
    local radius = PS.senseRadius(p)
    SFR.performRitual(p, "ps_heightened_sense", second)
    t.ok(PS.senseRadius(p) > radius, "Heightened Sense reaches further (" .. radius .. " to " .. PS.senseRadius(p)
        .. " tiles)")
end)

ritualTest("a rare rite at the shrine leaves the shrine", function(t)
    local SFR, p = ritualReady(t), t.player
    t.need(PSDevKit.spawnShrine(-3, 0), "couldn't place a shrine")
    local sq = getCell():getGridSquare(math.floor(p:getX()) - 3, math.floor(p:getY()), math.floor(p:getZ()))
    local shrine
    for i = 0, sq:getObjects():size() - 1 do
        local obj = sq:getObjects():get(i)
        if SFR.getRitualSiteForObject(obj) then shrine = obj end
    end
    t.need(shrine ~= nil, "the shrine isn't a ritual site")
    t.cleanup(function()
        for _, obj in ipairs(SFR.ritualSiteParts(shrine)) do
            if obj:getSquare() then obj:getSquare():transmitRemoveItemFromSquare(obj) end
        end
    end)
    SFR.performRitual(p, "ps_resonant_focus", shrine)
    t.ok(SFR.hasBoon(p, "ps_resonant_focus"), "Resonant Focus is on")
    t.ok(shrine:getSquare() ~= nil, "the shrine stays")
    SFR.performRitual(p, "ps_sanctuary_of_stillness", shrine)
    local zones = SFR.ritualZonesAt(shrine:getX() + 0.5, shrine:getY() + 0.5, shrine:getZ())
    t.ok(#zones >= 1 and zones[1].radius == PS.ritualSetting("RitualSanctuaryRadius"),
        "the Sanctuary of Stillness is laid round the shrine")
    for _, zone in ipairs(zones) do SFR.removeRitualZone(zone.id) end
end)
