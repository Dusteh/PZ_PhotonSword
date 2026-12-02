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
require "PhotonSword/PS_Powers"
require "PhotonSword/PS_PowersMore"
local SF = require "StyleFramework/SF_NpcAbilities"
local PS = PhotonSword

local DEFAULT_CHANCE = 2

local function settings()
    return SandboxVars and SandboxVars.PhotonSword or {}
end

if SF.registerNpcApplyList then
    SF.registerNpcApplyList("photonsword", {
        name = "Photon Sword",
        description = "Selected factions' NPCs always carry an ignited Photon Sword and know 1-2 Photon Powers.",
        colour = { 0.4, 0.85, 1.0 },
        sandboxOption = "PhotonSword.NpcApplyFactions",
        sandbox = function() return settings().NpcApplyFactions or "" end,
    })
end

SF.addNpcWeapon("photonsword", {
    type = PS.BLADE_TYPE,
    applyList = "photonsword",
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

-- NPC Force Powers (SF_NpcAbilities.lua): NPCs carrying a photon sword deterministically learn 1-2 Force Powers
-- at NpcPowerChance (default 50%) and cast them in combat across every NPC mod Style Framework supports.
local DEFAULT_POWER_CHANCE = 50

local function holdingPhotonSword(npc)
    return PS.getHeld and PS.getHeld(npc) ~= nil
end

if SF.enableNpcAbility and SF.registerNpcAbilityKit then
    SF.enableNpcAbility(PS.PUSH_ID, {
        role = "offense",
        chance = 0,
        range = 4,
        cooldown = 8,
        heavyChance = 20,
        requires = holdingPhotonSword,
        shouldUse = function(npc, ctx)
            if not ctx.target or ctx.dist > 4 then return false end
            local dx = ctx.target:getX() - npc:getX()
            local dy = ctx.target:getY() - npc:getY()
            local len = math.sqrt(dx * dx + dy * dy)
            if len < 0.01 then dx, dy = 1, 0 else dx, dy = dx / len, dy / len end
            return true, ctx.target, nil, { dx = dx, dy = dy }
        end,
    })
    SF.enableNpcAbility(PS.STORM_ID, {
        role = "offense",
        chance = 0,
        range = 8,
        cooldown = 15,
        heavyChance = 15,
        requires = holdingPhotonSword,
    })
    SF.enableNpcAbility(PS.FEAR_ID, {
        role = "control",
        chance = 0,
        range = 6,
        cooldown = 25,
        heavyChance = 10,
        requires = holdingPhotonSword,
    })
    SF.registerNpcAbilityKit("photonsword_user", {
        applyList = "photonsword",
        chance = function()
            return tonumber(settings().NpcPowerChance) or DEFAULT_POWER_CHANCE
        end,
        minAbilities = 1,
        maxAbilities = 2,
        abilities = { PS.PUSH_ID, PS.STORM_ID, PS.FEAR_ID },
        requires = holdingPhotonSword,
    })
end

return PS
