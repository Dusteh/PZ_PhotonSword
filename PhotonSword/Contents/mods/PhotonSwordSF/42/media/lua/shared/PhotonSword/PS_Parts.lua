-- The parts the photon sword takes, and how each looks on it: Artifact Parts (AP_Registry.lua) does the rest. Models come
-- from tools/gen_parts.py. Hilt and blade are the same shape, so they share them, and PS.swap moves what's fitted from
-- one to the other. A crystal shows as the blade's color rather than a model of its own.
local AP = require "ArtifactParts/AP_API"
require "PhotonSword/PS_Core"
local PS = PhotonSword

PS.PART_MODELS = {
    [AP.CLAW] = "Base.PS_Part_ClawMount",
    [AP.QUICK_WRAP] = "Base.PS_Part_QuickWrap",
    [AP.WEIGHTED] = "Base.PS_Part_WeightedCap",
}

-- Where the parts sit, for Attachments UI's window.
local points = { crystal = { 0.115, 0 }, top = { 0.1, 0.016 }, body = { 0, 0.016 }, bottom = { -0.06, 0.014 } }

AP.registerHost{ fullType = PS.HILT_TYPE, crystals = true, models = PS.PART_MODELS,
    preview = { centre = { 0.04, 0 }, zoom = 17, points = points } }
-- Nothing goes on or comes off a lit blade.
AP.registerHost{ fullType = PS.BLADE_TYPE, crystals = true, models = PS.PART_MODELS, locked = function() return true end,
    preview = { centre = { 0.27, 0 }, zoom = 13, points = points } }

return PS
