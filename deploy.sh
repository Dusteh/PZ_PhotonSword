#!/usr/bin/env bash
# Copies this repo's mods (modtools.conf) into ~/Zomboid/mods for local testing; --release leaves the dev kit out.
# The shared steps are pz_modtools' tools/common/lib.sh (tools/common links to pz_modtools/common).
root="$(cd "$(dirname "$0")" && pwd)"
source "$root/tools/common/lib.sh" "$@"

for mod in "${MODS[@]}"; do
    clear_copies "$mod"
done

deploy PhotonSwordSF
# With the NPC mods' dev kits and tests (Project A-Life, Bandits, Echoes of Humanity): each does nothing, and its
# suite skips, without its NPC mod. Style Framework's NPC layer does the NPC work these test.
devkit PhotonSwordSF PS_DevKit.lua PS_DevKitTest.lua PS_Trailer.lua PSA_DevKit.lua PSA_DevKitTest.lua PSB_DevKitTest.lua \
    PSE_DevKit.lua PSE_DevKitTest.lua
deployed PhotonSwordSF

warn_if_running
