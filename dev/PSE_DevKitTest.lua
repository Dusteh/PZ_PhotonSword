-- In-game tests for Photon Sword with Echoes of Humanity's NPCs, through Style Framework's NPC layer (run with
-- PSTest.run(), or PSTest.run("echoes"), from Photon Sword's dev kit, PS_DevKitTest.lua). Not part of the mod:
-- deploy.sh copies it into the deployed copy (media/lua/server/PhotonSword/) unless run with --release.
--
-- The parry tests run on a real EoH NPC: the dev kit's calm civilian with a photon sword (PSEDevKit.calm), spawned
-- 2 tiles east by the first of them and reused on later runs (EoH has no despawn). How a parry ended is read from
-- Style Framework's report (SF.onNpcReactionEnd): "played" means the PS_SurvivorParry node played the clip to its end in the
-- hitreaction state. Another hit reaction can take over first (EoH's own, a real hit), so a test that can't get a
-- clean parry in a few tries skips, saying what happened, rather than failing; "stuck" (the node never played) fails.

if isClient() then return end

require "PhotonSword/PS_Deflect"
require "PhotonSword/PSE_DevKit"
local SF = require "StyleFramework/SF_NpcMods"
local PS = PhotonSword
local PSE = PSEDevKit and PSEDevKit.npcs or {}

PSTest = PSTest or {}
PSTest.suites = PSTest.suites or {}
local suite = {
    name = "Photon Sword - Echoes of Humanity NPCs", tests = {},
    available = function()
        if not (EchoesOfHumanity and EchoesOfHumanity.NPC) then return false, "Echoes of Humanity not loaded" end
        if not (PSEDevKit and PSEDevKit.calm) then return false, "the EoH dev kit isn't loaded" end
        return true
    end,
}
PSTest.suites[#PSTest.suites + 1] = suite
local function test(name, fn, timeoutMs)
    suite.tests[#suite.tests + 1] = { name = name, fn = fn, timeoutMs = timeoutMs }
end

local BETWEEN_MS = 1500 -- between tries, for the NPC to settle
local TRIES = 3

-- The calm NPC, found or spawned by the "calm NPC" test.
local calm = nil

local function npcOf(t)
    if not calm or calm:isDead() then t.skip("no calm EoH NPC (see the spawn test)") end
    return calm
end

-- Clears a parry a test left on the NPC.
local function settle(t, npc)
    t.cleanup(function()
        if npc:getHitReaction() == PSE.PARRY_REACTION then npc:setHitReaction("") end
    end)
end

-- Runs fn with the global isServer / isClient answering as a multiplayer server or client, then puts them back.
-- Nothing yields inside, so no other code runs while they're changed. A failure is recorded, not raised (an error
-- inside a test's coroutine is lost, PS_DevKitTest.lua).
local function as(t, side, fn)
    local server, client = isServer, isClient
    isServer = function() return side == "server" end
    isClient = function() return side == "client" end
    local ok, err = pcall(fn)
    isServer, isClient = server, client
    t.need(ok, "failed as a multiplayer " .. side .. ": " .. tostring(err))
end

-- Waits for the parry npc just started to end (PSEDevKit.watchParry, in game time); returns its outcome.
local function outcome(t, npc)
    local result = nil
    PSEDevKit.watchParry(npc, function(o) result = o end)
    t.waitFor(function() return result ~= nil end, 20000)
    return result or { how = "stuck", ms = -1 }
end

---------------------------------------------------------------------------------------------------
-- Without an NPC body: the rules around the parry
---------------------------------------------------------------------------------------------------

test("a dead or downed NPC doesn't parry", function(t)
    local before = PSE.parryCount
    local dead = { isDead = function() return true end, isOnFloor = function() return false end }
    local down = { isDead = function() return false end, isOnFloor = function() return true end }
    t.ok(PSE.playParry(dead) == false, "a dead NPC parried")
    t.ok(PSE.playParry(down) == false, "a downed NPC parried")
    t.ok(PSE.playParry(nil) == false, "nil parried")
    t.eq(PSE.parryCount, before, "parries counted")
end)

test("a zombie-bodied NPC keeps Photon Sword's own parry", function(t)
    local zombie = t.zombie(3, 0)
    local before = PSE.parryCount
    PS.playNpcParry(zombie)
    t.eq(zombie:getBumpType(), "PSParry", "the zombie's BumpType")
    t.eq(PSE.parryCount, before, "the EoH parry ran for a zombie")
end)

---------------------------------------------------------------------------------------------------
-- On a real EoH NPC
---------------------------------------------------------------------------------------------------

test("a calm EoH NPC with a photon sword is ready", function(t)
    local found = nil
    PSEDevKit.calm(function(npc) found = npc end)
    t.need(t.waitFor(function() return found ~= nil end, 15000), "EoH didn't spawn the calm NPC (see the console)")
    calm = found
    t.ok(PSE.isNpc(calm), "not an EoH NPC")
    t.ok(PS.isIgnited(calm:getPrimaryHandItem()), "not holding a lit photon sword")
    t.wait(1500) -- let it settle where it stands
end, 30000)

test("EoH NPCs are found, though they're not in the cell's survivor list", function(t)
    local npc = npcOf(t)
    local inBodies, inScan, inSurvivors = false, false, false
    for _, body in ipairs(PSE.bodies()) do inBodies = inBodies or body == npc end
    t.need(inBodies, "Style Framework's EoH bodies don't list the calm NPC")
    local seen = false
    SF.forEachNpc(function(body, kind) seen = seen or (body == npc and kind == "echoes") end)
    t.ok(seen, "SF.forEachNpc doesn't find the calm NPC as an echoes NPC")
    -- Photon Sword's own NPC scan (lit blades, blocks, the npcBlock relay) must see it too.
    -- It rescans at most every 500 ms (NPC_SCAN_MS), so a body that just took up its sword shows on the next one.
    t.ok(t.waitFor(function() return PS.forEachNpcHolder(function() end)[npc] == true end, 1500),
        "Photon Sword's NPC scan doesn't see the calm NPC in 1.5 s (held: "
        .. tostring(npc:getPrimaryHandItem() and npc:getPrimaryHandItem():getFullType()) .. ")")
    local list = getCell():getSurvivorList()
    for i = 0, list:size() - 1 do inSurvivors = inSurvivors or list:get(i) == npc end
    print("[PSETest] the calm NPC is " .. (inSurvivors and "" or "not ") .. "in the cell's survivor list")
end)

test("the parry plays the PS_SurvivorParry node to its end", function(t)
    if not PSE.PARRY_ENABLED then t.skip("the survivor parry is off (PS.SURVIVOR_PARRY)") end
    local npc = npcOf(t)
    settle(t, npc)
    local seen = {}
    for try = 1, TRIES do
        t.need(PSE.playParry(npc), "the NPC can't parry (dead or down)")
        t.eq(npc:getHitReaction(), PSE.PARRY_REACTION, "the hit reaction")
        local o = outcome(t, npc)
        if o.how == "played" then
            t.ok(o.entered, "the reaction ended without the NPC reaching the hitreaction state")
            -- The clip is 0.9 s; the node's event fires at its end, give or take a frame and the blend.
            t.ok(o.ms >= 500 and o.ms <= 1400, "ended after " .. o.ms .. " ms, not about the clip's 900")
            return
        end
        t.need(o.how ~= "stuck", "the PS_SurvivorParry node never ended the parry: " .. PSEDevKit.describeParry(o))
        seen[#seen + 1] = PSEDevKit.describeParry(o)
        if try < TRIES then t.wait(BETWEEN_MS) end
    end
    t.skip("another hit reaction cut off every try: " .. table.concat(seen, "; "))
end, 60000)

test("a photon sword strike the NPC blocks plays its parry", function(t)
    if not PSE.PARRY_ENABLED then t.skip("the survivor parry is off (PS.SURVIVOR_PARRY)") end
    local npc = npcOf(t)
    settle(t, npc)
    t.wait(BETWEEN_MS)
    local seen = {}
    for try = 1, TRIES do
        local r = PSEDevKit.blockStrike(npc)
        t.need(r.hookRan, "Photon Sword's guard didn't see the hit (is Style Framework loaded?)")
        t.need(r.parried, "the strike wasn't blocked into a parry (blocked=" .. tostring(r.blocked) .. ")")
        t.ok(r.blocked, "the blocked strike still hurt the NPC")
        t.eq(npc:getHitReaction(), PSE.PARRY_REACTION, "the hit reaction after the block")
        local o = outcome(t, npc)
        if o.how == "played" then return end
        t.need(o.how ~= "stuck", "the PS_SurvivorParry node never ended the parry: " .. PSEDevKit.describeParry(o))
        seen[#seen + 1] = PSEDevKit.describeParry(o)
        if try < TRIES then t.wait(BETWEEN_MS) end
    end
    t.skip("the blocks parried, but another hit reaction cut off every parry: " .. table.concat(seen, "; "))
end, 60000)

---------------------------------------------------------------------------------------------------
-- Multiplayer, with the network sides stubbed
---------------------------------------------------------------------------------------------------

test("a multiplayer server leaves the parry to its clients", function(t)
    local npc = npcOf(t)
    settle(t, npc)
    local before = PSE.parryCount
    as(t, "server", function() PS.playNpcParry(npc) end)
    t.eq(PSE.parryCount, before, "the server played a parry")
    t.ok(PS.parrying(npc, 1000), "the server didn't note the parry")
end)

test("a multiplayer client plays the parry the server relays", function(t)
    if not PSE.PARRY_ENABLED then t.skip("the survivor parry is off (PS.SURVIVOR_PARRY)") end
    local npc = npcOf(t)
    settle(t, npc)
    t.wait(BETWEEN_MS)
    local before = PSE.parryCount
    -- What a client does with the reaction the server relays (Style Framework's npcReaction command).
    as(t, "client", function()
        SF._Npcs.onServerCommand("StyleFramework", "npcReaction", { id = npc:getOnlineID(), reaction = PS.PARRY_REACTION })
    end)
    t.eq(PSE.parryCount, before + 1, "parries the client played")
    t.eq(npc:getHitReaction(), PSE.PARRY_REACTION, "the client's hit reaction")
end, 30000)
