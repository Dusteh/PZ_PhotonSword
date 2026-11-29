-- NPCs who carry a photon sword, from every NPC mod Style Framework knows (Echoes of Humanity, Project A-Life,
-- Bandits): an NPC who carries a melee weapon carries the ignited photon sword instead at the NPC Photon Sword
-- Chance, rolled once from its id so it keeps its answer however often its mod rebuilds it (SF.addNpcWeapon). Each
-- sword its mod makes for it is readied as an NPC's (PS.issueNpcBlade: the damage multiplier and its blade color,
-- the NPC Blade Color option). Neither type turns up in an NPC mod's own loot (Project A-Life's mod loot scan would
-- put the blade in its top tier). The light, hum and clean blade are PS_NpcBlades.lua's; a dropped sword gets a
-- battery when a player picks it up (PS_PowerDrain.lua).
--
-- An NPC's parry (PS.playNpcParry, PS_Deflect.lua) is a Style Framework NPC reaction: BumpType PSParry on a zombie
-- body (the PS_parry zombie node), one of Project A-Life's own presets for its NPCs, and on a survivor body (Echoes
-- of Humanity's) hit reaction PSParry (the PS_SurvivorParry player node), drawn on the clients in multiplayer.
require "PhotonSword/PS_Core"
local SF = require "StyleFramework/SF_NpcMods"
local PS = PhotonSword

local DEFAULT_CHANCE = 2

local function settings()
    return SandboxVars and SandboxVars.PhotonSword or {}
end

SF.addNpcWeapon("photonsword", {
    type = PS.BLADE_TYPE,
    chance = function()
        return tonumber(settings().NpcSpawnChance) or DEFAULT_CHANCE
    end,
    issue = function(blade, npcId)
        PS.issueNpcBlade(blade, npcId and PS.npcBladeColor(npcId, settings().NpcBladeColor) or nil)
    end,
    keepOutOfLoot = { PS.HILT_TYPE, PS.BLADE_TYPE },
})

-- The parry on survivor bodies never showed reliably on Echoes of Humanity's NPCs in game (2026-11-25), so it's off:
-- their blocked strikes still block, with spark and sound, without the animation. True plays PS_SurvivorParry.
PS.SURVIVOR_PARRY = false

PS.PARRY_REACTION = "photonsword.parry"
SF.registerNpcReaction(PS.PARRY_REACTION, {
    bumpType = "PSParry",
    hitReaction = PS.SURVIVOR_PARRY and "PSParry" or nil,
    ms = 850, -- PS_Parry, less its blend back
})

return PS
