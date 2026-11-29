"""Runs inside Blender (pz_modtools' pipeline): authors Photon Sword's Force-power animations on PZRig
(starting from Bob_Idle.x) so pzblend.sh can export them as Project Zomboid .x clips.

Clips (30 fps):
- PS_ForcePush (28f): Braced stance -> sharp open-palm forward Force shove, held at peak.
- PS_ForcePull (28f): Extended forward reach -> sharp yank back to chest with torso twist.
- PS_ForceThrow (28f): Right-hand windup behind shoulder -> decisive forward blade-throw release.
- PS_ForceGrip (30f): Authoritative Force-choke raised hand held steady (for channeled Grip).
- PS_ForceMeditate (30f): Centered calm meditative stance with hands poised at navel/chest (for channeled Meditate).
- PS_ForceStorm (28f): Dramatic two-handed Force Lightning thrust with fingers aimed forward.
- PS_ForceMind (26f): Classic Jedi mind-trick hand wave across the front (Suggestion, Fear, Sense, Drain).
- PS_ForceSurge (26f): Coiled athletic launch/projection stance (Leap, Rush, Reflect).

Right-hand prop (Bip01_Prop1) rigidly tracks Bip01_R_Hand using Bob_Idle's exact offset (and Bip01_Prop2 tracks
Bip01_L_Hand), so a held photon sword or weapon moves naturally with the hand.

Usage (from make_powers.py):
  blender --background --python power_author.py -- BLEND CLIP_NAME MODTOOLS IDLE.x
"""

import os
import sys

import bpy
import numpy as np

args = sys.argv[sys.argv.index("--") + 1:]
blend, clip_name, modtools, idle_path = args
here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, here)
sys.path.insert(0, modtools + "/blender")
sys.path.insert(0, modtools + "/common")

from animlib import Pose, _rodrigues, solve_leg, solve_limb  # noqa: E402
from pzanim import xfile  # noqa: E402
from pzblend import rig as pzrig  # noqa: E402

LEFT = np.array([1.0, 0.0, 0.0])
UP = np.array([0.0, 1.0, 0.0])
FWD = np.array([0.0, 0.0, -1.0])

ARMS = {
    "R": ("Bip01_R_UpperArm", "Bip01_R_Forearm", "Bip01_R_Hand"),
    "L": ("Bip01_L_UpperArm", "Bip01_L_Forearm", "Bip01_L_Hand"),
}


def unit(v):
    n = np.linalg.norm(v)
    return v / n if n > 1e-9 else v


def smooth(u):
    u = float(np.clip(u, 0.0, 1.0))
    return u * u * (3.0 - 2.0 * u)


def hand_axes(pose, side):
    hand = pose.position(f"Bip01_{side}_Hand")
    return pose.position(f"Bip01_{side}_Finger1") - hand, pose.position(f"Bip01_{side}_Finger0") - hand


def palm_sign(idle, side):
    fingers, thumb = hand_axes(idle, side)
    inward = -LEFT if side == "L" else LEFT
    return 1.0 if np.dot(np.cross(fingers, thumb), inward) > 0 else -1.0


def frame_mat(fingers, palm):
    f = unit(fingers)
    p = palm - np.dot(palm, f) * f
    if np.linalg.norm(p) < 1e-6:
        p = np.cross(f, UP if abs(f[1]) < 0.9 else LEFT)
    p = unit(p)
    return np.column_stack([f, p, np.cross(f, p)])


def hand_target(pose, side, sign, at, fingers, palm):
    cur_f, thumb = hand_axes(pose, side)
    cur_palm = sign * np.cross(cur_f, thumb)
    turn = frame_mat(fingers, palm) @ frame_mat(cur_f, cur_palm).T
    world = pose.world[f"Bip01_{side}_Hand"].copy()
    world[:3, :3] = world[:3, :3] @ turn.T
    world[3, :3] = at
    return world


def place(pose, side, sign, at, fingers, palm, elbow):
    solve_limb(pose, *ARMS[side], hand_target(pose, side, sign, at, fingers, palm), elbow)


def lerp_spec(a, b, u):
    u = smooth(u)
    out = {}
    for k in a:
        va, vb = a[k], b[k]
        if isinstance(va, dict):
            out[k] = lerp_spec(va, vb, u)
        elif isinstance(va, np.ndarray):
            out[k] = (1.0 - u) * va + u * vb
        else:
            out[k] = (1.0 - u) * va + u * vb
    return out


def eval_timeline(keyframes, t):
    if t <= keyframes[0][0]:
        return keyframes[0][1]
    if t >= keyframes[-1][0]:
        return keyframes[-1][1]
    for (t0, s0), (t1, s1) in zip(keyframes, keyframes[1:]):
        if t0 <= t <= t1:
            u = (t - t0) / max(t1 - t0, 1e-9)
            return lerp_spec(s0, s1, u)
    return keyframes[-1][1]


def idle_spec(idle, signs):
    spec = {
        "sink": 0.0,
        "lift": 0.0,
        "foot_l_off": np.zeros(3),
        "foot_r_off": np.zeros(3),
        "stance": 0.0,
        "even_stance": 0.0,
        "torso_yaw": 0.0,
        "torso_pitch": 0.0,
        "head_pitch": 0.0,
        "R": {},
        "L": {},
    }
    for side in "RL":
        f, th = hand_axes(idle, side)
        p = signs[side] * np.cross(f, th)
        sign_x = -1.0 if side == "R" else 1.0
        spec[side] = {
            "at": idle.position(f"Bip01_{side}_Hand"),
            "fingers": unit(f),
            "palm": unit(p),
            "elbow": unit(np.array([sign_x * 0.8, -0.4, 0.6])),
        }
    return spec


# Wide, grounded athletic combat stance (left foot forward-left, right foot braced back-right).
STANCE_FEET = {
    "L": np.array([0.115, 0.0654, -0.095]),
    "R": np.array([-0.100, 0.0654, 0.105]),
}
# Centered shoulder-width meditative stance.
EVEN_FEET = {
    "L": np.array([0.110, 0.0654, -0.015]),
    "R": np.array([-0.110, 0.0654, 0.015]),
}
STANCE_DROP = 0.032


def apply_spec(idle, signs, prop_rel, spec):
    pose = idle.copy()
    stance = float(np.clip(spec.get("stance", 0.0), 0.0, 1.0))
    even = float(np.clip(spec.get("even_stance", 0.0), 0.0, 1.0))
    lift = float(spec.get("lift", 0.0))
    foot_off = {
        "L": np.asarray(spec.get("foot_l_off", np.zeros(3)), dtype=float),
        "R": np.asarray(spec.get("foot_r_off", np.zeros(3)), dtype=float),
    }
    feet = {}
    for s in "RL":
        f = idle.world[f"Bip01_{s}_Foot"].copy()
        target_pos = f[3, :3].copy()
        if stance > 0:
            target_pos = (1.0 - stance) * target_pos + stance * STANCE_FEET[s]
        if even > 0:
            target_pos = (1.0 - even) * target_pos + even * EVEN_FEET[s]
        target_pos = target_pos + np.array([0.0, lift, 0.0]) + foot_off[s]
        f[3, :3] = target_pos
        feet[s] = f

    root = pose.world["Bip01"].copy()
    root[3, 1] += lift - spec["sink"] - STANCE_DROP * max(stance, even * 0.6)
    pose.set_world("Bip01", root)
    for s in "RL":
        solve_leg(pose, s, feet[s])

    yaw = np.radians(spec["torso_yaw"] / 2.0)
    pitch = np.radians(spec["torso_pitch"] / 2.0)
    for bone in ("Bip01_Spine", "Bip01_Spine1"):
        if abs(yaw) > 1e-6:
            pose.rotate_world(bone, _rodrigues(UP, yaw))
        if abs(pitch) > 1e-6:
            pose.rotate_world(bone, _rodrigues(LEFT, pitch))
    if abs(spec["torso_yaw"]) > 1e-6:
        pose.rotate_world("Bip01_Head", _rodrigues(UP, np.radians(-spec["torso_yaw"] * 0.75)))
    head_p = np.radians(spec["head_pitch"] - spec["torso_pitch"] * 0.6)
    if abs(head_p) > 1e-6:
        pose.rotate_world("Bip01_Head", _rodrigues(LEFT, head_p))

    for s in "RL":
        solve_leg(pose, s, feet[s])

    for s in "RL":
        hs = spec[s]
        at = hs["at"] + np.array([0.0, lift, 0.0])
        place(pose, s, signs[s], at, hs["fingers"], hs["palm"], hs["elbow"])

    if "Bip01_Prop1" in prop_rel:
        pose.set_world("Bip01_Prop1", prop_rel["Bip01_Prop1"] @ pose.world["Bip01_R_Hand"])
    if "Bip01_Prop2" in prop_rel:
        pose.set_world("Bip01_Prop2", prop_rel["Bip01_Prop2"] @ pose.world["Bip01_L_Hand"])
    return pose


def mk_hand(at, fingers, palm, elbow):
    return {
        "at": np.array(at, dtype=float),
        "fingers": unit(np.array(fingers, dtype=float)),
        "palm": unit(np.array(palm, dtype=float)),
        "elbow": unit(np.array(elbow, dtype=float)),
    }


def build_clip_defs(base):
    """Returns {clip_name: (n_frames, [(t, spec), ...])}."""
    # Model coordinates: +X left, +Y up (chest ~0.68, shoulder ~0.75, head ~0.83), -Z forward.

    # 1. PS_ForcePush: Coil back -> crisp open-palm left-hand Force shove (leaves right sword hand ready low-right).
    push_wind = {
        "sink": 0.025, "stance": 1.0, "even_stance": 0.0, "torso_yaw": 20.0, "torso_pitch": -5.0, "head_pitch": 0.0,
        "R": mk_hand([-0.19, 0.57, 0.04], FWD * 0.6 - UP * 0.5, LEFT * 0.8 + UP * 0.2, [-1.0, -0.5, 0.7]),
        "L": mk_hand([0.14, 0.65, -0.05], UP * 0.9 + FWD * 0.2, FWD * 0.9 - LEFT * 0.2, [1.0, -0.5, 0.6]),
    }
    push_peak = {
        "sink": 0.012, "stance": 1.0, "even_stance": 0.0, "torso_yaw": -18.0, "torso_pitch": 9.0, "head_pitch": 0.0,
        "R": mk_hand([-0.21, 0.55, 0.08], FWD * 0.5 - UP * 0.6, LEFT * 0.85, [-1.0, -0.4, 0.8]),
        "L": mk_hand([0.04, 0.69, -0.35], UP * 0.92 + FWD * 0.2, FWD * 0.98, [0.85, -0.6, 0.3]),
    }

    # 2. PS_ForcePull: Reach far forward with left hand -> yank sharply back to chest.
    pull_reach = {
        "sink": 0.015, "stance": 1.0, "even_stance": 0.0, "torso_yaw": -16.0, "torso_pitch": 8.0, "head_pitch": 0.0,
        "R": mk_hand([-0.18, 0.56, 0.05], FWD * 0.6 - UP * 0.5, LEFT * 0.85, [-1.0, -0.5, 0.7]),
        "L": mk_hand([0.05, 0.70, -0.34], FWD * 0.85 + UP * 0.3, -LEFT * 0.4 + UP * 0.6 - FWD * 0.3, [0.85, -0.5, 0.3]),
    }
    pull_yank = {
        "sink": 0.026, "stance": 1.0, "even_stance": 0.0, "torso_yaw": 22.0, "torso_pitch": -7.0, "head_pitch": 2.0,
        "R": mk_hand([-0.16, 0.61, -0.08], FWD * 0.7 + UP * 0.3, LEFT * 0.8 + UP * 0.3, [-1.0, -0.5, 0.6]),
        "L": mk_hand([0.16, 0.63, 0.02], UP * 0.6 - FWD * 0.5, -FWD * 0.7 - LEFT * 0.5, [1.0, -0.4, 0.8]),
    }

    # 3. PS_ForceThrow: Right-hand blade winds behind right shoulder -> decisive sidearm/overhand throw forward.
    throw_wind = {
        "sink": 0.022, "stance": 1.0, "even_stance": 0.0, "torso_yaw": -30.0, "torso_pitch": -6.0, "head_pitch": 2.0,
        "R": mk_hand([-0.26, 0.78, 0.08], UP * 0.6 - FWD * 0.6, FWD * 0.7 + LEFT * 0.5, [-1.0, -0.2, 0.6]),
        "L": mk_hand([0.12, 0.65, -0.20], FWD * 0.8 + UP * 0.3, -LEFT * 0.8 + UP * 0.2, [0.9, -0.5, 0.3]),
    }
    throw_release = {
        "sink": 0.010, "stance": 1.0, "even_stance": 0.0, "torso_yaw": 24.0, "torso_pitch": 10.0, "head_pitch": 0.0,
        "R": mk_hand([0.02, 0.68, -0.34], FWD * 0.9 + LEFT * 0.2, LEFT * 0.7 - UP * 0.5, [-0.8, -0.5, 0.3]),
        "L": mk_hand([0.20, 0.57, 0.06], -UP * 0.5 + FWD * 0.5, -LEFT * 0.9, [1.0, -0.4, 0.8]),
    }

    # 4. PS_ForceGrip: Iconic Force-choke — left hand rises to chest/eye height, fingers poised inward, held steady.
    grip_raise = {
        "sink": 0.010, "stance": 0.9, "even_stance": 0.0, "torso_yaw": -10.0, "torso_pitch": 2.0, "head_pitch": 0.0,
        "R": mk_hand([-0.18, 0.55, 0.02], -UP * 0.6 + FWD * 0.5, LEFT * 0.9, [-1.0, -0.5, 0.6]),
        "L": mk_hand([0.08, 0.66, -0.24], FWD * 0.7 + UP * 0.6, -LEFT * 0.5 + UP * 0.4 + FWD * 0.4, [0.9, -0.6, 0.3]),
    }
    grip_hold = {
        "sink": 0.008, "stance": 0.9, "even_stance": 0.0, "torso_yaw": -12.0, "torso_pitch": 3.0, "head_pitch": -2.0,
        "R": mk_hand([-0.19, 0.54, 0.04], -UP * 0.65 + FWD * 0.45, LEFT * 0.9, [-1.0, -0.5, 0.65]),
        "L": mk_hand([0.06, 0.74, -0.32], FWD * 0.6 + UP * 0.7, -LEFT * 0.4 + FWD * 0.6 - UP * 0.3, [0.85, -0.6, 0.25]),
    }

    # 5. PS_ForceMeditate: Centered calm stance, hands cupped/poised at lower chest, head bowed gently.
    med_in = {
        "sink": 0.008, "stance": 0.0, "even_stance": 1.0, "torso_yaw": 0.0, "torso_pitch": 0.0, "head_pitch": -4.0,
        "R": mk_hand([-0.14, 0.58, -0.16], FWD * 0.7 + LEFT * 0.5, UP * 0.8 + LEFT * 0.4, [-1.0, -0.6, 0.4]),
        "L": mk_hand([0.14, 0.58, -0.16], FWD * 0.7 - LEFT * 0.5, UP * 0.8 - LEFT * 0.4, [1.0, -0.6, 0.4]),
    }
    med_hold = {
        "sink": 0.012, "stance": 0.0, "even_stance": 1.0, "torso_yaw": 0.0, "torso_pitch": -2.0, "head_pitch": -8.0,
        "R": mk_hand([-0.08, 0.59, -0.20], LEFT * 0.65 + FWD * 0.65, UP * 0.85 + LEFT * 0.3, [-1.0, -0.6, 0.35]),
        "L": mk_hand([0.08, 0.59, -0.20], -LEFT * 0.65 + FWD * 0.65, UP * 0.85 - LEFT * 0.3, [1.0, -0.6, 0.35]),
    }

    # 6. PS_ForceStorm: Two-handed Force Lightning discharge — coil back then thrust both hands forward.
    storm_wind = {
        "sink": 0.028, "stance": 1.0, "even_stance": 0.0, "torso_yaw": 0.0, "torso_pitch": -7.0, "head_pitch": 2.0,
        "R": mk_hand([-0.14, 0.65, -0.06], FWD * 0.6 + UP * 0.6, FWD * 0.7 + LEFT * 0.4, [-1.0, -0.5, 0.6]),
        "L": mk_hand([0.14, 0.65, -0.06], FWD * 0.6 + UP * 0.6, FWD * 0.7 - LEFT * 0.4, [1.0, -0.5, 0.6]),
    }
    storm_peak = {
        "sink": 0.014, "stance": 1.0, "even_stance": 0.0, "torso_yaw": 0.0, "torso_pitch": 11.0, "head_pitch": -3.0,
        "R": mk_hand([-0.11, 0.69, -0.34], FWD * 0.92 + UP * 0.25, -UP * 0.7 + FWD * 0.5, [-0.9, -0.6, 0.3]),
        "L": mk_hand([0.11, 0.69, -0.34], FWD * 0.92 + UP * 0.25, -UP * 0.7 + FWD * 0.5, [0.9, -0.6, 0.3]),
    }

    # 7. PS_ForceMind: Classic Jedi mind-trick hand wave — left hand sweeps smoothly across in front of chest/brow.
    mind_start = {
        "sink": 0.008, "stance": 0.75, "even_stance": 0.0, "torso_yaw": -8.0, "torso_pitch": 0.0, "head_pitch": 0.0,
        "R": mk_hand([-0.17, 0.55, 0.02], -UP * 0.65 + FWD * 0.4, LEFT * 0.9, [-1.0, -0.5, 0.6]),
        "L": mk_hand([-0.04, 0.72, -0.24], UP * 0.75 + FWD * 0.5, FWD * 0.8 + LEFT * 0.4, [0.8, -0.6, 0.3]),
    }
    mind_sweep = {
        "sink": 0.006, "stance": 0.75, "even_stance": 0.0, "torso_yaw": 6.0, "torso_pitch": 2.0, "head_pitch": 0.0,
        "R": mk_hand([-0.18, 0.55, 0.03], -UP * 0.65 + FWD * 0.4, LEFT * 0.9, [-1.0, -0.5, 0.6]),
        "L": mk_hand([0.22, 0.73, -0.26], UP * 0.75 + FWD * 0.5, FWD * 0.85 - LEFT * 0.3, [0.95, -0.5, 0.3]),
    }

    # 8. PS_ForceSurge: Coiled athletic kinetic launch / barrier focus (Leap, Rush, Reflect).
    surge_coil = {
        "sink": 0.042, "stance": 1.0, "even_stance": 0.0, "torso_yaw": 0.0, "torso_pitch": 12.0, "head_pitch": -6.0,
        "R": mk_hand([-0.12, 0.58, -0.18], FWD * 0.7 + UP * 0.4, LEFT * 0.8 + UP * 0.3, [-1.0, -0.5, 0.4]),
        "L": mk_hand([0.12, 0.58, -0.18], FWD * 0.7 + UP * 0.4, -LEFT * 0.8 + UP * 0.3, [1.0, -0.5, 0.4]),
    }
    surge_burst = {
        "sink": 0.006, "stance": 1.0, "even_stance": 0.0, "torso_yaw": 0.0, "torso_pitch": -4.0, "head_pitch": 4.0,
        "R": mk_hand([-0.26, 0.66, -0.10], FWD * 0.6 - LEFT * 0.6, FWD * 0.8 + UP * 0.3, [-0.8, -0.6, 0.5]),
        "L": mk_hand([0.26, 0.66, -0.10], FWD * 0.6 + LEFT * 0.6, FWD * 0.8 + UP * 0.3, [0.8, -0.6, 0.5]),
    }

    # 9. PS_ForceLeap: True vertical Force Jump arc (coiled crouch -> high airborne tuck -> superhero crouch landing).
    z0 = np.zeros(3)
    leap_crouch = {
        "sink": 0.085, "lift": 0.0, "foot_l_off": z0, "foot_r_off": z0, "stance": 1.0, "even_stance": 0.0,
        "torso_yaw": 0.0, "torso_pitch": 18.0, "head_pitch": -4.0,
        "R": mk_hand([-0.22, 0.48, 0.06], -UP * 0.6 - FWD * 0.5, LEFT * 0.8, [-1.0, -0.3, 0.7]),
        "L": mk_hand([0.22, 0.48, 0.06], -UP * 0.6 - FWD * 0.5, -LEFT * 0.8, [1.0, -0.3, 0.7]),
    }
    leap_rise = {
        "sink": 0.0, "lift": 0.62, "foot_l_off": np.array([0.02, 0.14, 0.08]), "foot_r_off": np.array([-0.02, 0.04, 0.12]),
        "stance": 0.8, "even_stance": 0.0, "torso_yaw": 0.0, "torso_pitch": 8.0, "head_pitch": 6.0,
        "R": mk_hand([-0.26, 0.76, -0.14], UP * 0.6 + FWD * 0.6, LEFT * 0.7 + FWD * 0.4, [-0.8, -0.4, 0.5]),
        "L": mk_hand([0.26, 0.76, -0.14], UP * 0.6 + FWD * 0.6, -LEFT * 0.7 + FWD * 0.4, [0.8, -0.4, 0.5]),
    }
    leap_apex = {
        "sink": 0.0, "lift": 0.92, "foot_l_off": np.array([0.03, 0.24, -0.06]), "foot_r_off": np.array([-0.03, 0.18, 0.10]),
        "stance": 0.6, "even_stance": 0.0, "torso_yaw": 0.0, "torso_pitch": 14.0, "head_pitch": -4.0,
        "R": mk_hand([-0.30, 0.70, -0.16], FWD * 0.7 - LEFT * 0.5, -UP * 0.6 + FWD * 0.5, [-0.7, -0.5, 0.5]),
        "L": mk_hand([0.30, 0.70, -0.16], FWD * 0.7 + LEFT * 0.5, -UP * 0.6 + FWD * 0.5, [0.7, -0.5, 0.5]),
    }
    leap_land = {
        "sink": 0.090, "lift": 0.0, "foot_l_off": z0, "foot_r_off": z0, "stance": 1.0, "even_stance": 0.0,
        "torso_yaw": 0.0, "torso_pitch": 20.0, "head_pitch": -6.0,
        "R": mk_hand([-0.24, 0.50, -0.14], FWD * 0.7 - UP * 0.5, -UP * 0.8, [-1.0, -0.3, 0.5]),
        "L": mk_hand([0.24, 0.50, -0.14], FWD * 0.7 - UP * 0.5, -UP * 0.8, [1.0, -0.3, 0.5]),
    }

    # 10. PS_ForceChoked: Lifted 0.36m off the ground, hands clutching throat, head tilted back, legs kicking! (looped)
    choke_a = {
        "sink": 0.0, "lift": 0.36, "foot_l_off": np.array([0.04, 0.08, -0.10]), "foot_r_off": np.array([-0.04, 0.0, 0.10]),
        "stance": 0.0, "even_stance": 0.0, "torso_yaw": -6.0, "torso_pitch": -10.0, "head_pitch": 18.0,
        "R": mk_hand([-0.05, 0.76, -0.11], LEFT * 0.8 + UP * 0.3, -FWD * 0.8 + LEFT * 0.3, [-1.0, -0.2, -0.3]),
        "L": mk_hand([0.05, 0.76, -0.11], -LEFT * 0.8 + UP * 0.3, -FWD * 0.8 - LEFT * 0.3, [1.0, -0.2, -0.3]),
    }
    choke_b = {
        "sink": 0.0, "lift": 0.39, "foot_l_off": np.array([0.05, 0.0, 0.11]), "foot_r_off": np.array([-0.05, 0.10, -0.10]),
        "stance": 0.0, "even_stance": 0.0, "torso_yaw": 7.0, "torso_pitch": -12.0, "head_pitch": 22.0,
        "R": mk_hand([-0.06, 0.77, -0.12], LEFT * 0.8 + UP * 0.4, -FWD * 0.8 + LEFT * 0.3, [-1.0, -0.1, -0.3]),
        "L": mk_hand([0.06, 0.77, -0.12], -LEFT * 0.8 + UP * 0.4, -FWD * 0.8 - LEFT * 0.3, [1.0, -0.1, -0.3]),
    }

    # 11. PS_ForceCower: Crouched low, knees bent, both arms raised shielding face/head, trembling slightly (looped).
    cower_a = {
        "sink": 0.14, "lift": 0.0, "foot_l_off": z0, "foot_r_off": z0, "stance": 0.9, "even_stance": 0.0,
        "torso_yaw": -4.0, "torso_pitch": 26.0, "head_pitch": -18.0,
        "R": mk_hand([-0.08, 0.72, -0.18], UP * 0.6 + LEFT * 0.7, -FWD * 0.7 + LEFT * 0.4, [-0.9, -0.3, -0.4]),
        "L": mk_hand([0.08, 0.72, -0.18], UP * 0.6 - LEFT * 0.7, -FWD * 0.7 - LEFT * 0.4, [0.9, -0.3, -0.4]),
    }
    cower_b = {
        "sink": 0.15, "lift": 0.0, "foot_l_off": z0, "foot_r_off": z0, "stance": 0.9, "even_stance": 0.0,
        "torso_yaw": 4.0, "torso_pitch": 28.0, "head_pitch": -20.0,
        "R": mk_hand([-0.07, 0.71, -0.19], UP * 0.6 + LEFT * 0.7, -FWD * 0.7 + LEFT * 0.4, [-0.9, -0.3, -0.4]),
        "L": mk_hand([0.07, 0.71, -0.19], UP * 0.6 - LEFT * 0.7, -FWD * 0.7 - LEFT * 0.4, [0.9, -0.3, -0.4]),
    }

    # Add default lift/foot offsets to the existing grounded specs so lerp_spec sees matching keys.
    for sp in (push_wind, push_peak, pull_reach, pull_yank, throw_wind, throw_release,
               grip_raise, grip_hold, med_in, med_hold, storm_wind, storm_peak,
               mind_start, mind_sweep, surge_coil, surge_burst):
        sp["lift"] = 0.0
        sp["foot_l_off"] = z0
        sp["foot_r_off"] = z0

    return {
        "PS_ForcePush": (28, [(0.0, base), (0.28, push_wind), (0.56, push_peak), (1.0, push_peak)]),
        "PS_ForcePull": (28, [(0.0, base), (0.30, pull_reach), (0.60, pull_yank), (1.0, pull_yank)]),
        "PS_ForceThrow": (28, [(0.0, base), (0.30, throw_wind), (0.58, throw_release), (1.0, throw_release)]),
        "PS_ForceGrip": (30, [(0.0, base), (0.35, grip_raise), (0.68, grip_hold), (1.0, grip_hold)]),
        "PS_ForceMeditate": (30, [(0.0, base), (0.40, med_in), (0.75, med_hold), (1.0, med_hold)]),
        "PS_ForceStorm": (28, [(0.0, base), (0.28, storm_wind), (0.56, storm_peak), (1.0, storm_peak)]),
        "PS_ForceMind": (26, [(0.0, base), (0.30, mind_start), (0.72, mind_sweep), (1.0, mind_sweep)]),
        "PS_ForceSurge": (26, [(0.0, base), (0.32, surge_coil), (0.65, surge_burst), (1.0, surge_burst)]),
        "PS_ForceLeap": (26, [(0.0, base), (0.14, leap_crouch), (0.36, leap_rise), (0.56, leap_apex), (0.86, leap_land), (1.0, base)]),
        "PS_ForceChoked": (30, [(0.0, choke_a), (0.5, choke_b), (1.0, choke_a)]),
        "PS_ForceCower": (24, [(0.0, cower_a), (0.5, cower_b), (1.0, cower_a)]),
    }


bpy.ops.wm.open_mainfile(filepath=blend)
rig = bpy.data.objects["PZRig"]

idle_x = xfile.XFile(idle_path)
idle = Pose(idle_x)
signs = {s: palm_sign(idle, s) for s in "RL"}
prop_rel = {}
if "Bip01_Prop1" in idle.world:
    prop_rel["Bip01_Prop1"] = idle.world["Bip01_Prop1"] @ np.linalg.inv(idle.world["Bip01_R_Hand"])
if "Bip01_Prop2" in idle.world:
    prop_rel["Bip01_Prop2"] = idle.world["Bip01_Prop2"] @ np.linalg.inv(idle.world["Bip01_L_Hand"])

base = idle_spec(idle, signs)
defs = build_clip_defs(base)
if clip_name not in defs:
    sys.exit(f"power_author: unknown clip {clip_name}")
n_frames, timeline = defs[clip_name]

scene = bpy.context.scene
scene.render.fps, scene.render.fps_base = 30, 1
prefs = bpy.context.preferences.edit
old_interp = prefs.keyframe_new_interpolation_type
prefs.keyframe_new_interpolation_type = "LINEAR"
rig.animation_data_create()
stale = bpy.data.actions.get(clip_name)
if stale:
    bpy.data.actions.remove(stale)
action = bpy.data.actions.new(clip_name)
action.use_fake_user = True
rig.animation_data.action = action
previous = None
try:
    for i in range(n_frames):
        t = i / (n_frames - 1)
        spec = eval_timeline(timeline, t)
        pose = apply_spec(idle, signs, prop_rel, spec)
        previous = pzrig.set_pose(rig, pose.world, previous)
        for pb in rig.pose.bones:
            for path in ("location", "rotation_quaternion", "scale"):
                pb.keyframe_insert(path, frame=i, group=pb.name)
finally:
    prefs.keyframe_new_interpolation_type = old_interp

action["pz_ticks"] = idle_x.ticks
action.use_frame_range = True
action.frame_start, action.frame_end = 0, n_frames - 1

bpy.ops.wm.save_as_mainfile(filepath=blend)
print(f"power_author action={clip_name} frames={n_frames}")
