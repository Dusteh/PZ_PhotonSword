# Photon Sword

Read `tools/common/AGENTS.md` first: the conventions all our mod repos share. This file adds what's particular here.

One mod, `PhotonSword` (the sword). Photon Sword Forms (`PhotonSwordForms`, fighting styles on Senator's Martial
Arms) was discontinued on 2026-11-27: it can't run beside the current code or with Senator's Martial Arms as it is,
so it's gone from the repo (its last release is the tag `photonswordforms-v0.1.2`). There are no NPC patch mods: the three (`PhotonSwordALife`, `PhotonSwordBandits`,
`PhotonSwordEoH`) were folded into Style Framework on 2026-11-26. The README's "Development notes" list the
conventions in full; they match the shared file.

- Globals are only the namespace tables (`PhotonSword`, the options tables) and the
  `ISPhotonSword*` timed actions.
- Every client and server command checks its module, arguments and rate.
- `PhotonSword` requires Style Framework (`../style_framework`) and builds on its public API: hits on anyone come
  through its hit guards (`SF.addHitGuard`; the NPC mods' adapters are Style Framework's, not ours), NPCs carry the
  sword through `SF.addNpcWeapon` and parry through `SF.registerNpcReaction` (`PS_NpcArms.lua`, one global NPC
  chance and color), cutting is a
  heavy swing breaking things with `SF.strikeEnvironment`, the sandbox page's sections are `SF.addSandboxSection`, and
  its Guard key raises the guard: the sword deflects, and the pose is Style Framework's guard pose (Photon Sword's
  default, `photonsword.block`, plays `PSF_Block`; guarding doesn't aim). Its fighting style is `PS_Style.lua` (stays out while Forms is loaded),
  its nodes written by `tools/gen_style_animsets.py`. Anything an NPC mod needs goes into Style Framework's
  adapter for it (`SF_Npc<Mod>.lua`), never a patch mod here; `docs/NPCS.md` lists what NPCs do and where.
- It requires Artifact Parts too (`../artifact_parts`): the crystals' items are there, and `PS_Parts.lua` registers the
  sword's models for the parts (`tools/gen_parts.py`). `PS.swap` carries what's fitted between hilt and blade.
- The stance and guard clips are built by `tools/anim` (on `tools/common/pzanim`); regenerate and compare after
  changing a tool.
- Vanilla's `item Katana` is the baseline for weapon stats.

## Commands

- `./deploy.sh` installs the mod with the dev kits (`--release` without).
- Offline: `lua5.1 tests/offline.lua` (the photon powers, Style Framework stubbed), `lua5.1 tests/test_parts.lua`
  (the parts, with the real Artifact Parts) and `lua5.1 tests/test_shrine_show.lua` (the shrine in use).
- In game: `PSTest.run()` (or `PSTest.run("powers")`, `PSTest.list()`), results in
  `~/Zomboid/Lua/PhotonSwordTests.log`; `PSDevKit.give(getPlayer())`, `PSDevKit.duel()` (A-Life), `PSEDevKit.spawn()`,
  `PSEDevKit.status()` and `PSEDevKit.parryDemo()` (EoH; its suite is `PSTest.run("echoes")`). The NPC mods' kits
  and suites deploy with Photon Sword's dev kit and skip without their NPC mod.
- Art: `python3 tools/gen_art.py`.
