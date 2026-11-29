# Photon Sword and NPCs

Photon Sword works with other mods' NPCs through Style Framework, with no patch mod per NPC mod (until 2026-11-26
there were three: Photon Sword - Bandits, - Project A-Life and - Echoes of Humanity). Style Framework knows each NPC
mod (its README's Combat and NPCs sections: `SF_NpcEchoes.lua`, `SF_NpcALife.lua`, `SF_NpcBandits.lua`), and Photon
Sword registers its rules once: its hit guard (`PS.guardHit`, `PS_Deflect.lua`), the NPC sword
(`SF.addNpcWeapon`, `PS_NpcArms.lua`) and the NPC parry (`SF.registerNpcReaction`, `PS_NpcArms.lua`). So every NPC
mod gets the same features, options and defaults. A feature that needs something new from an NPC mod goes into Style
Framework's adapter for it, never into Photon Sword.

## Features

| # | Feature | What happens | Echoes of Humanity | Project A-Life | Bandits |
|---|---|---|---|---|---|
| 1 | **Guard deflects NPC bullets** | A shot at a player whose guard is up is rolled by `PS.judgeShot` / `PS.judgeLocalShot` with the Deflect options; a deflected bullet never lands. | the game's `Hit` | `BodyDamage.DamageFromWeapon` | `PlayerDamageModel.BulletHit` |
| 2 | **Deflected bullets strike back** | With Deflected Bullets Hit the Shooter on, through the NPC mod's own damage (`SF.hitNpc`). | the game's `Hit` | `HumanDamage.apply` | `Hit`, health synced as Bandits does |
| 3 | **Shotgun blasts soaked** | The blast lands and the soaked share is given back. | yes | yes | yes |
| 4 | **Guard drain** | A mod whose guard has a meter (the guard hooks) has deflections and blocks drain it; the server settles it in multiplayer. | yes | yes | `deflect` command |
| 4b | **Guard blocks NPC swords** | An NPC's photon sword strike at a guarding player who faces it, with the Block options; its pain cry and blood are muted. | the game's `Hit` | `BodyDamage.DamageFromWeapon` | `PlayerDamageModel.MeleeHit` |
| 4c | **NPC swords block players'** | An NPC holding a lit sword, on its feet and facing the player, blocks at **NPC Block Chance** (35) through `PS.npcBlocks`, one roll per strike. | the game's `Hit` | `AIFence.shield` | the game's `Hit` |
| 4d | **NPC swords block NPCs'** | The same at **NPC vs NPC Block Chance** (20), settled as the NPC mod's own blocked hit where it has one. | the game's `Hit` | `HumanDamage.shielded` (source `alife_duel`) | `Smack.onWorking` (source `bandits_duel`) |
| 4e | **NPCs parry** | A blocking NPC plays `PS_Parry` once where the block is decided (`PS.playNpcParry`, reaction `photonsword.parry`); its hurt reaction and next swing wait. | hit reaction `PSParry` (the `PS_SurvivorParry` node), **off** (`PS.SURVIVOR_PARRY`: it never showed reliably) | the preset `sf_photonsword_parry` | BumpType `PSParry` (the zombie `PS_parry` node) |
| 5 | **NPCs carry photon swords** | An NPC with a melee weapon (not bare hands) carries the ignited sword instead at **NPC Photon Sword Chance** (`NpcSpawnChance`, 2%), rolled once per NPC from its id where its mod has authority. | looked over every 2 s (`SF.armNpcHolding`); id: instance id | `ProfileHydrator.plan`; id: uid | `Bandit.ApplyVisuals`; id: name and bid |
| 6 | **Authored swords honored** | A profile naming `PhotonSword.PhotonSword` keeps it whatever the chance. | n/a | yes | yes |
| 7 | **Blade color** | **NPC Blade Color** (`NpcBladeColor`): Random (stable per NPC, `PS.npcBladeColor`) or one of the eight. | yes | yes | yes |
| 8 | **The blade is a real photon sword** | Every sword the NPC holds, swings or drops goes through `PS.issueNpcBlade` (damage multiplier, color). | yes | `ProfileHydrator.apply` | `BanditCompatibility.InstanceItem` |
| 9 | **Lit only for a fight** | Carried dark; it ignites as soon as the NPC fights or closes in (`SF.npcInCombat`) and goes out 4 s after (`PS_NpcBlades.lua`). | aiming, or just hit | `ALifeCombatPhase` | a Smack task, or an enemy within 6 tiles |
| 9b | **Light, hum, clean blade** | While lit, with each player's own options. | yes | yes | yes |
| 10 | **Lootable sword** | Left on the corpse; picked up, it gets a part-drained battery (`PS_PowerDrain.lua`). | yes | yes | yes |
| 11 | **No back-door spawns** | The NPC mod's own loot never hands out either type (`keepOutOfLoot`). | nothing to exclude | ModLoot `excludeExact` | nothing to exclude |
| 12 | **Sandbox** | The NPCs section of Photon Sword's page: `NpcSpawnChance` and `NpcBladeColor`, one setting for every NPC mod. | | | |

## Not supported

- NPCs don't use Photon Sword's stance, raise a guard, or deflect gunfire themselves.
- An A-Life NPC's strike at a bandit isn't blocked: A-Life hits bandits the game's way, outside `HumanDamage.apply`.
- In multiplayer, a player's strike on an NPC another machine runs is blocked only where the attacker's client
  settles it (A-Life's server-side hit report carries no attacker).
- NPC swings don't cut doors, walls or objects; NPC blades don't drain a battery.

## Testing

`PSTest.run()` runs a suite per NPC mod loaded (`dev/PSA_DevKitTest.lua`, `PSB_DevKitTest.lua`,
`PSE_DevKitTest.lua`, with `PSA_DevKit.lua` and `PSE_DevKit.lua` for spawning), deployed with Photon Sword's dev
kit; each skips without its NPC mod. Style Framework's offline tests cover the adapters with the NPC mods stubbed.
