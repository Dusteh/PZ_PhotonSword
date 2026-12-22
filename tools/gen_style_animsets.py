#!/usr/bin/env python3
"""Writes the Photon Sword style's AnimSet nodes (Style Framework's style, shared/PhotonSword/PS_Style.lua) from its
move list.

    python3 -I tools/gen_style_animsets.py

Each move is one complete node of our own in the game's two-handed melee state: it names a clip (the game's
own two-handed clips as stand-ins until the style has its own), needs the style's slot variable (SFBothStyle)
and SFMove, and carries the game's attack events, so the game's hit check, sounds and melee delay run on it.
AimFloorAnim false leaves floor attacks to the game. Priority 10 is above the game's two-handed swings (4).
It also writes the style's guard pose, "photonsword.block" (PS_Style.lua registers it with Style Framework,
for the player to pick, as every pose here): PSF_Block, the two-handed center block (tools/anim/make_block.py), standing in the idle
state (SFWalking false), plus PSGuardPoseWalk.xml in each walk-speed folder (movement, strafe, aim-strafe)
playing PS_GuardWalk: the block baked over the game's walk by tools/anim/make_guard_walk.py (pz_modtools' Blender
pipeline), so the guard shows while walking without rooting the player. Running and sprinting keep the game's
run. Needing SFGuard and SFGuardPose, plus SFWalking/SFDodging. m_ConditionPriority 120 standing, 130 walking,
above the game's idles.
And the style's rest pose, "photonsword.rest": PS_Rest, the sword held in one hand, as
idle/PSRestPose.xml (standing still only: walking is driven by the walk clip's own motion), needing SFRestPose and sneaking false, at
m_ConditionPriority 105 like Style Framework's own rest poses: above the game's idles.
And its sneak pose, "photonsword.sneak": PS_RestSneak in idle/PSSneakPose.xml, needing SFSneakPose and sneaking true, and
PS_RestSneakLow in PSSneakPoseLow.xml for the low crouch by a wall or furniture. Its aiming stance is "photonsword.aim"; its walks are tools/gen_animsets.py's.
Re-run after changing MOVES; the committed XML must match what it writes.
"""

import os

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "PhotonSword", "Contents", "mods", "PhotonSwordSF",
                   "42", "media", "AnimSets", "player", "melee", "2handed")
STYLE = "photonsword"
PLAYER = os.path.join(ROOT, "PhotonSword", "Contents", "mods", "PhotonSwordSF", "42", "media", "AnimSets", "player")
GUARD_POSE = "photonsword.block"
GUARD_CLIP = "PSF_Block"
REST_POSE = "photonsword.rest"
REST_CLIP = "PS_Rest"
SNEAK_POSE = "photonsword.sneak"
SNEAK_CLIP = "PS_RestSneak"
AIM_POSE = "photonsword.aim"
AIM_CLIP = "PS_Ready"
AIM_WALK_CLIP = "PS_ReadyWalk"

AIM_NODE = """<?xml version="1.0" encoding="utf-8"?>
<!-- Photon Sword: the style's aiming stance "{pose}" ({where}), held with Style Framework's SFAimPose.
     Written by tools/gen_style_animsets.py. -->
<animNode>
\t<m_Name>PSAimPose{suffix}</m_Name>
\t<m_AnimName>{clip}</m_AnimName>
\t<m_Priority>260</m_Priority>
\t<m_ConditionPriority>{priority}</m_ConditionPriority>
\t<m_Looped>true</m_Looped>
\t<m_BlendTime>0.22</m_BlendTime>
\t<m_BlendOutTime>0.22</m_BlendOutTime>
\t<m_Conditions><m_Name>SFAimPose</m_Name><m_Type>STRING</m_Type><m_Value>{pose}</m_Value></m_Conditions>
\t<m_Conditions><m_Name>AimFloorAnim</m_Name><m_Type>BOOL</m_Type><m_Value>false</m_Value></m_Conditions>
{extra}</animNode>
"""

REST_NODE = """<?xml version="1.0" encoding="utf-8"?>
<!-- Photon Sword: the style's rest pose "{pose}" ({where}), held with Style Framework's SFRestPose. Our own node
     naming this mod's clip {clip}. Written by tools/gen_style_animsets.py. -->
<animNode>
\t<m_Name>PSRestPose{suffix}</m_Name>
\t<m_AnimName>{clip}</m_AnimName>
\t<m_Priority>260</m_Priority>
\t<m_ConditionPriority>105</m_ConditionPriority>
\t<m_Looped>true</m_Looped>
\t<m_BlendTime>0.22</m_BlendTime>
\t<m_BlendOutTime>0.22</m_BlendOutTime>
\t<m_Conditions><m_Name>SFRestPose</m_Name><m_Type>STRING</m_Type><m_Value>{pose}</m_Value></m_Conditions>
\t<m_Conditions><m_Name>sneaking</m_Name><m_Type>BOOL</m_Type><m_Value>false</m_Value></m_Conditions>
{bones}</animNode>
"""

GUARD_NODE = """<?xml version="1.0" encoding="utf-8"?>
<!-- Photon Sword: the style's guard pose "{pose}" ({where}), held while Style Framework's Guard key is down. Our own
     node naming this mod's clip {clip} (tools/anim/make_block.py). Written by tools/gen_style_animsets.py. -->
<animNode>
\t<m_Name>PSGuardPose{suffix}</m_Name>
\t<m_AnimName>{clip}</m_AnimName>
\t<m_Priority>260</m_Priority>
\t<m_ConditionPriority>{priority}</m_ConditionPriority>
\t<m_Looped>true</m_Looped>
\t<m_BlendTime>0.2</m_BlendTime>
\t<m_BlendOutTime>0.2</m_BlendOutTime>
\t<m_Conditions><m_Name>SFGuard</m_Name><m_Type>BOOL</m_Type><m_Value>true</m_Value></m_Conditions>
\t<m_Conditions><m_Name>SFGuardPose</m_Name><m_Type>STRING</m_Type><m_Value>{pose}</m_Value></m_Conditions>
{sneak}{bones}</animNode>
"""

# Where a walking character looks for its clip: the guard-walk node goes in each walk-speed state, playing
# PS_GuardWalk (the block baked over the game's walk by tools/anim/make_guard_walk.py, pz_modtools' Blender
# pipeline). Running and sprinting keep the game's run. The standing node must not match on the move: a held
# pose over the walk roots the player.
GUARD_WALK_FOLDERS = ("movement", "strafe", "aim-strafe")
GUARD_STILL = (
    "\t<m_Conditions><m_Name>SFWalking</m_Name><m_Type>BOOL</m_Type><m_Value>false</m_Value></m_Conditions>\n"
    "\t<m_Conditions><m_Name>SFDodging</m_Name><m_Type>BOOL</m_Type><m_Value>false</m_Value></m_Conditions>\n")
GUARD_WALKING = (
    "\t<m_Conditions><m_Name>SFWalking</m_Name><m_Type>BOOL</m_Type><m_Value>true</m_Value></m_Conditions>\n"
    "\t<m_Conditions><m_Name>SFDodging</m_Name><m_Type>BOOL</m_Type><m_Value>false</m_Value></m_Conditions>\n"
    "\t<m_Conditions><m_Name>sneaking</m_Name><m_Type>BOOL</m_Type><m_Value>false</m_Value></m_Conditions>\n")


# move -> (node name suffix, clip, hit point as a fraction of the clip, heavy). All are the game's own
# katana clips (the katana swings as a bat) as stand-ins until the style has its own: the cuts its three
# swings, the heavies their critical-hit versions, at vanilla's hit point (0.25). The game has no
# two-handed thrust, so the thrust uses the uppercut. tools/anim/make_style_heavy.py's own heavies are set aside
# until their grip holds steady in the hands.
MOVES = {
    "cut1": ("Cut1", "Bob_AttackBat01_Hit", 0.25, False),
    "cut2": ("Cut2", "Bob_AttackBat03_Hit", 0.25, False),
    "cut3": ("Cut3", "Bob_AttackBat02_Hit", 0.25, False),
    "slam": ("Slam", "Bob_AttackBat02_CritHit", 0.25, True),
    "cleave": ("Cleave", "Bob_AttackBat01_CritHit", 0.25, True),
    "thrust": ("Thrust", "Bob_AttackBat03_CritHit", 0.25, True),
}

HEADER = """<?xml version="1.0" encoding="utf-8"?>
<!-- Photon Sword: the photon sword's Style Framework style's "{move}" move. Our own node, which names {clip_note}
     and the game's attack events, so the game's attack runs on it: the hit check (AttackCollisionCheck), swing
     sound, voice, movement lock, melee delay and the zombie's hit reaction. AimFloorAnim false leaves floor
     attacks to the game. Priority 10 is above the game's two-handed swings (4) while the style is active.
     Written by tools/gen_style_animsets.py. -->
"""

NODE = """<animNode>
\t<m_Name>PSStyle{suffix}</m_Name>
\t<m_Priority>10</m_Priority>
\t<m_AnimName>{clip}</m_AnimName>
\t<m_Looped>false</m_Looped>
\t<m_BlendTime>0.15</m_BlendTime>
\t<m_BlendOutTime>0.25</m_BlendOutTime>
\t<m_EarlyTransitionOut>true</m_EarlyTransitionOut>
\t<m_SpeedScale>CombatSpeed</m_SpeedScale>
\t<m_Conditions><m_Name>SFBothStyle</m_Name><m_Type>STRING</m_Type><m_Value>{style}</m_Value></m_Conditions>
\t<m_Conditions><m_Name>SFMove</m_Name><m_Type>STRING</m_Type><m_Value>{move}</m_Value></m_Conditions>
\t<m_Conditions><m_Name>AimFloorAnim</m_Name><m_Type>BOOL</m_Type><m_Value>false</m_Value></m_Conditions>
\t<m_Events><m_EventName>AttackAnim</m_EventName><m_Time>Start</m_Time><m_ParameterValue>TRUE</m_ParameterValue></m_Events>
{swing_sound}\
\t<m_Events><m_EventName>PlayerVoiceSound</m_EventName><m_Time>Start</m_Time><m_ParameterValue>{voice}</m_ParameterValue></m_Events>
\t<m_Events><m_EventName>SetVariable</m_EventName><m_TimePc>0.1</m_TimePc><m_ParameterValue>ZombieHitReaction=HeadLeft</m_ParameterValue></m_Events>
\t<m_Events><m_EventName>BlockMovement</m_EventName><m_TimePc>0.1</m_TimePc><m_ParameterValue>TRUE</m_ParameterValue></m_Events>
\t<m_Events><m_EventName>AttackCollisionCheck</m_EventName><m_TimePc>{hit}</m_TimePc><m_ParameterValue>MeleeSwing</m_ParameterValue></m_Events>
\t<m_Events><m_EventName>BlockMovement</m_EventName><m_Time>End</m_Time><m_ParameterValue>FALSE</m_ParameterValue></m_Events>
\t<m_Events><m_EventName>AttackAnim</m_EventName><m_Time>End</m_Time><m_ParameterValue>FALSE</m_ParameterValue></m_Events>
\t<m_Events><m_EventName>SetMeleeDelay</m_EventName><m_Time>End</m_Time><m_ParameterValue>12</m_ParameterValue></m_Events>
\t<m_SubStateBoneWeights><boneName>Bip01_Spine1</boneName></m_SubStateBoneWeights>
\t<m_SubStateBoneWeights><boneName>Bip01_Neck</boneName></m_SubStateBoneWeights>
\t<m_SubStateBoneWeights><boneName>Bip01_BackPack</boneName></m_SubStateBoneWeights>
\t<m_SubStateBoneWeights><boneName>Bip01_Prop1</boneName></m_SubStateBoneWeights>
\t<m_SubStateBoneWeights><boneName>Bip01_Prop2</boneName></m_SubStateBoneWeights>
\t<m_SubStateBoneWeights><boneName>Bip01_Spine</boneName><includeDescendants>false</includeDescendants></m_SubStateBoneWeights>
</animNode>
"""


def node(move, suffix, clip, hit, heavy):
    # A heavy swing's sound lands a little into the clip, and its voice is the heavy attack's.
    swing_sound = ("\t<m_Events><m_EventName>PlaySwingSound</m_EventName><m_TimePc>0.15</m_TimePc>"
                   "<m_ParameterValue></m_ParameterValue></m_Events>\n" if heavy else
                   "\t<m_Events><m_EventName>PlaySwingSound</m_EventName><m_Time>Start</m_Time>"
                   "<m_ParameterValue></m_ParameterValue></m_Events>\n")
    clip_note = (f"the style's own clip ({clip}, by tools/anim/make_style_heavy.py)" if clip.startswith("PSStyle_")
                 else f"one of the game's clips ({clip}, a stand-in until the style has its own)")
    return (HEADER.format(move=move, clip_note=clip_note) +
            NODE.format(suffix=suffix, clip=clip, style=STYLE, move=move, hit=hit,
                        swing_sound=swing_sound, voice="MeleeAttackHeavy" if heavy else "MeleeAttack"))


def main():
    os.makedirs(OUT, exist_ok=True)
    for move, (suffix, clip, hit, heavy) in MOVES.items():
        path = os.path.join(OUT, "PSStyle" + suffix + ".xml")
        with open(path, "w", encoding="utf-8") as f:
            f.write(node(move, suffix, clip, hit, heavy))
    print(f"Wrote {len(MOVES)} AnimSet nodes to {os.path.relpath(OUT, ROOT)}")
    # Standing still only: walking is driven by the walk clip's own motion, so a held pose there stops the character.
    with open(os.path.join(PLAYER, "idle", "PSGuardPose.xml"), "w", encoding="utf-8") as f:
        f.write(GUARD_NODE.format(pose=GUARD_POSE, clip=GUARD_CLIP, suffix="", where="standing", priority=120,
                                  sneak=GUARD_STILL, bones=""))
    for folder in GUARD_WALK_FOLDERS:
        directory = os.path.join(PLAYER, folder)
        os.makedirs(directory, exist_ok=True)
        with open(os.path.join(directory, "PSGuardPoseWalk.xml"), "w", encoding="utf-8") as f:
            f.write(GUARD_NODE.format(pose=GUARD_POSE, clip="PS_GuardWalk", suffix="Walk", where="walking",
                                      priority=130, sneak=GUARD_WALKING, bones=""))
    print(f"Wrote the guard pose {GUARD_POSE} to idle/PSGuardPose.xml and its walk nodes to "
          f"{', '.join(GUARD_WALK_FOLDERS)}")
    with open(os.path.join(PLAYER, "idle", "PSRestPose.xml"), "w", encoding="utf-8") as f:
        f.write(REST_NODE.format(pose=REST_POSE, clip=REST_CLIP, suffix="", where="standing", bones=""))
    print(f"Wrote the rest pose {REST_POSE} to idle/PSRestPose.xml")
    for suffix, where, low in (("", "sneaking", "false"), ("Low", "sneaking low", "true")):
        sneak = (REST_NODE.format(pose=SNEAK_POSE, clip=SNEAK_CLIP + suffix, suffix=suffix, where=where, bones="")
                 .replace("PSRestPose", "PSSneakPose").replace("rest pose", "sneak pose")
                 .replace("SFRestPose", "SFSneakPose")
                 .replace("<m_Name>sneaking</m_Name><m_Type>BOOL</m_Type><m_Value>false",
                          "<m_Name>nearWallCrouching</m_Name><m_Type>BOOL</m_Type>"
                          f"<m_Value>{low}</m_Value></m_Conditions>\n"
                          "\t<m_Conditions><m_Name>sneaking</m_Name><m_Type>BOOL</m_Type><m_Value>true"))
        with open(os.path.join(PLAYER, "idle", f"PSSneakPose{suffix}.xml"), "w", encoding="utf-8") as f:
            f.write(sneak)
    print(f"Wrote the sneak pose {SNEAK_POSE} to idle/PSSneakPose.xml and PSSneakPoseLow.xml")
    os.makedirs(os.path.join(PLAYER, "aim"), exist_ok=True)
    with open(os.path.join(PLAYER, "aim", "PSAimPose.xml"), "w", encoding="utf-8") as f:
        f.write(AIM_NODE.format(pose=AIM_POSE, clip=AIM_CLIP, suffix="", where="aiming", priority=85,
                                extra=("\t<m_Conditions><m_Name>SFDodging</m_Name><m_Type>BOOL</m_Type><m_Value>false</m_Value></m_Conditions>\n"
                                       "\t<m_Conditions><m_Name>PSBeckon</m_Name><m_Type>BOOL</m_Type><m_Value>false</m_Value></m_Conditions>\n"
                                       "\t<m_Conditions><m_Name>PSParry</m_Name><m_Type>BOOL</m_Type><m_Value>false</m_Value></m_Conditions>\n")))
    os.makedirs(os.path.join(PLAYER, "aim-strafe"), exist_ok=True)
    with open(os.path.join(PLAYER, "aim-strafe", "PSAimPoseWalk.xml"), "w", encoding="utf-8") as f:
        f.write(AIM_NODE.format(pose=AIM_POSE, clip=AIM_WALK_CLIP, suffix="Walk", where="aim-strafing", priority=85,
                                extra=("\t<m_Conditions><m_Name>SFDodging</m_Name><m_Type>BOOL</m_Type><m_Value>false</m_Value></m_Conditions>\n"
                                       "\t<m_Conditions><m_Name>SFWalking</m_Name><m_Type>BOOL</m_Type><m_Value>true</m_Value></m_Conditions>\n"
                                       "\t<m_Conditions><m_Name>PSParry</m_Name><m_Type>BOOL</m_Type><m_Value>false</m_Value></m_Conditions>\n")))
    # Aiming, standing, in the strafe state: above its walks, which the standing clip must not match with.
    with open(os.path.join(PLAYER, "strafe", "PSAimPose.xml"), "w", encoding="utf-8") as f:
        f.write(AIM_NODE.format(pose=AIM_POSE, clip=AIM_CLIP, suffix="", where="aiming, standing", priority=115,
                                extra=("\t<m_Conditions><m_Name>SFDodging</m_Name><m_Type>BOOL</m_Type><m_Value>false</m_Value></m_Conditions>\n"
                                       "\t<m_Conditions><m_Name>SFWalking</m_Name><m_Type>BOOL</m_Type><m_Value>false</m_Value></m_Conditions>\n"
                                       "\t<m_Conditions><m_Name>PSBeckon</m_Name><m_Type>BOOL</m_Type><m_Value>false</m_Value></m_Conditions>\n"
                                       "\t<m_Conditions><m_Name>PSParry</m_Name><m_Type>BOOL</m_Type><m_Value>false</m_Value></m_Conditions>\n")))
    print(f"Wrote the aiming stance {AIM_POSE} to aim/ and strafe/PSAimPose.xml and aim-strafe/PSAimPoseWalk.xml")


if __name__ == "__main__":
    main()