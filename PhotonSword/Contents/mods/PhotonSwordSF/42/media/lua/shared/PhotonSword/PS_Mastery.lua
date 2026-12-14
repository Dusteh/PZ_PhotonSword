-- Force Mastery: Photon Sword's own base skill (42/media/perks.txt), 0 to 10 in the Skills panel, built on
-- Style Framework's SF.registerMastery (same pattern as Awakened's AWK_Magick.lua). Every Photon Power that
-- affects a target trains it (for as much as it gives its track), and every ignited photon blade strike trains
-- it too. Tracks and enhancements work as ever: Force Mastery multiplies with them.
--
--   PS.masteryLevel(character)        0 to 10 (an NPC's is 0)
--   PS.mastery(character, name)       multiplier at their level: "power" or "reach"
--   PS.gripHeavyRadius(character)     Heavy Grip AoE radius in tiles, scaling with Force Mastery level
--   PS.gripHeavyMaxTargets(character) Heavy Grip max simultaneous targets, scaling with Force Mastery level
local SF = require "StyleFramework/SF_Progression"
require "PhotonSword/PS_Core"
local PS = PhotonSword

PS.MASTERY = "photonsword_mastery"
PS.MASTERY_PERK = "PhotonMastery"
PS.MASTERY_XP = 15

local MASTERY_DEFAULTS = {
    MasteryXpRate = 100,
    MasteryPower = 10,
    MasteryReach = 4,
    GripHeavyRadius = 2.0,
    GripHeavyRadiusPerLevel = 0.35,
    GripHeavyMaxTargets = 6,
}

local function masteryOpt(key)
    local v = SandboxVars and SandboxVars.PhotonSword and SandboxVars.PhotonSword[key]
    if v ~= nil then return tonumber(v) or MASTERY_DEFAULTS[key] end
    return MASTERY_DEFAULTS[key]
end
PS.masteryOpt = masteryOpt

local function percent(option)
    return function(level) return 1 + level * masteryOpt(option) / 100 end
end

local function powerWorth(abilityId)
    local ability = SF.getAbility and SF.getAbility(abilityId)
    if not (ability and ability.group == PS.POWER_GROUP) then
        return nil
    end
    local worth = 1
    if SF.findTracksForAbility then
        for _, trackId in ipairs(SF.findTracksForAbility(abilityId)) do
            local track = SF.getProgressionTrack and SF.getProgressionTrack(trackId)
            if track and track.abilityPoints then
                worth = math.max(worth, track.abilityPoints[abilityId] or 0)
            end
        end
    end
    return worth
end

if SF.registerMastery then
    SF.registerMastery{
        id = PS.MASTERY,
        perk = PS.MASTERY_PERK,
        points = powerWorth,
        items = { [PS.BLADE_TYPE] = 1 },
        xp = function() return PS.MASTERY_XP * masteryOpt("MasteryXpRate") / 100 end,
        scales = {
            power = percent("MasteryPower"),
            reach = percent("MasteryReach"),
        },
    }
end

if SF.addItemSkill then
    SF.addItemSkill(PS.BLADE_TYPE, PS.MASTERY_PERK)
end

function PS.masteryLevel(character)
    if not SF.getMasteryLevel then return 0 end
    return SF.getMasteryLevel(character, PS.MASTERY)
end

function PS.mastery(character, name)
    if not SF.masteryScale then return 1 end
    return SF.masteryScale(character, PS.MASTERY, name)
end

function PS.gripHeavyRadius(character)
    local lvl = PS.masteryLevel(character)
    return masteryOpt("GripHeavyRadius") + lvl * masteryOpt("GripHeavyRadiusPerLevel")
end

function PS.gripHeavyMaxTargets(character)
    local lvl = PS.masteryLevel(character)
    return math.max(1, math.floor(masteryOpt("GripHeavyMaxTargets") + math.floor(lvl / 2)))
end

return PS
