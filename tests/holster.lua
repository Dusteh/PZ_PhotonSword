-- Offline tests of the holster wraps (client/PhotonSword/PS_Holster.lua), with vanilla's timed actions stubbed. Run
-- from tests/offline.lua: dofile(...)(check, here). Covers: nothing is wrapped at load, only on OnGameStart; a
-- missing target logs "not found; not patched"; a second install wraps nothing twice; arguments and results pass
-- through; a holstered lit blade queues its extinguish, one attached while still held doesn't.

return function(check, here)
    local PS = PhotonSword
    local saved = { Events = Events, ISUnequipAction = ISUnequipAction, ISAttachItemHotbar = ISAttachItemHotbar,
        ISTimedActionQueue = ISTimedActionQueue, ISPhotonSwordToggle = ISPhotonSwordToggle,
        PhotonSwordOptions = PhotonSwordOptions, isIgnited = PS.isIgnited, isThrowing = PS.isThrowing, pack = PS.pack,
        print = print }
    local queued, lines, started = {}, {}, {}
    local function action()
        return { perform = function(_, ...) return "done", select("#", ...), ... end }
    end
    ISUnequipAction, ISAttachItemHotbar = action(), action()
    ISTimedActionQueue = { add = function(a) queued[#queued + 1] = a end }
    ISPhotonSwordToggle = { new = function(_, character, item, on) return { item = item, on = on } end }
    PhotonSwordOptions = { extinguishOnHolster = { getValue = function() return true end } }
    PS.isIgnited, PS.isThrowing = function(item) return item.lit end, nil
    PS.pack = function(...) return { n = select("#", ...), ... } end -- as PS_Core's (a stub here)
    Events = { OnGameStart = { Add = function(fn) started[#started + 1] = fn end } }
    print = function(s) lines[#lines + 1] = tostring(s) end
    for _, m in ipairs({ "PhotonSword/PS_Options", "TimedActions/ISPhotonSwordToggle", "TimedActions/ISUnequipAction",
        "TimedActions/ISAttachItemHotbar" }) do
        package.preload[m] = function() return true end
    end
    dofile(here .. "/PhotonSword/Contents/mods/PhotonSwordSF/42/media/lua/client/PhotonSword/PS_Holster.lua")

    local function blade(slot) return { lit = true, getAttachedSlot = function() return slot end } end
    local held = {}
    local me = { isHandItem = function(_, item) return held[item] == true end }

    check(not ISUnequipAction._psHolsterHooked and not ISAttachItemHotbar._psHolsterHooked,
        "holster: nothing wrapped at load")
    check(#started == 1, "holster: installs on OnGameStart")
    local unequipOk, attachOk = started[1]()
    check(unequipOk and attachOk, "holster: both targets patched")
    local perform = ISUnequipAction.perform
    PS.installHolsterHooks()
    check(ISUnequipAction.perform == perform, "holster: a second install wraps nothing twice")

    local sword = blade(2)
    local r1, n, a, b = ISUnequipAction.perform({ character = me, item = sword }, "x", nil)
    check(r1 == "done" and n == 2 and a == "x" and b == nil, "holster: unequip arguments and results pass through")
    check(#queued == 1 and queued[1].item == sword and queued[1].on == false, "holster: holstered lit blade goes out")

    local inHand = blade(3)
    held[inHand] = true
    ISAttachItemHotbar.perform({ character = me, item = inHand })
    check(#queued == 1, "holster: attached while still held stays lit")
    ISAttachItemHotbar.perform({ character = me, item = blade(4) })
    check(#queued == 2, "holster: attached from outside the hands goes out")
    ISUnequipAction.perform({ character = me, item = blade(-1) })
    check(#queued == 2, "holster: an unequip off the hotbar queues nothing")

    ISAttachItemHotbar = nil
    ISUnequipAction._psHolsterHooked = nil
    local u2, a2 = PS.installHolsterHooks()
    check(u2 == true and a2 == false, "holster: a missing target is reported, the other still patched")
    check(lines[#lines]:find("hook_target_missing") and lines[#lines]:find("not found; not patched")
        and lines[#lines]:find("target=ISAttachItemHotbar.perform"), "holster: and logged: " .. tostring(lines[#lines]))

    for k, v in pairs(saved) do
        if k == "isIgnited" or k == "isThrowing" or k == "pack" then PS[k] = v else _G[k] = v end
    end
end
