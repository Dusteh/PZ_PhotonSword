#!/usr/bin/env python3
"""Generate the Photon Sword's own AnimSets: its walks, and what its ready stance does now and then.

Every node plays this mod's own clips (common/media/anims_X/PS, authored by tools/anim/make_*.py from
vanilla's animations). The walks (WALKS) are poses the player picks in Style Framework's Styles tab
("photonsword.walk" and "photonsword.sneakwalk", PS_Style.lua): without a pick, the game's own walks play.
The other poses' nodes are tools/gen_style_animsets.py's. The parry and the beckons (STANCES) read this mod's
animation variables, which client/PhotonSword/PS_Stance.lua sets while the ready stance is the pose in use.

Usage: gen_animsets.py   (rewrites 42/media/AnimSets/player/*/PS_*.xml, player/hitreaction's survivor parry
                          included, and zombie/*/PS_*.xml)
"""

from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "PhotonSword/Contents/mods/PhotonSwordSF/42/media/AnimSets/player"
ZOMBIE_OUT = OUT.parent / "zombie"

# The NPC mods' characters are zombies wearing the player skeleton, playing their actions in the
# zombie "bumped" state by BumpType (Bandits' and Project A-Life's own nodes do the same). An NPC
# whose photon sword blocks a strike gets BumpType PSParry (PS.playNpcParry, PS_Deflect.lua), which
# plays the ready stance's parry once and hands the NPC back to its mod.
ZOMBIE_BUMPS = {"PS_parry": dict(bump="PSParry", clip="PS_Parry", blend="0.1", blend_out="0.25")}

# NPCs on survivor bodies (Echoes of Humanity's) are on the player AnimSet. Their parry is a hit reaction: Style
# Framework's NPC reactions (SF.playNpcReaction, PS.PARRY_REACTION) set hitreaction PSParry, which takes the NPC into
# the game's hitreaction state from idle, movement, aim or strafe, and this node plays the parry there. Survivors get
# no PlayerHitReactionState to clear the reaction afterwards, so the node clears it at the clip's end (SetVariable
# hitreaction, to "", through the variable's own setter), and the state leaves on the game's ActiveAnimFinishing. (An emote, EoH's way
# for gestures, was tried first: EoH clears emotes whenever its NPC moves, attacks or aims, so it never showed in a
# fight.)
SURVIVOR_OUT = OUT / "hitreaction"
SURVIVOR_REACTIONS = {"PS_SurvivorParry": dict(reaction="PSParry", clip="PS_Parry", blend="0.08", blend_out="0.22")}

# In the ready stance (PS_Ready, the aim pose "photonsword.aim": PSAimPose.xml, which yields to these). PS_Guard
# (tools/anim/make_guard.py, a one-handed high guard with the off hand beckoning) is an earlier stance, not played.
STANCES = {
    # The guard meeting another photon sword (PS_Parry, tools/anim/make_parry.py, one pass): played
    # for the clip's length when the ready stance blocks a photon sword's strike (PS_Stance.lua sets
    # PSParry). It outranks the beckon and snaps in (a short blend) to meet the strike.
    "parry": dict(variable="PSParry", clip="PS_Parry", rank=2, looped=False, blend="0.08"),
    # Now and then, standing in the ready stance, the off hand leaves the hilt to beckon
    # (PS_ReadyBeckon, one pass; PS_Stance.lua sets PSBeckon for its length).
    "beckon": dict(variable="PSBeckon", clip="PS_ReadyBeckon", rank=1, looped=False,
                   conditions=[("PSWalking", "BOOL", "false"), ("PSParry", "BOOL", "false")]),
    # The same beckon while aiming an extinguished hilt (PS_AimBeckon, over vanilla's one-handed aim;
    # PS_Stance.lua sets PSHiltBeckon).
    "hiltBeckon": dict(variable="PSHiltBeckon", clip="PS_AimBeckon", rank=1, looped=False),
}

# Walking with the sword at rest, when picked: this mod's walks (tools/anim/make_rest.py, vanilla's one-handed
# walks with the blade held low) over vanilla's two-handed ones (walk2handed, sneakWalk2handed),
# blended by speed and limp as vanilla's defaultWalk and sneakWalk blend theirs. Walking in trees
# keeps vanilla's; the low crouch by a wall or furniture has its own (walkSneakLow). They limp by themselves (limps = true where they're registered), and sit at
# Style Framework's 105, above the start and stop steps of the mod Hardship: Inertia. Each blend: clip, x (WalkInjury), y (WalkSpeed).
WALKS = {
    "walk": dict(clip="PS_Walk", pose=("SFWalkPose", "photonsword.walk"),
                 speed="1.04", blend_time="0.20", footstep="walk",
                 conditions=[("sneaking", "BOOL", "false")],
                 blends=[("PS_WalkLightLimpR", 0.5, 1), ("PS_WalkLightLimpL", -0.5, 1),
                         ("PS_WalkHeavyLimpR", 1, 1), ("PS_WalkHeavyLimpL", -1, 1),
                         ("PS_Walk", 0, 1), ("PS_WalkSlow", 0, 0)],
                 triangles=[(2, 4, 6), (5, 2, 6), (6, 1, 5), (6, 3, 1)]),
    "walkSneak": dict(clip="PS_WalkSneak", pose=("SFSneakWalkPose", "photonsword.sneakwalk"),
                      speed="sneakLimpSpeedScale", blend_time="0.50", footstep="sneak_walk",
                      conditions=[("sneaking", "BOOL", "true"), ("nearWallCrouching", "BOOL", "false")],
                      blends=[("PS_WalkSneak_Slow", 0, 0), ("PS_WalkSneak", 0, 1),
                              ("PS_WalkSneak_Slow", -1, 0), ("PS_WalkSneak_Slow", 1, 0),
                              ("PS_WalkSneak_Slow", -1, 1), ("PS_WalkSneak_Slow", 1, 1)],
                      triangles=[(5, 3, 1), (2, 5, 1), (6, 2, 4), (1, 4, 2)]),
}
WALKS["walkSneakLow"] = {
    **WALKS["walkSneak"], "clip": "PS_WalkSneakLow",
    "conditions": [("sneaking", "BOOL", "true"), ("nearWallCrouching", "BOOL", "true")],
    "blends": [(clip.replace("PS_WalkSneak", "PS_WalkSneakLow"), x, y) for clip, x, y in WALKS["walkSneak"]["blends"]],
}

# Each stance per AnimSet state: condition priority, extra conditions, and bone weights
# (aim-strafe leaves the legs to the strafe animation).
STATES = {
    "aim": dict(priority=80, stances=["parry", "beckon", "hiltBeckon"]),
    "strafe": dict(priority=110, stances=["parry", "beckon", "hiltBeckon"],
                   conditions=[("PSWalking", "BOOL", "false")]),
    # A parry while walking plays over the walk, upper body only.
    "aim-strafe": dict(priority=80, stances=["parry"],
                       bones=[("Bip01", 0, True), ("Bip01_Spine", 1, False), ("Bip01_Spine1", 1, True),
                              ("Bip01_Prop1", 1, None), ("Bip01_Prop2", 1, None)]),
}


def condition(name, kind, value):
    return (f"  <m_Conditions><m_Name>{name}</m_Name><m_Type>{kind}</m_Type>"
            f"<m_Value>{value}</m_Value></m_Conditions>")


def bone(name, weight, descendants):
    extra = "" if descendants is None else f"<includeDescendants>{str(descendants).lower()}</includeDescendants>"
    return (f"  <m_SubStateBoneWeights><boneName>{name}</boneName><weight>{weight}</weight>"
            f"{extra}</m_SubStateBoneWeights>")


def event(name, value, pc):
    return (f"  <m_Events><m_EventName>{name}</m_EventName><m_TimePc>{pc}</m_TimePc>"
            f"<m_ParameterValue>{value}</m_ParameterValue></m_Events>")


def stance_node(stance, data):
    lines = [
        "<animNode>",
        f"  <m_Name>PS_{stance['name']}</m_Name>",
        f"  <m_AnimName>{stance['clip']}</m_AnimName>",
        "  <m_Priority>260</m_Priority>",
        f"  <m_ConditionPriority>{data['priority'] + stance['rank']}</m_ConditionPriority>",
        f"  <m_Looped>{str(stance.get('looped', True)).lower()}</m_Looped>",
        f"  <m_StopAnimOnExit>{str(not stance.get('looped', True)).lower()}</m_StopAnimOnExit>",
        "  <m_maxTorsoTwist>0</m_maxTorsoTwist>",
        f"  <m_BlendTime>{stance.get('blend', '0.22')}</m_BlendTime>",
        "  <m_BlendOutTime>0.22</m_BlendOutTime>",
        "  <m_useDeferredMovement>false</m_useDeferredMovement>",
        "  <m_SyncTrackingEnabled>false</m_SyncTrackingEnabled>",
    ]
    lines += [
        condition(stance["variable"], "BOOL", "true"),
        condition("AimFloorAnim", "BOOL", "false"),
    ]
    lines += [condition(*c) for c in stance.get("conditions", []) + data.get("conditions", [])]
    lines += [bone(*b) for b in data.get("bones", [])]
    lines.append("</animNode>")
    return "\n".join(lines) + "\n"


def walk_node(name, data):
    lines = [
        "<animNode>",
        f"  <m_Name>PS_{name}</m_Name>",
        f"  <m_AnimName>{data['clip']}</m_AnimName>",
        "  <m_ConditionPriority>105</m_ConditionPriority>",
        f"  <m_BlendTime>{data['blend_time']}</m_BlendTime>",
        f"  <m_SpeedScale>{data['speed']}</m_SpeedScale>",
        "  <m_Scalar>WalkInjury</m_Scalar>",
        "  <m_Scalar2>WalkSpeed</m_Scalar2>",
    ]
    for i, (clip, x, y) in enumerate(data["blends"], 1):
        lines.append(f'  <m_2DBlends referenceID="{i}"><m_AnimName>{clip}</m_AnimName><m_XPos>{x:.2f}</m_XPos>'
                     f"<m_YPos>{y:.2f}</m_YPos><m_SpeedScale>0.80</m_SpeedScale></m_2DBlends>")
    for a, b, c in data["triangles"]:
        lines.append(f"  <m_2DBlendTri><node1>{a}</node1><node2>{b}</node2><node3>{c}</node3></m_2DBlendTri>")
    lines += [
        condition(data["pose"][0], "STRING", data["pose"][1]),
        condition("SFDodging", "BOOL", "false"),
        condition("inTrees", "BOOL", "false"),
        condition("isTurningAround", "BOOL", "false"),
    ]
    lines += [condition(*c) for c in data["conditions"]]
    lines += [event("Footstep", data["footstep"], 0.2), event("Footstep", data["footstep"], 0.65)]
    lines.append("</animNode>")
    return "\n".join(lines) + "\n"


def bump_node(name, data):
    return f"""<?xml version="1.0" encoding="utf-8"?>
<animNode>
  <m_Name>{name}</m_Name>
  <m_AnimName>{data['clip']}</m_AnimName>
  <m_Priority>5</m_Priority>
  <m_deferredBoneAxis>Y</m_deferredBoneAxis>
  <m_Looped>false</m_Looped>
  <m_EarlyTransitionOut>true</m_EarlyTransitionOut>
  <m_SyncTrackingEnabled>false</m_SyncTrackingEnabled>
  <m_BlendTime>{data['blend']}</m_BlendTime>
  <m_BlendOutTime>{data['blend_out']}</m_BlendOutTime>
{condition("BumpType", "STRING", data['bump'])}
  <m_Events><m_EventName>SetVariable</m_EventName><m_Time>End</m_Time>\
<m_ParameterValue>BumpAnimFinished=true</m_ParameterValue></m_Events>
</animNode>
"""


def reaction_node(name, data):
    lines = [
        '<?xml version="1.0" encoding="utf-8"?>',
        "<animNode>",
        f"  <m_Name>{name}</m_Name>",
        f"  <m_AnimName>{data['clip']}</m_AnimName>",
        "  <m_ConditionPriority>10</m_ConditionPriority>",
        "  <m_Looped>false</m_Looped>",
        "  <m_StopAnimOnExit>true</m_StopAnimOnExit>",
        f"  <m_BlendTime>{data['blend']}</m_BlendTime>",
        f"  <m_BlendOutTime>{data['blend_out']}</m_BlendOutTime>",
        "  <m_SyncTrackingEnabled>false</m_SyncTrackingEnabled>",
        condition("hitreaction", "STRING", data["reaction"]),
        "  <m_Events><m_EventName>SetVariable</m_EventName><m_Time>End</m_Time>"
        # A bare name sets the variable to "" (AnimEventSetVariable: "name=" would split into the name "name=").
        "<m_ParameterValue>hitreaction</m_ParameterValue></m_Events>",
        "</animNode>",
    ]
    return "\n".join(lines) + "\n"


def main():
    for old in OUT.glob("*/PS_*.xml"):
        old.unlink()

    files = {}
    for name, stance in STANCES.items():
        stance["name"] = name
        for state, data in STATES.items():
            if name not in data["stances"]:
                continue
            files[f"{state}/PS_{name}.xml"] = stance_node(stance, data)

    for name, data in WALKS.items():
        files[f"movement/PS_{name}.xml"] = walk_node(name, data)

    for path, text in files.items():
        target = OUT / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(text)
    print(f"Wrote {len(files)} AnimSets to {OUT}")

    for old in ZOMBIE_OUT.glob("*/PS_*.xml"):
        old.unlink()
    for name, data in ZOMBIE_BUMPS.items():
        target = ZOMBIE_OUT / "bumped" / f"{name}.xml"
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(bump_node(name, data))
    print(f"Wrote {len(ZOMBIE_BUMPS)} zombie AnimSets to {ZOMBIE_OUT}")

    SURVIVOR_OUT.mkdir(parents=True, exist_ok=True)
    for name, data in SURVIVOR_REACTIONS.items():
        (SURVIVOR_OUT / f"{name}.xml").write_text(reaction_node(name, data))
    print(f"Wrote {len(SURVIVOR_REACTIONS)} survivor hit reaction AnimSets to {SURVIVOR_OUT}")


if __name__ == "__main__":
    main()
