require "PhotonSword/PS_Core"
local SF = require "StyleFramework/SF_Npcs"

-- NPCs carry their photon sword dark: the item stays the ignited blade and only its model is the hilt's
-- (client/PhotonSword/PS_NpcBlades.lua), and that model is saved with the item. So a blade taken from an NPC,
-- looted from its corpse or picked up where it fell, would show the hilt while ignited. A real player who equips an
-- ignited blade gets its lit model back. OnEquipPrimary fires on every side that sets a hand (the server, each
-- client drawing the player), so each fixes its own copy and nothing needs relaying.

local PS = PhotonSword

local function log(event, fields)
    local parts = { "[PhotonSword] " .. event }
    local keys = {}
    for k in pairs(fields or {}) do keys[#keys + 1] = k end
    table.sort(keys)
    for _, k in ipairs(keys) do parts[#parts + 1] = k .. "=" .. tostring(fields[k]) end
    print(table.concat(parts, " "))
end

-- Gives an ignited blade a real player holds its lit model if it shows another (the hilt an NPC left it with).
-- Returns whether it changed anything.
function PS.catchUpHeldModel(character, item)
    if not character or not item or not instanceof(character, "IsoPlayer") or SF.isNpc(character) then return false end
    if not PS.isIgnited(item) then return false end
    local model = "PhotonSword_Blade_" .. PS.getBladeColor(item)
    local was = item:getWeaponSprite()
    if was == model then return false end
    PS.applyBladeColor(item)
    character:resetEquippedHandsModels()
    log("blade_model_restored", { was = was, now = model })
    return true
end

if Events and Events.OnEquipPrimary then
    Events.OnEquipPrimary.Add(PS.catchUpHeldModel)
end
