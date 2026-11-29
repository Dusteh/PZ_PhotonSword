#!/usr/bin/env python3
"""Generate Photon Sword's Force-power AnimSet XML nodes.

Writes:
  - 42/media/AnimSets/player/melee/photonsword/PSMoveForce*.xml (keyed on SFMove for Style Framework chains)
  - 42/media/AnimSets/player/{idle,aim,aim-strafe,strafe,movement}/PSForce*.xml (keyed on PSPower + PSPowerCasting)

Usage:
  python3 tools/gen_power_animsets.py
"""

from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ANIMSETS = ROOT / "PhotonSword/Contents/mods/PhotonSwordSF/42/media/AnimSets/player"
OUT_MELEE = ANIMSETS / "melee/photonsword"
CAST_STATES = ("idle", "aim", "aim-strafe", "strafe", "movement")

MOVES = [
    ("PSMoveForcePush", "PSForcePush", "ps.force_push", "PS_ForcePush"),
    ("PSMoveForcePull", "PSForcePull", "ps.force_pull", "PS_ForcePull"),
    ("PSMoveForceThrow", "PSForceThrow", "ps.force_throw", "PS_ForceThrow"),
    ("PSMoveForceGrip", "PSForceGrip", "ps.force_grip", "PS_ForceGrip"),
    ("PSMoveForceMeditate", "PSForceMeditate", "ps.force_meditate", "PS_ForceMeditate"),
    ("PSMoveForceStorm", "PSForceStorm", "ps.force_storm", "PS_ForceStorm"),
    ("PSMoveForceMind", "PSForceMind", "ps.force_mind", "PS_ForceMind"),
    ("PSMoveForceSurge", "PSForceSurge", "ps.force_surge", "PS_ForceSurge"),
    ("PSMoveForceLeap", "PSForceLeap", "ps.force_leap", "PS_ForceLeap"),
]
FULL_BODY_CLIPS = {"PS_ForceLeap"}

CHOKE_TEMPLATE = """<?xml version="1.0" encoding="utf-8"?>
<!-- Photon Sword's Force Grip victim animation ({who}/{state}): plays PS_ForceChoked (lifted off the ground,
     clutching throat, legs kicking) while PSGripped=true. Priority 300 / ConditionPriority 280 beats A-Life
     zombie-shell nodes (up to 230). Written by tools/gen_power_animsets.py. -->
<animNode>
\t<m_Name>PSForceChoked</m_Name>
\t<m_AnimName>PS_ForceChoked</m_AnimName>
\t<m_Looped>true</m_Looped>
\t<m_Priority>300</m_Priority>
\t<m_ConditionPriority>280</m_ConditionPriority>
\t<m_BlendTime>0.12</m_BlendTime>
\t<m_BlendOutTime>0.18</m_BlendOutTime>
\t<m_StopAnimOnExit>true</m_StopAnimOnExit>
\t<m_SyncTrackingEnabled>false</m_SyncTrackingEnabled>
\t<m_Conditions><m_Name>PSGripped</m_Name><m_Type>BOOL</m_Type><m_Value>true</m_Value></m_Conditions>
\t<m_SubStateBoneWeights><boneName>Bip01</boneName><weight>1</weight></m_SubStateBoneWeights>
</animNode>
"""

MELEE_TEMPLATE = """<?xml version="1.0" encoding="utf-8"?>
<!-- Photon Sword's Force-power move "{move_id}": plays {clip} (tools/anim/make_powers.py).
     Needs only SFMove and AimFloorAnim false so it plays in any Style Framework chain or technique.
     Written by tools/gen_power_animsets.py. -->
<animNode>
\t<m_Name>{node_name}</m_Name>
\t<m_Priority>10</m_Priority>
\t<m_ConditionPriority>10</m_ConditionPriority>
\t<m_AnimName>{clip}</m_AnimName>
\t<m_Looped>false</m_Looped>
\t<m_BlendTime>0.12</m_BlendTime>
\t<m_BlendOutTime>0.20</m_BlendOutTime>
\t<m_EarlyTransitionOut>true</m_EarlyTransitionOut>
\t<m_SpeedScale>CombatSpeed</m_SpeedScale>
\t<m_Conditions><m_Name>SFMove</m_Name><m_Type>STRING</m_Type><m_Value>{move_id}</m_Value></m_Conditions>
\t<m_Conditions><m_Name>AimFloorAnim</m_Name><m_Type>BOOL</m_Type><m_Value>false</m_Value></m_Conditions>
\t<m_Events><m_EventName>AttackAnim</m_EventName><m_Time>Start</m_Time><m_ParameterValue>TRUE</m_ParameterValue></m_Events>
\t<m_Events><m_EventName>BlockMovement</m_EventName><m_TimePc>0.1</m_TimePc><m_ParameterValue>TRUE</m_ParameterValue></m_Events>
\t<m_Events><m_EventName>AttackCollisionCheck</m_EventName><m_TimePc>0.45</m_TimePc><m_ParameterValue>MeleeSwing</m_ParameterValue></m_Events>
\t<m_Events><m_EventName>BlockMovement</m_EventName><m_Time>End</m_Time><m_ParameterValue>FALSE</m_ParameterValue></m_Events>
\t<m_Events><m_EventName>AttackAnim</m_EventName><m_Time>End</m_Time><m_ParameterValue>FALSE</m_ParameterValue></m_Events>
\t<m_Events><m_EventName>SetMeleeDelay</m_EventName><m_Time>End</m_Time><m_ParameterValue>10</m_ParameterValue></m_Events>
\t<m_SubStateBoneWeights><boneName>Bip01_Spine1</boneName></m_SubStateBoneWeights>
\t<m_SubStateBoneWeights><boneName>Bip01_Neck</boneName></m_SubStateBoneWeights>
\t<m_SubStateBoneWeights><boneName>Bip01_BackPack</boneName></m_SubStateBoneWeights>
\t<m_SubStateBoneWeights><boneName>Bip01_Prop1</boneName></m_SubStateBoneWeights>
\t<m_SubStateBoneWeights><boneName>Bip01_Prop2</boneName></m_SubStateBoneWeights>
\t<m_SubStateBoneWeights><boneName>Bip01_Spine</boneName><includeDescendants>false</includeDescendants></m_SubStateBoneWeights>
</animNode>
"""

FULL_WEIGHTS = "\t<m_SubStateBoneWeights><boneName>Bip01</boneName><weight>1</weight></m_SubStateBoneWeights>\n"
UPPER_WEIGHTS = (
    "\t<m_SubStateBoneWeights><boneName>Bip01_Spine1</boneName><weight>1</weight></m_SubStateBoneWeights>\n"
    "\t<m_SubStateBoneWeights><boneName>Bip01_Neck</boneName><weight>1</weight></m_SubStateBoneWeights>\n"
    "\t<m_SubStateBoneWeights><boneName>Bip01_BackPack</boneName><weight>1</weight></m_SubStateBoneWeights>\n"
    "\t<m_SubStateBoneWeights><boneName>Bip01_Prop1</boneName><weight>1</weight></m_SubStateBoneWeights>\n"
    "\t<m_SubStateBoneWeights><boneName>Bip01_Prop2</boneName><weight>1</weight></m_SubStateBoneWeights>\n"
    "\t<m_SubStateBoneWeights><boneName>Bip01_Spine</boneName><includeDescendants>false</includeDescendants><weight>1</weight></m_SubStateBoneWeights>\n"
)

COWER_TEMPLATE = """<?xml version="1.0" encoding="utf-8"?>
<!-- Photon Sword's Force Fear cower animation ({state}): plays PS_ForceCower (crouched, shielding head)
     while PSFearCower=true on IsoSurvivor/NPCs. Written by tools/gen_power_animsets.py. -->
<animNode>
\t<m_Name>PSForceCower</m_Name>
\t<m_AnimName>PS_ForceCower</m_AnimName>
\t<m_Looped>true</m_Looped>
\t<m_Priority>275</m_Priority>
\t<m_ConditionPriority>150</m_ConditionPriority>
\t<m_BlendTime>0.12</m_BlendTime>
\t<m_BlendOutTime>0.18</m_BlendOutTime>
\t<m_StopAnimOnExit>true</m_StopAnimOnExit>
\t<m_SyncTrackingEnabled>false</m_SyncTrackingEnabled>
\t<m_Conditions><m_Name>PSFearCower</m_Name><m_Type>BOOL</m_Type><m_Value>true</m_Value></m_Conditions>
\t<m_SubStateBoneWeights><boneName>Bip01</boneName><weight>1</weight></m_SubStateBoneWeights>
</animNode>
"""

CAST_TEMPLATE = """<?xml version="1.0" encoding="utf-8"?>
<!-- Photon Sword's hotkey Force-power node "{action_name}" ({state}): plays {clip} on PSPower="{clip}" and
     PSPowerCasting=true. PS_PowerMoves.lua clears both at clip end (or when a channeled power ends), letting
     m_BlendOutTime return to idle cleanly while holding the final pose during channels (Grip, Meditate).
     Written by tools/gen_power_animsets.py. -->
<animNode>
\t<m_Name>{action_name}</m_Name>
\t<m_AnimName>{clip}</m_AnimName>
\t<m_Looped>false</m_Looped>
\t<m_Priority>270</m_Priority>
\t<m_ConditionPriority>140</m_ConditionPriority>
\t<m_BlendTime>0.08</m_BlendTime>
\t<m_BlendOutTime>0.20</m_BlendOutTime>
\t<m_StopAnimOnExit>true</m_StopAnimOnExit>
\t<m_SyncTrackingEnabled>false</m_SyncTrackingEnabled>
\t<m_Conditions><m_Name>PSPower</m_Name><m_Type>STRING</m_Type><m_Value>{clip}</m_Value></m_Conditions>
\t<m_Conditions><m_Name>PSPowerCasting</m_Name><m_Type>BOOL</m_Type><m_Value>true</m_Value></m_Conditions>
{weights}</animNode>
"""


def main():
    OUT_MELEE.mkdir(parents=True, exist_ok=True)
    for node_name, action_name, move_id, clip in MOVES:
        (OUT_MELEE / f"{node_name}.xml").write_text(
            MELEE_TEMPLATE.format(node_name=node_name, move_id=move_id, clip=clip), encoding="utf-8")
        for state in CAST_STATES:
            out_dir = ANIMSETS / state
            out_dir.mkdir(parents=True, exist_ok=True)
            weights = FULL_WEIGHTS if (state in ("idle", "aim") or clip in FULL_BODY_CLIPS) else UPPER_WEIGHTS
            (out_dir / f"{action_name}.xml").write_text(
                CAST_TEMPLATE.format(action_name=action_name, clip=clip, state=state, weights=weights), encoding="utf-8")
    # Force Grip victim choke nodes (player/NPC and all zombie/A-Life-shell AnimSet states).
    choke_count = 0
    for who, states in (
        ("player", CAST_STATES),
        ("zombie", ("idle", "walktoward", "walktoward-network", "pathfind", "lunge", "lunge-network", "alerted", "bumped")),
    ):
        for state in states:
            out_dir = ANIMSETS.parent / who / state
            out_dir.mkdir(parents=True, exist_ok=True)
            (out_dir / "PSForceChoked.xml").write_text(
                CHOKE_TEMPLATE.format(who=who, state=state), encoding="utf-8")
            choke_count += 1
    # Force Fear cower nodes on player/NPC AnimSets (EoH IsoSurvivor).
    for state in CAST_STATES:
        out_dir = ANIMSETS / state
        out_dir.mkdir(parents=True, exist_ok=True)
        (out_dir / "PSForceCower.xml").write_text(COWER_TEMPLATE.format(state=state), encoding="utf-8")
    print(f"Wrote {len(MOVES)} melee + {len(MOVES) * len(CAST_STATES)} state + {choke_count} choke + {len(CAST_STATES)} cower AnimSet nodes")


if __name__ == "__main__":
    main()
