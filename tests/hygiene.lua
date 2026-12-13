-- Hygiene-extracted stance and powers-tick tests (invoked from tests/offline.lua)
return function(check, here, shared, PS, SF)
-- The ready stance's parry and beckon (PS_Stance.lua) play only while it's the aim pose shown, local or relayed.
do
    local client = here .. "/PhotonSword/Contents/mods/PhotonSwordSF/42/media/lua/client/PhotonSword/PS_Stance.lua"
    local was = { Events = Events, IsoPlayer = IsoPlayer, ZombRand = ZombRand, options = PhotonSwordOptions,
        holds = PS.holdsIgnited, yields = PS.yieldsStance, ready = PS.readyStance, parrying = PS.parrying,
        now = SF.now, aim = PS.AIM_POSE, require = require }
    local onUpdate
    Events = { OnPlayerUpdate = { Add = function(fn) onUpdate = fn end }, OnTick = { Add = function() end } }
    IsoPlayer = { isLocalPlayer = function() return true end }
    PhotonSwordOptions = { beckonChance = { getValue = function() return 100 end } }
    PS.AIM_POSE = "photonsword.aim"
    require = function(name)
        if name == "PhotonSword/PS_Options" or name == "PhotonSword/PS_Style" then return true end
        return was.require(name)
    end
    local yields, parrying = false, false
    PS.holdsIgnited = function() return true end
    PS.yieldsStance = function() return yields end
    PS.readyStance = function() return true end
    PS.parrying = function() return parrying end
    local vars = {}
    local p = { setVariable = function(_, n, v) vars[n] = v end, getVariableString = function(_, n) return vars[n]
        or "" end,
        isPlayerMoving = function() return false end, getPrimaryHandItem = function() end,
        getSecondaryHandItem = function() end }
    SF.roll = 0
    assert(loadfile(client))()
    require = was.require
    local function at(ms) SF.now = ms onUpdate(p) end
    parrying = true
    at(0) at(3000)
    check(vars.PSParry == false and vars.PSBeckon == false, "stance: with the game's aim, no parry or beckon")
    vars.SFAimPose = "photonsword.aim"
    at(3100)
    check(vars.PSParry == true, "stance: in the picked ready stance, the parry shows")
    at(6200)
    check(vars.PSBeckon == true, "stance: and the beckon")
    yields = true
    at(6300)
    check(vars.PSParry == false and vars.PSBeckon == false, "stance: out while another mod's animation has the sword")
    Events, IsoPlayer, ZombRand, PhotonSwordOptions = was.Events, was.IsoPlayer, was.ZombRand, was.options
    PS.holdsIgnited, PS.yieldsStance, PS.readyStance, PS.parrying = was.holds, was.yields, was.ready, was.parrying
    SF.now, PS.AIM_POSE = was.now, was.aim
end

-- The powers' OnTick handler runs as the game runs it: without next() (gm-xdo.b.1).
do
    local was, tick = Events, nil
    Events = { OnTick = { Add = function(fn) tick = fn end } }
    dofile(shared .. "PhotonSword/PS_PowersMore.lua")
    Events = was
    check(tick ~= nil, "powers tick: PS_PowersMore registers an OnTick handler")
    local ok, err = pcall(tick)
    check(ok, "powers tick: runs without next(): " .. tostring(err))
end

end
