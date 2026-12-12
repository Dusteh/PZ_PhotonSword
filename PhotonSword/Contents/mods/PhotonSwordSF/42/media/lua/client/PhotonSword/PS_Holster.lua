require "PhotonSword/PS_Core"
require "PhotonSword/PS_Options"
require "TimedActions/ISPhotonSwordToggle"
require "TimedActions/ISUnequipAction"
require "TimedActions/ISAttachItemHotbar"

-- Auto-extinguish: a blade that goes back on the hotbar (holstered from the hands, or attached
-- to a slot while out of the hands) queues a normal extinguish action, so the swap still runs
-- with server authority and keeps the hotbar binding (see PS.swap).

local PS = PhotonSword
local PSO = PhotonSwordOptions

local function queueExtinguish(character, item)
    if not PSO.extinguishOnHolster:getValue() then return end
    if PS.isThrowing and PS.isThrowing(character) then return end
    if not PS.isIgnited(item) or item:getAttachedSlot() < 0 then return end
    ISTimedActionQueue.add(ISPhotonSwordToggle:new(character, item, false))
end

-- Wraps vanilla's perform(): the original's arguments and results pass through, its errors propagate untouched.
-- A missing target is logged and left alone; _psHolsterHooked keeps a Lua reload from wrapping twice.
local function wrapPerform(class, name, after)
    if type(class) ~= "table" or type(class.perform) ~= "function" then
        print("[PhotonSword] hook_target_missing note=\"not found; not patched\" target=" .. name .. ".perform")
        return false
    end
    if class._psHolsterHooked then return true end
    class._psHolsterHooked = true
    local original = class.perform
    class.perform = function(self, ...)
        local character, item = self.character, self.item
        local results = PS.pack(original(self, ...))
        after(character, item)
        return unpack(results, 1, results.n)
    end
    return true
end

-- Installed on OnGameStart, once vanilla's timed actions have loaded; returns whether each was patched.
function PS.installHolsterHooks()
    -- perform() runs before complete() takes the item out of the hands, so don't check hands here:
    -- an unequip that reaches perform() always finishes, and the extinguish queues right after it.
    local unequip = wrapPerform(ISUnequipAction, "ISUnequipAction", queueExtinguish)
    -- Attaching doesn't change hands, so a blade still held here stays lit until it's put away.
    local attach = wrapPerform(ISAttachItemHotbar, "ISAttachItemHotbar", function(character, item)
        if not character:isHandItem(item) then
            queueExtinguish(character, item)
        end
    end)
    return unequip, attach
end

Events.OnGameStart.Add(PS.installHolsterHooks)
