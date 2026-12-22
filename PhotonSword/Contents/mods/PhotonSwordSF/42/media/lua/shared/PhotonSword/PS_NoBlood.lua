require "PhotonSword/PS_Core"

-- An ignited blade cauterizes as it cuts, so it never shows blood. The game raises a held
-- weapon's blood level on hits (IsoGameCharacter.addBlood) with no item-script switch to stop it,
-- so each side keeps its own copy of a held blade clean. Hilts are left alone, and igniting or
-- extinguishing creates a fresh item, so blood never carries across.

local PS = PhotonSword

local function onPlayerUpdate(playerObj)
    local blade = PS.getHeld(playerObj)
    if blade and PS.isIgnited(blade) then
        if blade:getBloodLevel() > 0 then
            blade:setBloodLevel(0)
        end
        -- Pre-existing ignited blades from older saves may still carry a Sharpness attribute; keep them at 1.0
        -- until extinguished and re-ignited (newly created blades have no Sharpness attribute at all).
        if blade.hasSharpness and blade:hasSharpness() and blade.getSharpness and blade.setSharpness
                and blade:getSharpness() < 1.0 then
            blade:setSharpness(1.0)
        end
        PS.applyNoWornItemDamage(blade)
    end
end

Events.OnPlayerUpdate.Add(onPlayerUpdate)

-- NPCs' blades (Bandits, Project A-Life): each client cleans the ones it draws, every NPC_MS
-- (blood only rises on a hit, so a check per frame buys nothing).
local NPC_MS = 100
local cleanedMs = 0

if not isServer() then
    Events.OnTick.Add(function()
        local now = getTimestampMs()
        if now - cleanedMs < NPC_MS then return end
        cleanedMs = now
        PS.forEachNpcWielder(onPlayerUpdate)
    end)
end
