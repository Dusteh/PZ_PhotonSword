-- The photon sword's fighting style on Style Framework. The ignited blade is its own item (Photon Sword swaps hilt
-- and blade in Lua), so the acceptance filter alone keeps the style to a lit sword, and the both-hands slot to one
-- held two-handed. Between moves the sword's own stance holds (PS_Stance.lua); this style adds the attack chain and
-- the heavy moves (Caps Lock), whose swings also cut (PS_Cut.lua). Its moves are the AnimSet nodes in
-- media/AnimSets/player/melee/2handed (tools/gen_style_animsets.py), which name the game's two-handed clips as
-- stand-ins until the style has its own.
--
-- Its guard pose, held while Style Framework's Guard key is down: "photonsword.block", PSF_Block (the two-handed center
-- block, tools/anim/make_block.py). Its nodes are AnimSets/player/idle and movement/PSGuardPose.xml
-- (tools/gen_style_animsets.py).
--
-- This and the other poses below (rest, sneak, walk, sneak walk, aim) are the player's to pick in the Styles tab. The
-- style names none as a default, so the game's own animations play until then. What the sword does in a guard or an
-- aim (PS_Deflect.lua) doesn't depend on the pose.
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
PS.WALK_POSE = "photonsword.walk"
PS.SNEAK_WALK_POSE = "photonsword.sneakwalk"

SF.registerGuardPose{
    id = PS.GUARD_POSE,
    name = "UI_PS_Guard_Block",
    group = "UI_PS_Style_PhotonSword",
    description = "UI_PS_Guard_Block_Desc",
    clip = "PSF_Block",
    grip = "two",
}

-- The sword's rest, held low in one hand (PS_Rest; node idle/PSRestPose.xml).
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

-- And walking (PS_Walk*, PS_WalkSneak*; nodes movement/PS_walk.xml and PS_walkSneak.xml, which blend their own limps).
SF.registerWalkPose{
    id = PS.WALK_POSE,
    name = "UI_PS_Walk",
    group = "UI_PS_Style_PhotonSword",
    description = "UI_PS_Walk_Desc",
    clip = "PS_Walk",
    grip = "one",
    limps = true,
}
SF.registerSneakWalkPose{
    id = PS.SNEAK_WALK_POSE,
    name = "UI_PS_SneakWalk",
    group = "UI_PS_Style_PhotonSword",
    description = "UI_PS_SneakWalk_Desc",
    clip = "PS_WalkSneak",
    grip = "one",
    limps = true,
}

-- Another mod's animation taking the sword over (PS.addStanceYield) keeps every picked pose out too.
SF.addPoseBlocker("PhotonSword", function(character)
    return PS.holdsIgnited(character) and PS.yieldsStance(character) == true
end)

-- The sword's aiming stance (PS_Ready; nodes aim/ and strafe/PSAimPose.xml and aim-strafe/PSAimPoseWalk.xml).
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

pcall(require, "StyleFramework/SF_Bisection")
if SF.registerBisection then
    SF.registerBisection{
        id = PS.STYLE_ID .. "_bisect",
        items = { "PhotonSword.PhotonSword" },
        chance = 0.35,
        crawlChance = 0.65,
        cauterize = true,
        minDamage = 0.3,
        glowColor = { 1.0, 0.48, 0.14 },
        moveCuts = {
            cut1   = { cut = "arm",   chanceMult = 1.2 }, -- diagonal slash: arm sever (ZD) or waist fallback
            cut2   = { cut = "waist", chanceMult = 1.5 }, -- horizontal sweep: favors waist bisection
            cut3   = { cut = "arm",   chanceMult = 1.2 }, -- return diagonal slash: arm sever (ZD) or waist fallback
            cleave = { cut = "waist", chanceMult = 2.0 }, -- heavy wide cleave: high waist bisection chance
            slam   = { cut = "head",  chanceMult = 1.6 }, -- heavy overhead slam: decapitation (ZD) or waist fallback
            thrust = { cut = "none",  chanceMult = 0.0 }, -- lunging stab: does not bisect
        },
    }
end

return PS
