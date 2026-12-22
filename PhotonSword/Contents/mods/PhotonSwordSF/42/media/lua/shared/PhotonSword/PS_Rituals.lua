-- Photon Sword's rituals, on Style Framework's ritual core (SF_Rituals.lua).
--
-- The Meditation Cairn (scripts/entity_ps_cairn.txt): a one-tile stack of stones with a Photon crystal on top. The
-- everyday rites are performed beside it and use it up:
--   Stillness of Mind     the mind clears; Meditate, Sense and Suggestion come back sooner   (Force Mastery 1)
--   Breath of Endurance   endurance comes back while it lasts                                (Force Mastery 1)
--   Cell Attunement       the blade drains its cell slower                                   (Force Mastery 1)
--   Blade Communion       the guard deflects more often; the crystal is focused through      (Force Mastery 2)
--   Heightened Sense      Sense reaches further                                              (Force Mastery 2)
--   Inner Storm           Storm leaps to more targets and strikes harder                     (Force Mastery 4)
-- The Monastic Shrine (PS_Shrine.lua) keeps everything it does, and adds rare rites, never used up:
--   Resonant Focus        Force Mastery XP is doubled for a while                            (Force Mastery 3)
--   Calm of Ages          a day without stress or panic; every power comes back sooner       (Force Mastery 5)
--   Sanctuary of Stillness  the dead keep away from a wide ring around the shrine for days   (Force Mastery 4)
--   Far Sense             the map around the shrine is known                                 (Force Mastery 4)
--
-- Sandbox options (page Photon Sword, section Rituals): RitualEnduranceRegen, RitualSanctuaryRadius,
-- RitualSanctuaryHours, RitualFarSenseRadius. Cooldowns, boon lengths and whether sites are used up are Style
-- Framework's (RitualCooldownMultiplier...). Prepared for multiplayer but untested.
local SF = require "StyleFramework/SF_Rituals"
require "StyleFramework/SF_Mastery"
local PS = require "PhotonSword/PS_Shrine"
require "PhotonSword/PS_Mastery"
require "PhotonSword/PS_Tracks"

PS.CAIRN_SITE = "photonsword_cairn"
PS.SHRINE_RITES = "photonsword_shrine_rites"
PS.CAIRN_PREFIX = "ps_cairn_01_"
local COLOUR = { 0.35, 0.85, 1.0 }
local log = PS.powerLog or function() end

local DEFAULTS = { RitualEnduranceRegen = 1, RitualSanctuaryRadius = 25, RitualSanctuaryHours = 48,
    RitualFarSenseRadius = 250 }

-- A ritual setting from the sandbox (a number), else its default.
function PS.ritualSetting(name)
    local vars = SandboxVars and SandboxVars.PhotonSword
    local value = vars and vars[name]
    if type(value) ~= "number" or value ~= value then
        return DEFAULTS[name]
    end
    return value
end

local function mastery(level)
    return SF.hasMastery(PS.MASTERY, level)
end

PS.PHOTON_CRYSTALS = {}
for _, colour in ipairs({ "Blue", "Green", "Red", "Purple", "Yellow", "Orange", "Cyan", "White" }) do
    PS.PHOTON_CRYSTALS[#PS.PHOTON_CRYSTALS + 1] = "ArtifactParts.PhotonCrystal_" .. colour
end
local function photonCrystal(keep)
    return { types = PS.PHOTON_CRYSTALS, count = 1, keep = keep, name = "UI_PS_Rite_AnyCrystal" }
end
local CANDLE = { type = "Base.Candle", count = 1 }

-- Sites --------------------------------------------------------------------------------------------------------------

SF.registerRitualSite(PS.CAIRN_SITE, {
    name = "UI_PS_Cairn", description = "UI_PS_Cairn_Desc", colour = COLOUR, spritePrefix = PS.CAIRN_PREFIX,
})
SF.registerRitualSite(PS.SHRINE_RITES, { shrine = PS.SHRINE_ID })

-- The cairn's entity script calls this when it's built.
PSCairn = { OnCreate = SF.ritualSiteOnCreate(PS.CAIRN_SITE) }

-- Stats, where the world is kept -------------------------------------------------------------------------------------

local function stats(character)
    if isClient() or not character or not character.getStats or not CharacterStat then
        return nil
    end
    return character:getStats()
end

-- Clears stress and panic (and, with unhappy, unhappiness too).
function PS.ritualCalm(character, unhappy)
    local s = stats(character)
    if not s then return false end
    s:set(CharacterStat.STRESS, CharacterStat.STRESS:getMinimumValue())
    s:set(CharacterStat.PANIC, CharacterStat.PANIC:getMinimumValue())
    if unhappy and CharacterStat.UNHAPPINESS then
        s:set(CharacterStat.UNHAPPINESS, CharacterStat.UNHAPPINESS:getMinimumValue())
    end
    return true
end

-- Gives back percent of full endurance (each game minute of Breath of Endurance).
function PS.ritualBreathe(character, percent)
    local s = stats(character)
    if not s or not CharacterStat.ENDURANCE then return false end
    local now = s:get(CharacterStat.ENDURANCE)
    local max = CharacterStat.ENDURANCE:getMaximumValue()
    s:set(CharacterStat.ENDURANCE, math.min(max, now + max * percent / 100))
    return true
end

-- Boons ----------------------------------------------------------------------------------------------------------------

SF.registerBoon("ps_stillness", { name = "UI_PS_Boon_Stillness", description = "UI_PS_Boon_Stillness_Desc",
    colour = COLOUR, abilities = { PS.MEDITATE_ID, PS.SENSE_ID, PS.SUGGESTION_ID }, stats = { cooldown = -20 },
    onApply = function(character) PS.ritualCalm(character, false) end })

SF.registerBoon("ps_breath", { name = "UI_PS_Boon_Breath", description = "UI_PS_Boon_Breath_Desc",
    colour = { 0.55, 1.0, 0.70 }, stats = {},
    onTick = function(character) PS.ritualBreathe(character, PS.ritualSetting("RitualEnduranceRegen")) end })

SF.registerBoon("ps_cell_attuned", { name = "UI_PS_Boon_Cell", description = "UI_PS_Boon_Cell_Desc",
    colour = { 0.95, 0.90, 0.45 }, tracks = { PS.BLADE_TRACK }, stats = { drain = -40 } })

SF.registerBoon("ps_blade_communion", { name = "UI_PS_Boon_Blade", description = "UI_PS_Boon_Blade_Desc",
    colour = COLOUR, tracks = { PS.BLADE_TRACK }, stats = { guard = 10 } })

SF.registerBoon("ps_heightened_sense", { name = "UI_PS_Boon_Sense", description = "UI_PS_Boon_Sense_Desc",
    colour = PS.MIND_COLOUR, abilities = { PS.SENSE_ID }, stats = { range = 50 } })

SF.registerBoon("ps_inner_storm", { name = "UI_PS_Boon_Storm", description = "UI_PS_Boon_Storm_Desc",
    colour = { 0.65, 0.75, 1.0 }, abilities = { PS.STORM_ID }, stats = { chain = 2, power = 15 } })

SF.registerBoon("ps_resonant_focus", { name = "UI_PS_Boon_Focus", description = "UI_PS_Boon_Focus_Desc",
    colour = COLOUR, stats = { ["xp:" .. PS.MASTERY] = 100 } })

SF.registerBoon("ps_calm_of_ages", { name = "UI_PS_Boon_Calm", description = "UI_PS_Boon_Calm_Desc",
    colour = { 0.80, 0.95, 1.0 }, masteries = { PS.MASTERY }, stats = { cooldown = -15 },
    onApply = function(character) PS.ritualCalm(character, true) end,
    onTick = function(character) PS.ritualCalm(character, false) end })

-- Rites at the cairn -------------------------------------------------------------------------------------------------

local function cairnRite(id, boon, hours, def)
    def.sites = PS.CAIRN_SITE
    def.castSeconds = def.castSeconds or 10
    def.colour = def.colour or COLOUR
    def.cooldownHours = def.cooldownHours or 12
    def.boon = { id = boon, hours = hours }
    SF.registerRitual(id, def)
end

cairnRite("ps_stillness_of_mind", "ps_stillness", 6, { name = "UI_PS_Rite_Stillness",
    description = "UI_PS_Rite_Stillness_Desc", known = mastery(1), offerings = { CANDLE } })
cairnRite("ps_breath_of_endurance", "ps_breath", 4, { name = "UI_PS_Rite_Breath",
    description = "UI_PS_Rite_Breath_Desc", colour = { 0.55, 1.0, 0.70 }, known = mastery(1),
    offerings = { CANDLE } })
cairnRite("ps_cell_attunement", "ps_cell_attuned", 8, { name = "UI_PS_Rite_Cell", description = "UI_PS_Rite_Cell_Desc",
    colour = { 0.95, 0.90, 0.45 }, known = mastery(1), offerings = { { type = "Base.Battery", count = 1 } } })
cairnRite("ps_blade_communion", "ps_blade_communion", 6, { name = "UI_PS_Rite_Blade",
    description = "UI_PS_Rite_Blade_Desc", known = mastery(2), offerings = { photonCrystal(true), CANDLE } })
cairnRite("ps_heightened_sense", "ps_heightened_sense", 6, { name = "UI_PS_Rite_Sense",
    description = "UI_PS_Rite_Sense_Desc", colour = PS.MIND_COLOUR, known = mastery(2), offerings = { CANDLE } })
cairnRite("ps_inner_storm", "ps_inner_storm", 4, { name = "UI_PS_Rite_Storm", description = "UI_PS_Rite_Storm_Desc",
    colour = { 0.65, 0.75, 1.0 }, known = mastery(4), offerings = { photonCrystal(true), CANDLE } })

-- Rare rites at the Monastic Shrine ----------------------------------------------------------------------------------

local function shrineRite(id, def)
    def.sites = PS.SHRINE_RITES
    def.castSeconds = def.castSeconds or 20
    def.colour = def.colour or COLOUR
    def.cooldownHours = def.cooldownHours or 72
    SF.registerRitual(id, def)
end

shrineRite("ps_resonant_focus", { name = "UI_PS_Rite_Focus", description = "UI_PS_Rite_Focus_Desc",
    known = mastery(3), offerings = { photonCrystal(false), CANDLE }, boon = { id = "ps_resonant_focus", hours = 4 } })

shrineRite("ps_calm_of_ages", { name = "UI_PS_Rite_Calm", description = "UI_PS_Rite_Calm_Desc",
    colour = { 0.80, 0.95, 1.0 }, known = mastery(5), offerings = { { type = "Base.Candle", count = 3 } },
    boon = { id = "ps_calm_of_ages", hours = 24 } })

shrineRite("ps_sanctuary_of_stillness", { name = "UI_PS_Rite_Sanctuary", description = "UI_PS_Rite_Sanctuary_Desc",
    known = mastery(4), offerings = { { type = "Base.Candle", count = 2 }, { type = "Base.Stone2", count = 4 } },
    castSeconds = 30,
    perform = function(_, ctx)
        local zone = SF.addRitualZone{ kind = "sf_sanctuary", x = ctx.x, y = ctx.y, z = ctx.z,
            radius = PS.ritualSetting("RitualSanctuaryRadius"), hours = PS.ritualSetting("RitualSanctuaryHours") }
        if not zone then
            return false, "UI_SF_Ritual_NotNow"
        end
        ctx.data.zone = zone
        log("ritual_sanctuary", { x = ctx.x, y = ctx.y, zone = zone })
    end })

shrineRite("ps_far_sense", { name = "UI_PS_Rite_FarSense", description = "UI_PS_Rite_FarSense_Desc",
    colour = PS.MIND_COLOUR, known = mastery(4), offerings = { photonCrystal(true), { type = "Base.Candle", count = 2 } },
    perform = function(character, ctx)
        if not SF.revealMapAround(character, ctx.x, ctx.y, PS.ritualSetting("RitualFarSenseRadius")) then
            return false, "UI_SF_Ritual_NotNow"
        end
    end })

return PS
