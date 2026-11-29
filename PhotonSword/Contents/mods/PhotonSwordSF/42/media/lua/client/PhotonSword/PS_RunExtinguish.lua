-- A lit photon sword goes out, and relights after, while its holder:
--   - runs or sprints (the Extinguish While Running sandbox option): it relights when the run ends. A run's hilt
--     plays vanilla's one-handed run;
--   - sneaks without aiming (Extinguish While Sneaking), so its glow and hum don't give them away: it relights when
--     they aim, or stop sneaking.
-- Neither while another mod's stance yield holds (PS.addStanceYield); then the sword stays lit.
-- Both go through the toggle action (ISPhotonSwordToggle), so the swap runs with server authority (and reaches
-- every player in multiplayer) and plays the ignite and extinguish sounds; the action doesn't stop a run or a sneak.
-- The blade relights in the color it had (the swap keeps the item's modData), and only if it was this that put it
-- out: a sword lit again by hand stays lit, one put away or dropped isn't relit, and one this put out relights even
-- if its option is turned off meanwhile. PS.toggleTrace = true prints each automatic toggle.

require "PhotonSword/PS_Core"
require "TimedActions/ISPhotonSwordToggle"

local PS = PhotonSword
PS.toggleTrace = PS.toggleTrace or false
local doused = setmetatable({}, { __mode = "k" })  -- player -> why this put their sword out ("run", "sneak")

local function toggling(player)
    local queue = ISTimedActionQueue.queues[player]
    if not queue then return false end
    for _, action in ipairs(queue.queue) do
        if action.Type == "ISPhotonSwordToggle" then return true end
    end
    return false
end

local function toggle(player, item, ignite, why)
    local action = ISPhotonSwordToggle:new(player, item, ignite)
    action.useProgressBar = false
    ISTimedActionQueue.add(action)
    if PS.toggleTrace then
        print("[PhotonSword] auto_toggle ignite=" .. tostring(ignite) .. " why=" .. tostring(why) ..
            " player=" .. tostring(player:getPlayerNum()))
    end
end

-- Why the sword should be out now ("run", "sneak"), whatever it is: nil when nothing puts it out.
local function reasonOut(player)
    if player:isRunning() or player:isSprinting() then
        return PS.extinguishesWhileRunning() and "run" or nil
    end
    if player:isSneaking() and not player:isAiming() then
        return PS.extinguishesWhileSneaking() and "sneak" or nil
    end
    return nil
end

Events.OnPlayerUpdate.Add(function(player)
    if not IsoPlayer.isLocalPlayer(player) or player:isDead() then return end
    if toggling(player) then return end
    local item = PS.getHeld(player)
    local why = reasonOut(player)
    if why and not doused[player] then
        if PS.isIgnited(item) and not PS.yieldsStance(player) then
            doused[player] = why
            toggle(player, item, false, why)
        end
    elseif doused[player] and not player:isRunning() and not player:isSprinting() and
            not (player:isSneaking() and not player:isAiming()) then
        -- Relit only once nothing would put it out, whatever the options say now.
        doused[player] = nil
        if item and not PS.isIgnited(item) and PS.hasCrystal(item) and PS.getCharge(item) > 0 then
            toggle(player, item, true, "relight")
        end
    end
end)
