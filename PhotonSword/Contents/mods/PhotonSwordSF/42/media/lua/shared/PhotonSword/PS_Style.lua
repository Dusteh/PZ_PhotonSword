-- The photon sword's fighting style on Style Framework. The ignited blade is its own item (Photon Sword swaps hilt
-- and blade in Lua), so the acceptance filter alone keeps the style to a lit sword, and the both-hands slot to one
-- held two-handed. Between moves the sword's own stance holds (PS_Stance.lua); this style adds the attack chain and
-- the heavy moves (Caps Lock), whose swings also cut (PS_Cut.lua). Its moves are the AnimSet nodes in
-- media/AnimSets/player/melee/2handed (tools/gen_style_animsets.py), which name the game's two-handed clips as
-- stand-ins until the style has its own.
--
-- Its guard pose, held while Style Framework's Guard key is down: "photonsword.block", PSF_Block (the two-handed center
-- block, tools/anim/make_block.py), the style's default guard for the sword (a player can pick another per item on
-- the Styles page). Its nodes are AnimSets/player/idle and movement/PSGuardPose.xml (tools/gen_style_animsets.py).
--
-- PS.styleTrace = true prints each swing.
require "PhotonSword/PS_Core"
local SF = require "StyleFramework/SF_Moves"

local PS = PhotonSword
PS.STYLE_ID = "photonsword"
PS.styleTrace = PS.styleTrace or false
PS.GUARD_POSE = "photonsword.block"
PS.REST_POSE = "photonsword.rest"
PS.SNEAK_POSE = "photonsword.sneak"
PS.AIM_POSE = "photonsword.aim"

SF.registerGuardPose{
    id = PS.GUARD_POSE,
    name = "UI_PS_Guard_Block",
    group = "UI_PS_Style_PhotonSword",
    description = "UI_PS_Guard_Block_Desc",
    clip = "PSF_Block",
    grip = "two",
}

-- The sword's rest, held in one hand (PS_Rest; nodes idle/ and movement/PSRestPose.xml): the style's default rest
-- pose, so the sword rests in the main hand and the game's indicators agree. Players can pick another per item.
SF.registerRestPose{
    id = PS.REST_POSE,
    name = "UI_PS_Rest",
    group = "UI_PS_Style_PhotonSword",
    description = "UI_PS_Rest_Desc",
    clip = "PS_Rest",
    grip = "one",
}

-- The same crouched, sneaking (PS_RestSneak; node idle/PSSneakPose.xml).
SF.registerSneakPose{
    id = PS.SNEAK_POSE,
    name = "UI_PS_Sneak",
    group = "UI_PS_Style_PhotonSword",
    description = "UI_PS_Sneak_Desc",
    clip = "PS_RestSneak",
    grip = "one",
}

-- The sword's aiming stance (PS_Ready; nodes aim/PSAimPose.xml and aim-strafe/PSAimPoseWalk.xml).
SF.registerAimPose{
    id = PS.AIM_POSE,
    name = "UI_PS_Aim",
    group = "UI_PS_Style_PhotonSword",
    description = "UI_PS_Aim_Desc",
    clip = "PS_Ready",
    grip = "two",
}

SF.registerStyle{
    id = PS.STYLE_ID,
    slot = "both",
    items = { "PhotonSword.PhotonSword" },
    name = "UI_PS_Style_PhotonSword",
    description = "UI_PS_Style_PhotonSword_Desc",
    guard = PS.GUARD_POSE,
    rest = PS.REST_POSE,
    sneak = PS.SNEAK_POSE,
    aim = PS.AIM_POSE,
    attacks = {
        combo = { "cut1", "cut2", "cut3" },
        -- The clips our nodes play (tools/gen_style_animsets.py's MOVES), for the chain editor's preview.
        clips = { cut1 = "Bob_AttackBat01_Hit", cut2 = "Bob_AttackBat03_Hit", cut3 = "Bob_AttackBat02_Hit" },
        window = 1.0,
        -- One heavy per click (Continuous attacks off, the framework's default): an overhead slam, a wide
        -- cleave, then a lunging thrust.
        heavy = { combo = { "slam", "cleave", "thrust" }, endurance = 0.10, fatigue = 0.005 },
        onSwing = function(_, slot, move)
            if PS.styleTrace then
                print("[PhotonSword] style_swing move=" .. tostring(move) .. " slot=" .. tostring(slot))
            end
        end,
    },
}

if SF.registerPresetChain then
    SF.registerPresetChain("Default: Photon Sword", {
        PS.STYLE_ID .. ":cut1",
        PS.STYLE_ID .. ":cut2",
        PS.STYLE_ID .. ":cut3",
        PS.STYLE_ID .. ":cut1",
    })
end

return PS
