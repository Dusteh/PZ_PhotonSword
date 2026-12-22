-- Photon Sword's rituals (PS_Rituals.lua), with Style Framework's ritual registry stubbed (its own tests run the real
-- one): the Meditation Cairn and the shrine's rare rites are registered as approved, each rite asks the Force Mastery
-- it should, the boons reach the powers and tracks they name, the calm, the breath, the sanctuary and Far Sense do
-- their work, Sense reads its range stat, and every name, option and build entry they use exists.
return function(check, here, shared, PS, SF)
    local MEDIA = here .. "/PhotonSword/Contents/mods/PhotonSwordSF/42/media/"
    local function read(path)
        local f = io.open(path, "r")
        if not f then return "" end
        local s = f:read("*a")
        f:close()
        return s
    end
    local R = { sites = {}, rituals = {}, boons = {}, zones = {} }
    function R.registerRitualSite(id, def) def.id = id R.sites[id] = def end
    function R.registerRitual(id, def) def.id = id R.rituals[id] = def end
    function R.registerBoon(id, def) def.id = id R.boons[id] = def end
    function R.ritualSiteOnCreate(id) return function(params) params.thumpable.site = id end end
    function R.hasMastery(id, level) return function(c) return (c.masteryLevel or 0) >= level and id == PS.MASTERY end end
    function R.addRitualZone(def) R.zones[#R.zones + 1] = def return #R.zones end
    function R.revealMapAround(_, x, y, radius) R.revealed = { x, y, radius } return true end
    local savedLoaded = {}
    for _, name in ipairs({ "StyleFramework/SF_Rituals", "StyleFramework/SF_Mastery", "PhotonSword/PS_Rituals" }) do
        savedLoaded[name] = package.loaded[name]
    end
    package.loaded["StyleFramework/SF_Rituals"] = R
    package.loaded["StyleFramework/SF_Mastery"] = SF
    package.loaded["PhotonSword/PS_Rituals"] = nil
    if not package.loaded["PhotonSword/PS_Shrine"] then package.loaded["PhotonSword/PS_Shrine"] = PS end
    PS.SHRINE_ID = PS.SHRINE_ID or "photonsword_shrine"
    require "PhotonSword/PS_Mastery"
    require "PhotonSword/PS_Tracks"
    require "PhotonSword/PS_Rituals"

    -- Sites
    local cairn = R.sites[PS.CAIRN_SITE]
    check(cairn and cairn.spritePrefix == "ps_cairn_01_" and not cairn.tiles, "rituals: the cairn is a one-tile site")
    check(R.sites[PS.SHRINE_RITES] and R.sites[PS.SHRINE_RITES].shrine == PS.SHRINE_ID,
        "rituals: the rare rites are the Monastic Shrine's")
    local built = {}
    PSCairn.OnCreate({ thumpable = built })
    check(built.site == PS.CAIRN_SITE, "rituals: the build script's PSCairn.OnCreate tags the cairn")

    -- Rites, and who knows them
    local function ids(site, level)
        local out = {}
        for id, def in pairs(R.rituals) do
            if def.sites == site and (not level or def.known({ masteryLevel = level })) then out[#out + 1] = id end
        end
        table.sort(out)
        return table.concat(out, ",")
    end
    check(ids(PS.CAIRN_SITE) == "ps_blade_communion,ps_breath_of_endurance,ps_cell_attunement,ps_heightened_sense,"
        .. "ps_inner_storm,ps_stillness_of_mind", "rituals: the cairn's everyday rites (" .. ids(PS.CAIRN_SITE) .. ")")
    check(ids(PS.SHRINE_RITES) == "ps_calm_of_ages,ps_far_sense,ps_resonant_focus,ps_sanctuary_of_stillness",
        "rituals: the shrine's rare rites (" .. ids(PS.SHRINE_RITES) .. ")")
    check(ids(PS.CAIRN_SITE, 0) == "" and ids(PS.SHRINE_RITES, 2) == "", "rituals: Force Mastery 0 knows no rite, "
        .. "2 no rare one")
    check(ids(PS.CAIRN_SITE, 1) == "ps_breath_of_endurance,ps_cell_attunement,ps_stillness_of_mind",
        "rituals: Force Mastery 1 knows the first three")
    check(ids(PS.SHRINE_RITES, 10) == "ps_calm_of_ages,ps_far_sense,ps_resonant_focus,ps_sanctuary_of_stillness",
        "rituals: Force Mastery 10 knows every rare rite")
    for id, def in pairs(R.rituals) do
        if def.boon then
            check(R.boons[def.boon.id] ~= nil and def.boon.hours > 0, "rituals: " .. id .. "'s boon is registered")
        end
    end
    local blade = R.rituals.ps_blade_communion.offerings[1]
    check(blade.keep == true and #blade.types == 8, "rituals: Blade Communion focuses through any Photon crystal")
    check(R.rituals.ps_resonant_focus.offerings[1].keep ~= true, "rituals: Resonant Focus spends its crystal")

    -- Boons reach what they name
    check(R.boons.ps_resonant_focus.stats["xp:" .. PS.MASTERY] == 100, "rituals: Resonant Focus doubles Force "
        .. "Mastery XP")
    check(R.boons.ps_cell_attuned.tracks[1] == PS.BLADE_TRACK and R.boons.ps_cell_attuned.stats.drain == -40,
        "rituals: Cell Attunement slows the blade track's drain")
    check(R.boons.ps_blade_communion.stats.guard == 10, "rituals: Blade Communion adds to the guard")
    check(R.boons.ps_heightened_sense.abilities[1] == PS.SENSE_ID and R.boons.ps_heightened_sense.stats.range == 50,
        "rituals: Heightened Sense widens Sense")
    check(R.boons.ps_inner_storm.abilities[1] == PS.STORM_ID and R.boons.ps_inner_storm.stats.chain == 2,
        "rituals: Inner Storm adds Storm targets")
    SF.stats = SF.stats or {}
    local wasRange = SF.stats.range
    SF.stats.range = 50
    check(math.abs(PS.senseRadius({}) - PS.power("SenseRadius") * 1.5) < 1e-9, "rituals: Sense reads its range stat")
    SF.stats.range = wasRange

    -- Calm and breath, where the world is kept
    local values = {}
    local character = { getStats = function() return {
        set = function(_, stat, v) values[stat] = v end, get = function(_, stat) return values[stat] or 0 end } end }
    local wasStat = CharacterStat
    CharacterStat = { STRESS = { getMinimumValue = function() return 0 end },
        PANIC = { getMinimumValue = function() return 0 end },
        UNHAPPINESS = { getMinimumValue = function() return 0 end },
        ENDURANCE = { getMaximumValue = function() return 1 end } }
    values[CharacterStat.STRESS], values[CharacterStat.PANIC], values[CharacterStat.UNHAPPINESS] = 0.5, 60, 40
    R.boons.ps_stillness.onApply(character)
    check(values[CharacterStat.STRESS] == 0 and values[CharacterStat.PANIC] == 0
        and values[CharacterStat.UNHAPPINESS] == 40, "rituals: Stillness of Mind clears stress and panic")
    R.boons.ps_calm_of_ages.onApply(character)
    check(values[CharacterStat.UNHAPPINESS] == 0, "rituals: Calm of Ages clears unhappiness too")
    values[CharacterStat.ENDURANCE] = 0.995
    R.boons.ps_breath.onTick(character)
    check(values[CharacterStat.ENDURANCE] == 1, "rituals: Breath of Endurance gives endurance back, never past full")
    values[CharacterStat.ENDURANCE] = 0.5
    R.boons.ps_breath.onTick(character)
    check(math.abs(values[CharacterStat.ENDURANCE] - 0.51) < 1e-9, "rituals: 1% of full each minute")
    local wasClient = isClient
    isClient = function() return true end
    values[CharacterStat.PANIC] = 30
    R.boons.ps_calm_of_ages.onTick(character)
    check(values[CharacterStat.PANIC] == 30, "rituals: a multiplayer client leaves the stats to the server")
    isClient = wasClient
    CharacterStat = wasStat

    -- Sanctuary and Far Sense
    local ctx = { x = 300, y = 400, z = 0, data = {} }
    R.rituals.ps_sanctuary_of_stillness.perform(nil, ctx)
    local zone = R.zones[#R.zones]
    check(zone and zone.kind == "sf_sanctuary" and zone.radius == 25 and zone.hours == 48 and ctx.data.zone == #R.zones,
        "rituals: Sanctuary of Stillness keeps the dead 25 tiles off for two days")
    check(R.rituals.ps_far_sense.perform({}, { x = 10, y = 20, z = 0, data = {} }) ~= false and R.revealed
        and R.revealed[3] == 250, "rituals: Far Sense draws 250 tiles of map")

    -- Every name, option and build entry exists
    local ui = read(shared .. "Translate/EN/UI.json")
    local missing = {}
    local function needs(key)
        if type(key) == "string" and not ui:find('"' .. key .. '"', 1, true) then missing[#missing + 1] = key end
    end
    for _, def in pairs(R.rituals) do needs(def.name) needs(def.description) end
    for _, def in pairs(R.boons) do needs(def.name) needs(def.description) end
    needs(cairn.name) needs(cairn.description) needs("UI_PS_Rite_AnyCrystal")
    check(#missing == 0, "rituals: every name has its translation (" .. table.concat(missing, ", ") .. ")")
    local options, sandbox = read(MEDIA .. "sandbox-options.txt"), read(shared .. "Translate/EN/Sandbox.json")
    local absent = {}
    for _, name in ipairs({ "RitualEnduranceRegen", "RitualSanctuaryRadius", "RitualSanctuaryHours",
        "RitualFarSenseRadius" }) do
        if not (options:find("option PhotonSword." .. name .. "\n", 1, true)
                and sandbox:find('"Sandbox_PhotonSword_' .. name .. '"', 1, true) and PS.ritualSetting(name)) then
            absent[#absent + 1] = name
        end
    end
    check(#absent == 0, "rituals: every ritual setting is a sandbox option with a name (" .. table.concat(absent, ", ")
        .. ")")
    local script = read(MEDIA .. "scripts/entity_ps_cairn.txt")
    check(script:find("row = ps_cairn_01_0,", 1, true) and script:find("OnCreate = PSCairn.OnCreate", 1, true)
        and script:find("isThumpable = false", 1, true), "rituals: the build script lays the cairn and tags it")
    check(script:find("category = Mystic,", 1, true), "rituals: the cairn is in the Mystic build category")
    check(read(shared .. "Translate/EN/Recipes.json"):find('"PS_MeditationCairn"', 1, true)
        and read(shared .. "Translate/EN/Tooltip.json"):find('"Tooltip_PS_MeditationCairn"', 1, true),
        "rituals: the build menu names it and explains it")

    for name, was in pairs(savedLoaded) do package.loaded[name] = was end
end
