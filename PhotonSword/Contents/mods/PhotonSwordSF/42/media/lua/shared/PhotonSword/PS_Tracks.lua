-- How a blade wielder grows: progression tracks (Style Framework's SF_Enhancements.lua) for the powers of the body, the
-- mind and anger, and one for the blade itself. Each use of a power that affects someone (or something) gives its track
-- points, as each swing of an ignited blade that hits does, and they open slots for the enhancements below. Points never teach a power: that's its
-- holo's. The player sees and equips all of it in the Styles tab: Tracks and enhancements.
--
-- The stats the mod reads (another mod's enhancements may give them too):
--   cost, cooldown  percent, Style Framework applies them
--   power           percent: a power's damage, healing, distance or time (PS.castPower)
--   chain           more targets a Storm arcs to
--   pierce          more bodies a thrown blade goes on through
--   guard           percentage points on the chance to deflect a bullet (PS.deflectChance)
--   drain           percent: what ignited blades take from their power cells
local SF = require "StyleFramework/SF_Progression"
local PS = require "PhotonSword/PS_PowersMore"

PS.TRACKS = { force = "photonsword_force", mind = "photonsword_mind", fury = "photonsword_fury",
    blade = PS.BLADE_TRACK }

local function track(kind, title, def)
    def.id = PS.TRACKS[kind]
    def.name, def.description = "UI_PS_Track_" .. title, "UI_PS_Track_" .. title .. "_Desc"
    def.thresholds = def.thresholds or { 25, 75, 150 }
    SF.registerProgressionTrack(def)
end

track("force", "Force", { colour = { 0.55, 0.3, 1.0 },
    abilities = { [PS.PULL_ID] = 1, [PS.LEAP_ID] = 1, [PS.RUSH_ID] = 1, [PS.PUSH_ID] = 2, [PS.GRIP_ID] = 3 } })
track("mind", "Mind", { colour = { 0.5, 0.35, 0.85 },
    abilities = { [PS.MEDITATE_ID] = 2, [PS.SENSE_ID] = 2, [PS.SUGGESTION_ID] = 3 } })
track("fury", "Fury", { colour = { 1.0, 0.95, 0.55 },
    abilities = { [PS.STORM_ID] = 3, [PS.DRAIN_ID] = 3, [PS.FEAR_ID] = 3 } })
track("blade", "Blade", { colour = { 0.5, 1.0, 0.7 }, thresholds = { 100, 300, 700 },
    items = { PS.BLADE_TYPE }, abilities = { [PS.THROW_ID] = 2 } })

local function enhancement(id, title, kinds, stats, abilities)
    local targets = {}
    for i, kind in ipairs(kinds) do
        targets[i] = PS.TRACKS[kind]
    end
    SF.registerEnhancement{ id = "photonsword_" .. id, name = "UI_PS_Enh_" .. title,
        description = "UI_PS_Enh_" .. title .. "_Desc", target = targets, stats = stats, abilities = abilities }
end

local POWERS = { "force", "mind", "fury" }
enhancement("frugal", "Frugal", POWERS, { cost = -25 })
enhancement("swift", "Swift", POWERS, { cooldown = -25 })
enhancement("potent", "Potent", POWERS, { power = 25 })
enhancement("chain", "Chain", { "fury" }, { chain = 2 }, { PS.STORM_ID })
enhancement("pierce", "Pierce", { "blade" }, { pierce = 1 }, { PS.THROW_ID })
enhancement("guard", "Guard", { "blade" }, { guard = 10 })
enhancement("cell", "Cell", { "blade" }, { drain = -25 })

return PS
