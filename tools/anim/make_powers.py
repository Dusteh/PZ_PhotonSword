#!/usr/bin/env python3
"""Builds Photon Sword's 8 Force-power .x clips through pz_modtools' Blender pipeline (pzblend.sh).

    python3 tools/anim/make_powers.py                 # build all 8 clips
    python3 tools/anim/make_powers.py PS_ForcePush    # build specific clip(s)

Writes:
  PhotonSword/Contents/mods/PhotonSwordSF/common/media/anims_X/PS/PS_Force*.x
"""

import os
import subprocess
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
MOD = ROOT / "PhotonSword/Contents/mods/PhotonSwordSF"
OUT = MOD / "common/media/anims_X/PS"
WORK = ROOT / ".working/powers"
MODTOOLS = ROOT.parent / "pz_modtools"
PZ = Path.home() / ".local/share/Steam/steamapps/common/ProjectZomboid/projectzomboid"
IDLE = PZ / "media/anims_X/Bob/Bob_Idle.x"
BLENDER = os.environ.get("BLENDER", "blender")

CLIPS = [
    "PS_ForcePush",
    "PS_ForcePull",
    "PS_ForceThrow",
    "PS_ForceGrip",
    "PS_ForceMeditate",
    "PS_ForceStorm",
    "PS_ForceMind",
    "PS_ForceSurge",
    "PS_ForceLeap",
    "PS_ForceChoked",
    "PS_ForceCower",
]
AIRBORNE = {"PS_ForceLeap", "PS_ForceChoked"}


def verify(clip_path, name):
    sys.path.insert(0, str(ROOT / "tools/common"))
    from pzanim import xfile
    made = xfile.XFile(clip_path)
    idle = xfile.XFile(IDLE)
    if getattr(made, "animation_name", None) != name:
        sys.exit(f"{clip_path.name}: internal AnimationSet name is {getattr(made, 'animation_name', None)!r}, want {name!r}")
    iworld = idle.world_matrices(idle.local_matrices(0))
    prop1_ref = iworld["Bip01_Prop1"] @ np.linalg.inv(iworld["Bip01_R_Hand"])
    prop2_ref = iworld["Bip01_Prop2"] @ np.linalg.inv(iworld["Bip01_L_Hand"])
    ticks = sorted({t for kinds in made.keys.values() for ks in kinds.values() for t, _ in ks})
    err_feet_y = err_prop1 = err_prop2 = err_root = max_lift = 0.0
    for t in ticks:
        m = made.world_matrices(made.local_matrices(t))
        max_lift = max(max_lift, float(m["Bip01"][3, 1] - iworld["Bip01"][3, 1]))
        if name not in AIRBORNE:
            for s in "RL":
                err_feet_y = max(err_feet_y, abs(float(m[f"Bip01_{s}_Foot"][3, 1] - iworld[f"Bip01_{s}_Foot"][3, 1])))
        err_prop1 = max(err_prop1, float(abs(m["Bip01_Prop1"] @ np.linalg.inv(m["Bip01_R_Hand"]) - prop1_ref).max()))
        err_prop2 = max(err_prop2, float(abs(m["Bip01_Prop2"] @ np.linalg.inv(m["Bip01_L_Hand"]) - prop2_ref).max()))
        err_root = max(err_root, float(abs(m["Translation_Data"] - iworld["Translation_Data"]).max()))
    print(f"{clip_path.name}: frames={len(ticks)} lift={max_lift:.2f} feet_y={err_feet_y:.2g} prop1={err_prop1:.2g} "
          f"prop2={err_prop2:.2g} root={err_root:.2g}")
    if err_feet_y > 2e-3 or max(err_prop1, err_prop2, err_root) > 1e-4:
        sys.exit(f"{clip_path.name}: verification failed")


def main():
    targets = sys.argv[1:] or CLIPS
    for name in targets:
        if name not in CLIPS:
            sys.exit(f"unknown clip {name!r}; expected one of: {', '.join(CLIPS)}")
    WORK.mkdir(parents=True, exist_ok=True)
    OUT.mkdir(parents=True, exist_ok=True)
    pzblend = ["bash", str(MODTOOLS / "blender/pzblend.sh")]
    for name in targets:
        blend = WORK / f"{name}.blend"
        subprocess.run(pzblend + ["import", str(IDLE), str(blend)], check=True)
        subprocess.run([BLENDER, "--background", "--python", str(HERE / "power_author.py"), "--",
                        str(blend), name, str(MODTOOLS), str(IDLE)], check=True)
        subprocess.run(pzblend + ["export", str(blend), str(OUT), "--action", name], check=True)
        verify(OUT / f"{name}.x", name)
    print(f"Wrote {len(targets)} power clip(s) to {OUT}")


if __name__ == "__main__":
    main()
