-- Programmatic in-game trailer choreographer for Photon Sword (dev kit only; excluded from --release).
--
-- Usage from the PZ debug Lua console (stand in a house room with a closed window and a table nearby):
--   PSTrailer.run()            -- stages the room and rolls the full sequence automatically
-- PSTrailer.run("Green")     -- same, with a specific crystal color (Blue, Green, Red, Purple, Yellow, Orange, Cyan,
-- White)
--   PSTrailer.stage("Blue")    -- only stages the hilt on the table (inspect framing first, then PSTrailer.action())
--   PSTrailer.action()         -- starts the choreography after stage()
--   PSTrailer.stop()           -- aborts a running sequence and restores player state
--
-- Tip: pass a lead time in ms (default 2000) so you have time to close the debug console and press V to hide the HUD:
--   PSTrailer.run("Blue", 2500)
require "PhotonSword/PS_Core"
require "PhotonSword/PS_Powers"
require "PhotonSword/PS_PowersMore"
local PS = PhotonSword
local SF = require "StyleFramework/SF_API"

PSTrailer = PSTrailer or {}
PSTrailer.color = "Blue"

local state = nil -- active sequence state

local function log(msg)
    print("[PSTrailer] " .. tostring(msg))
end

local function facePoint(p, tx, ty)
    local dx, dy = tx - p:getX(), ty - p:getY()
    local len = math.sqrt(dx * dx + dy * dy)
    if len > 0.01 and Vector2 and p.setForwardDirection then
        p:setForwardDirection(Vector2.new(dx / len, dy / len))
    end
    if p.faceLocationF then
        p:faceLocationF(tx, ty)
    elseif p.faceLocation then
        p:faceLocation(tx, ty)
    end
end

local function isTableLike(obj)
    local sp = obj and obj.getSprite and obj:getSprite()
    local props = sp and sp:getProperties()
    if props and props.Is and (props:Is("IsTable") or props:Is("IsTableTop")) then
        return true
    end
    local name = sp and sp:getName() or ""
    return name:find("furniture_tables", 1, true) ~= nil
        or name:find("fixtures_counters", 1, true) ~= nil
end

-- Find nearest window and nearest table with clear line of sight from the player (same room).
local function scanRoom(p, radius)
    local cell = getCell()
    local px, py, pz = p:getX(), p:getY(), math.floor(p:getZ())
    local ix, iy = math.floor(px), math.floor(py)
    local pSq = cell:getGridSquare(ix, iy, pz)
    local pRoom = pSq and pSq:getRoom() or nil
    local bestWin, bestWinD = nil, 1e9
    local bestTab, bestTabD = nil, 1e9
    for dx = -radius, radius do
        for dy = -radius, radius do
            local sx, sy = ix + dx, iy + dy
            local sq = cell:getGridSquare(sx, sy, pz)
            if sq then
                local d2 = dx * dx + dy * dy
                local tx, ty = sx + 0.5, sy + 0.5
                local sameRoom = (pRoom == nil) or (sq:getRoom() == pRoom)
                local objs = sq:getObjects()
                for i = 0, objs:size() - 1 do
                    local o = objs:get(i)
                    if instanceof(o, "IsoWindow") and d2 < bestWinD and SF.clearLine(px, py, tx, ty, pz) then
                        bestWin = { obj = o, sq = sq, x = sx, y = sy }
                        bestWinD = d2
                    elseif sameRoom and d2 >= 2 and d2 < bestTabD and isTableLike(o)
                            and SF.clearLine(px, py, tx, ty, pz) then
                        bestTab = { sq = sq, x = sx, y = sy }
                        bestTabD = d2
                    end
                end
            end
        end
    end
    return bestWin, bestTab
end

-- Create an unlit, charged, crystal-fitted Photon Sword hilt so Pull auto-ignites it on arrival.
local function makeChargedHilt(color)
    local hilt = instanceItem(PS.HILT_TYPE)
    if not hilt then return nil end
    local col = color or PSTrailer.color or "Blue"
    PS.setCharge(hilt, 1.0)
    PS.fitCrystal(hilt, col)
    return hilt
end

local function useAimed(p, abilityId, x, y, z, target)
    local prev = SF.abilityAimPoint
    SF.abilityAimPoint = function()
        return { x = x, y = y, z = z, aimed = true, target = target }
    end
    local ok, why = SF.useAbility(p, abilityId)
    SF.abilityAimPoint = prev
    if not ok then
        log("ability " .. tostring(abilityId) .. " refused: " .. tostring(why))
    end
    return ok, why
end

local function pickLeapZombie(p, list) -- luacheck: ignore (for the leap shot commented out below)
    local bestFar, farD = nil, 0
    local bestNear, nearD = nil, 1e9
    for _, z in ipairs(list or {}) do
        if z and not z:isDead() then
            local d = z:DistTo(p)
            if d >= 2.0 and d <= 5.5 and d < nearD then
                bestNear, nearD = z, d
            end
            if d > farD and d <= 6.0 then
                bestFar, farD = z, d
            end
        end
    end
    return bestNear or bestFar
end

local function nearestZombie(p, list)
    local best, bestD = nil, 1e9
    for _, z in ipairs(list or {}) do
        if z and not z:isDead() then
            local d = z:DistTo(p)
            if d < bestD then
                best, bestD = z, d
            end
        end
    end
    return best
end

function PSTrailer.stop()
    if state then
        local p = state.player
        if p then
            if SF.setHeavyMode then pcall(SF.setHeavyMode, p, false) end
            if state.wasInvincible ~= nil and p.setInvincible then
                pcall(function() p:setInvincible(state.wasInvincible) end)
            end
        end
        state = nil
        log("stopped")
    end
end

-- Stage the room: learn powers, enable wall-breaking sandbox rules, empty hands, and place the hilt on a visible table.
function PSTrailer.stage(color)
    PSTrailer.stop()
    local p = getSpecificPlayer(0)
    if not p then
        log("no local player")
        return nil
    end
    if color then PSTrailer.color = color end
    SandboxVars.PhotonSword = SandboxVars.PhotonSword or {}
    SandboxVars.PhotonSword.CutWalls = true
    SandboxVars.PhotonSword.CutDoorsAndWindows = true
    SandboxVars.PhotonSword.PushBreaksDoorsAndWindows = true
    SandboxVars.PhotonSword.PushCooldown = 0
    SandboxVars.PhotonSword.PullCooldown = 0
    SandboxVars.PhotonSword.LeapCooldown = 0
    for _, rec in ipairs({ "PS_Power_Pull", "PS_Power_Leap", "PS_Power_Push" }) do
        if not p:isRecipeKnown(rec) then p:learnRecipe(rec) end
    end
    p:setPrimaryHandItem(nil)
    p:setSecondaryHandItem(nil)
    if SF.setHeavyMode then SF.setHeavyMode(p, false) end

    local win, tab = scanRoom(p, 7)
    local px, py, pz = p:getX(), p:getY(), math.floor(p:getZ())
    local hiltSq, hiltX, hiltY, hiltZ
    if tab then
        hiltSq, hiltX, hiltY, hiltZ = tab.sq, tab.x + 0.5, tab.y + 0.5, 0.45
    else
        -- Fallback: find a clear floor square 2-3 tiles away in line of sight.
        local dirs = { { 3, 0 }, { -3, 0 }, { 0, 3 }, { 0, -3 }, { 2, 2 }, { -2, 2 }, { 2, -2 }, { -2, -2 } }
        for _, d in ipairs(dirs) do
            local sx, sy = math.floor(px) + d[1], math.floor(py) + d[2]
            local sq = getCell():getGridSquare(sx, sy, pz)
            if sq and sq:isFree(false) and SF.clearLine(px, py, sx + 0.5, sy + 0.5, pz) then
                hiltSq, hiltX, hiltY, hiltZ = sq, sx + 0.5, sy + 0.5, 0.05
                break
            end
        end
    end
    local hilt = makeChargedHilt(PSTrailer.color)
    if hilt and hiltSq then
        hiltSq:AddWorldInventoryItem(hilt, 0.5, 0.5, hiltZ)
        log("placed charged " .. tostring(PSTrailer.color) .. " hilt at " .. math.floor(hiltX) .. ","
            .. math.floor(hiltY))
    end
    state = {
        player = p,
        wasInvincible = p.isInvincible and p:isInvincible() or false,
        win = win,
        hiltX = hiltX,
        hiltY = hiltY,
        hiltZ = pz,
        zombies = {},
        running = false,
        step = 0,
    }
    log("staged (window=" .. tostring(win ~= nil) .. " table=" .. tostring(tab ~= nil)
        .. "). Run PSTrailer.action() when ready.")
    return state
end

-- Roll the choreographed sequence. Optional leadMs gives you time to close the console and press V.
function PSTrailer.action(leadMs)
    if not state then
        PSTrailer.stage(PSTrailer.color)
    end
    if not state then return end
    local p = state.player
    if p and p.setInvincible then
        state.wasInvincible = p:isInvincible()
        p:setInvincible(true)
    end
    state.running = true
    state.step = 1
    state.t0 = getTimestampMs() + (tonumber(leadMs) or 1500)
    log("rolling in " .. tostring(tonumber(leadMs) or 1500) .. " ms (close console & press V to hide HUD)")
end

function PSTrailer.run(color, leadMs)
    PSTrailer.stage(color)
    PSTrailer.action(leadMs or 2000)
end

local function spawnHordeAtWindow(st)
    local p = st.player
    local pz = math.floor(p:getZ())
    local sx, sy
    if st.win then
        if st.win.obj and not st.win.obj:isSmashed() then
            st.win.obj:smashWindow()
        end
        sx, sy = st.win.x, st.win.y
    else
        sx, sy = math.floor(p:getX()) + 4, math.floor(p:getY())
    end
    local offsets = { { 0, 0 }, { 1, 0 }, { 0, 1 }, { -1, 0 } }
    for _, off in ipairs(offsets) do
        local list = addZombiesInOutfit(sx + off[1], sy + off[2], pz, 1, nil, 0)
        if list and list:size() > 0 then
            local z = list:get(0)
            if z then
                z:setTarget(p)
                if z.pathToCharacter then pcall(function() z:pathToCharacter(p) end) end
                st.zombies[#st.zombies + 1] = z
            end
        end
    end
    log("beat 1: window smashed & " .. #st.zombies .. " zombies spawned")
end

local function onTick()
    if not state or not state.running then return end
    local p = state.player
    if not p or p:isDead() then
        PSTrailer.stop()
        return
    end
    local elapsed = getTimestampMs() - state.t0
    if elapsed < 0 then return end

    if state.step == 1 and elapsed >= 0 then
        state.step = 2
        spawnHordeAtWindow(state)
    elseif state.step == 2 and elapsed >= 700 then
        state.step = 3
        if state.hiltX and state.hiltY then
            facePoint(p, state.hiltX, state.hiltY)
            log("beat 2: facing hilt on table")
        end
    elseif state.step == 3 and elapsed >= 1200 then
        state.step = 4
        if state.hiltX and state.hiltY then
            facePoint(p, state.hiltX, state.hiltY)
            useAimed(p, PS.PULL_ID, state.hiltX, state.hiltY, state.hiltZ, nil)
            log("beat 3: Force Pull hilt + auto-ignite")
        end
    elseif state.step == 4 and elapsed >= 2500 then
        state.step = 5
		-- Skip the leap
        --[[ local z = pickLeapZombie(p, state.zombies)
        local tx, ty
        if z then
            tx, ty = z:getX(), z:getY()
            state.leapTarget = z
        elseif state.win then
            tx, ty = state.win.x + 0.5, state.win.y + 0.5
        end
        if tx and ty then
            facePoint(p, tx, ty)
            local dx, dy = tx - p:getX(), ty - p:getY()
            local dist = math.max(1, math.sqrt(dx * dx + dy * dy))
            local lx = tx - (dx / dist) * 0.85
            local ly = ty - (dy / dist) * 0.85
            useAimed(p, PS.LEAP_ID, lx, ly, math.floor(p:getZ()), nil)
            log("beat 4: Force Leap toward zombie")
        end -- ]]
    elseif state.step == 5 and elapsed >= 3250 then
        state.step = 6
        local z = (state.leapTarget and not state.leapTarget:isDead()) and state.leapTarget
            or nearestZombie(p, state.zombies)
        if z then
            facePoint(p, z:getX(), z:getY())
        end
        if p.AttemptAttack then pcall(function() p:AttemptAttack() end) end
        log("beat 4b: sword strike")
    elseif state.step == 6 and elapsed >= 4250 then
        state.step = 7
        local wx = state.win and (state.win.x + 0.5) or (p:getX() + 4)
        local wy = state.win and (state.win.y + 0.5) or p:getY()
        facePoint(p, wx, wy)
        if SF.setHeavyMode then SF.setHeavyMode(p, true) end
        useAimed(p, PS.PUSH_ID, wx, wy, math.floor(p:getZ()), nil)
        log("beat 5: Heavy Force Push — walls blown out & zombies launched!")
    elseif state.step == 7 and elapsed >= 5500 then
        log("complete!")
        PSTrailer.stop()
    end
end

if Events and Events.OnTick then
    Events.OnTick.Add(onTick)
end

return PSTrailer
