#!/usr/bin/env python3
"""Author PSF_Block, the photon sword's block pose, as a looped Project Zomboid animation.

Starts from vanilla's two-handed aim (Bob_IdleAimBat, frame 0), squares the torso, moves the
weapon bone (Bip01_Prop1) to a center guard (two-handed, hilt in front of the body's middle,
blade held vertical), then solves both arms with make_style_heavy's twist-aware hinge arm (elbow axis read
from the aim pose, the grip's twist split between forearm roll and wrist, the wrist's bend costed) so each
hand keeps a grip on the weapon without twisting the skinned sleeve into a balloon. The held pose breathes: over each loop the chest rises and the shoulders lift, the
body sinks and rises a little on planted feet, and the sword rides along in both hands.
The weapon's blade runs along Prop1's +Y axis.

With --parry DIR, also writes PSF_BlockParry there, a clip to play once over the block when it stops another photon
sword's strike (it was Photon Sword Forms', discontinued 2026-11-27; kept for a guard parry of our own): the blades meet, the strike drives the guard back toward
the chest and down, knocking the tip out toward the off side, and the body gives with it, rocking
back and sinking into the knees on planted feet; then the guard pushes back out to the held pose.

Usage: make_block.py [--pz PATH_TO_projectzomboid] [--parry DIR]
       (writes PhotonSword's common/media/anims_X/PS/PSF_Block.x, the guard pose of Photon Sword's style)
"""

import argparse
from pathlib import Path

import numpy as np

from animlib import xfile
from animlib import (DEFAULT_PZ, BREATH_KEYS, BREATH_SECONDS, CHEST_DEGREES, SHOULDER_DEGREES,
                     SINK, Pose, _rodrigues, rotation_between, solve_leg, write)
from make_parry import head_gap
from make_style_heavy import Arm, BIND, spun, twist_split, unit_rot

ROOT = Path(__file__).resolve().parents[2]
# Under common/, not 42/: the game only loads a mod's 42/media/anims_X if common/media/anims_X exists
# (ModelManager.loadHumanAnimations returns early otherwise), and clips aren't version-specific.
OUT = ROOT / "PhotonSword/Contents/mods/PhotonSwordSF/common/media/anims_X/PS/PSF_Block.x"
BASE = "media/anims_X/Bob/Bob_IdleAimBat.x"
NAME = "PSF_Block"

# The pose, in the model's space: +X is the character's left, +Y up, -Z forward.
GRIP = np.array([0.01, 0.58, -0.18])         # where the weapon bone (the grip) sits: centerline, mid-torso
BLADE = np.array([0.0, 1.0, -0.05])          # blade direction: straight up, tip a touch forward
TORSO_TURN = -45                              # degrees about Y to square the shoulders, split over the spine
# The arms are solved by make_style_heavy's hinge Arm: the elbow axis read from the aim pose, the grip's twist
# split between forearm roll and wrist, the wrist's bend costed anatomically. A minimal-rotation IK with a fixed
# grip roll left the forearm twisted and the skinned sleeve ballooned ("meatballing", in game and in Blender
# renders, 2026-11-28); the Arm search regrips and swings the elbow instead.
# Continuity: a breath frame prefers the previous frame's regrip and swing, so the loop doesn't jitter.
CONT = 0.5

# The breath (animlib.py's), plus:
SWORD_LIFT = 0.004     # the sword rises a touch on the inhale

# The parry (PSF_BlockParry): its length and keys (30 a second), when the blades meet, when the
# guard is back out; how far the strike drives the sword (back toward the chest and down) and knocks
# the blade over toward the off side (the blade stands in front of the face, so it can't tip back),
# and how the body gives (degrees back about the hips, sink into the knees).
PARRY_NAME = "PSF_BlockParry"
PARRY_SECONDS = 0.5
PARRY_KEYS = 15
PARRY_IMPACT = 0.06
PARRY_RECOVER = 0.42
PARRY_RECOIL = np.array([0.0, -0.03, 0.04])
PARRY_KNOCK = 14
PARRY_ROCK = 5
PARRY_SINK = 0.02


def solve_arms(pose, sword, grips, arms, last):
    """Each hand keeps its grip on the sword the cheapest twist-aware way; returns the picks for continuity."""
    picks = {}
    for side in "RL":
        cands = arms[side].candidates(pose, grips[side], sword)
        if last and side in last:
            spin0, swing0 = last[side]
            best = min(cands, key=lambda c: c[3] + CONT * (abs(c[0] - spin0) + abs(c[1] - swing0)))
        else:
            best = min(cands, key=lambda c: c[3])
        arms[side].apply(pose, best[4])
        picks[side] = (best[0], best[1])
    return picks


def build(clip, bind):
    """The held block pose, plus what each breath frame needs to rebuild it."""
    pose = Pose(clip)
    arms = {s: Arm(pose, bind, s) for s in "RL"}
    prop = pose.world["Bip01_Prop1"].copy()
    # Each hand's grip and Prop2 (the off-hand prop) relative to the weapon, from the vanilla pose.
    grips = {side: pose.world[f"Bip01_{side}_Hand"] @ np.linalg.inv(prop) for side in "RL"}
    prop2 = pose.world["Bip01_Prop2"] @ np.linalg.inv(pose.world["Bip01_L_Hand"])

    for bone in ("Bip01_Spine", "Bip01_Spine1"):
        pose.rotate_world(bone, _rodrigues(np.array([0, 1.0, 0]), np.radians(TORSO_TURN / 2)))

    target = prop.copy()
    target[:3, :3] = prop[:3, :3] @ rotation_between(prop[1, :3], BLADE).T
    target[3, :3] = GRIP
    pose.set_world("Bip01_Prop1", target)
    solve_arms(pose, target, grips, arms, None)
    pose.set_world("Bip01_Prop2", prop2 @ pose.world["Bip01_L_Hand"])
    return pose, grips, prop2, arms


def breathe(held, grips, prop2, arms, last, phase):
    """The held pose at phase (0-1) of a breath, and the arm picks for the next frame's continuity."""
    inhale = 0.5 - 0.5 * np.cos(2 * np.pi * phase)   # 0 at rest, 1 at the top of the breath
    pose = held.copy()
    feet = {side: held.world[f"Bip01_{side}_Foot"].copy() for side in "RL"}
    sword = held.world["Bip01_Prop1"].copy()
    drop = -SINK * (1 - inhale)

    root = pose.world["Bip01"].copy()
    root[3, 1] += drop
    pose.set_world("Bip01", root)
    for side in "RL":
        solve_leg(pose, side, feet[side])

    # Chest up and back, head held level, shoulders lifted.
    chest = np.radians(CHEST_DEGREES * inhale)
    pose.rotate_world("Bip01_Spine1", _rodrigues(np.array([1.0, 0, 0]), chest))
    pose.rotate_world("Bip01_Head", _rodrigues(np.array([1.0, 0, 0]), -chest))
    for side, sign in (("L", 1), ("R", -1)):
        pose.rotate_world(f"Bip01_{side}_Clavicle",
                          _rodrigues(np.array([0, 0, 1.0]), np.radians(sign * SHOULDER_DEGREES * inhale)))

    sword[3, 1] += drop + SWORD_LIFT * inhale
    pose.set_world("Bip01_Prop1", sword)
    picks = solve_arms(pose, sword, grips, arms, last)
    pose.set_world("Bip01_Prop2", prop2 @ pose.world["Bip01_L_Hand"])
    return pose, picks


def parry_frame(held, grips, prop2, arms, last, t):
    """PSF_BlockParry at t seconds: the held block, breathing, driven back by a strike and recovering."""
    pose, picks = breathe(held, grips, prop2, arms, last, t / BREATH_SECONDS % 1)
    if t <= 0 or t >= PARRY_RECOVER:
        return pose, picks
    # Snaps back at the hit, eases out again.
    if t < PARRY_IMPACT:
        hit = (t / PARRY_IMPACT) ** 2
    else:
        u = (t - PARRY_IMPACT) / (PARRY_RECOVER - PARRY_IMPACT)
        hit = 1 - u * u * (3 - 2 * u)
    feet = {side: pose.world[f"Bip01_{side}_Foot"].copy() for side in "RL"}
    sword = pose.world["Bip01_Prop1"].copy()
    root = pose.world["Bip01"].copy()
    root[3, 1] -= PARRY_SINK * hit
    pose.set_world("Bip01", root)
    # The legs hang from the spine, so put the feet back after rocking it.
    pose.rotate_world("Bip01_Spine", _rodrigues(np.array([1.0, 0, 0]), np.radians(-PARRY_ROCK * hit)))
    for side in "RL":
        solve_leg(pose, side, feet[side])
    # The blade is knocked over about the grip, its tip out toward the off side (+X).
    knock = _rodrigues(np.array([0, 0, 1.0]), np.radians(PARRY_KNOCK * hit))
    sword[:3, :3] = sword[:3, :3] @ knock.T
    sword[3, :3] += PARRY_RECOIL * hit + np.array([0, -PARRY_SINK * hit, 0])
    pose.set_world("Bip01_Prop1", sword)
    picks = solve_arms(pose, sword, grips, arms, picks)
    pose.set_world("Bip01_Prop2", prop2 @ pose.world["Bip01_L_Hand"])
    return pose, picks


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--pz", type=Path, default=DEFAULT_PZ, help="the game's projectzomboid folder")
    parser.add_argument("--out", type=Path, default=OUT)
    parser.add_argument("--parry", type=Path, help="also write PSF_BlockParry.x into this folder")
    args = parser.parse_args()

    clip = xfile.XFile(args.pz / BASE)
    bind = {n: np.linalg.inv(o) for n, _, _, o in xfile.XFile(args.pz / BIND).skins}
    held, grips, prop2, arms = build(clip, bind)
    frames, picks = [], []
    last = None
    for i in range(BREATH_KEYS + 1):
        phase = (i % BREATH_KEYS) / BREATH_KEYS
        pose, last = breathe(held, grips, prop2, arms, last, phase)
        frames.append((round(i / BREATH_KEYS * BREATH_SECONDS * clip.ticks), pose))
        picks.append(last)
    # How far the feet slide and the hands slip off their picked grip over the loop (should be ~0).
    slide = max(np.linalg.norm(p.position(f"Bip01_{s}_Foot") - held.position(f"Bip01_{s}_Foot"))
                for _, p in frames for s in "RL")
    slip = max(np.linalg.norm((p.world[f"Bip01_{s}_Hand"] @ np.linalg.inv(p.world["Bip01_Prop1"]))[3, :3]
                              - spun(grips[s], pk[s][0])[3, :3])
               for (_, p), pk in zip(frames, picks) for s in "RL")
    twist = max(abs(np.degrees(twist_split((unit_rot(p.world[f"Bip01_{s}_Forearm"]).T @
                                            unit_rot(p.world[f"Bip01_{s}_Hand"])) @ arms[s].hand_rel.T,
                                           arms[s].fore_axis)[0]))
                for _, p in frames for s in "RL")
    strain = max(arms[s].strain(unit_rot(p.world[f"Bip01_{s}_Forearm"]), unit_rot(p.world[f"Bip01_{s}_Hand"]))
                 for _, p in frames for s in "RL")
    print(f"{len(frames)} keys over {BREATH_SECONDS}s; feet slide {slide:.2g}, hands slip {slip:.2g}, "
          f"worst grip twist {twist:.0f} deg, wrist strain {strain:.2f}")
    write(clip, frames, args.out, NAME)
    if not args.parry:
        return

    parry, parry_picks, last = [], [], None
    for i in range(PARRY_KEYS + 1):
        prev = last
        pose, last = parry_frame(held, grips, prop2, arms, last, i / PARRY_KEYS * PARRY_SECONDS)
        parry.append((round(i / PARRY_KEYS * PARRY_SECONDS * clip.ticks), pose))
        parry_picks.append(prev)
    slide = max(np.linalg.norm(p.position(f"Bip01_{s}_Foot") - held.position(f"Bip01_{s}_Foot"))
                for _, p in parry for s in "RL")
    slip = max(np.linalg.norm((p.world[f"Bip01_{s}_Hand"] @ np.linalg.inv(p.world["Bip01_Prop1"]))[3, :3]
                              - grips[s][3, :3]) for _, p in parry for s in "RL")
    joins = max(np.abs(parry[-1][1].world[n] -
                       breathe(held, grips, prop2, arms, parry_picks[-1],
                               PARRY_SECONDS / BREATH_SECONDS % 1)[0].world[n]).max()
                for n in held.world)
    gap = min(head_gap(clip, p) for _, p in parry)
    print(f"{PARRY_NAME}: {len(parry)} keys over {PARRY_SECONDS}s; feet slide {slide:.2g}, hands slip {slip:.2g}, "
          f"rejoins the block within {joins:.2g}; blade clears the head by {gap:.3f} (held: {head_gap(clip, held):.3f})")
    write(clip, parry, args.parry / f"{PARRY_NAME}.x", PARRY_NAME)


if __name__ == "__main__":
    main()
